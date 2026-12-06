import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:fitrah_launcher/data/isar_service.dart';
import 'package:fitrah_launcher/data/repositories/focus_session_sync_repository.dart';
import 'package:fitrah_launcher/data/repositories/sync_outbox_repository.dart';
import 'package:fitrah_launcher/data/store/native_focus_store.dart';
import 'package:fitrah_launcher/domain/sync_operation.dart';
import 'package:fitrah_launcher/models/terminal_focus_session.dart';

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

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('focus_session_sync_');
    store = NativeFocusStore((await IsarService.openAt(dir.path)).isar!);
  });

  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  test('initial snapshot exports only portable session evidence', () async {
    final local =
        _session(
            id: '423e4567-e89b-42d3-a456-426614174000',
            start: DateTime.utc(2026, 11, 28, 9),
            end: DateTime.utc(2026, 11, 28, 9, 25),
          )
          ..habitId = 42
          ..activityId = 73;
    await store.writeTxn(() => store.terminalFocusSessions.put(local));

    await FocusSessionSyncRepository(store).queueInitialSnapshots('owner', []);

    final pending = await SyncOutboxRepository().pendingFor(
      store,
      'owner',
      entityType: 'focusSession',
    );
    expect(pending, hasLength(1));
    expect(pending.single.payload.keys, {
      'id',
      'sourceKind',
      'titleSnapshot',
      'goalId',
      'goalTitleSnapshot',
      'startedAtUtc',
      'completedAtUtc',
      'actualDurationSeconds',
      'status',
    });
  });

  test(
    'overlapping remote session stays a conflict and is not imported',
    () async {
      await store.writeTxn(
        () => store.terminalFocusSessions.put(
          _session(
            id: '423e4567-e89b-42d3-a456-426614174000',
            start: DateTime.utc(2026, 11, 28, 9),
            end: DateTime.utc(2026, 11, 28, 9, 25),
          ),
        ),
      );

      final result = await FocusSessionSyncRepository(store)
          .applyRemoteOperation(
            _operation(
              id: '523e4567-e89b-42d3-a456-426614174000',
              start: DateTime.utc(2026, 11, 28, 9, 20),
              end: DateTime.utc(2026, 11, 28, 9, 45),
            ),
            isStillAuthorized: () async => true,
          );

      expect(result, RemoteFocusSessionApplyResult.conflict);
      expect(await store.terminalFocusSessions.count(), 1);
    },
  );

  test(
    'non-overlapping remote session imports without local links or echo',
    () async {
      final operation = _operation(
        id: '523e4567-e89b-42d3-a456-426614174000',
        start: DateTime.utc(2026, 11, 28, 10),
        end: DateTime.utc(2026, 11, 28, 10, 25),
      );

      final result = await FocusSessionSyncRepository(
        store,
      ).applyRemoteOperation(operation, isStillAuthorized: () async => true);

      expect(result, RemoteFocusSessionApplyResult.applied);
      final imported = (await store.terminalFocusSessions.all()).single;
      expect(imported.sessionId, operation.entityKey);
      expect(imported.habitId, isNull);
      expect(imported.activityId, isNull);
      expect(await SyncOutboxRepository().pending(store), isEmpty);
    },
  );
}

TerminalFocusSession _session({
  required String id,
  required DateTime start,
  required DateTime end,
}) => TerminalFocusSession()
  ..sessionId = id
  ..sourceKind = 'focus_clock'
  ..titleSnapshot = 'Read chapter'
  ..startedAt = start
  ..completedAt = end
  ..actualDurationSeconds = end.difference(start).inSeconds
  ..status = TerminalSessionStatus.completed;

SyncOperation _operation({
  required String id,
  required DateTime start,
  required DateTime end,
}) => SyncOperation.create(
  operationId: 'remote-${id.substring(0, 8)}',
  sourceStoreId: 'other-device',
  entityType: 'focusSession',
  entityKey: id,
  baseRevision: 0,
  payload: {
    'id': id,
    'sourceKind': 'focus_clock',
    'titleSnapshot': 'Read chapter',
    'goalId': null,
    'goalTitleSnapshot': null,
    'startedAtUtc': start.toIso8601String(),
    'completedAtUtc': end.toIso8601String(),
    'actualDurationSeconds': end.difference(start).inSeconds,
    'status': 'completed',
  },
  updatedAtUtc: end,
);
