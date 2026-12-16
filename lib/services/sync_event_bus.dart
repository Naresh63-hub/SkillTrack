import 'dart:async';
import 'package:flutter/foundation.dart';

enum SyncConnectionState {
  offline,
  idle,
  syncing,
  synced,
  error,
}

class SyncStatusInfo {
  final SyncConnectionState state;
  final int pendingCount;
  final DateTime? lastSyncedAt;
  final String? errorMessage;
  final bool realtimeConnected;

  const SyncStatusInfo({
    this.state = SyncConnectionState.idle,
    this.pendingCount = 0,
    this.lastSyncedAt,
    this.errorMessage,
    this.realtimeConnected = false,
  });

  SyncStatusInfo copyWith({
    SyncConnectionState? state,
    int? pendingCount,
    DateTime? lastSyncedAt,
    String? errorMessage,
    bool clearError = false,
    bool? realtimeConnected,
  }) {
    return SyncStatusInfo(
      state: state ?? this.state,
      pendingCount: pendingCount ?? this.pendingCount,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      realtimeConnected: realtimeConnected ?? this.realtimeConnected,
    );
  }
}

/// Broadcasts live cloud sync state and table-change notifications to active UI screens.
class SyncEventBus {
  static final SyncEventBus instance = SyncEventBus._internal();
  SyncEventBus._internal();

  final ValueNotifier<SyncStatusInfo> statusNotifier =
      ValueNotifier<SyncStatusInfo>(const SyncStatusInfo());

  final StreamController<Set<String>> _tablesChangedController =
      StreamController<Set<String>>.broadcast();

  Stream<Set<String>> get onTablesChanged => _tablesChangedController.stream;

  void updateStatus(SyncStatusInfo next) {
    statusNotifier.value = next;
  }

  void notifyTablesChanged(Set<String> tables) {
    if (tables.isEmpty || _tablesChangedController.isClosed) return;
    _tablesChangedController.add(Set<String>.unmodifiable(tables));
  }
}
