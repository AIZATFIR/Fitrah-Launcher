import 'package:uuid/uuid.dart';

import '../../domain/sync_operation.dart';
import '../../domain/task_sync_codec.dart';
import '../store/focus_store.dart';
import 'sync_outbox_repository.dart';

enum RemoteTaskApplyResult { applied, unchanged, conflict }

class TaskSyncRepository {
  TaskSyncRepository(this._store, [SyncOutboxRepository? outbox])
    : _outbox = outbox ?? SyncOutboxRepository();

  final FocusStore _store;
  final SyncOutboxRepository _outbox;

  Future<void> queueInitialSnapshots(
    String ownerUid,
    List<SyncOperation> remote,
  ) async {
    final known = remote
        .where((op) => op.entityType == 'task')
        .map((op) => op.entityKey)
        .toSet();
    final pending = (await _outbox.pendingFor(
      _store,
      ownerUid,
      limit: 5000,
      entityType: 'task',
    )).map((op) => op.entityKey).toSet();
    await _store.writeTxn(() async {
      for (final task in await _store.tasks.all()) {
        if (known.contains(task.syncId) || pending.contains(task.syncId)) {
          continue;
        }
        final base = task.syncRevision;
        task
          ..syncRevision = base + 1
          ..updatedAt = DateTime.now();
        await _store.tasks.put(task);
        await _outbox.enqueueTaskInTransaction(
          _store,
          task,
          baseRevision: base,
          ownerUid: ownerUid,
        );
      }
    });
  }

  Future<RemoteTaskApplyResult> applyRemoteOperation(
    SyncOperation operation, {
    required Future<bool> Function() isStillAuthorized,
  }) async {
    if (operation.entityType != 'task') {
      throw const FormatException('Expected a task operation');
    }
    return _store.writeTxn(() async {
      if (!await isStillAuthorized()) return RemoteTaskApplyResult.conflict;
      final rows = (await _store.tasks.all())
          .where((row) => row.syncId == operation.entityKey)
          .toList();
      final existing = rows.firstOrNull;
      if (operation.tombstone) {
        if (existing == null) return RemoteTaskApplyResult.unchanged;
        if (existing.syncRevision != operation.baseRevision) {
          return RemoteTaskApplyResult.conflict;
        }
        await _store.tasks.delete(existing.id);
        if (!await isStillAuthorized()) {
          throw StateError('Task consent changed during import.');
        }
        return RemoteTaskApplyResult.applied;
      }
      final revision = operation.payload['revision'] as int;
      if (existing != null && existing.syncRevision == revision) {
        return existing.title == operation.payload['title'] &&
                existing.isCompleted == operation.payload['isCompleted']
            ? RemoteTaskApplyResult.unchanged
            : RemoteTaskApplyResult.conflict;
      }
      if (existing != null &&
          existing.syncRevision == 0 &&
          operation.baseRevision == 0) {
        return RemoteTaskApplyResult.conflict;
      }
      if ((existing?.syncRevision ?? 0) != operation.baseRevision) {
        return RemoteTaskApplyResult.conflict;
      }
      final imported = decodeTaskSyncPayload(
        Map<String, dynamic>.from(operation.payload),
        existing: existing,
      );
      if (!await isStillAuthorized()) {
        throw StateError('Task consent changed during import.');
      }
      await _store.tasks.put(imported);
      if (!await isStillAuthorized()) {
        throw StateError('Task consent changed during import.');
      }
      return RemoteTaskApplyResult.applied;
    });
  }

  Future<int> resolveConflict(
    SyncOperation selected, {
    required String ownerUid,
    required bool keepLocal,
    required Future<bool> Function() isStillAuthorized,
  }) async {
    if (selected.entityType != 'task') {
      throw const FormatException('Expected a task operation');
    }
    return _store.writeTxn(() async {
      if (!await isStillAuthorized()) {
        throw StateError('Account or task consent changed.');
      }
      final conflicts = await _outbox.conflictsFor(
        _store,
        ownerUid,
        limit: 500,
      );
      final matches = conflicts.where(
        (op) => op.operationId == selected.operationId,
      );
      if (matches.isEmpty) return 0;
      final entity = conflicts.where(
        (op) => op.entityKey == selected.entityKey,
      );
      final head = entity.fold<int>(0, (current, op) {
        final revision = op.tombstone
            ? op.baseRevision + 1
            : op.payload['revision'] as int;
        return revision > current ? revision : current;
      });
      final row = (await _store.tasks.all())
          .where((task) => task.syncId == selected.entityKey)
          .firstOrNull;
      for (final pending in await _outbox.pendingFor(
        _store,
        ownerUid,
        limit: 5000,
        entityType: 'task',
      )) {
        if (pending.entityKey == selected.entityKey) {
          await _store.removeSyncRecord(pending.operationId);
        }
      }
      for (final conflict in entity) {
        await _store.resolveSyncConflict(ownerUid, conflict.operationId);
      }
      if (keepLocal) {
        if (row == null) {
          final tombstone = SyncOperation.create(
            operationId: const Uuid().v4(),
            sourceStoreId: 'fitrah-task-${selected.entityKey}',
            entityType: 'task',
            entityKey: selected.entityKey,
            baseRevision: head,
            payload: {'id': selected.entityKey},
            updatedAtUtc: DateTime.now().toUtc(),
            tombstone: true,
          );
          await _outbox.enqueueInTransaction(
            _store,
            tombstone,
            ownerUid: ownerUid,
          );
        } else {
          row.syncRevision = head + 1;
          row.updatedAt = DateTime.now();
          await _store.tasks.put(row);
          await _outbox.enqueueTaskInTransaction(
            _store,
            row,
            baseRevision: head,
            ownerUid: ownerUid,
          );
        }
      } else if (selected.tombstone) {
        if (row != null) {
          await _store.tasks.delete(row.id);
        }
      } else {
        final imported = decodeTaskSyncPayload(
          Map<String, dynamic>.from(selected.payload),
          existing: row,
        );
        await _store.tasks.put(imported);
      }
      if (!await isStillAuthorized()) {
        throw StateError('Account or task consent changed.');
      }
      return 1;
    });
  }
}
