import 'dart:convert';

import '../models/task.dart';

Map<String, Object?> encodeTaskSyncPayload(
  Task task, {
  required int revision,
}) => {
  'id': task.syncId,
  'title': task.title,
  'description': task.description ?? '',
  'importance': task.importance,
  'deadline': task.deadline == null
      ? null
      : '${task.deadline!.year.toString().padLeft(4, '0')}-${task.deadline!.month.toString().padLeft(2, '0')}-${task.deadline!.day.toString().padLeft(2, '0')}',
  'isCompleted': task.isCompleted,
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
      ..importance = (payload['importance'] as num).toInt()
      ..deadline = payload['deadline'] == null
          ? null
          : DateTime.parse(payload['deadline'] as String).toLocal()
      ..isCompleted = payload['isCompleted'] as bool
      ..subtasks = (payload['subtasks'] as List)
          .map((item) => jsonEncode(Map<String, dynamic>.from(item as Map)))
          .toList()
      ..createdAt = DateTime.parse(payload['createdAtUtc'] as String).toLocal()
      ..updatedAt = DateTime.parse(payload['updatedAtUtc'] as String).toLocal();
