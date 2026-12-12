import '../../models/focus_intent_document.dart';
import 'dart:convert';
import 'dart:async';
import 'package:isar_community/isar.dart';
import 'focus_store.dart';
import '../../models/preset.dart';
import '../../models/activity.dart';
import '../../models/app_settings.dart';
import '../../models/task.dart';
import '../../models/habit.dart';
import '../../models/habit_entry.dart';
import '../../models/daily_reflection.dart';
import '../../models/daily_note.dart';
import '../../models/timer_session.dart';
import '../../models/terminal_focus_session.dart';
import '../../models/sync_outbox_record.dart';

class NativeFocusStore extends FocusStore {
  NativeFocusStore(this.isar);
  final Isar isar;
  @override
  bool get isDurable => true;
  IsarCollection<T> _collection<T>() => isar.collection<T>();
  @override
  Future<List<T>> all<T>() => _collection<T>().where().findAll();
  @override
  Future<T?> get<T>(int id) => _collection<T>().get(id);
  @override
  Future<int> put<T>(T row) => _collection<T>().put(row);
  @override
  Future<bool> delete<T>(int id) => _collection<T>().delete(id);
  @override
  Future<void> enqueueSyncRecord(SyncOutboxRecord record) async {
    await isar.collection<SyncOutboxRecord>().put(record);
  }

  @override
  Future<List<SyncOutboxRecord>> pendingSyncRecords({int limit = 100}) async {
    if (limit < 1 || limit > 5000) throw ArgumentError.value(limit, 'limit');
    return isar
        .collection<SyncOutboxRecord>()
        .filter()
        .stateEqualTo('pending')
        .limit(limit)
        .findAll();
  }

  @override
  Future<void> bindUnassignedSyncRecords(
    String ownerUid, {
    required Set<String> entityTypes,
  }) async {
    final collection = isar.collection<SyncOutboxRecord>();
    final records = await collection
        .filter()
        .ownerUidIsNull()
        .and()
        .stateEqualTo('pending')
        .findAll();
    for (final record in records) {
      try {
        final operation = jsonDecode(record.encodedOperation);
        if (operation is Map && entityTypes.contains(operation['entityType'])) {
          record.ownerUid = ownerUid;
        }
      } catch (_) {
        // Malformed pending records remain unbound and cannot cross accounts.
      }
    }
    final bound = records
        .where((record) => record.ownerUid == ownerUid)
        .toList();
    if (bound.isNotEmpty) await collection.putAll(bound);
  }

  @override
  Future<List<SyncOutboxRecord>> pendingSyncRecordsFor(
    String ownerUid, {
    int limit = 100,
  }) async {
    if (limit < 1 || limit > 5000) throw ArgumentError.value(limit, 'limit');
    return isar
        .collection<SyncOutboxRecord>()
        .filter()
        .ownerUidEqualTo(ownerUid)
        .and()
        .stateEqualTo('pending')
        .limit(limit)
        .findAll();
  }

  @override
  Future<void> saveSyncConflict(SyncOutboxRecord record) async {
    if (record.state != 'conflict' || record.ownerUid == null) {
      throw ArgumentError('A conflict must be bound to its owner account.');
    }
    final collection = isar.collection<SyncOutboxRecord>();
    final existing = await collection
        .filter()
        .operationIdEqualTo(record.operationId)
        .findFirst();
    if (existing != null) {
      if ((existing.state == 'conflict' || existing.state == 'resolved') &&
          existing.ownerUid == record.ownerUid &&
          existing.encodedOperation == record.encodedOperation) {
        return;
      }
      throw StateError('Sync record ID is already in use.');
    }
    await collection.put(record);
  }

  @override
  Future<List<SyncOutboxRecord>> syncConflictsFor(
    String ownerUid, {
    int limit = 100,
  }) async {
    if (limit < 1 || limit > 500) throw ArgumentError.value(limit, 'limit');
    return isar
        .collection<SyncOutboxRecord>()
        .filter()
        .ownerUidEqualTo(ownerUid)
        .and()
        .stateEqualTo('conflict')
        .limit(limit)
        .findAll();
  }

  @override
  Future<bool> removeSyncConflict(String operationId) async {
    final collection = isar.collection<SyncOutboxRecord>();
    final record = await collection
        .filter()
        .operationIdEqualTo(operationId)
        .stateEqualTo('conflict')
        .findFirst();
    return record == null ? false : collection.delete(record.id);
  }

  @override
  Future<bool> resolveSyncConflict(String ownerUid, String operationId) async {
    final collection = isar.collection<SyncOutboxRecord>();
    final record = await collection
        .filter()
        .ownerUidEqualTo(ownerUid)
        .operationIdEqualTo(operationId)
        .stateEqualTo('conflict')
        .findFirst();
    if (record == null) return false;
    record.state = 'resolved';
    await collection.put(record);
    return true;
  }

  @override
  Future<bool> hasResolvedSyncConflict(
    String ownerUid,
    String operationId,
  ) async => await isar
      .collection<SyncOutboxRecord>()
      .filter()
      .ownerUidEqualTo(ownerUid)
      .operationIdEqualTo(operationId)
      .stateEqualTo('resolved')
      .isNotEmpty();

  @override
  Future<bool> removeSyncRecord(String operationId) async {
    final records = await isar
        .collection<SyncOutboxRecord>()
        .filter()
        .operationIdEqualTo(operationId)
        .stateEqualTo('pending')
        .findAll();
    if (records.isEmpty) return false;
    await isar.collection<SyncOutboxRecord>().delete(records.single.id);
    return true;
  }

  @override
  Future<void> clear() => isar.clear();
  @override
  Future<R> txn<R>(Future<R> Function() action) => isar.txn(action);
  @override
  Future<R> writeTxn<R>(Future<R> Function() action) => isar.writeTxn(action);
  @override
  Stream<void> watch() async* {
    final controller = StreamController<void>();
    final subscriptions = <StreamSubscription<void>>[
      isar.focusIntentDocuments.watchLazy().listen((_) => controller.add(null)),
      isar.presets.watchLazy().listen((_) => controller.add(null)),
      isar.activitys.watchLazy().listen((_) => controller.add(null)),
      isar.appSettings.watchLazy().listen((_) => controller.add(null)),
      isar.tasks.watchLazy().listen((_) => controller.add(null)),
      isar.habits.watchLazy().listen((_) => controller.add(null)),
      isar.habitEntrys.watchLazy().listen((_) => controller.add(null)),
      isar.dailyReflections.watchLazy().listen((_) => controller.add(null)),
      isar.dailyNotes.watchLazy().listen((_) => controller.add(null)),
      isar.timerSessions.watchLazy().listen((_) => controller.add(null)),
      isar.terminalFocusSessions.watchLazy().listen(
        (_) => controller.add(null),
      ),
      isar.collection<SyncOutboxRecord>().watchLazy().listen(
        (_) => controller.add(null),
      ),
    ];
    controller.add(null);
    try {
      yield* controller.stream;
    } finally {
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
      await controller.close();
    }
  }

  @override
  Future<void> close() async {
    await isar.close();
  }
}
