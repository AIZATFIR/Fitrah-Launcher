import '../models/habit.dart';
import '../models/habit_entry.dart';

Map<String, Object?> encodeHabitSyncPayload(
  Habit habit, {
  required int revision,
}) => {
  'id': habit.syncId,
  'name': habit.name,
  'iconKey': habit.iconKey,
  'target': habit.target,
  'unit': habit.unit.name,
  'thingType': habit.thingType.name,
  'habitType': habit.habitType,
  'progressionPlanJson': habit.progressionPlanJson,
  'currentProgressionIndex': habit.currentProgressionIndex,
  'hybridSets': habit.hybridSets,
  'hybridDurationSeconds': habit.hybridDurationSeconds,
  'hybridRestSeconds': habit.hybridRestSeconds,
  'category': habit.category,
  'preferredTime': habit.preferredTime,
  'timerEnabled': habit.timerEnabled,
  'colorValue': habit.colorValue,
  'recurrence': habit.recurrence,
  'orderIndex': habit.orderIndex,
  'isArchived': habit.isArchived,
  'createdAtUtc': habit.createdAt.toUtc().toIso8601String(),
  'updatedAtUtc': (habit.updatedAt ?? habit.createdAt)
      .toUtc()
      .toIso8601String(),
  'revision': revision,
};

Habit decodeHabitSyncPayload(Map<String, dynamic> payload, {Habit? existing}) {
  final createdAt = _date(payload['createdAtUtc']);
  final updatedAt = _date(payload['updatedAtUtc']);
  final habit = existing ?? Habit();
  habit
    ..syncId = payload['id'] as String
    ..syncRevision = payload['revision'] as int
    ..name = payload['name'] as String
    ..iconKey = payload['iconKey'] as String
    ..target = payload['target'] as int
    ..unit = HabitUnit.values.byName(payload['unit'] as String)
    ..thingType = ThingType.values.byName(payload['thingType'] as String)
    ..habitType = payload['habitType'] as String
    ..progressionPlanJson = payload['progressionPlanJson'] as String?
    ..currentProgressionIndex = payload['currentProgressionIndex'] as int
    ..hybridSets = payload['hybridSets'] as int
    ..hybridDurationSeconds = payload['hybridDurationSeconds'] as int
    ..hybridRestSeconds = payload['hybridRestSeconds'] as int
    ..category = payload['category'] as String
    ..preferredTime = payload['preferredTime'] as String?
    ..timerEnabled = payload['timerEnabled'] as bool
    ..colorValue = payload['colorValue'] as int
    ..recurrence = payload['recurrence'] as String
    ..orderIndex = payload['orderIndex'] as int
    ..isArchived = payload['isArchived'] as bool
    ..createdAt = createdAt
    ..updatedAt = updatedAt;
  // allowedPackages is intentionally device-local and stays from `existing`.
  return habit;
}

Map<String, Object?> encodeHabitEntrySyncPayload(
  HabitEntry entry, {
  required String habitSyncId,
  required int revision,
}) => {
  'id': entry.syncId,
  'habitId': habitSyncId,
  'dateString': entry.dateString,
  'status': entry.status.name,
  'valueCompleted': entry.valueCompleted,
  'targetSnapshot': entry.targetSnapshot,
  'actualDurationMinutes': entry.actualDurationMinutes,
  'actualDurationSeconds': entry.actualDurationSeconds,
  'completedAtUtc': entry.completedAt?.toUtc().toIso8601String(),
  'source': entry.source,
  'note': entry.note,
  'progressionCompletionSnapshotJson': entry.progressionCompletionSnapshotJson,
  'createdAtUtc': (entry.createdAt ?? entry.updatedAt)
      .toUtc()
      .toIso8601String(),
  'updatedAtUtc': entry.updatedAt.toUtc().toIso8601String(),
  'revision': revision,
};

HabitEntry decodeHabitEntrySyncPayload(
  Map<String, dynamic> payload, {
  required int localHabitId,
  HabitEntry? existing,
}) {
  final entry = existing ?? HabitEntry();
  final completedAt = payload['completedAtUtc'];
  final createdAt = _date(payload['createdAtUtc']);
  entry
    ..syncId = payload['id'] as String
    ..syncRevision = payload['revision'] as int
    ..habitId = localHabitId
    ..dateString = payload['dateString'] as String
    ..status = HabitStatus.values.byName(payload['status'] as String)
    ..valueCompleted = payload['valueCompleted'] as int
    ..targetSnapshot = payload['targetSnapshot'] as int
    ..actualDurationMinutes = payload['actualDurationMinutes'] as int
    ..actualDurationSeconds = payload['actualDurationSeconds'] as int
    ..completedAt = completedAt == null ? null : _date(completedAt)
    ..source = payload['source'] as String
    ..note = payload['note'] as String?
    ..progressionCompletionSnapshotJson =
        payload['progressionCompletionSnapshotJson'] as String?
    ..createdAt = createdAt
    ..updatedAt = _date(payload['updatedAtUtc']);
  return entry;
}

DateTime _date(Object? value) {
  if (value is! String) throw const FormatException('Invalid habit timestamp');
  final parsed = DateTime.tryParse(value);
  if (parsed == null || !parsed.isUtc) {
    throw const FormatException('Invalid habit timestamp');
  }
  return parsed.toLocal();
}
