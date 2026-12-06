import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift/wasm.dart';
import 'package:isar_community/isar.dart';
import 'package:uuid/uuid.dart';

import 'focus_store.dart';
import 'live_model_codec.dart';
import '../../models/sync_outbox_record.dart';
import '../../models/task.dart';

class _RecordsDatabase extends GeneratedDatabase {
  _RecordsDatabase(super.connection) : super.connect();
  @override
  int get schemaVersion => 1;
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => const [];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) async {
      await customStatement(
        'CREATE TABLE records (collection TEXT NOT NULL, id INTEGER NOT NULL, payload TEXT NOT NULL, PRIMARY KEY(collection, id))',
      );
      await customStatement(
        'CREATE TABLE counters (collection TEXT PRIMARY KEY, next_id INTEGER NOT NULL)',
      );
      await customStatement(
        'CREATE TABLE recovery (id INTEGER PRIMARY KEY CHECK(id=1), payload TEXT NOT NULL)',
      );
    },
    onUpgrade: (_, from, to) async =>
        throw StateError('Unsupported storage version $from'),
    beforeOpen: (details) async {
      if (details.versionBefore != null &&
          details.versionBefore! > schemaVersion) {
        throw StateError('This database needs a newer app version');
      }
    },
  );
}

/// All related writes and monotonic ID reservations share SQLite's transaction.
class BrowserFocusStore extends FocusStore implements RecoveryJournal {
  BrowserFocusStore._(this._db, this.mode);
  final _RecordsDatabase _db;
  final WasmStorageImplementation mode;
  final Object _transactionKey = Object();
  final Object _undoKey = Object();
  @override
  bool get isDurable => true;

  static Future<BrowserFocusStore> open({
    String name = 'focus_clock_production_v1',
  }) async {
    final probe = await WasmDatabase.probe(
      databaseName: name,
      sqlite3Uri: Uri.base.resolve('sqlite3.wasm'),
      driftWorkerUri: Uri.base.resolve('drift_worker.js'),
    );
    final existing = probe.existingDatabases
        .where((entry) => entry.$2 == name)
        .toList();
    final modes =
        probe.availableStorages
            .where(
              (mode) =>
                  mode != WasmStorageImplementation.inMemory &&
                  mode != WasmStorageImplementation.unsafeIndexedDb &&
                  (existing.isEmpty ||
                      existing.any((entry) => entry.$1 == mode.storageApi)),
            )
            .toList()
          ..sort((a, b) => a.index.compareTo(b.index));
    if (modes.isEmpty) {
      throw UnsupportedError(
        'Durable browser storage is unavailable. Try a supported browser.',
      );
    }
    final db = _RecordsDatabase(await probe.open(modes.first, name));
    try {
      // Force opening and schema validation before production can render Home.
      await db.customSelect('SELECT count(*) AS n FROM records').getSingle();
      await db.customStatement(
        "CREATE TABLE IF NOT EXISTS sync_outbox (operation_id TEXT PRIMARY KEY NOT NULL, owner_uid TEXT, state TEXT NOT NULL DEFAULT 'pending', encoded_operation TEXT NOT NULL)",
      );
      final outboxColumns = await db
          .customSelect('PRAGMA table_info(sync_outbox)')
          .get();
      if (!outboxColumns.any(
        (row) => row.read<String>('name') == 'owner_uid',
      )) {
        await db.customStatement(
          'ALTER TABLE sync_outbox ADD COLUMN owner_uid TEXT',
        );
      }
      if (!outboxColumns.any((row) => row.read<String>('name') == 'state')) {
        await db.customStatement(
          "ALTER TABLE sync_outbox ADD COLUMN state TEXT NOT NULL DEFAULT 'pending'",
        );
      }
      final store = BrowserFocusStore._(db, modes.first);
      await store._backfillActivitySyncIds();
      await store._backfillTaskSyncIds();
      return store;
    } catch (_) {
      await db.close();
      rethrow;
    }
  }

  Future<void> _backfillActivitySyncIds() => writeTxn(() async {
    for (final activity in await activitys.all()) {
      if (activity.syncId.isEmpty) {
        activity.syncId = const Uuid().v4();
        await activitys.put(activity);
      }
    }
    for (final habit in await habits.all()) {
      if (habit.syncId.isEmpty) {
        habit.syncId = const Uuid().v4();
        await habits.put(habit);
      }
    }
    for (final entry in await habitEntrys.all()) {
      if (entry.syncId.isEmpty) {
        entry.syncId = const Uuid().v4();
        await habitEntrys.put(entry);
      }
    }
  });

