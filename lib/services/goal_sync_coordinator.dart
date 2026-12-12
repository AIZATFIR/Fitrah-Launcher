import '../data/repositories/intent_repository.dart';
import '../data/repositories/sync_outbox_repository.dart';
import '../data/store/focus_store.dart';
import '../domain/sync_operation.dart';
import 'firebase_sync_service.dart';

class GoalSyncResult {
  const GoalSyncResult({
    required this.downloaded,
    required this.uploaded,
    required this.conflicts,
  });

  final int downloaded;
  final int uploaded;
  final int conflicts;
}

/// Coordinates local-first goal replication for the signed-in, consented user.
class GoalSyncCoordinator {
  GoalSyncCoordinator({
    required FirebaseSyncService service,
    required FocusStore store,
    required IntentRepository intents,
    SyncOutboxRepository? outbox,
  }) : _service = service,
       _store = store,
       _intents = intents,
       _outbox = outbox ?? SyncOutboxRepository();

  final FirebaseSyncService _service;
  final FocusStore _store;
  final IntentRepository _intents;
  final SyncOutboxRepository _outbox;
  bool _running = false;
  bool get isRunning => _running;

  Future<GoalSyncResult> syncNow() async {
    if (_running) {
      throw StateError('Sinkronisasi sedang berjalan.');
    }
    if (!_store.isDurable) {
      throw StateError('Penyimpanan lokal tidak tersedia.');
    }
    if (!_service.isAuthenticated || !await _service.hasSyncConsent) {
      throw StateError('Masuk dan aktifkan sinkronisasi tujuan terlebih dulu.');
    }
    _running = true;
    try {
      final initialUser = _service.currentUser;
      if (initialUser == null || !_service.isAuthenticated) {
        throw StateError('Akun berubah. Sinkronisasi dihentikan.');
      }
      final operations = await _service.pullOperations();
      var downloaded = 0;
      var conflicts = 0;
      await _requireSameConsentedAccount(initialUser.uid);
      await _intents.queueInitialGoalSnapshots(initialUser.uid, operations);
      final orderedRemote = [...operations]..sort(_compareOperations);
      final blockedGoals = <String>{};
      for (final operation in orderedRemote) {
        if (operation.entityType != 'goal') continue;
        await _requireSameConsentedAccount(initialUser.uid);
        if (await _outbox.wasConflictResolved(
          _store,
          initialUser.uid,
          operation.operationId,
        )) {
          continue;
        }
        await _requireSameConsentedAccount(initialUser.uid);
        if (blockedGoals.contains(operation.entityKey)) {
          await _outbox.recordConflict(_store, initialUser.uid, operation);
          conflicts++;
          continue;
        }
        final result = await _intents.applyRemoteGoalOperation(
          operation,
          isStillAuthorized: () => _isSameConsentedAccount(initialUser.uid),
        );
        if (result == RemoteGoalApplyResult.applied) downloaded++;
        if (result == RemoteGoalApplyResult.conflict) {
          await _requireSameConsentedAccount(initialUser.uid);
          await _outbox.recordConflict(_store, initialUser.uid, operation);
          blockedGoals.add(operation.entityKey);
          conflicts++;
        }
      }

      var uploaded = 0;
      while (true) {
        final user = _service.currentUser;
        if (user == null ||
            !_service.isAuthenticated ||
            !await _service.hasSyncConsent) {
          throw StateError(
            'Akun atau persetujuan berubah. Sinkronisasi dihentikan.',
          );
        }
        final pending = await _outbox.pendingFor(
          _store,
          user.uid,
          limit: 100,
          entityType: 'goal',
        );
        if (pending.isEmpty) break;
        await _requireSameConsentedAccount(initialUser.uid);
        final ordered = [...pending]..sort(_compareOperations);
        for (final operation in ordered) {
          if (operation.entityType != 'goal') {
            throw FormatException(
              'Jenis data ${operation.entityType} belum didukung untuk sinkronisasi.',
            );
          }
          await _service.pushOperation(operation, expectedUid: initialUser.uid);
          await _outbox.acknowledge(_store, operation.operationId);
          uploaded++;
        }
      }
      return GoalSyncResult(
        downloaded: downloaded,
        uploaded: uploaded,
        conflicts: conflicts,
      );
    } finally {
      _running = false;
    }
  }

  Future<void> _requireSameConsentedAccount(String uid) async {
    if (!await _isSameConsentedAccount(uid)) {
      throw StateError('Akun berubah. Sinkronisasi dihentikan.');
    }
  }

  Future<bool> _isSameConsentedAccount(String uid) async =>
      _service.isAuthenticated &&
      _service.currentUser?.uid == uid &&
      await _service.hasSyncConsent &&
      _service.currentUser?.uid == uid;

  int _compareOperations(SyncOperation a, SyncOperation b) {
    final type = a.entityType.compareTo(b.entityType);
    if (type != 0) return type;
    final entity = a.entityKey.compareTo(b.entityKey);
    if (entity != 0) return entity;
    final base = a.baseRevision.compareTo(b.baseRevision);
    if (base != 0) return base;
    return a.updatedAtUtc.compareTo(b.updatedAtUtc);
  }
}
