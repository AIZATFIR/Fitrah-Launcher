import 'dart:convert';

import '../../domain/focus_session_sync_codec.dart';
import '../../domain/sync_operation.dart';
import '../../models/terminal_focus_session.dart';
import '../store/focus_store.dart';
import 'sync_outbox_repository.dart';

enum RemoteFocusSessionApplyResult { applied, unchanged, conflict }

class FocusSessionSyncRepository {
  FocusSessionSyncRepository(this._store, [SyncOutboxRepository? outbox])
    : _outbox = outbox ?? SyncOutboxRepository();

  final FocusStore _store;
  final SyncOutboxRepository _outbox;

  Future<void> queueInitialSnapshots(
    String ownerUid,
    List<SyncOperation> remote,
  ) async {
    final known = remote
        .where((operation) => operation.entityType == 'focusSession')
        .map((operation) => operation.entityKey)
        .toSet();
    final pending = (await _outbox.pendingFor(
      _store,
      ownerUid,
      limit: 5000,
      entityType: 'focusSession',
    )).map((operation) => operation.entityKey).toSet();
    await _store.writeTxn(() async {
      for (final session in await _store.terminalFocusSessions.all()) {
        if (!hasPortableFocusSessionId(session.sessionId) ||
            known.contains(session.sessionId) ||
            pending.contains(session.sessionId)) {
          continue;
        }
        await _outbox.enqueueFocusSessionInTransaction(
          _store,
          session,
          ownerUid: ownerUid,
        );
      }
    });
  }

  Future<RemoteFocusSessionApplyResult> applyRemoteOperation(
    SyncOperation operation, {
    required Future<bool> Function() isStillAuthorized,
  }) async {
    if (operation.entityType != 'focusSession') {
      throw const FormatException('Expected a focus-session operation');
    }
    return _store.writeTxn(() async {
      if (!await isStillAuthorized()) {
        return RemoteFocusSessionApplyResult.conflict;
      }
      final sessions = await _store.terminalFocusSessions.all();
      final existing = sessions
          .where((row) => row.sessionId == operation.entityKey)
          .firstOrNull;
      if (existing != null) {
        return jsonEncode(encodeFocusSessionSyncPayload(existing)) ==
                jsonEncode(operation.payload)
            ? RemoteFocusSessionApplyResult.unchanged
            : RemoteFocusSessionApplyResult.conflict;
      }
      final imported = decodeFocusSessionSyncPayload(
        Map<String, dynamic>.from(operation.payload),
      )..validate();
      final overlaps = sessions.any(
        (local) =>
            local.status != TerminalSessionStatus.cancelled &&
            imported.status != TerminalSessionStatus.cancelled &&
            local.completedAt.isAfter(local.startedAt) &&
            imported.completedAt.isAfter(imported.startedAt) &&
            local.startedAt.isBefore(imported.completedAt) &&
            imported.startedAt.isBefore(local.completedAt),
      );
      if (overlaps) return RemoteFocusSessionApplyResult.conflict;
      if (!await isStillAuthorized()) {
        throw StateError('Focus-session consent changed during import.');
      }
      await _store.terminalFocusSessions.put(imported);
      if (!await isStillAuthorized()) {
        throw StateError('Focus-session consent changed during import.');
      }
      return RemoteFocusSessionApplyResult.applied;
    });
  }
}
