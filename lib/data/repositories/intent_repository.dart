import 'dart:convert';

import 'package:uuid/uuid.dart';
import '../../domain/focus_intent.dart';
import '../../models/focus_intent_document.dart';
import '../../models/habit.dart';
import '../../models/task.dart';
import '../../domain/sync_operation.dart';
import '../store/focus_store.dart';
import 'sync_outbox_repository.dart';

class IntentConflict implements Exception {
  const IntentConflict();
  @override
  String toString() =>
      'Data berubah. Tutup dan buka editor lagi untuk memakai versi terbaru.';
}

enum RemoteGoalApplyResult { applied, alreadyApplied, conflict }

/// Reads the latest singleton inside each transaction, including across owners.
class IntentRepository {
  IntentRepository(
    this.store, {
    DateTime Function()? now,
    SyncOutboxRepository? syncOutbox,
    String? Function()? currentOwnerUid,
  }) : now = now ?? DateTime.now,
       _syncOutbox = syncOutbox ?? SyncOutboxRepository(),
       _currentOwnerUid = currentOwnerUid;
  final FocusStore? store;
  final DateTime Function() now;
  final SyncOutboxRepository _syncOutbox;
  final String? Function()? _currentOwnerUid;
  static String newId() => const Uuid().v4();
  FocusStore get _db {
    final db = store;
    if (db == null || !db.isDurable) {
      throw StateError('Penyimpanan tidak tersedia. Coba lagi.');
    }
    return db;
  }

  Future<IntentState> read() async {
    final db = _db;
    return db.writeTxn(() async {
      final document = await _latest(db);
      if (document != null) return _decode(document);
      final state = IntentState(sourceStoreId: newId());
      await _put(db, state);
      return state;
    });
  }

  /// Queues one current-state snapshot for each pre-sync goal with no remote
  /// history and no pending local operation.
  Future<int> queueInitialGoalSnapshots(
    String ownerUid,
    List<SyncOperation> remoteOperations,
  ) => _db.writeTxn(() async {
    final row = await _latest(_db);
    if (row == null) return 0;
    final current = _decode(row);
    final remoteKeys = remoteOperations
        .where((operation) => operation.entityType == 'goal')
        .map((operation) => operation.entityKey)
        .toSet();
    final pendingRecords = await _db.pendingSyncRecordsFor(
      ownerUid,
      limit: 500,
    );
    final pendingKeys = pendingRecords
        .map(
          (record) => SyncOperation.decode(
            jsonDecode(record.encodedOperation) as Map<String, dynamic>,
          ),
        )
        .where(
          (operation) =>
              operation.entityType == 'goal' &&
              operation.sourceStoreId == current.sourceStoreId,
        )
        .map((operation) => operation.entityKey)
        .toSet();

    var queued = 0;
    for (final goal in current.goals) {
      if (remoteKeys.contains(goal.id) || pendingKeys.contains(goal.id)) {
        continue;
      }
      final operation = SyncOperation.create(
        operationId: newId(),
        sourceStoreId: current.sourceStoreId,
        entityType: 'goal',
        entityKey: goal.id,
        baseRevision: goal.revision - 1,
        payload: {...goal.toJson(), '_snapshot': true},
        updatedAtUtc: now().toUtc(),
      );
      await _syncOutbox.enqueueInTransaction(
        _db,
        operation,
        ownerUid: ownerUid,
      );
      queued++;
    }
    return queued;
  });

  Future<FocusIntentDocument?> _latest(FocusStore db) async {
    final rows = await db.all<FocusIntentDocument>();
    if (rows.length > 1 || rows.any((r) => r.id != 1)) {
      throw const FormatException('Invalid intent singleton');
    }
    return rows.firstOrNull;
  }

  IntentState _decode(FocusIntentDocument row) {
    if (row.id != 1) throw const FormatException('Invalid intent singleton');
    return IntentState.decode(row.payload);
  }

  Future<void> _put(FocusStore db, IntentState state) async {
    final payload = state.encode();
    IntentState.decode(payload);
    await db.put(FocusIntentDocument()..payload = payload);
  }