  Future<void> _backfillTaskSyncIds() => writeTxn(() async {
    for (final task in await all<Task>()) {
      if (task.syncId.isEmpty) {
        task.syncId = const Uuid().v4();
        await put<Task>(task);
      }
    }
  });

  bool get _inTransaction => Zone.current[_transactionKey] != null;
  void _requireWrite() {
    if (Zone.current[_transactionKey] != true) {
      throw StateError('A write transaction is required');
    }
  }

  @override
  Future<R> txn<R>(Future<R> Function() action) => _transaction(false, action);
  @override
  Future<R> writeTxn<R>(Future<R> Function() action) =>
      _transaction(true, action);
  Future<R> _transaction<R>(bool write, Future<R> Function() action) async {
    if (_inTransaction) {
      throw StateError('Nested storage transactions are not supported');
    }
    final undo = <void Function()>[];
    try {
      return await _db.transaction(
        () => runZoned(
          action,
          zoneValues: {_transactionKey: write, _undoKey: undo},
        ),
      );
    } catch (_) {
      for (final restore in undo.reversed) {
        restore();
      }
      rethrow;
    }
  }

  T _decode<T>(QueryRow row) {
    final payload =
        jsonDecode(row.read<String>('payload')) as Map<String, dynamic>;
    final value = LiveModelCodec.decode<T>(payload);
    final id = row.read<int>('id');
    LiveModelCodec.validateId(id);
    if (LiveModelCodec.id(value as Object) != id) {
      throw const FormatException('Mismatched live row ID');
    }
    return value;
  }

  @override
  Future<List<T>> all<T>() async =>
      (await _db
              .customSelect(
                'SELECT id,payload FROM records WHERE collection = ? ORDER BY id',
                variables: [Variable(LiveModelCodec.collectionFor<T>())],
              )
              .get())
          .map(_decode<T>)
          .toList();
  @override
  Future<T?> get<T>(int id) async {
    LiveModelCodec.validateId(id);
    final row = await _db
        .customSelect(
          'SELECT id,payload FROM records WHERE collection = ? AND id = ?',
          variables: [
            Variable(LiveModelCodec.collectionFor<T>()),
            Variable(id),
          ],
        )
        .getSingleOrNull();
    return row == null ? null : _decode<T>(row);
  }

  @override
  Future<int> put<T>(T value) async {
    _requireWrite();
    final row = value as Object;
    final collection = LiveModelCodec.collectionFor<T>();
    var id = LiveModelCodec.id(row);
    final counter = await _db
        .customSelect(
          'SELECT next_id FROM counters WHERE collection = ?',
          variables: [Variable(collection)],
        )
        .getSingleOrNull();
    var next = counter?.read<int>('next_id') ?? 1;
    LiveModelCodec.validateId(next);
    if (id == Isar.autoIncrement) id = next;
    LiveModelCodec.validateId(id);
    if (id >= next) next = id + 1;
    LiveModelCodec.validateId(next);
    final previousId = LiveModelCodec.id(row);
    (Zone.current[_undoKey] as List<void Function()>).add(
      () => LiveModelCodec.setId(row, previousId),
    );
    LiveModelCodec.setId(row, id);
    String payload;
    try {
      payload = jsonEncode(LiveModelCodec.encode(row));
    } catch (_) {
      LiveModelCodec.setId(row, previousId);
      rethrow;
    }
    await _db.customStatement(
      'INSERT INTO counters(collection,next_id) VALUES(?,?) ON CONFLICT(collection) DO UPDATE SET next_id=excluded.next_id',
      [collection, next],
    );
    await _db.customStatement(
      'INSERT INTO records(collection,id,payload) VALUES(?,?,?) ON CONFLICT(collection,id) DO UPDATE SET payload=excluded.payload',
      [collection, id, payload],
    );
    _db.notifyUpdates({const TableUpdate('records')});
    return id;
  }

