import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../domain/sync_operation.dart';
import '../../domain/focus_session_sync_codec.dart';
import '../../domain/activity_sync_codec.dart';
import '../../domain/habit_sync_codec.dart';
import '../../domain/task_sync_codec.dart';
import '../../domain/reflection_sync_codec.dart';
import '../../models/activity.dart';
import '../../models/habit.dart';
import '../../models/habit_entry.dart';
import '../../models/daily_reflection.dart';
import '../../models/daily_note.dart';
import '../../models/terminal_focus_session.dart';
import '../../models/sync_outbox_record.dart';
import '../../models/task.dart';
import '../store/focus_store.dart';

/// Durable queue shared by the native Isar and browser SQLite stores.
class SyncOutboxRepository {
  Future<void> enqueueDailyNoteInTransaction(
    FocusStore store,
    DailyNote note, {
    required int baseRevision,
    required bool tombstone,
    bool snapshot = false,
    int? snapshotRevision,
    String? ownerUid,
  }) {
    final operation = SyncOperation.create(
      operationId: const Uuid().v4(),
      sourceStoreId: 'fitrah-daily-note-${note.dateKey}',
      entityType: 'dailyNote',
      entityKey: note.dateKey,
      baseRevision: baseRevision,
      payload: tombstone
          ? {'id': note.dateKey}
          : {
              'id': note.dateKey,
              'text': note.text,
              'revision': snapshot ? snapshotRevision : baseRevision + 1,
              'updatedAtUtc': note.updatedAt.toUtc().toIso8601String(),
              if (snapshot) '_snapshot': true,
            },
      updatedAtUtc: note.updatedAt.toUtc(),
      tombstone: tombstone,
    );
    return enqueueInTransaction(store, operation, ownerUid: ownerUid);
  }

  Future<void> enqueueFocusSessionInTransaction(
    FocusStore store,
    TerminalFocusSession session, {
    String? ownerUid,
  }) {
    if (!hasPortableFocusSessionId(session.sessionId)) return Future.value();
    final operation = SyncOperation.create(
      operationId: const Uuid().v4(),
      sourceStoreId: 'fitrah-focus-session-${session.sessionId}',
      entityType: 'focusSession',
      entityKey: session.sessionId,
      baseRevision: 0,
      payload: encodeFocusSessionSyncPayload(session),
      updatedAtUtc: session.completedAt.toUtc(),
    );
    return enqueueInTransaction(store, operation, ownerUid: ownerUid);
  }

  Future<void> enqueueTaskInTransaction(
    FocusStore store,
    Task task, {
    required int baseRevision,
    bool tombstone = false,
    String? ownerUid,
  }) {
    final operation = SyncOperation.create(
      operationId: const Uuid().v4(),
      sourceStoreId: 'fitrah-task-${task.syncId}',
      entityType: 'task',
      entityKey: task.syncId,
      baseRevision: baseRevision,
      payload: tombstone
          ? {'id': task.syncId}
          : encodeTaskSyncPayload(task, revision: baseRevision + 1),
      updatedAtUtc: (task.updatedAt ?? task.createdAt).toUtc(),
      tombstone: tombstone,
    );
    return enqueueInTransaction(store, operation, ownerUid: ownerUid);
  }

  Future<void> enqueueReflectionInTransaction(
    FocusStore store,
    DailyReflection reflection, {
    required int baseRevision,
    String? ownerUid,
  }) {
    final operation = SyncOperation.create(
      operationId: const Uuid().v4(),
      sourceStoreId: 'fitrah-reflection-${reflection.dateString}',
      entityType: 'reflection',
      entityKey: reflection.dateString,
      baseRevision: baseRevision,
      payload: encodeReflectionSyncPayload(reflection),
      updatedAtUtc: reflection.updatedAt.toUtc(),
    );
    return enqueueInTransaction(store, operation, ownerUid: ownerUid);
  }

  Future<void> enqueueActivityInTransaction(
    FocusStore store,
    Activity activity, {
    required int baseRevision,
    bool tombstone = false,
    String? ownerUid,
  }) {
    final operation = SyncOperation.create(
      operationId: const Uuid().v4(),
      sourceStoreId: 'fitrah-${activity.syncId}',
      entityType: 'activity',
      entityKey: activity.syncId,
      baseRevision: baseRevision,
      payload: tombstone
          ? {'id': activity.syncId}
          : encodeActivitySyncPayload(activity, revision: baseRevision + 1),
      updatedAtUtc: activity.updatedAt,
      tombstone: tombstone,
    );
    return enqueueInTransaction(store, operation, ownerUid: ownerUid);
  }

  Future<void> enqueueHabitInTransaction(
    FocusStore store,
    Habit habit, {
    required int baseRevision,
    bool tombstone = false,
    String? ownerUid,
  }) {
    final operation = SyncOperation.create(
      operationId: const Uuid().v4(),
      sourceStoreId: 'fitrah-habit-${habit.syncId}',
      entityType: 'habit',
      entityKey: habit.syncId,
      baseRevision: baseRevision,
      payload: tombstone
          ? {'id': habit.syncId}
          : encodeHabitSyncPayload(habit, revision: baseRevision + 1),
      updatedAtUtc: (habit.updatedAt ?? habit.createdAt).toUtc(),
      tombstone: tombstone,
    );
    return enqueueInTransaction(store, operation, ownerUid: ownerUid);
  }