  /// Applies a remote goal only when its declared base matches local state.
  /// Conflicting revisions stay untouched for later conflict review.
  Future<RemoteGoalApplyResult> applyRemoteGoalOperation(
    SyncOperation operation, {
    Future<bool> Function()? isStillAuthorized,
  }) async {
    if (operation.entityType != 'goal') {
      throw const FormatException('Expected a goal sync operation');
    }
    if (operation.tombstone) return RemoteGoalApplyResult.conflict;
    final goal = IntentGoal.fromJson(
      Map<String, dynamic>.from(operation.payload),
    );
    if (goal.id != operation.entityKey ||
        goal.revision != operation.baseRevision + 1) {
      throw const FormatException('Goal operation revision does not match');
    }

    return _db.writeTxn(() async {
      if (isStillAuthorized != null && !await isStillAuthorized()) {
        throw StateError('Akun berubah. Sinkronisasi dihentikan.');
      }
      final row = await _latest(_db);
      final current = row == null
          ? IntentState(sourceStoreId: newId())
          : _decode(row);
      if (operation.sourceStoreId == current.sourceStoreId) {
        return RemoteGoalApplyResult.alreadyApplied;
      }
      final existing = current.goals
          .where((candidate) => candidate.id == goal.id)
          .firstOrNull;
      if (existing != null &&
          jsonEncode(existing.toJson()) == jsonEncode(goal.toJson())) {
        return RemoteGoalApplyResult.alreadyApplied;
      }
      if (existing != null && existing.revision != operation.baseRevision) {
        return RemoteGoalApplyResult.conflict;
      }
      final pinned = current.pinnedGoal;
      if (goal.pinned && pinned != null && pinned.id != goal.id) {
        return RemoteGoalApplyResult.conflict;
      }

      if (isStillAuthorized != null && !await isStillAuthorized()) {
        throw StateError('Akun berubah. Sinkronisasi dihentikan.');
      }

      final goals = [
        ...current.goals.where((candidate) => candidate.id != goal.id),
        goal,
      ];
      await _put(
        _db,
        current.copyWith(revision: current.revision + 1, goals: goals),
      );
      if (isStillAuthorized != null && !await isStillAuthorized()) {
        throw StateError('Akun berubah. Sinkronisasi dihentikan.');
      }
      return RemoteGoalApplyResult.applied;
    });
  }

  /// Resolves a previously preserved remote goal conflict without discarding
  /// the local branch. Keeping local creates a new operation based on both
  /// observed revisions so other devices can converge on the chosen value.
  Future<RemoteGoalApplyResult> resolveRemoteGoalConflict(
    SyncOperation operation, {
    required String ownerUid,
    required bool keepLocal,
    Future<bool> Function()? isStillAuthorized,
  }) async {
    if (operation.entityType != 'goal') {
      return RemoteGoalApplyResult.conflict;
    }
    final remoteGoal = operation.tombstone
        ? null
        : IntentGoal.fromJson(Map<String, dynamic>.from(operation.payload));
    if (operation.tombstone && operation.payload['id'] != operation.entityKey) {
      throw const FormatException('Goal tombstone key does not match');
    }
    if (remoteGoal != null &&
        (remoteGoal.id != operation.entityKey ||
            remoteGoal.revision != operation.baseRevision + 1)) {
      throw const FormatException('Goal conflict revision does not match');
    }

    return _db.writeTxn(() async {
      if (isStillAuthorized != null && !await isStillAuthorized()) {
        throw StateError('Akun berubah. Konflik tidak diterapkan.');
      }
      final storedConflicts = await _db.syncConflictsFor(ownerUid, limit: 500);
      final storedConflict = storedConflicts
          .where((record) => record.operationId == operation.operationId)
          .firstOrNull;
      if (storedConflict == null ||
          storedConflict.encodedOperation != jsonEncode(operation.encode())) {
        return RemoteGoalApplyResult.conflict;
      }
      final row = await _latest(_db);
      if (row == null) return RemoteGoalApplyResult.conflict;
      final current = _decode(row);
      final localGoal = current.goals
          .where((candidate) => candidate.id == operation.entityKey)
          .firstOrNull;
      if (keepLocal && localGoal == null) {
        return RemoteGoalApplyResult.conflict;
      }
      if (!keepLocal &&
          remoteGoal?.pinned == true &&
          current.pinnedGoal != null &&
          current.pinnedGoal!.id != operation.entityKey) {
        return RemoteGoalApplyResult.conflict;
      }

      if (localGoal != null &&
          remoteGoal != null &&
          jsonEncode(localGoal.toJson()) == jsonEncode(remoteGoal.toJson())) {
        if (isStillAuthorized != null && !await isStillAuthorized()) {
          throw StateError('Akun berubah. Konflik tidak diterapkan.');
        }
        await _db.resolveSyncConflict(ownerUid, operation.operationId);
        return RemoteGoalApplyResult.alreadyApplied;
      }

      if (isStillAuthorized != null && !await isStillAuthorized()) {
        throw StateError('Akun berubah. Konflik tidak diterapkan.');
      }

      final queued = await _db.pendingSyncRecordsFor(ownerUid, limit: 500);
      for (final record in queued) {
        final queuedOperation = SyncOperation.decode(
          jsonDecode(record.encodedOperation) as Map<String, dynamic>,
        );
        if (queuedOperation.entityType == 'goal' &&
            queuedOperation.entityKey == operation.entityKey) {
          await _db.removeSyncRecord(queuedOperation.operationId);
        }
      }

      final nextGoal = keepLocal
          ? IntentGoal(
              id: localGoal!.id,
              title: localGoal.title,
              why: localGoal.why,
              targetDate: localGoal.targetDate,
              pinned: localGoal.pinned,
              archived: localGoal.archived,
              revision:
                  localGoal.revision >
                      (remoteGoal?.revision ?? operation.baseRevision + 1)
                  ? localGoal.revision + 1
                  : (remoteGoal?.revision ?? operation.baseRevision + 1) + 1,
            )
          : remoteGoal;
      final goals = operation.tombstone && !keepLocal
          ? current.goals
                .where((candidate) => candidate.id != operation.entityKey)
                .toList()
          : [
              ...current.goals.where(
                (candidate) => candidate.id != nextGoal!.id,
              ),
              nextGoal!,
            ];
      if (isStillAuthorized != null && !await isStillAuthorized()) {
        throw StateError('Akun berubah. Konflik tidak diterapkan.');
      }
      await _put(
        _db,
        current.copyWith(revision: current.revision + 1, goals: goals),
      );
      if (isStillAuthorized != null && !await isStillAuthorized()) {
        throw StateError('Akun berubah. Konflik tidak diterapkan.');
      }
      if (keepLocal) {
        final nextLocalGoal = nextGoal!;
        final remoteRevision =
            remoteGoal?.revision ?? operation.baseRevision + 1;
        final operationToShare = SyncOperation.create(
          operationId: newId(),
          sourceStoreId: current.sourceStoreId,
          entityType: 'goal',
          entityKey: nextLocalGoal.id,
          baseRevision: remoteRevision > localGoal!.revision
              ? remoteRevision
              : localGoal.revision,
          payload: nextLocalGoal.toJson(),
          updatedAtUtc: now().toUtc(),
        );
        await _syncOutbox.enqueueInTransaction(
          _db,
          operationToShare,
          ownerUid: ownerUid,
        );
      }
      await _db.resolveSyncConflict(ownerUid, operation.operationId);
      return RemoteGoalApplyResult.applied;
    });
  }

