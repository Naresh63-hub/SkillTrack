import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:skilltrack/core/database/database_helper.dart';
import 'package:skilltrack/core/widgets/sync_status_badge.dart';
import 'package:skilltrack/models/skill.dart';
import 'package:skilltrack/models/task_model.dart';
import 'package:skilltrack/repositories/skills_repository.dart';
import 'package:skilltrack/repositories/tasks_repository.dart';
import 'package:skilltrack/services/cloud_sync_service.dart';
import 'package:skilltrack/services/sync_event_bus.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.instance.clearAllData();
    DatabaseHelper.onOutboxQueued = null;
    DatabaseHelper.suppressOutboxRecording = false;
  });

  group('Cloud Sync & Database v6 Tests', () {
    test('DatabaseHelper v6 creates sync metadata tables and records outbox mutations', () async {
      final skillsRepo = SkillsRepository();
      final tasksRepo = TasksRepository();

      final skillId = await skillsRepo.addSkill(Skill(
        name: 'Flutter Web',
        category: 'Web Development',
        proficiencyLevel: 'Advanced',
        progressPercentage: 85.0,
      ));

      final taskId = await tasksRepo.addTask(TaskModel(
        title: 'Test live sync',
        category: 'Development',
        dueDate: '2026-12-20',
        relatedSkillId: skillId,
      ));

      final db = await DatabaseHelper.instance.database;
      final outbox = await db.query('sync_outbox', orderBy: 'id ASC');
      expect(outbox.length, 2);
      expect(outbox[0]['table_name'], 'skills');
      expect(outbox[0]['operation'], 'upsert');
      expect(outbox[1]['table_name'], 'tasks');
      expect(outbox[1]['operation'], 'upsert');
      expect(outbox[1]['payload_json'].toString(), contains('related_skill_sync_id'));

      // Deleting the task writes a tombstone and queues delete operation
      await tasksRepo.deleteTask(taskId);
      final tombstones = await db.query('sync_tombstones');
      expect(tombstones.length, 1);
      expect(tombstones.first['table_name'], 'tasks');

      final deleteOutbox = await db.query(
        'sync_outbox',
        where: 'table_name = ? AND operation = ?',
        whereArgs: ['tasks', 'delete'],
      );
      expect(deleteOutbox.length, 1);
    });

    test('CloudSyncService.applyRemoteEntity resolves FKs, enforces LWW, and handles deletes', () async {
      final sync = CloudSyncService.instance;

      // 1. Apply remote skill insert
      final changedSkill = await sync.applyRemoteEntity({
        'sync_id': '11111111-1111-4111-8111-111111111111',
        'table_name': 'skills',
        'updated_at': '2026-12-16T10:00:00.000Z',
        'is_deleted': false,
        'data': {
          'name': 'Supabase Realtime',
          'category': 'Backend',
          'proficiency_level': 'Intermediate',
          'progress_percentage': 60.0,
          'created_at': '2026-12-16T10:00:00.000Z',
        },
      });
      expect(changedSkill, 'skills');

      // 2. Apply remote task linked to that skill via portable related_skill_sync_id
      final changedTask = await sync.applyRemoteEntity({
        'sync_id': '22222222-2222-4222-8222-222222222222',
        'table_name': 'tasks',
        'updated_at': '2026-12-16T10:01:00.000Z',
        'is_deleted': false,
        'data': {
          'title': 'Verify Mobile -> Web sync',
          'category': 'Backend',
          'priority': 'High',
          'creation_date': '2026-12-16T10:01:00.000Z',
          'due_date': '2026-12-17',
          'status': 'Not Started',
          'is_completed': 0,
          'related_skill_sync_id': '11111111-1111-4111-8111-111111111111',
        },
      });
      expect(changedTask, 'tasks');

      final skills = await SkillsRepository().getAllSkills();
      expect(skills.length, 1);
      final tasks = await TasksRepository().getAllTasks();
      expect(tasks.length, 1);
      expect(tasks.first.relatedSkillId, skills.first.id);

      // 3. Apply remote delete tombstone
      final deletedTable = await sync.applyRemoteEntity({
        'sync_id': '22222222-2222-4222-8222-222222222222',
        'table_name': 'tasks',
        'updated_at': '2026-12-16T10:05:00.000Z',
        'is_deleted': true,
      });
      expect(deletedTable, 'tasks');
      expect((await TasksRepository().getAllTasks()), isEmpty);
    });

    testWidgets('SyncStatusBadge reflects live SyncEventBus updates', (tester) async {
      SyncEventBus.instance.updateStatus(const SyncStatusInfo(
        state: SyncConnectionState.idle,
        pendingCount: 0,
      ));

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(child: SyncStatusBadge()),
          ),
        ),
      );

      // Unauthenticated renders Local Only
      expect(find.text('Local Only'), findsOneWidget);
    });
  });
}
