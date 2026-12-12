import '../data/repositories/habit_sync_repository.dart';
import '../data/repositories/sync_outbox_repository.dart';
import '../data/store/focus_store.dart';
import '../domain/sync_operation.dart';
import 'firebase_sync_service.dart';

class HabitSyncResult {
  const HabitSyncResult(this.downloaded, this.uploaded, this.conflicts);
  final int downloaded;
  final int uploaded;
  final int conflicts;
}

class HabitSyncCoordinator {
  HabitSyncCoordinator({
    required FirebaseSyncService service,
    required FocusStore store,
    HabitSyncRepository? habits,
    SyncOutboxRepository? outbox,
  }) : _service = service,
       _store = store,
       _habits = habits ?? HabitSyncRepository(store, outbox),
       _outbox = outbox ?? SyncOutboxRepository();

  final FirebaseSyncService _service;
  final FocusStore _store;
  final HabitSyncRepository _habits;
  final SyncOutboxRepository _outbox;
  bool _running = false;

  Future<HabitSyncResult> syncNow() async {
    if (_running) throw StateError('Habit sync is already running.');
    if (!_store.isDurable) throw StateError('Local storage is unavailable.');
    final user = _service.currentUser;
    if (user == null ||
        !_service.isAuthenticated ||
        !await _service.hasHabitSyncConsent) {
      throw StateError('Sign in and consent to habit sync first.');
    }
    _running = true;
    try {
      final remote =
          (await _service.pullOperations())
              .where(
                (operation) =>
                    operation.entityType == 'habit' ||
                    operation.entityType == 'habitEntry',
              )
              .toList()
            ..sort(_compare);
      await _requireAuthorized(user.uid);
      await _habits.queueInitialSnapshots(user.uid, remote);

      var downloaded = 0;
      var conflicts = 0;
      final blocked = <String>{};
      for (final operation in remote) {
        await _requireAuthorized(user.uid);
        final conflictKey = '${operation.entityType}:${operation.entityKey}';
        if (await _outbox.wasConflictResolved(
          _store,
          user.uid,
          operation.operationId,
        )) {
          continue;
        }
        if (blocked.contains(conflictKey)) {
          await _outbox.recordConflict(_store, user.uid, operation);
          conflicts++;
          continue;
        }
        final result = await _habits.applyRemoteOperation(
          operation,
          isStillAuthorized: () => _isAuthorized(user.uid),
        );
        if (result == RemoteHabitApplyResult.applied) downloaded++;
        if (result == RemoteHabitApplyResult.conflict) {
          await _requireAuthorized(user.uid);
          await _outbox.recordConflict(_store, user.uid, operation);
          blocked.add(conflictKey);
          conflicts++;
        }
      }

      var uploaded = 0;
      for (final type in const ['habit', 'habitEntry']) {
        while (true) {
          await _requireAuthorized(user.uid);
          final pending = await _outbox.pendingFor(
            _store,
            user.uid,
            entityType: type,
            limit: 100,
          );
          if (pending.isEmpty) break;
          for (final operation in pending..sort(_compare)) {
            await _service.pushOperation(operation, expectedUid: user.uid);
            await _outbox.acknowledge(_store, operation.operationId);
            uploaded++;
          }
        }
      }
      return HabitSyncResult(downloaded, uploaded, conflicts);
    } finally {
      _running = false;
    }
  }

  Future<void> _requireAuthorized(String uid) async {
    if (!await _isAuthorized(uid)) {
      throw StateError('Account or habit consent changed.');
    }
  }

  Future<bool> _isAuthorized(String uid) async =>
      _service.isAuthenticated &&
      _service.currentUser?.uid == uid &&
      await _service.hasHabitSyncConsent &&
      _service.currentUser?.uid == uid;

  int _compare(SyncOperation a, SyncOperation b) {
    final typeOrder = _typeOrder(
      a.entityType,
    ).compareTo(_typeOrder(b.entityType));
    if (typeOrder != 0) return typeOrder;
    final entity = a.entityKey.compareTo(b.entityKey);
    if (entity != 0) return entity;
    final revision = a.baseRevision.compareTo(b.baseRevision);
    return revision != 0 ? revision : a.updatedAtUtc.compareTo(b.updatedAtUtc);
  }

  int _typeOrder(String type) => type == 'habit' ? 0 : 1;
}
