import '../data/repositories/reflection_sync_repository.dart';
import '../data/repositories/sync_outbox_repository.dart';
import '../data/store/focus_store.dart';
import '../domain/sync_operation.dart';
import 'firebase_sync_service.dart';

class ReflectionSyncResult {
  const ReflectionSyncResult(this.downloaded, this.uploaded, this.conflicts);
  final int downloaded;
  final int uploaded;
  final int conflicts;
}

class ReflectionSyncCoordinator {
  ReflectionSyncCoordinator({
    required FirebaseSyncService service,
    required FocusStore store,
    ReflectionSyncRepository? reflections,
    SyncOutboxRepository? outbox,
  }) : _service = service,
       _store = store,
       _reflections = reflections ?? ReflectionSyncRepository(store, outbox),
       _outbox = outbox ?? SyncOutboxRepository();

  final FirebaseSyncService _service;
  final FocusStore _store;
  final ReflectionSyncRepository _reflections;
  final SyncOutboxRepository _outbox;
  bool _running = false;

  Future<ReflectionSyncResult> syncNow() async {
    if (_running) throw StateError('Reflection sync is already running.');
    if (!_store.isDurable) throw StateError('Local storage is unavailable.');
    final user = _service.currentUser;
    if (user == null ||
        !_service.isAuthenticated ||
        !await _service.hasReflectionSyncConsent) {
      throw StateError('Sign in and consent to reflection sync first.');
    }
    _running = true;
    try {
      final remote = (await _service.pullOperations())
          .where((op) => op.entityType == 'reflection')
          .toList()
        ..sort(_compare);
      await _requireAuthorized(user.uid);
      await _reflections.queueInitialSnapshots(user.uid, remote);
      var downloaded = 0;
      var conflicts = 0;
      final blocked = <String>{};
      for (final operation in remote) {
        await _requireAuthorized(user.uid);
        if (await _outbox.wasConflictResolved(
          _store,
          user.uid,
          operation.operationId,
        )) {
          continue;
        }
        if (blocked.contains(operation.entityKey)) {
          await _outbox.recordConflict(_store, user.uid, operation);
          conflicts++;
          continue;
        }
        final result = await _reflections.applyRemoteOperation(
          operation,
          isStillAuthorized: () => _isAuthorized(user.uid),
        );
        if (result == RemoteReflectionApplyResult.applied) downloaded++;
        if (result == RemoteReflectionApplyResult.conflict) {
          await _requireAuthorized(user.uid);
          await _outbox.recordConflict(_store, user.uid, operation);
          blocked.add(operation.entityKey);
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
          entityType: 'reflection',
        );
        if (pending.isEmpty) break;
        for (final operation in pending..sort(_compare)) {
          await _service.pushOperation(operation, expectedUid: user.uid);
          await _outbox.acknowledge(_store, operation.operationId);
          uploaded++;
        }
      }
      return ReflectionSyncResult(downloaded, uploaded, conflicts);
    } finally {
      _running = false;
    }
  }

  Future<void> _requireAuthorized(String uid) async {
    if (!await _isAuthorized(uid)) {
      throw StateError('Account or reflection consent changed.');
    }
  }

  Future<bool> _isAuthorized(String uid) async =>
      _service.isAuthenticated &&
      _service.currentUser?.uid == uid &&
      await _service.hasReflectionSyncConsent &&
      _service.currentUser?.uid == uid;

  int _compare(SyncOperation a, SyncOperation b) {
    final entity = a.entityKey.compareTo(b.entityKey);
    if (entity != 0) return entity;
    final revision = a.baseRevision.compareTo(b.baseRevision);
    return revision != 0 ? revision : a.updatedAtUtc.compareTo(b.updatedAtUtc);
  }
}
