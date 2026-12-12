import '../models/daily_note.dart';

Map<String, Object?> encodeDailyNoteSyncPayload(
  DailyNote note, {
  bool snapshot = false,
}) => {
  'id': note.dateKey,
  'text': note.text,
  'revision': note.syncRevision,
  'updatedAtUtc': note.updatedAt.toUtc().toIso8601String(),
  if (snapshot) '_snapshot': true,
};

DailyNote decodeDailyNoteSyncPayload(
  Map<String, dynamic> payload, {
  DailyNote? existing,
}) => DailyNote()
  ..id = existing?.id ?? DailyNote().id
  ..dateKey = payload['id'] as String
  ..text = payload['text'] as String
  ..syncRevision = payload['revision'] as int
  ..baseRevision = payload['revision'] as int
  ..localOnlyChange = false
  ..isDeleted = false
  ..updatedAt = DateTime.parse(payload['updatedAtUtc'] as String).toLocal();
