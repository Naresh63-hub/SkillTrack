import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../core/database/database_helper.dart';
import '../models/achievement.dart';
import '../models/certificate.dart';
import '../models/education.dart';
import '../models/project.dart';
import '../models/skill.dart';
import '../models/student_profile.dart';
import 'supabase_auth_service.dart';
import 'sync_event_bus.dart';

/// Bi-directional offline-first cloud sync engine backed by Supabase Postgres
/// (`sync_entities`, `public_portfolios`) and Supabase Realtime (`postgres_changes`).
class CloudSyncService {
  static final CloudSyncService instance = CloudSyncService._internal();
  CloudSyncService._internal();

  static const Uuid _uuid = Uuid();
  static const String _prefTableName = 'user_preferences';

  final DatabaseHelper _dbHelper = DatabaseHelper.instance;
  final Map<String, Set<String>> _tableColumnsCache = {};

  RealtimeChannel? _channel;
  StreamSubscription<AuthState>? _authSub;
  Timer? _pushDebounceTimer;
  Timer? _periodicPullTimer;
  bool _initialized = false;
  bool _isSyncing = false;
  bool _pendingSyncAfterCurrent = false;
  DateTime? _lastSyncCompletedAt;

  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// Initializes listeners for local outbox changes, auth state changes,
  /// and Supabase Realtime events. Safe to call multiple times.
  void initialize() {
    if (_initialized) return;
    _initialized = true;

    DatabaseHelper.onOutboxQueued = () {
      _refreshPendingCount();
      schedulePush();
    };

    _authSub?.cancel();
    _authSub = SupabaseAuthService.instance.onAuthStateChange?.listen((data) {
      if (data.event == AuthChangeEvent.signedIn ||
          data.event == AuthChangeEvent.tokenRefreshed) {
        subscribeRealtime();
        syncAll();
      } else if (data.event == AuthChangeEvent.signedOut) {
        unsubscribeRealtime();
        SyncEventBus.instance.updateStatus(
          const SyncStatusInfo(
            state: SyncConnectionState.idle,
            pendingCount: 0,
            realtimeConnected: false,
          ),
        );
      }
    });

    if (SupabaseAuthService.instance.isAuthenticated) {
      // Defer initial realtime + cloud sync slightly so startup UI & DB queries finish uncontended.
      Future.delayed(const Duration(milliseconds: 500), () {
        if (!_initialized) return;
        subscribeRealtime();
        syncAll();
      });
    } else {
      Future.delayed(const Duration(milliseconds: 400), () {
        if (_initialized) _refreshPendingCount();
      });
    }
  }

  void dispose() {
    _pushDebounceTimer?.cancel();
    _periodicPullTimer?.cancel();
    _authSub?.cancel();
    unsubscribeRealtime();
    _initialized = false;
  }

  /// Schedules a debounced background push when local writes occur.
  void schedulePush({Duration delay = const Duration(milliseconds: 450)}) {
    _pushDebounceTimer?.cancel();
    _pushDebounceTimer = Timer(delay, () {
      pushPendingChanges();
    });
  }

  /// Subscribes to live Postgres changes on `public.sync_entities` for the
  /// signed-in user so edits on Web or Mobile reflect live within ~200ms.
  Future<void> subscribeRealtime() async {
    final client = _client;
    final user = SupabaseAuthService.instance.currentUser;
    if (client == null || user == null) return;

    await unsubscribeRealtime();

    try {
      final channelName = 'sync_entities_${user.id}';
      _channel = client
          .channel(channelName)
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'sync_entities',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: user.id,
            ),
            callback: (payload) {
              _handleRealtimePayload(payload);
            },
          )
          .subscribe((status, [error]) {
        final isSubscribed = status == RealtimeSubscribeStatus.subscribed;
        final current = SyncEventBus.instance.statusNotifier.value;
        SyncEventBus.instance.updateStatus(
          current.copyWith(realtimeConnected: isSubscribed),
        );
      });

