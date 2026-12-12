import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:fitrah_launcher/data/isar_service.dart';
import 'package:fitrah_launcher/data/repositories/sync_outbox_repository.dart';
import 'package:fitrah_launcher/data/store/native_focus_store.dart';
import 'package:fitrah_launcher/domain/sync_operation.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    if (!Platform.isLinux) return;
    final config =
        jsonDecode(await File('.dart_tool/package_config.json').readAsString())
            as Map<String, dynamic>;
    final package = (config['packages'] as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((item) => item['name'] == 'isar_community_flutter_libs');
    await Isar.initializeIsarCore(
      libraries: {
        ffi.Abi.current():
            '${Uri.parse(package['rootUri'] as String).path}/linux/libisar.so',
      },
    );
  });

  late Directory directory;
  late NativeFocusStore store;
  late SyncOutboxRepository outbox;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('sync_sign_out_');
    store = NativeFocusStore((await IsarService.openAt(directory.path)).isar!);
    outbox = SyncOutboxRepository();
  });

  tearDown(() async {
    await store.close();
    await directory.delete(recursive: true);
  });

  test('sign-out review includes pending work across entity types', () async {
    await store.writeTxn(() async {
      await outbox.enqueueInTransaction(
        store,
        _goalOperation('423e4567-e89b-42d3-a456-426614174000'),
        ownerUid: 'owner-a',
      );
      await outbox.enqueueInTransaction(
        store,
        _taskOperation('523e4567-e89b-42d3-a456-426614174000'),
        ownerUid: 'owner-a',
      );
      await outbox.enqueueInTransaction(
        store,
        _taskOperation('623e4567-e89b-42d3-a456-426614174000'),
        ownerUid: 'owner-b',
      );
    });

    final pending = await outbox.pendingForSignOut(store, 'owner-a');

    expect(pending.map((operation) => operation.entityType).toSet(), {
      'goal',
      'task',
    });
    expect(pending, hasLength(2));
  });
}

SyncOperation _goalOperation(String id) => SyncOperation.create(
  operationId: 'goal-$id',
  sourceStoreId: 'device-a',
  entityType: 'goal',
  entityKey: id,
  baseRevision: 0,
  payload: {
    'id': id,
    'title': 'Read',
    'why': null,
    'targetDate': null,
    'pinned': false,
    'archived': false,
    'revision': 1,
  },
  updatedAtUtc: DateTime.utc(2026, 11, 28),
);

SyncOperation _taskOperation(String id) => SyncOperation.create(
  operationId: 'task-$id',
  sourceStoreId: 'device-a',
  entityType: 'task',
  entityKey: id,
  baseRevision: 0,
  payload: {
    'id': id,
    'title': 'Read',
    'description': '',
    'importance': 0,
    'deadline': null,
    'isCompleted': false,
    'subtasks': <Map<String, Object?>>[],
    'createdAtUtc': '2026-11-28T00:00:00.000Z',
    'updatedAtUtc': '2026-11-28T00:00:00.000Z',
    'revision': 1,
  },
  updatedAtUtc: DateTime.utc(2026, 11, 28),
);
