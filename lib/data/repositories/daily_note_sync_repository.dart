import '../../domain/daily_note_sync_codec.dart';
import '../../domain/sync_operation.dart';
import '../../models/daily_note.dart';
import '../store/focus_store.dart';
import 'sync_outbox_repository.dart';

enum RemoteDailyNoteApplyResult { applied, unchanged, conflict }

class DailyNoteSyncRepository {
  DailyNoteSyncRepository(this._store, [SyncOutboxRepository? outbox])
    : _outbox = outbox ?? SyncOutboxRepository();

  final FocusStore _store;
  final SyncOutboxRepository _outbox;

  Future<DailyNote?> get(String dateKey) async =>
      (await _store.dailyNotes.all())
          .where((row) => row.dateKey == dateKey)
          .firstOrNull;

  Future<void> migrateLegacy(Map<String, String> legacy) async {
    if (!_store.isDurable || legacy.isEmpty) return;
    await _store.writeTxn(() async {
      final known = (await _store.dailyNotes.all())
          .map((row) => row.dateKey)
          .toSet();
      for (final entry in legacy.entries) {
        if (known.contains(entry.key) || entry.value.isEmpty) continue;
        final note = DailyNote()
          ..dateKey = entry.key
          ..text = entry.value
          ..syncRevision = 0
          ..baseRevision = 0
          ..localOnlyChange = true
          ..updatedAt = DateTime.now().toUtc();
        await _store.dailyNotes.put(note);
      }
    });
  }

  Future<void> save(String dateKey, String text, {String? ownerUid}) async {
    final trimmed = text;
    await _store.writeTxn(() async {
      final note = (await _store.dailyNotes.all())
          .where((row) => row.dateKey == dateKey)
          .firstOrNull;
      if (note == null && trimmed.isEmpty) return;
      if (note != null && note.text == trimmed && !note.isDeleted) return;
      final previousRevision = note?.syncRevision ?? 0;
      final row = note ?? DailyNote()
        ..dateKey = dateKey;
      row.text = trimmed;
      row.isDeleted = trimmed.isEmpty;
      row.syncRevision = previousRevision + 1;
      row.updatedAt = DateTime.now().toUtc();
      if (ownerUid == null || row.localOnlyChange) {
        row.baseRevision = note?.localOnlyChange == true
            ? note!.baseRevision
            : previousRevision;
        row.localOnlyChange = true;
        await _store.dailyNotes.put(row);
        return;
      }
      row.baseRevision = row.syncRevision;
      row.localOnlyChange = false;
      await _store.dailyNotes.put(row);
      await _outbox.enqueueDailyNoteInTransaction(
        _store,
        row,
        baseRevision: previousRevision,
        tombstone: row.isDeleted,
        ownerUid: ownerUid,
      );
    });
  }

  Future<void> queueInitialSnapshots(
    String ownerUid,
    List<SyncOperation> remote,
  ) async {
    final known = remote
        .where((op) => op.entityType == 'dailyNote')
        .map((op) => op.entityKey)
        .toSet();
    final pending = (await _outbox.pendingFor(
      _store,
      ownerUid,
      limit: 5000,
      entityType: 'dailyNote',
    )).map((op) => op.entityKey).toSet();
    await _store.writeTxn(() async {
      for (final note in await _store.dailyNotes.all()) {
        if (known.contains(note.dateKey) || pending.contains(note.dateKey)) {
          continue;
        }
        if (note.isDeleted && note.syncRevision == 0) continue;
        if (note.isDeleted) {
          final base = note.baseRevision;
          await _outbox.enqueueDailyNoteInTransaction(
            _store,
            note,
            baseRevision: base,
            tombstone: true,
            ownerUid: ownerUid,
          );
          continue;
        }
        final revision = note.syncRevision < 1 ? 1 : note.syncRevision;
        note.syncRevision = revision;
        note.baseRevision = revision;
        note.localOnlyChange = false;
        await _store.dailyNotes.put(note);
        await _outbox.enqueueDailyNoteInTransaction(
          _store,
          note,
          baseRevision: 0,
          tombstone: false,
          snapshot: true,
          snapshotRevision: revision,
          ownerUid: ownerUid,
        );
      }
    });
  }