  @override
  Future<bool> delete<T>(int id) async {
    _requireWrite();
    LiveModelCodec.validateId(id);
    final count = await _db.customUpdate(
      'DELETE FROM records WHERE collection = ? AND id = ?',
      variables: [Variable(LiveModelCodec.collectionFor<T>()), Variable(id)],
    );
    _db.notifyUpdates({const TableUpdate('records')});
    return count > 0;
  }

  @override
  Future<void> enqueueSyncRecord(SyncOutboxRecord record) async {
    _requireWrite();
    await _db.customStatement(
      'INSERT INTO sync_outbox(operation_id,owner_uid,state,encoded_operation) VALUES(?,?,?,?) ON CONFLICT(operation_id) DO UPDATE SET owner_uid=excluded.owner_uid,state=excluded.state,encoded_operation=excluded.encoded_operation',
      [
        record.operationId,
        record.ownerUid,
        record.state,
        record.encodedOperation,
      ],
    );
    _db.notifyUpdates({const TableUpdate('sync_outbox')});
  }

  @override
  Future<List<SyncOutboxRecord>> pendingSyncRecords({int limit = 100}) async {
    if (limit < 1 || limit > 5000) throw ArgumentError.value(limit, 'limit');
    final rows = await _db
        .customSelect(
          "SELECT operation_id,owner_uid,state,encoded_operation FROM sync_outbox WHERE state = 'pending' ORDER BY operation_id LIMIT ?",
          variables: [Variable(limit)],
        )
        .get();
    return rows
        .map(
          (row) => SyncOutboxRecord()
            ..operationId = row.read<String>('operation_id')
            ..ownerUid = row.readNullable<String>('owner_uid')
            ..state = row.read<String>('state')
            ..encodedOperation = row.read<String>('encoded_operation'),
        )
        .toList();
  }

  @override
  Future<void> bindUnassignedSyncRecords(
    String ownerUid, {
    required Set<String> entityTypes,
  }) async {
    _requireWrite();
    final rows = await _db
        .customSelect(
          "SELECT operation_id,encoded_operation FROM sync_outbox WHERE owner_uid IS NULL AND state = 'pending'",
        )
        .get();
    for (final row in rows) {
      try {
        final operation = jsonDecode(row.read<String>('encoded_operation'));
        if (operation is Map && entityTypes.contains(operation['entityType'])) {
          await _db.customUpdate(
            "UPDATE sync_outbox SET owner_uid = ? WHERE operation_id = ? AND owner_uid IS NULL AND state = 'pending'",
            variables: [
              Variable(ownerUid),
              Variable(row.read<String>('operation_id')),
            ],
          );
        }
      } catch (_) {
        // Leave malformed pending records unbound; never infer their scope.
      }
    }
    _db.notifyUpdates({const TableUpdate('sync_outbox')});
  }

  @override
  Future<List<SyncOutboxRecord>> pendingSyncRecordsFor(
    String ownerUid, {
    int limit = 100,
  }) async {
    if (limit < 1 || limit > 5000) throw ArgumentError.value(limit, 'limit');
    final rows = await _db
        .customSelect(
          "SELECT operation_id,owner_uid,state,encoded_operation FROM sync_outbox WHERE owner_uid = ? AND state = 'pending' ORDER BY operation_id LIMIT ?",
          variables: [Variable(ownerUid), Variable(limit)],
        )
        .get();
    return rows
        .map(
          (row) => SyncOutboxRecord()
            ..operationId = row.read<String>('operation_id')
            ..ownerUid = row.readNullable<String>('owner_uid')
            ..state = row.read<String>('state')
            ..encodedOperation = row.read<String>('encoded_operation'),
        )
        .toList();
  }

  @override
  Future<void> saveSyncConflict(SyncOutboxRecord record) async {
    _requireWrite();
    if (record.state != 'conflict' || record.ownerUid == null) {
      throw ArgumentError('A conflict must be bound to its owner account.');
    }
    final existing = await _db
        .customSelect(
          'SELECT owner_uid,state,encoded_operation FROM sync_outbox WHERE operation_id = ?',
          variables: [Variable(record.operationId)],
        )
        .getSingleOrNull();
    if (existing != null) {
      if ((existing.read<String>('state') == 'conflict' ||
              existing.read<String>('state') == 'resolved') &&
          existing.readNullable<String>('owner_uid') == record.ownerUid &&
          existing.read<String>('encoded_operation') ==
              record.encodedOperation) {
        return;
      }
      throw StateError('Sync record ID is already in use.');
    }
    await _db.customStatement(
      'INSERT INTO sync_outbox(operation_id,owner_uid,state,encoded_operation) VALUES(?,?,?,?)',
      [
        record.operationId,
        record.ownerUid,
        'conflict',
        record.encodedOperation,
      ],
    );
    _db.notifyUpdates({const TableUpdate('sync_outbox')});
  }

