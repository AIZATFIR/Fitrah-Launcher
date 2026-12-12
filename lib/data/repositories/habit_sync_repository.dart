import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../domain/habit_sync_codec.dart';
import '../../domain/sync_operation.dart';
import '../store/focus_store.dart';
import 'sync_outbox_repository.dart';

enum RemoteHabitApplyResult { applied, unchanged, conflict }

/// Applies portable habit and completion-history operations to the local store.
class HabitSyncRepository {
  HabitSyncRepository(this._store, [SyncOutboxRepository? outbox])
    : _outbox = outbox ?? SyncOutboxRepository();

  final FocusStore _store;
  final SyncOutboxRepository _outbox;

  Future<void> queueInitialSnapshots(
    String ownerUid,
    List<SyncOperation> remoteOperations,
  ) async {
    final remoteHabitIds = remoteOperations
        .where((operation) => operation.entityType == 'habit')
        .map((operation) => operation.entityKey)
        .toSet();
    final remoteEntryIds = remoteOperations
        .where((operation) => operation.entityType == 'habitEntry')
        .map((operation) => operation.entityKey)
        .toSet();
    final pending = await _outbox.pendingFor(_store, ownerUid, limit: 5000);
    final pendingHabitIds = pending
        .where((operation) => operation.entityType == 'habit')
        .map((operation) => operation.entityKey)
        .toSet();
    final pendingEntryIds = pending
        .where((operation) => operation.entityType == 'habitEntry')
        .map((operation) => operation.entityKey)
        .toSet();

    await _store.writeTxn(() async {
      final habits = await _store.habits.all();
      final habitByLocalId = {for (final habit in habits) habit.id: habit};
      for (final habit in habits) {
        if (remoteHabitIds.contains(habit.syncId) ||
            pendingHabitIds.contains(habit.syncId)) {
          continue;
        }
        final base = habit.syncRevision;
        habit
          ..syncRevision = base + 1
          ..updatedAt = DateTime.now();
        await _store.habits.put(habit);
        await _outbox.enqueueHabitInTransaction(
          _store,
          habit,
          baseRevision: base,
          ownerUid: ownerUid,
        );
      }
      for (final entry in await _store.habitEntrys.all()) {
        final habit = habitByLocalId[entry.habitId];
        if (habit == null ||
            remoteEntryIds.contains(entry.syncId) ||
            pendingEntryIds.contains(entry.syncId)) {
          continue;
        }
        final base = entry.syncRevision;
        entry
          ..syncRevision = base + 1
          ..updatedAt = DateTime.now();
        await _store.habitEntrys.put(entry);
        await _outbox.enqueueHabitEntryInTransaction(
          _store,
          entry,
          habitSyncId: habit.syncId,
          baseRevision: base,
          ownerUid: ownerUid,
        );
      }
    });
  }