  Future<RemoteDailyNoteApplyResult> applyRemoteOperation(
    SyncOperation operation, {
    required Future<bool> Function() isStillAuthorized,
  }) async {
    if (operation.entityType != 'dailyNote') {
      throw const FormatException('Expected a daily-note operation');
    }
    return _store.writeTxn(() async {
      if (!await isStillAuthorized()) {
        return RemoteDailyNoteApplyResult.conflict;
      }
      final note = (await _store.dailyNotes.all())
          .where((row) => row.dateKey == operation.entityKey)
          .firstOrNull;
      if (operation.tombstone) {
        if (note == null || (note.isDeleted && !note.localOnlyChange)) {
          return RemoteDailyNoteApplyResult.unchanged;
        }
        if (note.localOnlyChange ||
            note.syncRevision != operation.baseRevision) {
          return RemoteDailyNoteApplyResult.conflict;
        }
        note.text = '';
        note.isDeleted = true;
        note.syncRevision = operation.baseRevision + 1;
        note.baseRevision = note.syncRevision;
        note.localOnlyChange = false;
        note.updatedAt = operation.updatedAtUtc.toUtc();
        await _store.dailyNotes.put(note);
        if (!await isStillAuthorized()) {
          throw StateError('Daily-note consent changed during import.');
        }
        return RemoteDailyNoteApplyResult.applied;
      }
      final revision = operation.payload['revision'] as int;
      final remoteText = operation.payload['text'] as String;
      if (note != null && note.localOnlyChange) {
        if (note.text == remoteText && !note.isDeleted) {
          note.syncRevision = revision;
          note.baseRevision = revision;
          note.localOnlyChange = false;
          await _store.dailyNotes.put(note);
          return RemoteDailyNoteApplyResult.unchanged;
        }
        return RemoteDailyNoteApplyResult.conflict;
      }
      if (note != null && note.syncRevision > revision) {
        return RemoteDailyNoteApplyResult.unchanged;
      }
      if (note != null && note.syncRevision == revision) {
        return note.text == remoteText && !note.isDeleted
            ? RemoteDailyNoteApplyResult.unchanged
            : RemoteDailyNoteApplyResult.conflict;
      }
      final isSnapshot = operation.payload['_snapshot'] == true;
      if (note == null && !isSnapshot && operation.baseRevision != 0) {
        return RemoteDailyNoteApplyResult.conflict;
      }
      if (note != null &&
          !isSnapshot &&
          operation.baseRevision != note.syncRevision) {
        return RemoteDailyNoteApplyResult.conflict;
      }
      final imported = decodeDailyNoteSyncPayload(
        Map<String, dynamic>.from(operation.payload),
        existing: note,
      );
      if (!await isStillAuthorized()) {
        throw StateError('Daily-note consent changed during import.');
      }
      await _store.dailyNotes.put(imported);
      if (!await isStillAuthorized()) {
        throw StateError('Daily-note consent changed during import.');
      }
      return RemoteDailyNoteApplyResult.applied;
    });
  }

  Future<int> resolveConflict(
    String ownerUid,
    SyncOperation selected, {
    required bool keepLocal,
    required Future<bool> Function() isStillAuthorized,
  }) async => _store.writeTxn(() async {
    if (!await isStillAuthorized()) {
      throw StateError('Account or consent changed.');
    }
    final conflicts = await _outbox.conflictsFor(_store, ownerUid, limit: 500);
    final sameDate = conflicts
        .where(
          (op) =>
              op.entityType == 'dailyNote' &&
              op.entityKey == selected.entityKey,
        )
        .toList();
    if (!sameDate.any((op) => op.operationId == selected.operationId)) return 0;
    var head = selected.baseRevision;
    for (final op in sameDate) {
      final revision = op.tombstone
          ? op.baseRevision + 1
          : op.payload['revision'];
      if (revision is int && revision > head) head = revision;
    }
    final note = (await _store.dailyNotes.all())
        .where((row) => row.dateKey == selected.entityKey)
        .firstOrNull;
    for (final pending in await _outbox.pendingFor(
      _store,
      ownerUid,
      limit: 5000,
      entityType: 'dailyNote',
    )) {
      if (pending.entityKey == selected.entityKey) {
        await _store.removeSyncRecord(pending.operationId);
      }
    }
    for (final conflict in sameDate) {
      await _store.resolveSyncConflict(ownerUid, conflict.operationId);
    }
    if (keepLocal) {
      if (note == null) {
        throw StateError('Local daily note is missing.');
      }
      note.baseRevision = head;
      note.syncRevision = head + 1;
      note.localOnlyChange = false;
      await _store.dailyNotes.put(note);
      await _outbox.enqueueDailyNoteInTransaction(
        _store,
        note,
        baseRevision: head,
        tombstone: note.isDeleted,
        ownerUid: ownerUid,
      );
    } else if (selected.tombstone) {
      if (note != null) {
        note.text = '';
        note.isDeleted = true;
        note.syncRevision = head;
        note.baseRevision = head;
        note.localOnlyChange = false;
        await _store.dailyNotes.put(note);
      }
    } else {
      final remote =
          decodeDailyNoteSyncPayload(
              Map<String, dynamic>.from(selected.payload),
              existing: note,
            )
            ..syncRevision = head
            ..baseRevision = head;
      await _store.dailyNotes.put(remote);
    }
    if (!await isStillAuthorized()) {
      throw StateError('Account or consent changed.');
    }
    return 1;
  });
}
