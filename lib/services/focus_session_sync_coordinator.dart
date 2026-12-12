import '../data/repositories/focus_session_sync_repository.dart';
import '../data/repositories/sync_outbox_repository.dart';
import '../data/store/focus_store.dart';
import '../domain/sync_operation.dart';
import 'firebase_sync_service.dart';

class FocusSessionSyncResult {
  const FocusSessionSyncResult(this.downloaded, this.uploaded, this.conflicts);
  final int downloaded;
  final int uploaded;
  final int conflicts;
}

class FocusSessionSyncCoordinator {
  FocusSessionSyncCoordinator({
    required FirebaseSyncService service,
    required FocusStore store,
    FocusSessionSyncRepository? sessions,
    SyncOutboxRepository? outbox,
  }) : _service = service,
       _store = store,
       _outbox = outbox ?? SyncOutboxRepository(),
       _sessions = sessions ?? FocusSessionSyncRepository(store, outbox);

  final FirebaseSyncService _service;
  final FocusStore _store;
  final SyncOutboxRepository _outbox;
  final FocusSessionSyncRepository _sessions;
  bool _running = false;

  Future<FocusSessionSyncResult> syncNow() async {
    if (_running) throw StateError('Focus-session sync is already running.');
    if (!_store.isDurable) throw StateError('Local storage is unavailable.');
    final user = _service.currentUser;
    if (user == null ||
        !_service.isAuthenticated ||
        !await _service.hasFocusSessionSyncConsent) {
      throw StateError('Sign in and consent to focus-session sync first.');
    }
    _running = true;
    try {
      final remote =
          (await _service.pullOperations())
              .where((operation) => operation.entityType == 'focusSession')
              .toList()
            ..sort(_compare);
      await _requireAuthorized(user.uid);
      await _sessions.queueInitialSnapshots(user.uid, remote);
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
        if (blocked.contains(operation.entityKey)) continue;
        final result = await _sessions.applyRemoteOperation(
          operation,
          isStillAuthorized: () => _isAuthorized(user.uid),
        );
        if (result == RemoteFocusSessionApplyResult.applied) downloaded++;
        if (result == RemoteFocusSessionApplyResult.conflict) {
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
          entityType: 'focusSession',
          limit: 100,
        );
        if (pending.isEmpty) break;
        for (final operation in pending..sort(_compare)) {
          await _service.pushOperation(operation, expectedUid: user.uid);
          await _outbox.acknowledge(_store, operation.operationId);
          uploaded++;
        }
      }
      return FocusSessionSyncResult(downloaded, uploaded, conflicts);
    } finally {
      _running = false;
    }
  }

  Future<void> _requireAuthorized(String uid) async {
    if (!await _isAuthorized(uid)) {
      throw StateError('Account or focus-session consent changed.');
    }
  }

  Future<bool> _isAuthorized(String uid) async =>
      _service.isAuthenticated &&
      _service.currentUser?.uid == uid &&
      await _service.hasFocusSessionSyncConsent &&
      _service.currentUser?.uid == uid;

  int _compare(SyncOperation a, SyncOperation b) {
    final entity = a.entityKey.compareTo(b.entityKey);
    if (entity != 0) return entity;
    return a.updatedAtUtc.compareTo(b.updatedAtUtc);
  }
}
