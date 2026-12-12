import '../data/repositories/activity_sync_repository.dart';
import '../data/repositories/sync_outbox_repository.dart';
import '../data/store/focus_store.dart';
import '../domain/sync_operation.dart';
import 'firebase_sync_service.dart';

class ActivitySyncResult {
  const ActivitySyncResult(this.downloaded, this.uploaded, this.conflicts);
  final int downloaded;
  final int uploaded;
  final int conflicts;
}

class ActivitySyncCoordinator {
  ActivitySyncCoordinator({
    required FirebaseSyncService service,
    required FocusStore store,
    ActivitySyncRepository? activities,
    SyncOutboxRepository? outbox,
  }) : _service = service,
       _store = store,
       _activities = activities ?? ActivitySyncRepository(store, outbox),
       _outbox = outbox ?? SyncOutboxRepository();

  final FirebaseSyncService _service;
  final FocusStore _store;
  final ActivitySyncRepository _activities;
  final SyncOutboxRepository _outbox;
  bool _running = false;

  Future<ActivitySyncResult> syncNow() async {
    if (_running) throw StateError('Activity sync is already running.');
    if (!_store.isDurable) throw StateError('Local storage is unavailable.');
    final initialUser = _service.currentUser;
    if (initialUser == null ||
        !_service.isAuthenticated ||
        !await _service.hasActivitySyncConsent) {
      throw StateError('Sign in and consent to activity sync first.');
    }
    _running = true;
    try {
      final remote =
          (await _service.pullOperations())
              .where((operation) => operation.entityType == 'activity')
              .toList()
            ..sort(_compare);
      await _requireAuthorized(initialUser.uid);
      await _activities.queueInitialSnapshots(initialUser.uid, remote);
      var downloaded = 0;
      var conflicts = 0;
      final blocked = <String>{};
      for (final operation in remote) {
        await _requireAuthorized(initialUser.uid);
        if (await _outbox.wasConflictResolved(
          _store,
          initialUser.uid,
          operation.operationId,
        )) {
          continue;
        }
        if (blocked.contains(operation.entityKey)) {
          await _outbox.recordConflict(_store, initialUser.uid, operation);
          conflicts++;
          continue;
        }
        final result = await _activities.applyRemoteOperation(
          operation,
          isStillAuthorized: () => _isAuthorized(initialUser.uid),
        );
        if (result == RemoteActivityApplyResult.applied) downloaded++;
        if (result == RemoteActivityApplyResult.conflict) {
          await _requireAuthorized(initialUser.uid);
          await _outbox.recordConflict(_store, initialUser.uid, operation);
          blocked.add(operation.entityKey);
          conflicts++;
        }
      }
      var uploaded = 0;
      while (true) {
        await _requireAuthorized(initialUser.uid);
        final pending = await _outbox.pendingFor(
          _store,
          initialUser.uid,
          entityType: 'activity',
          limit: 100,
        );
        if (pending.isEmpty) break;
        for (final operation in pending..sort(_compare)) {
          await _service.pushOperation(operation, expectedUid: initialUser.uid);
          await _outbox.acknowledge(_store, operation.operationId);
          uploaded++;
        }
      }
      return ActivitySyncResult(downloaded, uploaded, conflicts);
    } finally {
      _running = false;
    }
  }

  Future<void> _requireAuthorized(String uid) async {
    if (!await _isAuthorized(uid)) {
      throw StateError('Account or consent changed.');
    }
  }

  Future<bool> _isAuthorized(String uid) async =>
      _service.isAuthenticated &&
      _service.currentUser?.uid == uid &&
      await _service.hasActivitySyncConsent &&
      _service.currentUser?.uid == uid;

  int _compare(SyncOperation a, SyncOperation b) {
    final entity = a.entityKey.compareTo(b.entityKey);
    if (entity != 0) return entity;
    final revision = a.baseRevision.compareTo(b.baseRevision);
    return revision != 0 ? revision : a.updatedAtUtc.compareTo(b.updatedAtUtc);
  }
}