  Future<RemoteHabitApplyResult> applyRemoteOperation(
    SyncOperation operation, {
    required Future<bool> Function() isStillAuthorized,
  }) async {
    if (!{'habit', 'habitEntry'}.contains(operation.entityType)) {
      throw const FormatException('Expected a habit operation');
    }
    return _store.writeTxn(() async {
      if (!await isStillAuthorized()) return RemoteHabitApplyResult.conflict;
      if (operation.entityType == 'habit') {
        final rows = (await _store.habits.all())
            .where((row) => row.syncId == operation.entityKey)
            .toList();
        final existing = rows.isEmpty ? null : rows.first;
        if (operation.tombstone) {
          if (existing == null) return RemoteHabitApplyResult.unchanged;
          if (existing.syncRevision > operation.baseRevision + 1) {
            return RemoteHabitApplyResult.unchanged;
          }
          if (existing.syncRevision != operation.baseRevision) {
            return RemoteHabitApplyResult.conflict;
          }
          await _store.habits.delete(existing.id);
          return RemoteHabitApplyResult.applied;
        }
        final remoteRevision = operation.payload['revision'] as int;
        if (existing != null && existing.syncRevision > remoteRevision) {
          return RemoteHabitApplyResult.unchanged;
        }
        if (existing != null && existing.syncRevision == remoteRevision) {
          return _samePayload(
                encodeHabitSyncPayload(existing, revision: remoteRevision),
                operation.payload,
              )
              ? RemoteHabitApplyResult.unchanged
              : RemoteHabitApplyResult.conflict;
        }
        if (existing != null &&
            existing.syncRevision == 0 &&
            operation.baseRevision == 0) {
          return RemoteHabitApplyResult.conflict;
        }
        if ((existing?.syncRevision ?? 0) != operation.baseRevision) {
          return RemoteHabitApplyResult.conflict;
        }
        final imported = decodeHabitSyncPayload(
          Map<String, dynamic>.from(operation.payload),
          existing: existing,
        );
        if (!await isStillAuthorized()) {
          throw StateError('Habit sync consent changed during import.');
        }
        await _store.habits.put(imported);
        return RemoteHabitApplyResult.applied;
      }

      final payload = Map<String, dynamic>.from(operation.payload);
      final entries = (await _store.habitEntrys.all())
          .where((row) => row.syncId == operation.entityKey)
          .toList();
      final existing = entries.isEmpty ? null : entries.first;
      if (operation.tombstone) {
        if (existing == null) return RemoteHabitApplyResult.unchanged;
        if (existing.syncRevision > operation.baseRevision + 1) {
          return RemoteHabitApplyResult.unchanged;
        }
        if (existing.syncRevision != operation.baseRevision) {
          return RemoteHabitApplyResult.conflict;
        }
        await _store.habitEntrys.delete(existing.id);
        return RemoteHabitApplyResult.applied;
      }
      final habitSyncId = payload['habitId'] as String;
      final matchingHabits = (await _store.habits.all())
          .where((habit) => habit.syncId == habitSyncId)
          .toList();
      if (matchingHabits.isEmpty) return RemoteHabitApplyResult.conflict;
      final habit = matchingHabits.first;
      final dateString = payload['dateString'] as String;
      final sameDayEntry = (await _store.habitEntrys.all()).any(
        (row) =>
            row.habitId == habit.id &&
            row.dateString == dateString &&
            row.syncId != operation.entityKey,
      );
      if (sameDayEntry) return RemoteHabitApplyResult.conflict;
      final remoteRevision = payload['revision'] as int;
      if (existing != null && existing.syncRevision > remoteRevision) {
        return RemoteHabitApplyResult.unchanged;
      }
      if (existing != null && existing.syncRevision == remoteRevision) {
        return _samePayload(
              encodeHabitEntrySyncPayload(
                existing,
                habitSyncId: habit.syncId,
                revision: remoteRevision,
              ),
              payload,
            )
            ? RemoteHabitApplyResult.unchanged
            : RemoteHabitApplyResult.conflict;
      }
      if (existing != null &&
          existing.syncRevision == 0 &&
          operation.baseRevision == 0) {
        return RemoteHabitApplyResult.conflict;
      }
      if ((existing?.syncRevision ?? 0) != operation.baseRevision) {
        return RemoteHabitApplyResult.conflict;
      }
      final imported = decodeHabitEntrySyncPayload(
        payload,
        localHabitId: habit.id,
        existing: existing,
      );
      if (!await isStillAuthorized()) {
        throw StateError('Habit sync consent changed during import.');
      }
      await _store.habitEntrys.put(imported);
      return RemoteHabitApplyResult.applied;
    });
  }