  Future<void> enqueueHabitEntryInTransaction(
    FocusStore store,
    HabitEntry entry, {
    required String habitSyncId,
    required int baseRevision,
    bool tombstone = false,
    String? ownerUid,
  }) {
    final operation = SyncOperation.create(
      operationId: const Uuid().v4(),
      sourceStoreId: 'fitrah-habit-entry-${entry.syncId}',
      entityType: 'habitEntry',
      entityKey: entry.syncId,
      baseRevision: baseRevision,
      payload: tombstone
          ? {'id': entry.syncId}
          : encodeHabitEntrySyncPayload(
              entry,
              habitSyncId: habitSyncId,
              revision: baseRevision + 1,
            ),
      updatedAtUtc: entry.updatedAt.toUtc(),
      tombstone: tombstone,
    );
    return enqueueInTransaction(store, operation, ownerUid: ownerUid);
  }

  /// Call inside the same store write transaction as the user's data change.
  Future<void> enqueueInTransaction(
    FocusStore store,
    SyncOperation operation, {
    String? ownerUid,
  }) => store.enqueueSyncRecord(
    SyncOutboxRecord()
      ..operationId = operation.operationId
      ..ownerUid = ownerUid
      ..encodedOperation = jsonEncode(operation.encode()),
  );

  Future<List<SyncOperation>> pending(
    FocusStore store, {
    int limit = 100,
  }) async => (await store.pendingSyncRecords(limit: limit)).map((record) {
    final operation = SyncOperation.decode(
      jsonDecode(record.encodedOperation) as Map<String, dynamic>,
    );
    if (operation.operationId != record.operationId) {
      throw const FormatException('Outbox operation ID does not match record');
    }
    return operation;
  }).toList();

  Future<void> bindUnassigned(
    FocusStore store,
    String ownerUid, {
    required Set<String> entityTypes,
  }) {
    if (entityTypes.isEmpty ||
        !SyncOperation.supportedEntityTypes.containsAll(entityTypes)) {
      throw ArgumentError.value(entityTypes, 'entityTypes');
    }
    return store.writeTxn(
      () => store.bindUnassignedSyncRecords(ownerUid, entityTypes: entityTypes),
    );
  }

  Future<List<SyncOperation>> pendingFor(
    FocusStore store,
    String ownerUid, {
    int limit = 100,
    String? entityType,
  }) async => (await store.pendingSyncRecordsFor(ownerUid, limit: 5000))
      .map((record) {
        final operation = SyncOperation.decode(
          jsonDecode(record.encodedOperation) as Map<String, dynamic>,
        );
        if (operation.operationId != record.operationId ||
            record.ownerUid != ownerUid) {
          throw const FormatException('Outbox owner does not match record');
        }
        return operation;
      })
      .where(
        (operation) => entityType == null || operation.entityType == entityType,
      )
      .take(limit)
      .toList();

  /// Bounded review for leaving an account, across every consented entity type.
  Future<List<SyncOperation>> pendingForSignOut(
    FocusStore store,
    String ownerUid,
  ) => pendingFor(store, ownerUid, limit: 501);

  Future<void> recordConflict(
    FocusStore store,
    String ownerUid,
    SyncOperation operation,
  ) => store.writeTxn(
    () => store.saveSyncConflict(
      SyncOutboxRecord()
        ..operationId = operation.operationId
        ..ownerUid = ownerUid
        ..state = 'conflict'
        ..encodedOperation = jsonEncode(operation.encode()),
    ),
  );

  Future<List<SyncOperation>> conflictsFor(
    FocusStore store,
    String ownerUid, {
    int limit = 100,
  }) async =>
      (await store.syncConflictsFor(ownerUid, limit: limit)).map((record) {
        final operation = SyncOperation.decode(
          jsonDecode(record.encodedOperation) as Map<String, dynamic>,
        );
        if (operation.operationId != record.operationId ||
            record.ownerUid != ownerUid ||
            record.state != 'conflict') {
          throw const FormatException('Sync conflict does not match record');
        }
        return operation;
      }).toList();

  Future<bool> removeConflict(FocusStore store, String operationId) =>
      store.writeTxn(() => store.removeSyncConflict(operationId));

  Future<bool> resolveConflict(
    FocusStore store,
    String ownerUid,
    String operationId,
  ) => store.writeTxn(() => store.resolveSyncConflict(ownerUid, operationId));

  Future<bool> wasConflictResolved(
    FocusStore store,
    String ownerUid,
    String operationId,
  ) => store.hasResolvedSyncConflict(ownerUid, operationId);

  Future<bool> acknowledge(FocusStore store, String operationId) =>
      store.writeTxn(() => store.removeSyncRecord(operationId));
}