  @override
  Future<List<SyncOutboxRecord>> syncConflictsFor(
    String ownerUid, {
    int limit = 100,
  }) async {
    if (limit < 1 || limit > 500) throw ArgumentError.value(limit, 'limit');
    final rows = await _db
        .customSelect(
          "SELECT operation_id,owner_uid,state,encoded_operation FROM sync_outbox WHERE owner_uid = ? AND state = 'conflict' ORDER BY operation_id LIMIT ?",
          variables: [Variable(ownerUid), Variable(limit)],
        )
        .get();
    return rows
        .map(
          (row) => SyncOutboxRecord()
            ..operationId = row.read<String>('operation_id')
            ..ownerUid = row.readNullable<String>('owner_uid')
            ..state = row.read<String>('state')
            ..encodedOperation = row.read<String>('encoded_operation'),
        )
        .toList();
  }

  @override
  Future<bool> removeSyncConflict(String operationId) async {
    _requireWrite();
    final count = await _db.customUpdate(
      "DELETE FROM sync_outbox WHERE operation_id = ? AND state = 'conflict'",
      variables: [Variable(operationId)],
    );
    _db.notifyUpdates({const TableUpdate('sync_outbox')});
    return count > 0;
  }

  @override
  Future<bool> resolveSyncConflict(String ownerUid, String operationId) async {
    _requireWrite();
    final count = await _db.customUpdate(
      "UPDATE sync_outbox SET state = 'resolved' WHERE operation_id = ? AND owner_uid = ? AND state = 'conflict'",
      variables: [Variable(operationId), Variable(ownerUid)],
    );
    _db.notifyUpdates({const TableUpdate('sync_outbox')});
    return count > 0;
  }

  @override
  Future<bool> hasResolvedSyncConflict(
    String ownerUid,
    String operationId,
  ) async =>
      await _db
          .customSelect(
            "SELECT 1 FROM sync_outbox WHERE operation_id = ? AND owner_uid = ? AND state = 'resolved' LIMIT 1",
            variables: [Variable(operationId), Variable(ownerUid)],
          )
          .getSingleOrNull() !=
      null;

  @override
  Future<bool> removeSyncRecord(String operationId) async {
    _requireWrite();
    final count = await _db.customUpdate(
      "DELETE FROM sync_outbox WHERE operation_id = ? AND state = 'pending'",
      variables: [Variable(operationId)],
    );
    _db.notifyUpdates({const TableUpdate('sync_outbox')});
    return count > 0;
  }

  @override
  Future<void> clear() async {
    _requireWrite();
    await _db.customStatement('DELETE FROM records');
    await _db.customStatement('DELETE FROM sync_outbox');
    _db.notifyUpdates({const TableUpdate('records')});
  }

  @override
  Stream<void> watch() async* {
    // Subscribe before the first snapshot to avoid losing a concurrent commit.
    final controller = StreamController<void>();
    final subscriptions = ['records', 'sync_outbox'].map(
      (tableName) => _db
          .tableUpdates(TableUpdateQuery.onTableName(tableName))
          .listen((_) => controller.add(null), onError: controller.addError),
    );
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
  Future<String> saveRecovery(Uint8List bytes) async {
    await writeTxn(() async {
      await _db.customStatement(
        'INSERT INTO recovery(id,payload) VALUES(1,?) ON CONFLICT(id) DO UPDATE SET payload=excluded.payload',
        [utf8.decode(bytes)],
      );
    });
    return 'Salinan pemulihan di Pengaturan';
  }

  @override
  Future<Uint8List?> latestRecovery() async {
    final row = await _db
        .customSelect('SELECT payload FROM recovery WHERE id=1')
        .getSingleOrNull();
    return row == null
        ? null
        : Uint8List.fromList(utf8.encode(row.read<String>('payload')));
  }

  @override
  Future<void> close() => _db.close();
}
