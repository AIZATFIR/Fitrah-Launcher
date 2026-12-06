import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:fitrah_launcher/data/isar_service.dart';
import 'package:fitrah_launcher/data/repositories/sync_outbox_repository.dart';
import 'package:fitrah_launcher/data/repositories/task_repository.dart';
import 'package:fitrah_launcher/data/repositories/task_sync_repository.dart';
import 'package:fitrah_launcher/data/store/native_focus_store.dart';
import 'package:fitrah_launcher/domain/sync_operation.dart';
import 'package:fitrah_launcher/models/sync_outbox_record.dart';
import 'package:fitrah_launcher/models/task.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (Platform.isLinux) {
      final config =
          jsonDecode(
                await File('.dart_tool/package_config.json').readAsString(),
              )
              as Map<String, dynamic>;
      final pkg = (config['packages'] as List)
          .cast<Map<String, dynamic>>()
          .firstWhere((p) => p['name'] == 'isar_community_flutter_libs');
      await Isar.initializeIsarCore(
        libraries: {
          ffi.Abi.current():
              '${Uri.parse(pkg['rootUri'] as String).path}/linux/libisar.so',
        },
      );
    }
  });

  late Directory dir;
  late NativeFocusStore store;
  late TaskRepository tasks;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('task_sync_');
    store = NativeFocusStore((await IsarService.openAt(dir.path)).isar!);
    tasks = TaskRepository.store(store);
  });

  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  test(
    'create, edit and delete persist task operations in the same local path',
    () async {
      final task = Task()..title = 'Read';
      final id = await tasks.add(task);
      await tasks.toggleCompletion(id);
      await tasks.delete(id);

      final operations = await SyncOutboxRepository().pending(store, limit: 10);
      expect(
        operations.map((operation) => operation.entityType),
        everyElement('task'),
      );
      final revisions =
          operations.map((operation) => operation.baseRevision).toList()
            ..sort();
      expect(revisions, [0, 1, 2]);
      expect(
        operations.where((operation) => operation.tombstone),
        hasLength(1),
      );
      expect(operations.map((operation) => operation.entityKey).toSet(), {
        task.syncId,
      });
    },
  );

  test(
    'divergent remote task preserves the local revision for review',
    () async {
      final task = Task()..title = 'Local title';
      final id = await tasks.add(task);
      await tasks.update(task..title = 'Local edit');
      final remote = SyncOperation.create(
        operationId: 'remote-task-op',
        sourceStoreId: 'other-device',
        entityType: 'task',
        entityKey: task.syncId,
        baseRevision: 1,
        payload: {
          'id': task.syncId,
          'title': 'Remote edit',
          'description': '',
          'importance': 0,
          'deadline': null,
          'isCompleted': false,
          'subtasks': <Map<String, Object?>>[],
          'createdAtUtc': task.createdAt.toUtc().toIso8601String(),
          'updatedAtUtc': DateTime.utc(2026, 11, 27).toIso8601String(),
          'revision': 2,
        },
        updatedAtUtc: DateTime.utc(2026, 11, 27),
      );

      final result = await TaskSyncRepository(
        store,
      ).applyRemoteOperation(remote, isStillAuthorized: () async => true);

      expect(result, RemoteTaskApplyResult.conflict);
      final stored = await store.tasks.get(id);
      expect(stored?.title, 'Local edit');
      expect(stored?.syncRevision, 2);
    },
  );

  test('task consent binding leaves goal outbox work unbound', () async {
    final task = Task()..title = 'Read';
    await tasks.add(task);
    final goal = SyncOperation.create(
      operationId: 'local-goal-op',
      sourceStoreId: 'local-store',
      entityType: 'goal',
      entityKey: 'goal-uuid',
      baseRevision: 0,
      payload: {
        'id': 'goal-uuid',
        'title': 'Learn',
        'why': null,
        'targetDate': null,
        'pinned': true,
        'archived': false,
        'revision': 1,
      },
      updatedAtUtc: DateTime.utc(2026, 11, 27),
    );
    await store.writeTxn(() async {
      await store.enqueueSyncRecord(
        SyncOutboxRecord()
          ..operationId = goal.operationId
          ..encodedOperation = jsonEncode(goal.encode()),
      );
    });

    await SyncOutboxRepository().bindUnassigned(
      store,
      'task-owner',
      entityTypes: {'task'},
    );

    final records = await store.pendingSyncRecords(limit: 10);
    expect(
      records
          .singleWhere((record) => record.operationId == goal.operationId)
          .ownerUid,
      isNull,
    );
    final taskPending = await SyncOutboxRepository().pendingFor(
      store,
      'task-owner',
      limit: 10,
    );
    expect(taskPending.map((operation) => operation.entityType), ['task']);
  });
}