  Stream<IntentState> watch() async* {
    yield await read();
    await for (final _ in _db.watch()) {
      yield await read();
    }
  }

  Future<IntentState> _change(
    Future<IntentState> Function(IntentState) update,
  ) async {
    final ownerUid = _currentOwnerUid?.call();
    return _db.writeTxn(() async {
      final row = await _latest(_db);
      final current = row == null
          ? IntentState(sourceStoreId: newId())
          : _decode(row);
      final changed = await update(current);
      final result = changed.copyWith(revision: current.revision + 1);
      await _put(_db, result);
      await _enqueueChangedGoals(current, result, ownerUid);
      return result;
    });
  }

  Future<void> _enqueueChangedGoals(
    IntentState before,
    IntentState after,
    String? ownerUid,
  ) async {
    final previous = {for (final goal in before.goals) goal.id: goal};
    final next = {for (final goal in after.goals) goal.id: goal};
    final ids = {...previous.keys, ...next.keys}.toList()..sort();
    for (final id in ids) {
      final oldGoal = previous[id];
      final newGoal = next[id];
      if (oldGoal != null &&
          newGoal != null &&
          jsonEncode(oldGoal.toJson()) == jsonEncode(newGoal.toJson())) {
        continue;
      }
      final operation = SyncOperation.create(
        operationId: newId(),
        sourceStoreId: after.sourceStoreId,
        entityType: 'goal',
        entityKey: id,
        baseRevision: oldGoal?.revision ?? 0,
        payload: newGoal?.toJson() ?? {'id': id},
        updatedAtUtc: now().toUtc(),
        tombstone: newGoal == null,
      );
      await _syncOutbox.enqueueInTransaction(
        _db,
        operation,
        ownerUid: ownerUid,
      );
    }
  }

