import '../core/time_math.dart';
import '../models/activity.dart';

/// The cross-app Activity contract. Local IDs, preset IDs, habit links, and
/// timer state are deliberately omitted.
Map<String, Object?> encodeActivitySyncPayload(
  Activity activity, {
  required int revision,
}) => {
  'id': activity.syncId,
  'title': activity.title,
  'date': _date(activity.date),
  'startMinute': activity.startMinute,
  'endMinute': activity.endMinute,
  'ampmHalf': activity.ampmHalf == AmPmHalf.am ? 'am' : 'pm',
  'description': activity.description,
  'focusGoalLink': activity.focusGoalLink,
  'iconKey': activity.iconKey,
  'colorValue': activity.colorValue,
  'recurrence': activity.recurrence,
  'recurrenceEndDate': activity.recurrenceEndDate == null
      ? null
      : _date(activity.recurrenceEndDate!),
  'groupId': activity.groupId,
  'importance': activity.importance,
  'deadline': activity.deadline == null ? null : _date(activity.deadline!),
  'isCompleted': activity.isCompleted,
  'actualDurationSeconds': activity.actualDurationSeconds,
  'isLocked': activity.isLocked,
  'excludedDates': activity.excludedDates.map(_date).toList()..sort(),
  'createdAtUtc': activity.createdAt.toUtc().toIso8601String(),
  'updatedAtUtc': activity.updatedAt.toUtc().toIso8601String(),
  'revision': revision,
};

String _date(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
