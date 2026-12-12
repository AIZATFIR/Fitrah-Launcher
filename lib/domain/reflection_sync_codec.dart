import '../models/daily_reflection.dart';

Map<String, Object?> encodeReflectionSyncPayload(DailyReflection reflection) => {
  'id': reflection.dateString,
  'feeling': reflection.feeling.name,
  'proudOfToday': reflection.proudOfToday,
  'note': reflection.note,
  'completedCount': reflection.completedCount,
  'totalCount': reflection.totalCount,
  'updatedAtUtc': reflection.updatedAt.toUtc().toIso8601String(),
  'revision': reflection.updatedAt.toUtc().millisecondsSinceEpoch,
};

DailyReflection decodeReflectionSyncPayload(
  Map<String, dynamic> payload, {
  DailyReflection? existing,
}) =>
    DailyReflection()
      ..id = existing?.id ?? DailyReflection().id
      ..dateString = payload['id'] as String
      ..feeling = ReflectionFeeling.values.byName(payload['feeling'] as String)
      ..proudOfToday = payload['proudOfToday'] as String
      ..note = payload['note'] as String
      ..completedCount = payload['completedCount'] as int
      ..totalCount = payload['totalCount'] as int
      ..updatedAt = DateTime.parse(payload['updatedAtUtc'] as String).toLocal();
