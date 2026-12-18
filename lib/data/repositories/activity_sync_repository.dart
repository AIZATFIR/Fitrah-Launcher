import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../core/time_math.dart';
import '../../domain/sync_operation.dart';
import '../../models/activity.dart';
import '../store/focus_store.dart';
import 'sync_outbox_repository.dart';

enum RemoteActivityApplyResult { applied, unchanged, conflict }

/// Applies portable activity operations through the durable local store.
class ActivitySyncRepository {
  ActivitySyncRepository(this._store, [SyncOutboxRepository? outbox])
    : _outbox = outbox ?? SyncOutboxRepository();

  final FocusStore _store;
  final SyncOutboxRepository _outbox;

  Future<void> queueInitialSnapshots(
    String ownerUid,
    List<SyncOperation> remoteOperations,
  ) async {
    final knownRemote = remoteOperations
        .where((operation) => operation.entityType == 'activity')
        .map((operation) => operation.entityKey)
        .toSet();
    final pending = await _outbox.pendingFor(
      _store,
      ownerUid,
      limit: 5000,
      entityType: 'activity',
    );
    final alreadyPending = pending
        .where((operation) => operation.entityType == 'activity')
        .map((operation) => operation.entityKey)
        .toSet();
    await _store.writeTxn(() async {
      for (final activity in await _store.activitys.all()) {
        if (knownRemote.contains(activity.syncId) ||
            alreadyPending.contains(activity.syncId)) {
          continue;
        }
        final base = activity.syncRevision;
        activity.syncRevision = base + 1;
        activity.updatedAt = DateTime.now();
        await _store.activitys.put(activity);
        await _outbox.enqueueActivityInTransaction(
          _store,
          activity,
          baseRevision: base,
        );
      }
    });
  }

  Future<RemoteActivityApplyResult> applyRemoteOperation(
    SyncOperation operation, {
    required Future<bool> Function() isStillAuthorized,
  }) async {
    if (operation.entityType != 'activity') {
      throw const FormatException('Expected an activity operation');
    }
    final applied = await _store.writeTxn(() async {
      if (!await isStillAuthorized()) return RemoteActivityApplyResult.conflict;
      final matches = (await _store.activitys.all())
          .where((row) => row.syncId == operation.entityKey)
          .toList();
      final existing = matches.isEmpty ? null : matches.first;
      if (operation.tombstone) {
        if (existing == null) return RemoteActivityApplyResult.unchanged;
        if (existing.syncRevision != operation.baseRevision) {
          return RemoteActivityApplyResult.conflict;
        }
        await _store.activitys.delete(existing.id);
        if (!await isStillAuthorized()) {
          throw StateError('Activity consent changed during import.');
        }
        return RemoteActivityApplyResult.applied;
      }
      final payload = operation.payload;
      final remoteRevision = payload['revision'] as int;
      if (existing != null &&
          existing.syncRevision == remoteRevision &&
          existing.updatedAt.toUtc().toIso8601String() ==
              payload['updatedAtUtc']) {
        return RemoteActivityApplyResult.unchanged;
      }
      if (existing != null &&
          existing.syncRevision == 0 &&
          operation.baseRevision == 0) {
        // A bootstrap snapshot must not erase an unversioned local row that
        // has not been exported yet. Preserve both versions for review.
        return RemoteActivityApplyResult.conflict;
      }
      if ((existing?.syncRevision ?? 0) != operation.baseRevision) {
        return RemoteActivityApplyResult.conflict;
      }
      final imported = existing ?? Activity();
      imported
        ..syncId = operation.entityKey
        ..syncRevision = remoteRevision
        ..title = payload['title'] as String
        ..date = _date(payload['date'] as String)
        ..startMinute = payload['startMinute'] as int
        ..endMinute = payload['endMinute'] as int
        ..ampmHalf = payload['ampmHalf'] == 'am' ? AmPmHalf.am : AmPmHalf.pm
        ..description = payload['description'] as String
        ..iconKey = payload['iconKey'] as String?
        ..colorValue = payload['colorValue'] as int
        ..recurrence = payload['recurrence'] as String
        ..groupId = payload['groupId'] as String?
        ..importance = payload['importance'] as int
        ..deadline = payload['deadline'] == null
            ? null
            : _date(payload['deadline'] as String)
        ..isCompleted = payload['isCompleted'] as bool
        ..actualDurationSeconds = payload['actualDurationSeconds'] as int
        ..isLocked = payload['isLocked'] as bool
        ..excludedDates = (payload['excludedDates'] as List)
            .cast<String>()
            .map(_date)
            .toList()
        ..createdAt = DateTime.parse(
          payload['createdAtUtc'] as String,
        ).toLocal()
        ..updatedAt = DateTime.parse(
          payload['updatedAtUtc'] as String,
        ).toLocal();
      if (!await isStillAuthorized()) {
        throw StateError('Activity consent changed during import.');
      }
      await _store.activitys.put(imported);
      if (!await isStillAuthorized()) {
        throw StateError('Activity consent changed during import.');
      }
      return RemoteActivityApplyResult.applied;
    });
    return applied;
  }