  Future<RemoteHabitApplyResult> resolveConflict(
    SyncOperation selectedOperation, {
    required String ownerUid,
    required bool keepLocal,
    required Future<bool> Function() isStillAuthorized,
  }) async {
    if (!{'habit', 'habitEntry'}.contains(selectedOperation.entityType)) {
      throw const FormatException('Expected a habit operation');
    }
    return _store.writeTxn(() async {
      if (!await isStillAuthorized()) {
        throw StateError('Account or habit consent changed.');
      }
      final stored = await _store.syncConflictsFor(ownerUid, limit: 500);
      final matching = stored
          .where(
            (record) => record.operationId == selectedOperation.operationId,
          )
          .firstOrNull;
      if (matching == null ||
          matching.encodedOperation != jsonEncode(selectedOperation.encode())) {
        return RemoteHabitApplyResult.conflict;
      }
      final sameEntity = <SyncOperation>[];
      for (final record in stored) {
        final operation = SyncOperation.decode(
          jsonDecode(record.encodedOperation) as Map<String, dynamic>,
        );
        if (operation.entityType == selectedOperation.entityType &&
            operation.entityKey == selectedOperation.entityKey) {
          sameEntity.add(operation);
        }
      }
      final headRevision = sameEntity.fold<int>(
        selectedOperation.baseRevision,
        (head, operation) {
          final revision = operation.tombstone
              ? operation.baseRevision + 1
              : operation.payload['revision'] as int;
          return revision > head ? revision : head;
        },
      );
      for (final record in await _store.pendingSyncRecords(limit: 5000)) {
        final operation = SyncOperation.decode(
          jsonDecode(record.encodedOperation) as Map<String, dynamic>,
        );
        if (operation.entityType == selectedOperation.entityType &&
            operation.entityKey == selectedOperation.entityKey) {
          await _store.removeSyncRecord(operation.operationId);
        }
      }
      for (final operation in sameEntity) {
        await _store.resolveSyncConflict(ownerUid, operation.operationId);
      }

      final now = DateTime.now();
      if (selectedOperation.entityType == 'habit') {
        final rows = (await _store.habits.all())
            .where((row) => row.syncId == selectedOperation.entityKey)
            .toList();
        final local = rows.isEmpty ? null : rows.first;
        if (keepLocal) {
          if (local == null) {
            final tombstone = SyncOperation.create(
              operationId: const Uuid().v4(),
              sourceStoreId: 'fitrah-habit-${selectedOperation.entityKey}',
              entityType: 'habit',
              entityKey: selectedOperation.entityKey,
              baseRevision: headRevision,
              payload: {'id': selectedOperation.entityKey},
              updatedAtUtc: now.toUtc(),
              tombstone: true,
            );
            await _outbox.enqueueInTransaction(
              _store,
              tombstone,
              ownerUid: ownerUid,
            );
          } else {
            local
              ..syncRevision = headRevision + 1
              ..updatedAt = now;
            await _store.habits.put(local);
            await _outbox.enqueueHabitInTransaction(
              _store,
              local,
              baseRevision: headRevision,
              ownerUid: ownerUid,
            );
          }
        } else if (selectedOperation.tombstone) {
          if (local != null) await _store.habits.delete(local.id);
        } else {
          final imported = decodeHabitSyncPayload(
            Map<String, dynamic>.from(selectedOperation.payload),
            existing: local,
          )..syncRevision = headRevision + 1;
          imported.updatedAt = now;
          await _store.habits.put(imported);
          await _outbox.enqueueHabitInTransaction(
            _store,
            imported,
            baseRevision: headRevision,
            ownerUid: ownerUid,
          );
        }
      } else {
        final rows = (await _store.habitEntrys.all())
            .where((row) => row.syncId == selectedOperation.entityKey)
            .toList();
        final local = rows.isEmpty ? null : rows.first;
        if (keepLocal) {
          if (local == null) {
            final tombstone = SyncOperation.create(
              operationId: const Uuid().v4(),
              sourceStoreId:
                  'fitrah-habit-entry-${selectedOperation.entityKey}',
              entityType: 'habitEntry',
              entityKey: selectedOperation.entityKey,
              baseRevision: headRevision,
              payload: {'id': selectedOperation.entityKey},
              updatedAtUtc: now.toUtc(),
              tombstone: true,
            );
            await _outbox.enqueueInTransaction(
              _store,
              tombstone,
              ownerUid: ownerUid,
            );
          } else {
            local
              ..syncRevision = headRevision + 1
              ..updatedAt = now;
            await _store.habitEntrys.put(local);
            final habit = await _store.habits.get(local.habitId);
            if (habit == null) return RemoteHabitApplyResult.conflict;
            await _outbox.enqueueHabitEntryInTransaction(
              _store,
              local,
              habitSyncId: habit.syncId,
              baseRevision: headRevision,
              ownerUid: ownerUid,
            );
          }
        } else if (selectedOperation.tombstone) {
          if (local != null) await _store.habitEntrys.delete(local.id);
        } else {
          final payload = Map<String, dynamic>.from(selectedOperation.payload);
          final habit = (await _store.habits.all())
              .where((row) => row.syncId == payload['habitId'])
              .firstOrNull;
          if (habit == null) return RemoteHabitApplyResult.conflict;
          final imported = decodeHabitEntrySyncPayload(
            payload,
            localHabitId: habit.id,
            existing: local,
          )..syncRevision = headRevision + 1;
          imported.updatedAt = now;
          await _store.habitEntrys.put(imported);
          await _outbox.enqueueHabitEntryInTransaction(
            _store,
            imported,
            habitSyncId: habit.syncId,
            baseRevision: headRevision,
            ownerUid: ownerUid,
          );
        }
      }
      if (!await isStillAuthorized()) {
        throw StateError('Account or habit consent changed.');
      }
      return RemoteHabitApplyResult.applied;
    });
  }

  bool _samePayload(Map<String, Object?> left, Map<String, Object?> right) =>
      _canonical(left) == _canonical(right);

  String _canonical(Object? value) {
    if (value is Map) {
      final keys = value.keys.cast<String>().toList()..sort();
      return '{${keys.map((key) => '${jsonEncode(key)}:${_canonical(value[key])}').join(',')}}';
    }
    if (value is List) return '[${value.map(_canonical).join(',')}]';
    return jsonEncode(value);
  }
}
