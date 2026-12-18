import 'dart:convert';

import '../core/time_math.dart';
import '../models/task.dart';

Map<String, Object?> encodeTaskSyncPayload(
  Task task, {
  required int revision,
}) => {
  'id': task.syncId,
  'title': task.title,
  'description': task.description ?? '',
  'location': task.location,
  'category': task.category,
  'colorValue': task.colorValue,
  'symbolKey': task.symbolKey,
  'importance': task.importance,
  'deadline': task.deadline == null
      ? null
      : '${task.deadline!.year.toString().padLeft(4, '0')}-${task.deadline!.month.toString().padLeft(2, '0')}-${task.deadline!.day.toString().padLeft(2, '0')}',
  'isCompleted': task.isCompleted,
  'activitySyncId': task.activitySyncId,
  'startMinute': task.startMinute,
  'endMinute': task.endMinute,
  'date': task.date == null
      ? null
      : '${task.date!.year.toString().padLeft(4, '0')}-${task.date!.month.toString().padLeft(2, '0')}-${task.date!.day.toString().padLeft(2, '0')}',
  'ampmHalf': task.ampmHalf.name,
  'subtasks': task.subtasks.map((value) {
    try {
      final decoded = jsonDecode(value);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return {'title': value, 'isCompleted': false};
  }).toList(),
  'createdAtUtc': task.createdAt.toUtc().toIso8601String(),
  'updatedAtUtc': (task.updatedAt ?? task.createdAt).toUtc().toIso8601String(),
  'revision': revision,
};

Task decodeTaskSyncPayload(Map<String, dynamic> payload, {Task? existing}) =>
    Task()
      ..id = existing?.id ?? Task().id
      ..syncId = payload['id'] as String
      ..syncRevision = payload['revision'] as int
      ..title = payload['title'] as String
      ..description = payload['description'] as String?
      ..location = payload['location'] as String?
      ..category = payload['category'] as String?
      ..colorValue = (payload['colorValue'] as num?)?.toInt()
      ..symbolKey = payload['symbolKey'] as String?
      ..importance = (payload['importance'] as num).toInt()
      ..deadline = payload['deadline'] == null
          ? null
          : DateTime.parse(payload['deadline'] as String).toLocal()
      ..isCompleted = payload['isCompleted'] as bool
      ..activitySyncId = payload['activitySyncId'] as String?
      ..startMinute = payload['startMinute'] as int?
      ..endMinute = payload['endMinute'] as int?
      ..date = payload['date'] == null
          ? null
          : DateTime.parse(payload['date'] as String)
      ..ampmHalf = payload['ampmHalf'] == 'pm' ? AmPmHalf.pm : AmPmHalf.am
      ..subtasks = (payload['subtasks'] as List).map((item) {
        if (item is String) {
          try {
            final decoded = jsonDecode(item);
            if (decoded is Map<String, dynamic>) return jsonEncode(decoded);
          } catch (_) {}
          return jsonEncode({'title': item, 'isCompleted': false});
        }
        return jsonEncode(Map<String, dynamic>.from(item as Map));
      }).toList()
      ..createdAt = DateTime.parse(payload['createdAtUtc'] as String).toLocal()
      ..updatedAt = DateTime.parse(payload['updatedAtUtc'] as String).toLocal();