  Future<RemoteActivityApplyResult> resolveConflict(
    SyncOperation selectedOperation, {
    required String ownerUid,
    required bool keepLocal,
    required Future<bool> Function() isStillAuthorized,
  }) async {
    if (selectedOperation.entityType != 'activity') {
      throw const FormatException('Expected an activity operation');
    }
    final result = await _store.writeTxn(() async {
      if (!await isStillAuthorized()) {
        throw StateError('Account or activity consent changed.');
      }
      final storedConflicts = await _store.syncConflictsFor(
        ownerUid,
        limit: 500,
      );
      final matching = storedConflicts
          .where(
            (record) => record.operationId == selectedOperation.operationId,
          )
          .firstOrNull;
      if (matching == null ||
          matching.encodedOperation != jsonEncode(selectedOperation.encode())) {
        return RemoteActivityApplyResult.conflict;
      }
      final allEntityConflicts = storedConflicts.where((record) {
        final operation = SyncOperation.decode(
          jsonDecode(record.encodedOperation) as Map<String, dynamic>,
        );
        return operation.entityType == 'activity' &&
            operation.entityKey == selectedOperation.entityKey;
      }).toList();
      final operations = allEntityConflicts
          .map(
            (record) => SyncOperation.decode(
              jsonDecode(record.encodedOperation) as Map<String, dynamic>,
            ),
          )
          .toList();
      final headRevision = operations.fold<int>(0, (head, operation) {
        final revision = operation.tombstone
            ? operation.baseRevision + 1
            : operation.payload['revision'] as int;
        return revision > head ? revision : head;
      });
      final rows = (await _store.activitys.all())
          .where((row) => row.syncId == selectedOperation.entityKey)
          .toList();
      final local = rows.isEmpty ? null : rows.first;
      final pending = await _store.pendingSyncRecords(limit: 5000);
      for (final record in pending) {
        final operation = SyncOperation.decode(
          jsonDecode(record.encodedOperation) as Map<String, dynamic>,
        );
        if (operation.entityType == 'activity' &&
            operation.entityKey == selectedOperation.entityKey) {
          await _store.removeSyncRecord(operation.operationId);
        }
      }
      for (final operation in operations) {
        await _store.resolveSyncConflict(ownerUid, operation.operationId);
      }
      if (keepLocal) {
        final now = DateTime.now();
        if (local == null) {
          final tombstone = SyncOperation.create(
            operationId: const Uuid().v4(),
            sourceStoreId: 'fitrah-${selectedOperation.entityKey}',
            entityType: 'activity',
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
          local.syncRevision = headRevision + 1;
          local.updatedAt = now;
          await _store.activitys.put(local);
          await _outbox.enqueueActivityInTransaction(
            _store,
            local,
            baseRevision: headRevision,
            ownerUid: ownerUid,
          );
        }
      } else if (selectedOperation.tombstone) {
        if (local != null) await _store.activitys.delete(local.id);
      } else {
        final imported = _activityFromPayload(
          Map<String, dynamic>.from(selectedOperation.payload),
          local,
        );
        await _store.activitys.put(imported);
      }
      if (!await isStillAuthorized()) {
        throw StateError('Account or activity consent changed.');
      }
      return RemoteActivityApplyResult.applied;
    });
    return result;
  }

  Activity _activityFromPayload(Map<String, dynamic> payload, Activity? old) {
    final activity = Activity()
      ..id = old?.id ?? 0
      ..syncId = payload['id'] as String
      ..syncRevision = payload['revision'] as int
      ..title = payload['title'] as String
      ..date = _date(payload['date'] as String)
      ..startMinute = payload['startMinute'] as int
      ..endMinute = payload['endMinute'] as int
      ..ampmHalf = payload['ampmHalf'] == 'am' ? AmPmHalf.am : AmPmHalf.pm
      ..description = payload['description'] as String
      ..focusGoalLink = payload['focusGoalLink'] as String? ?? ''
      ..iconKey = payload['iconKey'] as String?
      ..colorValue = payload['colorValue'] as int
      ..recurrence = payload['recurrence'] as String
      ..recurrenceEndDate = payload['recurrenceEndDate'] == null
          ? null
          : _date(payload['recurrenceEndDate'] as String)
      ..groupId = payload['groupId'] as String?
      ..importance = payload['importance'] as int
      ..deadline = payload['deadline'] == null
          ? null
          : _date(payload['deadline'] as String)
      ..isCompleted = payload['isCompleted'] as bool
      ..actualDurationSeconds = payload['actualDurationSeconds'] as int
      ..isLocked = payload['isLocked'] as bool
      ..excludedDates = (payload['excludedDates'] as List)
          .cast<String>()
          .map(_date)
          .toList()
      ..createdAt = DateTime.parse(payload['createdAtUtc'] as String).toLocal()
      ..updatedAt = DateTime.parse(payload['updatedAtUtc'] as String).toLocal()
      ..presetId = old?.presetId;
    return activity;
  }

  DateTime _date(String value) => dateOnly(DateTime.parse(value));
}
