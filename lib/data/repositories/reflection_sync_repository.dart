import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../domain/reflection_sync_codec.dart';
import '../../domain/sync_operation.dart';
import '../store/focus_store.dart';
import 'sync_outbox_repository.dart';

enum RemoteReflectionApplyResult { applied, unchanged, conflict }

class ReflectionSyncRepository {
  ReflectionSyncRepository(this._store, [SyncOutboxRepository? outbox])
    : _outbox = outbox ?? SyncOutboxRepository();

  final FocusStore _store;
  final SyncOutboxRepository _outbox;

  Future<void> queueInitialSnapshots(
    String ownerUid,
    List<SyncOperation> remote,
  ) async {
    final known = remote
        .where((op) => op.entityType == 'reflection')
        .map((op) => op.entityKey)
        .toSet();
    final pending = (await _outbox.pendingFor(
      _store,
      ownerUid,
      limit: 5000,
      entityType: 'reflection',
    )).map((op) => op.entityKey).toSet();
    await _store.writeTxn(() async {
      for (final reflection in await _store.dailyReflections.all()) {
        if (known.contains(reflection.dateString) ||
            pending.contains(reflection.dateString)) {
          continue;
        }
        await _outbox.enqueueReflectionInTransaction(
          _store,
          reflection,
          baseRevision: 0,
          ownerUid: ownerUid,
        );
      }
    });
  }

  Future<RemoteReflectionApplyResult> applyRemoteOperation(
    SyncOperation operation, {
    required Future<bool> Function() isStillAuthorized,
  }) async {
    if (operation.entityType != 'reflection') {
      throw const FormatException('Expected a reflection operation');
    }
    return _store.writeTxn(() async {
      if (!await isStillAuthorized()) {
        return RemoteReflectionApplyResult.conflict;
      }
      final rows = (await _store.dailyReflections.all())
          .where((row) => row.dateString == operation.entityKey)
          .toList();
      final existing = rows.firstOrNull;
      final currentRevision =
          existing?.updatedAt.toUtc().millisecondsSinceEpoch ?? 0;
      if (operation.tombstone) {
        if (existing == null) return RemoteReflectionApplyResult.unchanged;
        if (currentRevision != operation.baseRevision) {
          return RemoteReflectionApplyResult.conflict;
        }
        await _store.dailyReflections.delete(existing.id);
        if (!await isStillAuthorized()) {
          throw StateError('Reflection consent changed during import.');
        }
        return RemoteReflectionApplyResult.applied;
      }
      final revision = operation.payload['revision'] as int;
      if (existing != null && currentRevision > revision) {
        return RemoteReflectionApplyResult.unchanged;
      }
      if (existing != null && currentRevision == revision) {
        return jsonEncode(encodeReflectionSyncPayload(existing)) ==
                jsonEncode(operation.payload)
            ? RemoteReflectionApplyResult.unchanged
            : RemoteReflectionApplyResult.conflict;
      }
      if (currentRevision != operation.baseRevision) {
        return RemoteReflectionApplyResult.conflict;
      }
      final imported = decodeReflectionSyncPayload(
        Map<String, dynamic>.from(operation.payload),
        existing: existing,
      );
      if (!await isStillAuthorized()) {
        throw StateError('Reflection consent changed during import.');
      }
      await _store.dailyReflections.put(imported);
      if (!await isStillAuthorized()) {
        throw StateError('Reflection consent changed during import.');
      }
      return RemoteReflectionApplyResult.applied;
    });
  }

  Future<int> resolveConflict(
    SyncOperation selected, {
    required String ownerUid,
    required bool keepLocal,
    required Future<bool> Function() isStillAuthorized,
  }) async {
    if (selected.entityType != 'reflection') {
      throw const FormatException('Expected a reflection operation');
    }
    return _store.writeTxn(() async {
      if (!await isStillAuthorized()) {
        throw StateError('Account or reflection consent changed.');
      }
      final conflicts = await _outbox.conflictsFor(
        _store,
        ownerUid,
        limit: 500,
      );
      if (!conflicts.any((op) => op.operationId == selected.operationId)) {
        return 0;
      }
      final sameEntity = conflicts
          .where(
            (op) =>
                op.entityType == 'reflection' &&
                op.entityKey == selected.entityKey,
          )
          .toList();
      final head = sameEntity.fold<int>(selected.baseRevision, (current, op) {
        final revision = op.payload['revision'];
        return revision is int && revision > current ? revision : current;
      });
      final local = (await _store.dailyReflections.all())
          .where((row) => row.dateString == selected.entityKey)
          .firstOrNull;
      for (final pending in await _outbox.pendingFor(
        _store,
        ownerUid,
        limit: 5000,
        entityType: 'reflection',
      )) {
        if (pending.entityKey == selected.entityKey) {
          await _store.removeSyncRecord(pending.operationId);
        }
      }
      for (final conflict in sameEntity) {
        await _store.resolveSyncConflict(ownerUid, conflict.operationId);
      }
      if (keepLocal) {
        if (local == null) {
          await _outbox.enqueueInTransaction(
            _store,
            SyncOperation.create(
              operationId: const Uuid().v4(),
              sourceStoreId: 'fitrah-reflection-${selected.entityKey}',
              entityType: 'reflection',
              entityKey: selected.entityKey,
              baseRevision: head,
              payload: {'id': selected.entityKey},
              updatedAtUtc: DateTime.now().toUtc(),
              tombstone: true,
            ),
            ownerUid: ownerUid,
          );
        } else {
          local.updatedAt = DateTime.fromMillisecondsSinceEpoch(
            head + 1,
            isUtc: true,
          );
          await _store.dailyReflections.put(local);
          await _outbox.enqueueReflectionInTransaction(
            _store,
            local,
            baseRevision: head,
            ownerUid: ownerUid,
          );
        }
      } else if (selected.tombstone) {
        if (local != null) await _store.dailyReflections.delete(local.id);
      } else {
        await _store.dailyReflections.put(
          decodeReflectionSyncPayload(
            Map<String, dynamic>.from(selected.payload),
            existing: local,
          ),
        );
      }
      if (!await isStillAuthorized()) {
        throw StateError('Account or reflection consent changed.');
      }
      return 1;
    });
  }
}
