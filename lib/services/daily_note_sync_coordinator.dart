import '../data/repositories/daily_note_sync_repository.dart';
import '../data/repositories/sync_outbox_repository.dart';
import '../data/store/focus_store.dart';
import '../domain/sync_operation.dart';
import 'firebase_sync_service.dart';

class DailyNoteSyncResult {
  const DailyNoteSyncResult(this.downloaded, this.uploaded, this.conflicts);
  final int downloaded;
  final int uploaded;
  final int conflicts;
}

class DailyNoteSyncCoordinator {
  DailyNoteSyncCoordinator({
    required FirebaseSyncService service,
    required FocusStore store,
    DailyNoteSyncRepository? notes,
    SyncOutboxRepository? outbox,
  }) : _service = service,
       _store = store,
       _outbox = outbox ?? SyncOutboxRepository(),
       _notes = notes ?? DailyNoteSyncRepository(store, outbox);

  final FirebaseSyncService _service;
  final FocusStore _store;
  final SyncOutboxRepository _outbox;
  final DailyNoteSyncRepository _notes;
  bool _running = false;

  Future<DailyNoteSyncResult> syncNow() async {
    if (_running) throw StateError('Daily-note sync is already running.');
    if (!_store.isDurable) throw StateError('Local storage is unavailable.');
    final user = _service.currentUser;
    if (user == null ||
        !_service.isAuthenticated ||
        !await _service.hasDailyNoteSyncConsent) {
      throw StateError('Sign in and consent to daily-note sync first.');
    }
    _running = true;
    try {
      final remote =
          (await _service.pullOperations())
              .where((op) => op.entityType == 'dailyNote')
              .toList()
            ..sort(_compare);
      await _requireAuthorized(user.uid);
      await _notes.queueInitialSnapshots(user.uid, remote);
      var downloaded = 0;
      var conflicts = 0;
      final blocked = <String>{};
      for (final operation in remote) {
        await _requireAuthorized(user.uid);
        if (blocked.contains(operation.entityKey)) {
          if (!await _outbox.wasConflictResolved(
            _store,
            user.uid,
            operation.operationId,
          )) {
            await _outbox.recordConflict(_store, user.uid, operation);
            conflicts++;
          }
          continue;
        }
        if (await _outbox.wasConflictResolved(
          _store,
          user.uid,
          operation.operationId,
        )) {
          continue;
        }
        final result = await _notes.applyRemoteOperation(
          operation,
          isStillAuthorized: () => _isAuthorized(user.uid),
        );
        if (result == RemoteDailyNoteApplyResult.applied) downloaded++;
        if (result == RemoteDailyNoteApplyResult.conflict) {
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
          entityType: 'dailyNote',
          limit: 100,
        );
        if (pending.isEmpty) break;
        for (final operation in pending..sort(_compare)) {
          await _service.pushOperation(operation, expectedUid: user.uid);
          await _outbox.acknowledge(_store, operation.operationId);
          uploaded++;
        }
      }
      return DailyNoteSyncResult(downloaded, uploaded, conflicts);
    } finally {
      _running = false;
    }
  }

  Future<void> _requireAuthorized(String uid) async {
    if (!await _isAuthorized(uid)) {
      throw StateError('Account or daily-note consent changed.');
    }
  }

  Future<bool> _isAuthorized(String uid) async =>
      _service.isAuthenticated &&
      _service.currentUser?.uid == uid &&
      await _service.hasDailyNoteSyncConsent &&
      _service.currentUser?.uid == uid;

  int _compare(SyncOperation a, SyncOperation b) {
    final date = a.entityKey.compareTo(b.entityKey);
    return date == 0 ? a.updatedAtUtc.compareTo(b.updatedAtUtc) : date;
  }
}
