import 'package:flutter_test/flutter_test.dart';
import 'package:fitrah_launcher/domain/sync_operation.dart';

void main() {
  group('SyncOperation', () {
    test('round trips a versioned operation with a stable payload hash', () {
      final operation = SyncOperation.create(
        operationId: 'op-1',
        sourceStoreId: 'store-1',
        entityType: 'goal',
        entityKey: 'goal-uuid',
        baseRevision: 3,
        payload: {
          'id': 'goal-uuid',
          'title': 'Read',
          'why': null,
          'targetDate': null,
          'pinned': false,
          'archived': false,
          'revision': 4,
        },
        updatedAtUtc: DateTime.utc(2026, 11, 25),
      );

      final decoded = SyncOperation.decode(operation.encode());

      expect(decoded, operation);
      expect(decoded.payloadHash, operation.payloadHash);
      expect(decoded.acknowledgedAtUtc, isNull);
      expect(decoded.tombstone, isFalse);
    });

    test('caller values cannot mutate the payload after hashing', () {
      final source = _goalPayload();
      final operation = SyncOperation.create(
        operationId: 'op-2',
        sourceStoreId: 'store-1',
        entityType: 'goal',
        entityKey: 'goal-uuid',
        baseRevision: 3,
        payload: source,
        updatedAtUtc: DateTime.utc(2026, 11, 25),
      );
      final hash = operation.payloadHash;

      source['title'] = 'Changed';
      expect(operation.payloadHash, hash);
      expect(
        () => operation.payload['title'] = 'Changed',
        throwsUnsupportedError,
      );
      expect(operation.payload['title'], 'Read');
    });

    test('rejects malformed and unsupported operation documents', () {
      expect(
        () => SyncOperation.decode({'version': 999}),
        throwsFormatException,
      );
      expect(
        () => SyncOperation.decode({
          'version': 1,
          'operationId': 'op-1',
          'sourceStoreId': 'store-1',
          'entityType': 'activeTimer',
          'entityKey': '1',
          'baseRevision': 0,
          'payload': {},
          'payloadHash': 'bad',
          'updatedAtUtc': '2026-11-25T00:00:00.000Z',
          'tombstone': false,
        }),
        throwsFormatException,
      );
      expect(
        () => SyncOperation.create(
          operationId: 'op-task',
          sourceStoreId: 'store-1',
          entityType: 'task',
          entityKey: 'task-uuid',
          baseRevision: 0,
          payload: {'title': 'Read'},
          updatedAtUtc: DateTime.utc(2026, 11, 25),
        ),
        throwsFormatException,
      );
    });

    test('content hash binds entity identity and base revision', () {
      final operation = SyncOperation.create(
        operationId: 'op-activity',
        sourceStoreId: 'store-1',
        entityType: 'goal',
        entityKey: 'goal-uuid',
        baseRevision: 3,
        payload: _goalPayload(),
        updatedAtUtc: DateTime.utc(2026, 11, 25),
      );
      final changedRevision = operation.encode()..['baseRevision'] = 4;
      final changedType = operation.encode()..['entityType'] = 'task';

      expect(
        () => SyncOperation.decode(changedRevision),
        throwsFormatException,
      );
      expect(() => SyncOperation.decode(changedType), throwsFormatException);
      expect(
        () => SyncOperation.create(
          operationId: 'unsafe/path',
          sourceStoreId: 'store-1',
          entityType: 'goal',
          entityKey: '42',
          baseRevision: 0,
          payload: {},
          updatedAtUtc: DateTime.utc(2026, 11, 25),
        ),
        throwsFormatException,
      );
    });

    test('rejects goal payload fields outside the consented data scope', () {
      expect(
        () => SyncOperation.create(
          operationId: 'op-private',
          sourceStoreId: 'store-1',
          entityType: 'goal',
          entityKey: 'goal-uuid',
          baseRevision: 0,
          payload: {..._goalPayload(), 'privateNote': 'unexpected'},
          updatedAtUtc: DateTime.utc(2026, 11, 25),
        ),
        throwsFormatException,
      );
    });

    test('accepts immutable focus session evidence without local IDs', () {
      final operation = SyncOperation.create(
        operationId: '550e8400-e29b-41d4-a716-446655440010',
        sourceStoreId: 'fitrah-focus-session',
        entityType: 'focusSession',
        entityKey: '550e8400-e29b-41d4-a716-446655440011',
        baseRevision: 0,
        payload: {
          'id': '550e8400-e29b-41d4-a716-446655440011',
          'sourceKind': 'habit',
          'titleSnapshot': 'Belajar LKS',
          'goalId': null,
          'goalTitleSnapshot': null,
          'startedAtUtc': '2026-11-28T01:00:00.000Z',
          'completedAtUtc': '2026-11-28T01:25:00.000Z',
          'actualDurationSeconds': 1500,
          'status': 'completed',
        },
        updatedAtUtc: DateTime.utc(2026, 11, 28, 1, 25),
      );

      expect(SyncOperation.decode(operation.encode()), operation);
    });

    test('rejects focus session payloads with device-local IDs or edits', () {
      final payload = {
        'id': '550e8400-e29b-41d4-a716-446655440011',
        'sourceKind': 'habit',
        'titleSnapshot': 'Belajar LKS',
        'goalId': null,
        'goalTitleSnapshot': null,
        'startedAtUtc': '2026-11-28T01:00:00.000Z',
        'completedAtUtc': '2026-11-28T01:25:00.000Z',
        'actualDurationSeconds': 1500,
        'status': 'completed',
      };

      expect(
        () => SyncOperation.create(
          operationId: '550e8400-e29b-41d4-a716-446655440010',
          sourceStoreId: 'fitrah-focus-session',
          entityType: 'focusSession',
          entityKey: '550e8400-e29b-41d4-a716-446655440011',
          baseRevision: 0,
          payload: {...payload, 'habitId': 12},
          updatedAtUtc: DateTime.utc(2026, 11, 28, 1, 25),
        ),
        throwsFormatException,
      );
      expect(
        () => SyncOperation.create(
          operationId: '550e8400-e29b-41d4-a716-446655440010',
          sourceStoreId: 'fitrah-focus-session',
          entityType: 'focusSession',
          entityKey: '550e8400-e29b-41d4-a716-446655440011',
          baseRevision: 1,
          payload: payload,
          updatedAtUtc: DateTime.utc(2026, 11, 28, 1, 25),
        ),
        throwsFormatException,
      );
    });

    test('rejects goal payloads with invalid field types', () {
      expect(
        () => SyncOperation.create(
          operationId: 'op-malformed-goal',
          sourceStoreId: 'store-1',
          entityType: 'goal',
          entityKey: 'goal-uuid',
          baseRevision: 0,
          payload: {..._goalPayload(), 'pinned': 'yes', 'revision': 1},
          updatedAtUtc: DateTime.utc(2026, 11, 25),
        ),
        throwsFormatException,
      );
    });

    test('accepts the documented snapshot and tombstone payload shapes', () {
      final snapshot = SyncOperation.create(
        operationId: 'op-snapshot',
        sourceStoreId: 'store-1',
        entityType: 'goal',
        entityKey: 'goal-uuid',
        baseRevision: 3,
        payload: {..._goalPayload(), '_snapshot': true},
        updatedAtUtc: DateTime.utc(2026, 11, 25),
      );
      final tombstone = SyncOperation.create(
        operationId: 'op-tombstone',
        sourceStoreId: 'store-1',
        entityType: 'goal',
        entityKey: 'goal-uuid',
        baseRevision: 4,
        payload: {'id': 'goal-uuid'},
        tombstone: true,
        updatedAtUtc: DateTime.utc(2026, 11, 25),
      );

      expect(SyncOperation.decode(snapshot.encode()), snapshot);
      expect(SyncOperation.decode(tombstone.encode()), tombstone);
    });

    test(
      'validates portable activity payloads and rejects local-only fields',
      () {
        final operation = SyncOperation.create(
          operationId: 'op-activity',
          sourceStoreId: 'store-1',
          entityType: 'activity',
          entityKey: '123e4567-e89b-12d3-a456-426614174000',
          baseRevision: 0,
          payload: _activityPayload(),
          updatedAtUtc: DateTime.utc(2026, 11, 25),
        );
        expect(SyncOperation.decode(operation.encode()), operation);
        expect(
          () => SyncOperation.create(
            operationId: 'op-bad-activity',
            sourceStoreId: 'store-1',
            entityType: 'activity',
            entityKey: '123e4567-e89b-12d3-a456-426614174000',
            baseRevision: 0,
            payload: {..._activityPayload(), 'habitId': 7},
            updatedAtUtc: DateTime.utc(2026, 11, 25),
          ),
          throwsFormatException,
        );
      },
    );

    test('accepts portable task records without device-local links', () {
      final task = SyncOperation.create(
        operationId: 'op-task',
        sourceStoreId: 'store-1',
        entityType: 'task',
        entityKey: '123e4567-e89b-12d3-a456-426614174000',
        baseRevision: 0,
        payload: _taskPayload(),
        updatedAtUtc: DateTime.utc(2026, 11, 25),
      );

      expect(SyncOperation.decode(task.encode()), task);
      expect(
        () => SyncOperation.create(
          operationId: 'op-task-local-link',
          sourceStoreId: 'store-1',
          entityType: 'task',
          entityKey: '123e4567-e89b-12d3-a456-426614174000',
          baseRevision: 0,
          payload: {..._taskPayload(), 'activityId': 42},
          updatedAtUtc: DateTime.utc(2026, 11, 25),
        ),
        throwsFormatException,
      );
    });

    test(
      'accepts scoped daily reflections and rejects extra private fields',
      () {
        final updatedAt = DateTime.utc(2026, 11, 27, 12);
        final payload = {
          'id': '2026-11-27',
          'feeling': 'good',
          'proudOfToday': 'Kept my promise',
          'note': '',
          'completedCount': 2,
          'totalCount': 3,
          'updatedAtUtc': updatedAt.toIso8601String(),
          'revision': updatedAt.millisecondsSinceEpoch,
        };
        final operation = SyncOperation.create(
          operationId: 'reflection-1',
          sourceStoreId: 'store-1',
          entityType: 'reflection',
          entityKey: '2026-11-27',
          baseRevision: 0,
          payload: payload,
          updatedAtUtc: updatedAt,
        );

        expect(SyncOperation.decode(operation.encode()), operation);
        expect(
          () => SyncOperation.create(
            operationId: 'reflection-private',
            sourceStoreId: 'store-1',
            entityType: 'reflection',
            entityKey: '2026-11-27',
            baseRevision: 0,
            payload: {...payload, 'transcript': 'must stay local'},
            updatedAtUtc: updatedAt,
          ),
          throwsFormatException,
        );
      },
    );
  });
}