  Future<IntentState> importLegacy(String title) => _change((state) async {
    if (state.legacyImported) return state;
    final clean = title.trim();
    if (clean.isEmpty) return state.copyWith(legacyImported: true);
    final goal = IntentGoal(
      id: newId(),
      title: clean,
      pinned: state.pinnedGoal == null,
    );
    return state.copyWith(
      legacyImported: true,
      legacyMappings: [
        ...state.legacyMappings,
        IntentLegacyMapping(
          sourceStoreId: state.sourceStoreId,
          entityType: 'goal',
          legacyId: 'focusGoal',
          stableId: goal.id,
        ),
      ],
      goals: [...state.goals, goal],
    );
  });
  Future<IntentState> saveGoal({
    required String id,
    required String title,
    String? why,
    int? expectedRevision,
    bool? pinned,
    bool? archived,
  }) => _change((state) async {
    final existing = state.goals.where((g) => g.id == id).firstOrNull;
    if (existing != null && expectedRevision != existing.revision) {
      throw const IntentConflict();
    }
    if (existing == null && expectedRevision != null) {
      throw const IntentConflict();
    }
    final goal = IntentGoal(
      id: id,
      title: title.trim(),
      why: why == null
          ? existing?.why
          : (why.trim().isEmpty ? null : why.trim()),
      targetDate: existing?.targetDate,
      pinned: (archived ?? existing?.archived ?? false)
          ? false
          : (pinned ?? existing?.pinned ?? false),
      archived: archived ?? existing?.archived ?? false,
      revision: (existing?.revision ?? 0) + 1,
    );
    final goals =
        state.goals
            .where((g) => g.id != id)
            .map(
              (g) => goal.pinned && g.pinned
                  ? IntentGoal(
                      id: g.id,
                      title: g.title,
                      why: g.why,
                      targetDate: g.targetDate,
                      archived: g.archived,
                      revision: g.revision + 1,
                    )
                  : g,
            )
            .toList()
          ..add(goal);
    return state.copyWith(goals: goals);
  });
  Future<void> _validateSource(IntentSource source, IntentState state) async {
    if (source.sourceStoreId != state.sourceStoreId) {
      throw StateError(
        'Sumber berasal dari penyimpanan lain dan tidak tersedia.',
      );
    }
    if (source.type == IntentSourceType.habit) {
      final habit = await _db.get<Habit>(source.legacyId);
      if (habit == null || habit.isArchived) {
        throw StateError('Habit tidak tersedia atau sudah diarsipkan.');
      }
    } else {
      final task = await _db.get<Task>(source.legacyId);
      if (task == null || task.isCompleted) {
        throw StateError('Tugas tidak tersedia atau sudah selesai.');
      }
    }
  }

  Future<IntentState> choose({
    required String localDate,
    IntentSourceType? type,
    int? legacyId,
    String? goalId,
    int? expectedRevision,
  }) => _change((state) async {
    validLocalDate(localDate);
    // Historical selection is retained for display; Home commands use today's clock.
    if (localDate != intentLocalDate(now())) {
      throw StateError('Pilihan hanya dapat diubah untuk hari ini.');
    }
    final old = state.selectionFor(localDate);
    if ((old?.revision ?? 0) != (expectedRevision ?? 0)) {
      throw const IntentConflict();
    }
    if ((type == null) != (legacyId == null)) {
      throw ArgumentError('Incomplete source');
    }
    var sources = state.sources;
    var links = state.links;
    IntentSource? source;
    if (type != null) {
      source =
          sources
              .where(
                (s) =>
                    s.sourceStoreId == state.sourceStoreId &&
                    s.type == type &&
                    s.legacyId == legacyId,
              )
              .firstOrNull ??
          IntentSource(
            id: newId(),
            sourceStoreId: state.sourceStoreId,
            type: type,
            legacyId: legacyId!,
          );
      await _validateSource(source, state);
      if (!sources.any((s) => s.id == source!.id)) {
        sources = [...sources, source];
      }
      if (goalId != null) {
        if (!state.goals.any((g) => g.id == goalId && !g.archived)) {
          throw StateError('Tujuan tidak tersedia.');
        }
        links = [
          ...links.where((l) => l.sourceId != source!.id),
          IntentLink(sourceId: source.id, goalId: goalId),
        ];
      } else {
        links = links.where((l) => l.sourceId != source!.id).toList();
      }
    }
    final selection = TodaySelection(
      localDate: localDate,
      sourceId: source?.id,
      chosenAtUtc: now().toUtc(),
      revision: (old?.revision ?? 0) + 1,
    );
    return state.copyWith(
      sources: sources,
      links: links,
      selections: [
        ...state.selections.where((s) => s.localDate != localDate),
        selection,
      ],
    );
  });
}
