import '../data/repositories/sync_outbox_repository.dart';
import '../data/repositories/task_sync_repository.dart';
import '../data/store/focus_store.dart';
import '../domain/sync_operation.dart';
import 'firebase_sync_service.dart';

class TaskSyncResult {
  const TaskSyncResult(this.downloaded, this.uploaded, this.conflicts);
  final int downloaded;
  final int uploaded;
  final int conflicts;
}

class TaskSyncCoordinator {
  TaskSyncCoordinator({
    required FirebaseSyncService service,
    required FocusStore store,
    TaskSyncRepository? tasks,
    SyncOutboxRepository? outbox,
  }) : _service = service,
       _store = store,
       _tasks = tasks ?? TaskSyncRepository(store, outbox),
       _outbox = outbox ?? SyncOutboxRepository();

  final FirebaseSyncService _service;
  final FocusStore _store;
  final TaskSyncRepository _tasks;
  final SyncOutboxRepository _outbox;
  bool _running = false;

  Future<TaskSyncResult> syncNow() async {
    if (_running) throw StateError('Task sync is already running.');
    if (!_store.isDurable) throw StateError('Local storage is unavailable.');
    final user = _service.currentUser;
    if (user == null ||
        !_service.isAuthenticated ||
        !await _service.hasTaskSyncConsent) {
      throw StateError('Sign in and consent to task sync first.');
    }
    _running = true;
    try {
      final remote =
          (await _service.pullOperations())
              .where(
                (op) =>
                    op.entityType == 'task' || op.entityType == 'plannedTask',
              )
              .toList()
            ..sort(_compare);
      await _requireAuthorized(user.uid);
      await _tasks.queueInitialSnapshots(user.uid, remote);
      var downloaded = 0;
      var conflicts = 0;
      final blocked = <String>{};
      for (final op in remote) {
        await _requireAuthorized(user.uid);
        if (await _outbox.wasConflictResolved(
          _store,
          user.uid,
          op.operationId,
        )) {
          continue;
        }
        if (blocked.contains(op.entityKey)) {
          await _outbox.recordConflict(_store, user.uid, op);
          conflicts++;
          continue;
        }
        final result = await _tasks.applyRemoteOperation(
          op,
          isStillAuthorized: () => _isAuthorized(user.uid),
        );
        if (result == RemoteTaskApplyResult.applied) downloaded++;
        if (result == RemoteTaskApplyResult.conflict) {
          await _requireAuthorized(user.uid);
          await _outbox.recordConflict(_store, user.uid, op);
          blocked.add(op.entityKey);
          conflicts++;
        }
      }
      var uploaded = 0;
      while (true) {
        await _requireAuthorized(user.uid);
        final pending = await _outbox.pendingFor(
          _store,
          user.uid,
          limit: 100,
          entityType: 'task',
        );
        if (pending.isEmpty) break;
        for (final op in pending..sort(_compare)) {
          await _service.pushOperation(op, expectedUid: user.uid);
          await _outbox.acknowledge(_store, op.operationId);
          uploaded++;
        }
      }
      return TaskSyncResult(downloaded, uploaded, conflicts);
    } finally {
      _running = false;
    }
  }

  Future<void> _requireAuthorized(String uid) async {
    if (!await _isAuthorized(uid)) {
      throw StateError('Account or task consent changed.');
    }
  }

  Future<bool> _isAuthorized(String uid) async =>
      _service.isAuthenticated &&
      _service.currentUser?.uid == uid &&
      await _service.hasTaskSyncConsent &&
      _service.currentUser?.uid == uid;

  int _compare(SyncOperation a, SyncOperation b) {
    final entity = a.entityKey.compareTo(b.entityKey);
    if (entity != 0) return entity;
    final revision = a.baseRevision.compareTo(b.baseRevision);
    return revision != 0 ? revision : a.updatedAtUtc.compareTo(b.updatedAtUtc);
  }
}