      // Lightweight fallback heartbeat pull every 45s while app is open
      _periodicPullTimer?.cancel();
      _periodicPullTimer = Timer.periodic(
        const Duration(seconds: 45),
        (_) => pullRemoteChanges(),
      );
    } catch (e) {
      debugPrint('CloudSyncService.subscribeRealtime notice: $e');
    }
  }

  Future<void> unsubscribeRealtime() async {
    _periodicPullTimer?.cancel();
    _periodicPullTimer = null;
    final client = _client;
    final ch = _channel;
    _channel = null;
    if (client != null && ch != null) {
      try {
        await client.removeChannel(ch);
      } catch (_) {}
    }
  }

  Future<void> _handleRealtimePayload(PostgresChangePayload payload) async {
    try {
      Map<String, dynamic>? record;
      if (payload.eventType == PostgresChangeEvent.delete) {
        final oldRec = payload.oldRecord;
        if (oldRec.isNotEmpty) {
          record = {
            ...oldRec,
            'is_deleted': true,
          };
        }
      } else {
        if (payload.newRecord.isNotEmpty) {
          record = payload.newRecord;
        }
      }

      if (record == null) return;

      final changedTable = await applyRemoteEntity(record);
      if (changedTable != null) {
        SyncEventBus.instance.notifyTablesChanged({changedTable});
        final current = SyncEventBus.instance.statusNotifier.value;
        SyncEventBus.instance.updateStatus(
          current.copyWith(
            state: SyncConnectionState.synced,
            lastSyncedAt: DateTime.now(),
            clearError: true,
          ),
        );
      }
    } catch (e) {
      debugPrint('Realtime payload error: $e');
    }
  }

  /// Lightweight sync helper for lifecycle resume events so quick app switches
  /// do not hammer SQLite and network repeatedly.
  Future<bool> syncIfStale({Duration minInterval = const Duration(seconds: 25)}) async {
    final last = _lastSyncCompletedAt;
    if (last != null && DateTime.now().difference(last) < minInterval) {
      final pending = await getPendingOutboxCount();
      if (pending == 0) return true;
    }
    return syncAll();
  }

  /// Runs a complete two-way sync:
  /// 1. Enqueues any pre-existing unsynced local rows
  /// 2. Pushes local outbox mutations to Supabase
  /// 3. Pulls remote deltas since `last_pulled_at`
  /// 4. Syncs daily focus / streak preferences
  Future<bool> syncAll({bool forceBackfill = false}) async {
    final client = _client;
    final user = SupabaseAuthService.instance.currentUser;
    if (client == null || user == null) {
      await _refreshPendingCount();
      return false;
    }

    if (_isSyncing) {
      _pendingSyncAfterCurrent = true;
      return true;
    }

    _isSyncing = true;
    final currentStatus = SyncEventBus.instance.statusNotifier.value;
    SyncEventBus.instance.updateStatus(
      currentStatus.copyWith(
        state: SyncConnectionState.syncing,
        clearError: true,
      ),
    );

    try {
      await _dbHelper.enqueueAllUnsyncedRows(force: forceBackfill);
      await pushPreferences();
      await pushPendingChanges(fromSyncAll: true);
      await pullRemoteChanges(fromSyncAll: true);
      _lastSyncCompletedAt = DateTime.now();

      final pending = await getPendingOutboxCount();
      SyncEventBus.instance.updateStatus(
        SyncEventBus.instance.statusNotifier.value.copyWith(
          state: SyncConnectionState.synced,
          pendingCount: pending,
          lastSyncedAt: DateTime.now(),
          clearError: true,
        ),
      );
      return true;
    } catch (e) {
      debugPrint('CloudSyncService.syncAll error: $e');
      final pending = await getPendingOutboxCount();
      SyncEventBus.instance.updateStatus(
        SyncEventBus.instance.statusNotifier.value.copyWith(
          state: SyncConnectionState.error,
          pendingCount: pending,
          errorMessage: e.toString(),
        ),
      );
      return false;
    } finally {
      _isSyncing = false;
      if (_pendingSyncAfterCurrent) {
        _pendingSyncAfterCurrent = false;
        schedulePush(delay: const Duration(milliseconds: 250));
      }
    }
  }

  /// Pushes queued local outbox items to `public.sync_entities`.
  Future<void> pushPendingChanges({bool fromSyncAll = false}) async {
    final client = _client;
    final user = SupabaseAuthService.instance.currentUser;
    if (client == null || user == null) return;
    if (!fromSyncAll && _isSyncing) return;

    final db = await _dbHelper.database;
    final outboxRows = await db.query('sync_outbox', orderBy: 'id ASC');
    if (outboxRows.isEmpty) {
      await _refreshPendingCount();
      return;
    }

    if (!fromSyncAll) {
      SyncEventBus.instance.updateStatus(
        SyncEventBus.instance.statusNotifier.value.copyWith(
          state: SyncConnectionState.syncing,
          clearError: true,
        ),
      );
    }

    final batch = <Map<String, dynamic>>[];
    final pushedIds = <int>[];
    final syncedRecords = <(String table, String syncId, bool isDelete)>[];
    final touchedTables = <String>{};

    for (final item in outboxRows) {
      final outboxId = item['id'] as int;
      final tableName = item['table_name'] as String;
      final syncId = item['sync_id'] as String;
      final op = item['operation'] as String;
      final payloadJson = item['payload_json'] as String?;
      final createdAt = item['created_at'] as String;

      Map<String, dynamic> decoded = {};
      if (payloadJson != null && payloadJson.isNotEmpty) {
        try {
          decoded = Map<String, dynamic>.from(jsonDecode(payloadJson) as Map);
        } catch (_) {}
      }

      final updatedAt = (decoded['updated_at'] as String?) ?? createdAt;
      batch.add({
        'sync_id': syncId,
        'user_id': user.id,
        'table_name': tableName,
        'data': decoded,
        'updated_at': updatedAt,
        'is_deleted': op == 'delete',
      });
      pushedIds.add(outboxId);
      syncedRecords.add((tableName, syncId, op == 'delete'));
      touchedTables.add(tableName);
    }

    try {
      // Upload in chunks of 100 to stay well within payload limits
      for (var i = 0; i < batch.length; i += 100) {
        final chunk = batch.sublist(
          i,
          i + 100 > batch.length ? batch.length : i + 100,
        );
        await client.from('sync_entities').upsert(chunk, onConflict: 'sync_id');
      }

      await db.transaction((txn) async {
        for (final id in pushedIds) {
          await txn.delete('sync_outbox', where: 'id = ?', whereArgs: [id]);
        }
        for (final rec in syncedRecords) {
          if (!rec.$3 && DatabaseHelper.syncedTables.contains(rec.$1)) {
            await txn.update(
              rec.$1,
              {'sync_status': 'synced'},
              where: 'sync_id = ?',
              whereArgs: [rec.$2],
            );
          }
        }
      });

      await _publishPublicPortfolioIfNeeded(touchedTables);

      final pending = await getPendingOutboxCount();
      if (!fromSyncAll) {
        SyncEventBus.instance.updateStatus(
          SyncEventBus.instance.statusNotifier.value.copyWith(
            state: SyncConnectionState.synced,
            pendingCount: pending,
            lastSyncedAt: DateTime.now(),
            clearError: true,
          ),
        );
      }
    } catch (e) {
      debugPrint('CloudSyncService.pushPendingChanges error: $e');
      if (!fromSyncAll) {
        final pending = await getPendingOutboxCount();
        SyncEventBus.instance.updateStatus(
          SyncEventBus.instance.statusNotifier.value.copyWith(
            state: SyncConnectionState.error,
            pendingCount: pending,
            errorMessage: e.toString(),
          ),
        );
      }
    }
  }

  /// Pulls remote deltas created/updated after `last_pulled_at`.
  Future<void> pullRemoteChanges({bool fromSyncAll = false}) async {
    final client = _client;
    final user = SupabaseAuthService.instance.currentUser;
    if (client == null || user == null) return;

    final db = await _dbHelper.database;
    final syncedUser = await _getMetadata(db, 'synced_user_id');
    String lastPulledAt = '1970-01-01T00:00:00.000Z';
    if (syncedUser == user.id) {
      lastPulledAt =
          (await _getMetadata(db, 'last_pulled_at')) ?? lastPulledAt;
    } else {
      await _setMetadata(db, 'synced_user_id', user.id);
    }

    try {
      final response = await client
          .from('sync_entities')
          .select()
          .eq('user_id', user.id)
          .gt('updated_at', lastPulledAt)
          .order('updated_at', ascending: true);

      final records = (response as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      if (records.isEmpty) return;

      // Sort records in parent-first table order so FK resolution never misses
      final tableOrder = <String, int>{};
      for (var i = 0; i < DatabaseHelper.syncedTables.length; i++) {
        tableOrder[DatabaseHelper.syncedTables[i]] = i;
      }
      records.sort((a, b) {
        final aIdx = tableOrder[a['table_name']] ?? 999;
        final bIdx = tableOrder[b['table_name']] ?? 999;
        if (aIdx != bIdx) return aIdx.compareTo(bIdx);
        final aTime = (a['updated_at'] as String?) ?? '';
        final bTime = (b['updated_at'] as String?) ?? '';
        return aTime.compareTo(bTime);
      });

      final changedTables = <String>{};
      String maxUpdatedAt = lastPulledAt;

      for (final record in records) {
        final changed = await applyRemoteEntity(record);
        if (changed != null) {
          changedTables.add(changed);
        }
        final recUpdated = record['updated_at'] as String?;
        if (recUpdated != null && recUpdated.compareTo(maxUpdatedAt) > 0) {
          maxUpdatedAt = recUpdated;
        }
      }

      await _setMetadata(db, 'last_pulled_at', maxUpdatedAt);

      if (changedTables.isNotEmpty) {
        SyncEventBus.instance.notifyTablesChanged(changedTables);
      }
    } catch (e) {
      debugPrint('CloudSyncService.pullRemoteChanges error: $e');
      if (fromSyncAll) rethrow;
    }
  }

  /// Applies a single remote `sync_entities` row into local SQLite or SharedPreferences.
  /// Returns the local table name if data changed, otherwise `null`.
  Future<String?> applyRemoteEntity(Map<String, dynamic> record) async {
    final tableName = record['table_name'] as String?;
    final syncId = record['sync_id'] as String?;
    final isDeleted = record['is_deleted'] == true;
    final remoteUpdatedAt =
        (record['updated_at'] as String?) ?? DateTime.now().toUtc().toIso8601String();

    if (tableName == null || syncId == null || syncId.isEmpty) return null;

    if (tableName == _prefTableName) {
      final rawData = record['data'];
      if (rawData is Map) {
        await _applyRemotePreferences(
          Map<String, dynamic>.from(rawData),
          remoteUpdatedAt,
        );
        return _prefTableName;
      }
      return null;
    }

    if (!DatabaseHelper.syncedTables.contains(tableName)) return null;

    final db = await _dbHelper.database;

    // Respect newer local deletions
    final tombstones = await db.query(
      'sync_tombstones',
      where: 'sync_id = ?',
      whereArgs: [syncId],
      limit: 1,
    );
    if (tombstones.isNotEmpty) {
      final deletedAt = tombstones.first['deleted_at'] as String? ?? '';
      if (!isDeleted && _isAfterOrEqual(deletedAt, remoteUpdatedAt)) {
        return null;
      }
    }

    DatabaseHelper.suppressOutboxRecording = true;
    try {
      if (isDeleted) {
        final deleted = await db.delete(
          tableName,
          where: 'sync_id = ?',
          whereArgs: [syncId],
        );
        await db.insert(
          'sync_tombstones',
          {
            'sync_id': syncId,
            'table_name': tableName,
            'deleted_at': remoteUpdatedAt,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        await db.delete('sync_outbox', where: 'sync_id = ?', whereArgs: [syncId]);
        return deleted > 0 ? tableName : null;
      }

      final rawData = record['data'];
      if (rawData is! Map) return null;
      final incoming = Map<String, dynamic>.from(rawData);

      // Resolve portable `*_sync_id` values back into local integer foreign keys
      final fkSpec = DatabaseHelper.foreignKeyMappings[tableName];
      if (fkSpec != null) {
        for (final entry in fkSpec.entries) {
          final localCol = entry.key;
          final parentTable = entry.value[0];
          final remoteKey = entry.value[1];
          final parentSyncId = incoming.remove(remoteKey) as String?;
          if (parentSyncId != null && parentSyncId.isNotEmpty) {
            final parents = await db.query(
              parentTable,
              columns: ['id'],
              where: 'sync_id = ?',
              whereArgs: [parentSyncId],
              limit: 1,
            );
            if (parents.isNotEmpty) {
              incoming[localCol] = parents.first['id'];
            }
          }
        }
      }

      incoming['sync_id'] = syncId;
      incoming['updated_at'] = remoteUpdatedAt;
      incoming['sync_status'] = 'synced';
      incoming.remove('id');

      // Filter strictly to columns present in local SQLite schema
      final validCols = await _getTableColumns(db, tableName);
      final sanitized = <String, dynamic>{};
      for (final entry in incoming.entries) {
        if (validCols.contains(entry.key)) {
          sanitized[entry.key] = entry.value;
        }
      }

      // Check existing match by sync_id, or singleton/unique natural key
      List<Map<String, dynamic>> existing = await db.query(
        tableName,
        where: 'sync_id = ?',
        whereArgs: [syncId],
        limit: 1,
      );

      if (existing.isEmpty && tableName == 'student_profile') {
        existing = await db.query(tableName, limit: 1);
      } else if (existing.isEmpty &&
          tableName == 'github_profile' &&
          sanitized['username'] != null) {
        existing = await db.query(
          tableName,
          where: 'username = ?',
          whereArgs: [sanitized['username']],
          limit: 1,
        );
      } else if (existing.isEmpty &&
          tableName == 'github_repositories' &&
          sanitized['repo_id'] != null) {
        existing = await db.query(
          tableName,
          where: 'repo_id = ?',
          whereArgs: [sanitized['repo_id']],
          limit: 1,
        );
      }

      if (existing.isNotEmpty) {
        final localRow = existing.first;
        final localUpdatedAt = localRow['updated_at'] as String? ?? '';
        // Last-Write-Wins: keep local if local is strictly newer
        if (localUpdatedAt.isNotEmpty &&
            _isAfter(localUpdatedAt, remoteUpdatedAt) &&
            localRow['sync_status'] == 'pending') {
          return null;
        }
        await db.update(
          tableName,
          sanitized,
          where: 'id = ?',
          whereArgs: [localRow['id']],
        );
      } else {
        await db.insert(
          tableName,
          sanitized,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      return tableName;
    } finally {
      DatabaseHelper.suppressOutboxRecording = false;
    }
  }

  /// Syncs `SharedPreferences` items (`streak_active_dates` and today's `daily_focus_*`).
  Future<void> pushPreferences() async {
    final client = _client;
    final user = SupabaseAuthService.instance.currentUser;
    if (client == null || user == null) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final prefPayload = <String, dynamic>{};

      final streakDates = prefs.getStringList('skilltrack_student_active_dates');
      if (streakDates != null) {
        prefPayload['skilltrack_student_active_dates'] = streakDates;
      }

      for (final key in prefs.getKeys()) {
        if (key.startsWith('daily_focus_')) {
          final val = prefs.get(key);
          if (val != null) prefPayload[key] = val;
        }
      }

      if (prefPayload.isEmpty) return;

      final prefSyncId = _deterministicUuid('${user.id}_$_prefTableName');
      final nowIso = DateTime.now().toUtc().toIso8601String();
      prefPayload['updated_at'] = nowIso;

      await client.from('sync_entities').upsert({
        'sync_id': prefSyncId,
        'user_id': user.id,
        'table_name': _prefTableName,
        'data': prefPayload,
        'updated_at': nowIso,
        'is_deleted': false,
      }, onConflict: 'sync_id');
    } catch (e) {
      debugPrint('CloudSyncService.pushPreferences notice: $e');
    }
  }

  Future<void> _applyRemotePreferences(
    Map<String, dynamic> data,
    String remoteUpdatedAt,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Union-merge active streak dates so no active day is lost across devices
      final remoteDates = data['skilltrack_student_active_dates'];
      if (remoteDates is List) {
        final localDates =
            prefs.getStringList('skilltrack_student_active_dates') ?? [];
        final merged = <String>{
          ...localDates,
          ...remoteDates.map((e) => e.toString()),
        }.toList()
          ..sort();
        await prefs.setStringList('skilltrack_student_active_dates', merged);
      }

      // Apply daily focus checkboxes
      for (final entry in data.entries) {
        if (entry.key.startsWith('daily_focus_') && entry.value is bool) {
          final localVal = prefs.getBool(entry.key) ?? false;
          // Prefer true if completed on either device, or take remote state
          await prefs.setBool(entry.key, localVal || (entry.value as bool));
        }
      }
    } catch (e) {
      debugPrint('_applyRemotePreferences notice: $e');
    }
  }

  /// Publishes a sanitized snapshot of the student's portfolio to `public.public_portfolios`
  /// so `/#/p/<handle>` web links resolve live for recruiters on any browser.
  Future<void> _publishPublicPortfolioIfNeeded(Set<String> touchedTables) async {
    const portfolioTables = {
      'student_profile',
      'skills',
      'projects',
      'certificates',
      'education',
      'achievements',
    };
    if (!touchedTables.any(portfolioTables.contains)) return;

    final client = _client;
    final user = SupabaseAuthService.instance.currentUser;
    if (client == null || user == null) return;

    try {
      final db = await _dbHelper.database;
      final profileRows = await db.query('student_profile', limit: 1);
      if (profileRows.isEmpty) return;

      final profile = StudentProfile.fromMap(profileRows.first);
      if (profile.name.trim().isEmpty) return;

      final handle = _computeHandle(profile);
      final skills = (await db.query('skills', orderBy: 'progress_percentage DESC'))
          .map(Skill.fromMap)
          .map((s) => s.toMap())
          .toList();
      final projects = (await db.query('projects', orderBy: 'updated_at DESC'))
          .map(Project.fromMap)
          .map((p) {
            final m = p.toMap();
            m.remove('image_path'); // Strip local device path
            return m;
          })
          .toList();
      final certificates = (await db.query('certificates', orderBy: 'completion_date DESC'))
          .map(Certificate.fromMap)
          .map((c) {
            final m = c.toMap();
            // Keep remote HTTPS URLs, strip phone-only file paths
            final path = m['local_file_path'] as String?;
            if (path != null && !path.startsWith('http')) {
              m.remove('local_file_path');
            }
            m.remove('preview_image_path');
            return m;
          })
          .toList();
      final education = (await db.query('education', orderBy: 'start_year DESC'))
          .map(Education.fromMap)
          .map((e) => e.toMap())
          .toList();
      final achievements = (await db.query('achievements', orderBy: 'created_at DESC'))
          .map(Achievement.fromMap)
          .map((a) => a.toMap())
          .toList();

      final payload = {
        'handle': handle,
        'profile': profile.toMap(),
        'skills': skills,
        'projects': projects,
        'certificates': certificates,
        'education': education,
        'achievements': achievements,
        'generated_at': DateTime.now().toUtc().toIso8601String(),
      };

      await client.from('public_portfolios').upsert({
        'handle': handle,
        'user_id': user.id,
        'payload': payload,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'handle');
    } catch (e) {
      debugPrint('Public portfolio snapshot notice: $e');
    }
  }

  /// Fetches a published recruiter portfolio snapshot from Supabase by handle.
  Future<Map<String, dynamic>?> fetchPublicPortfolio(String handle) async {
    final client = _client;
    if (client == null || handle.trim().isEmpty) return null;

    try {
      final row = await client
          .from('public_portfolios')
          .select('payload')
          .eq('handle', handle.trim().toLowerCase())
          .maybeSingle();
      if (row != null && row['payload'] is Map) {
        return Map<String, dynamic>.from(row['payload'] as Map);
      }
    } catch (e) {
      debugPrint('fetchPublicPortfolio notice: $e');
    }
    return null;
  }

  Future<int> getPendingOutboxCount() async {
    try {
      final db = await _dbHelper.database;
      final res =
          await db.rawQuery('SELECT COUNT(*) as cnt FROM sync_outbox');
      return Sqflite.firstIntValue(res) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<void> _refreshPendingCount() async {
    final pending = await getPendingOutboxCount();
    final cur = SyncEventBus.instance.statusNotifier.value;
    SyncEventBus.instance.updateStatus(cur.copyWith(pendingCount: pending));
  }

  Future<Set<String>> _getTableColumns(Database db, String tableName) async {
    final cached = _tableColumnsCache[tableName];
    if (cached != null) return cached;

    final info = await db.rawQuery('PRAGMA table_info($tableName)');
    final cols = info
        .map((r) => r['name'] as String?)
        .whereType<String>()
        .toSet();
    _tableColumnsCache[tableName] = cols;
    return cols;
  }

  Future<String?> _getMetadata(Database db, String key) async {
    final rows = await db.query(
      'sync_metadata',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> _setMetadata(Database db, String key, String value) async {
    await db.insert(
      'sync_metadata',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  bool _isAfter(String aIso, String bIso) {
    final a = DateTime.tryParse(aIso);
    final b = DateTime.tryParse(bIso);
    if (a == null || b == null) return aIso.compareTo(bIso) > 0;
    return a.toUtc().isAfter(b.toUtc());
  }

  bool _isAfterOrEqual(String aIso, String bIso) {
    final a = DateTime.tryParse(aIso);
    final b = DateTime.tryParse(bIso);
    if (a == null || b == null) return aIso.compareTo(bIso) >= 0;
    return !a.toUtc().isBefore(b.toUtc());
  }

  String _deterministicUuid(String seed) {
    return _uuid.v5(Namespace.url.value, seed);
  }

  String _computeHandle(StudentProfile profile) {
    if (profile.email.trim().isNotEmpty && profile.email.contains('@')) {
      final prefix = profile.email.split('@').first;
      return prefix.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\-]'), '-');
    }
    if (profile.name.trim().isNotEmpty) {
      return profile.name
          .trim()
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    }
    return 'student';
  }
}