Map<String, Object?> _goalPayload() => {
  'id': 'goal-uuid',
  'title': 'Read',
  'why': null,
  'targetDate': null,
  'pinned': false,
  'archived': false,
  'revision': 4,
};

Map<String, Object?> _activityPayload() => {
  'id': '123e4567-e89b-12d3-a456-426614174000',
  'title': 'Reading',
  'date': '2026-11-25',
  'startMinute': 30,
  'endMinute': 60,
  'ampmHalf': 'am',
  'description': '',
  'iconKey': 'book',
  'colorValue': 4280391411,
  'recurrence': 'none',
  'groupId': null,
  'importance': 0,
  'deadline': null,
  'isCompleted': false,
  'actualDurationSeconds': 0,
  'isLocked': false,
  'excludedDates': <String>[],
  'createdAtUtc': '2026-11-25T00:00:00.000Z',
  'updatedAtUtc': '2026-11-25T00:00:00.000Z',
  'revision': 1,
};

Map<String, Object?> _taskPayload() => {
  'id': '123e4567-e89b-12d3-a456-426614174000',
  'title': 'Read chapter',
  'description': '',
  'importance': 0,
  'deadline': null,
  'isCompleted': false,
  'subtasks': <Map<String, Object?>>[],
  'createdAtUtc': '2026-11-25T00:00:00.000Z',
  'updatedAtUtc': '2026-11-25T00:00:00.000Z',
  'revision': 1,
};
