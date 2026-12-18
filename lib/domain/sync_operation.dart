import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Versioned, idempotent description of one local durable-data change.
///
/// Credentials, app settings and the active timer are intentionally outside the
/// supported entity list. The server stores these as immutable operation
/// receipts under the authenticated user's path.
class SyncOperation {
  SyncOperation._({
    required this.operationId,
    required this.sourceStoreId,
    required this.entityType,
    required this.entityKey,
    required this.baseRevision,
    required this.payload,
    required this.payloadHash,
    required this.updatedAtUtc,
    required this.tombstone,
    this.acknowledgedAtUtc,
  });

  static const schemaVersion = 1;
  // Types remain excluded until their complete sync path is enabled.
  static const supportedEntityTypes = <String>{
    'goal',
    'activity',
    'habit',
    'habitEntry',
    'task',
    'plannedTask',
    'reflection',
    'focusSession',
    'dailyNote',
  };

  final String operationId;
  final String sourceStoreId;
  final String entityType;
  final String entityKey;
  final int baseRevision;
  final Map<String, Object?> payload;
  final String payloadHash;
  final DateTime updatedAtUtc;
  final bool tombstone;
  final DateTime? acknowledgedAtUtc;

  static void _validateFocusSessionPayload(
    Map<String, Object?> payload, {
    required String entityKey,
    required int baseRevision,
    required bool tombstone,
  }) {
    const fields = {
      'id',
      'sourceKind',
      'titleSnapshot',
      'goalId',
      'goalTitleSnapshot',
      'startedAtUtc',
      'completedAtUtc',
      'actualDurationSeconds',
      'status',
    };
    final started = DateTime.tryParse(payload['startedAtUtc'] as String? ?? '');
    final completed = DateTime.tryParse(
      payload['completedAtUtc'] as String? ?? '',
    );
    final goalId = payload['goalId'];
    final goalTitle = payload['goalTitleSnapshot'];
    if (tombstone ||
        baseRevision != 0 ||
        payload.keys.toSet().difference(fields).isNotEmpty ||
        fields.difference(payload.keys.toSet()).isNotEmpty ||
        payload['id'] != entityKey ||
        !_isUuid(entityKey) ||
        payload['sourceKind'] is! String ||
        (payload['sourceKind'] as String).trim().isEmpty ||
        (payload['sourceKind'] as String).length > 80 ||
        payload['titleSnapshot'] is! String ||
        (payload['titleSnapshot'] as String).trim().isEmpty ||
        (payload['titleSnapshot'] as String).length > 200 ||
        (goalId == null) != (goalTitle == null) ||
        (goalId != null && (goalId is! String || !_isUuid(goalId))) ||
        (goalTitle != null &&
            (goalTitle is! String ||
                goalTitle.trim().isEmpty ||
                goalTitle.length > 200)) ||
        started == null ||
        !started.isUtc ||
        completed == null ||
        !completed.isUtc ||
        completed.isBefore(started) ||
        !_boundedInt(payload['actualDurationSeconds'], 0, 43200) ||
        !{
          'completed',
          'cancelled',
          'interrupted',
        }.contains(payload['status']) ||
        (payload['status'] == 'cancelled' &&
            payload['actualDurationSeconds'] != 0)) {
      throw const FormatException('Invalid focus session operation payload');
    }
  }

  factory SyncOperation.create({
    required String operationId,
    required String sourceStoreId,
    required String entityType,
    required String entityKey,
    required int baseRevision,
    required Map<String, Object?> payload,
    required DateTime updatedAtUtc,
    bool tombstone = false,
  }) {
    final normalized = _normalize(payload);
    final normalizedTime = updatedAtUtc.toUtc();
    final cleanOperationId = _requiredText(operationId);
    final cleanSourceStoreId = _requiredText(sourceStoreId);
    final cleanEntityType = _supportedType(entityType);
    final cleanEntityKey = _requiredText(entityKey);
    final cleanBaseRevision = _revision(baseRevision);
    _validatePayload(
      normalized,
      entityType: cleanEntityType,
      entityKey: cleanEntityKey,
      baseRevision: cleanBaseRevision,
      tombstone: tombstone,
    );
    return SyncOperation._(
      operationId: cleanOperationId,
      sourceStoreId: cleanSourceStoreId,
      entityType: cleanEntityType,
      entityKey: cleanEntityKey,
      baseRevision: cleanBaseRevision,
      payload: normalized,
      payloadHash: _contentHash(
        operationId: cleanOperationId,
        sourceStoreId: cleanSourceStoreId,
        entityType: cleanEntityType,
        entityKey: cleanEntityKey,
        baseRevision: cleanBaseRevision,
        payload: normalized,
        updatedAtUtc: normalizedTime,
        tombstone: tombstone,
      ),
      updatedAtUtc: normalizedTime,
      tombstone: tombstone,
    );
  }

  static void _validateActivityPayload(
    Map<String, Object?> payload, {
    required String entityKey,
    required int baseRevision,
    required bool tombstone,
  }) {
    const fields = {
      'id',
      'title',
      'date',
      'startMinute',
      'endMinute',
      'ampmHalf',
      'description',
      'focusGoalLink',
      'iconKey',
      'colorValue',
      'recurrence',
      'recurrenceEndDate',
      'groupId',
      'importance',
      'deadline',
      'isCompleted',
      'actualDurationSeconds',
      'isLocked',
      'excludedDates',
      'createdAtUtc',
      'updatedAtUtc',
      'revision',
    };
    const requiredFields = {
      'id',
      'title',
      'date',
      'startMinute',
      'endMinute',
      'ampmHalf',
      'description',
      'iconKey',
      'colorValue',
      'recurrence',
      'groupId',
      'importance',
      'deadline',
      'isCompleted',
      'actualDurationSeconds',
      'isLocked',
      'excludedDates',
      'createdAtUtc',
      'updatedAtUtc',
      'revision',
    };
    if (tombstone) {
      if (payload.length != 1 ||
          payload['id'] != entityKey ||
          !_isUuid(entityKey)) {
        throw const FormatException('Invalid activity tombstone payload');
      }
      return;
    }
    final date = payload['date'];
    final deadline = payload['deadline'];
    final excludedDates = payload['excludedDates'];
    final createdText = payload['createdAtUtc'];
    final updatedText = payload['updatedAtUtc'];
    final created = createdText is String
        ? DateTime.tryParse(createdText)
        : null;
    final updated = updatedText is String
        ? DateTime.tryParse(updatedText)
        : null;
    if (payload.keys.toSet().difference(fields).isNotEmpty ||
        requiredFields.difference(payload.keys.toSet()).isNotEmpty ||
        payload['id'] != entityKey ||
        !_isUuid(entityKey) ||
        payload['revision'] != baseRevision + 1 ||
        payload['title'] is! String ||
        (payload['title'] as String).trim().isEmpty ||
        (payload['title'] as String).length > 200 ||
        !_validDateValue(date) ||
        (deadline != null && !_validDateValue(deadline)) ||
        payload['startMinute'] is! int ||
        payload['endMinute'] is! int ||
        (payload['startMinute'] as int) < 0 ||
        (payload['startMinute'] as int) > 720 ||
        (payload['endMinute'] as int) < 0 ||
        (payload['endMinute'] as int) > 720 ||
        !{'am', 'pm'}.contains(payload['ampmHalf']) ||
        payload['description'] is! String ||
        (payload['description'] as String).length > 5000 ||
        (payload['focusGoalLink'] != null &&
            (payload['focusGoalLink'] is! String ||
                (payload['focusGoalLink'] as String).length > 500)) ||
        (payload['iconKey'] != null &&
            (payload['iconKey'] is! String ||
                (payload['iconKey'] as String).length > 120)) ||
        payload['colorValue'] is! int ||
        !{
          'none',
          'daily',
          'weekly',
          'weekday',
          'custom',
        }.contains(payload['recurrence']) ||
        (payload['recurrenceEndDate'] != null &&
            !_validDateValue(payload['recurrenceEndDate'])) ||
        (payload['groupId'] != null &&
            (payload['groupId'] is! String ||
                (payload['groupId'] as String).isEmpty ||
                (payload['groupId'] as String).length > 256)) ||
        payload['importance'] is! int ||
        !{0, 1}.contains(payload['importance']) ||
        payload['isCompleted'] is! bool ||
        payload['actualDurationSeconds'] is! int ||
        (payload['actualDurationSeconds'] as int) < 0 ||
        payload['isLocked'] is! bool ||
        excludedDates is! List ||
        !excludedDates.every(_validDateValue) ||
        created == null ||
        !created.isUtc ||
        updated == null ||
        !updated.isUtc) {
      throw const FormatException('Invalid activity operation payload');
    }
  }

  static bool _validDateValue(Object? value) {
    if (value is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      return false;
    }
    return _isValidDate(value);
  }

  static void _validateHabitPayload(
    Map<String, Object?> payload, {
    required String entityKey,
    required int baseRevision,
    required bool tombstone,
  }) {
    const fields = {
      'id',
      'name',
      'iconKey',
      'target',
      'unit',
      'thingType',
      'habitType',
      'progressionPlanJson',
      'currentProgressionIndex',
      'hybridSets',
      'hybridDurationSeconds',
      'hybridRestSeconds',
      'category',
      'preferredTime',
      'timerEnabled',
      'colorValue',
      'recurrence',
      'orderIndex',
      'isArchived',
      'createdAtUtc',
      'updatedAtUtc',
      'revision',
    };
    if (tombstone) {
      if (payload.length != 1 ||
          payload['id'] != entityKey ||
          !_isUuid(entityKey)) {
        throw const FormatException('Invalid habit tombstone payload');
      }
      return;
    }
    final created = DateTime.tryParse(payload['createdAtUtc'] as String? ?? '');
    final updated = DateTime.tryParse(payload['updatedAtUtc'] as String? ?? '');
    final progressionPlan = payload['progressionPlanJson'];
    final preferredTime = payload['preferredTime'];
    if (payload.keys.toSet().difference(fields).isNotEmpty ||
        fields.difference(payload.keys.toSet()).isNotEmpty ||
        payload['id'] != entityKey ||
        !_isUuid(entityKey) ||
        payload['revision'] != baseRevision + 1 ||
        payload['name'] is! String ||
        (payload['name'] as String).trim().isEmpty ||
        (payload['name'] as String).length > 160 ||
        payload['iconKey'] is! String ||
        (payload['iconKey'] as String).length > 120 ||
        payload['target'] is! int ||
        (payload['target'] as int) < 0 ||
        (payload['target'] as int) > 1000000 ||
        !{'min', 'count', 'binary'}.contains(payload['unit']) ||
        !{'habit', 'task', 'practice'}.contains(payload['thingType']) ||
        !{
          'timed',
          'count',
          'progression',
          'hybrid',
          'binary',
        }.contains(payload['habitType']) ||
        (progressionPlan != null &&
            (progressionPlan is! String || progressionPlan.length > 20000)) ||
        !_boundedInt(payload['currentProgressionIndex'], 0, 1000000) ||
        !_boundedInt(payload['hybridSets'], 0, 10000) ||
        !_boundedInt(payload['hybridDurationSeconds'], 0, 86400) ||
        !_boundedInt(payload['hybridRestSeconds'], 0, 86400) ||
        payload['category'] is! String ||
        (payload['category'] as String).length > 120 ||
        (preferredTime != null &&
            (preferredTime is! String || preferredTime.length > 80)) ||
        payload['timerEnabled'] is! bool ||
        payload['colorValue'] is! int ||
        !{'daily', 'weekdays', 'custom'}.contains(payload['recurrence']) ||
        !_boundedInt(payload['orderIndex'], 0, 1000000) ||
        payload['isArchived'] is! bool ||
        created == null ||
        !created.isUtc ||
        updated == null ||
        !updated.isUtc) {
      throw const FormatException('Invalid habit operation payload');
    }
  }

  static void _validateHabitEntryPayload(
    Map<String, Object?> payload, {
    required String entityKey,
    required int baseRevision,
    required bool tombstone,
  }) {
    const fields = {
      'id',
      'habitId',
      'dateString',
      'status',
      'valueCompleted',
      'targetSnapshot',
      'actualDurationMinutes',
      'actualDurationSeconds',
      'completedAtUtc',
      'source',
      'note',
      'progressionCompletionSnapshotJson',
      'createdAtUtc',
      'updatedAtUtc',
      'revision',
    };
    if (tombstone) {
      if (payload.length != 1 ||
          payload['id'] != entityKey ||
          !_isUuid(entityKey)) {
        throw const FormatException('Invalid habit-entry tombstone payload');
      }
      return;
    }
    final completedAt = payload['completedAtUtc'];
    final created = DateTime.tryParse(payload['createdAtUtc'] as String? ?? '');
    final updated = DateTime.tryParse(payload['updatedAtUtc'] as String? ?? '');
    final note = payload['note'];
    final snapshot = payload['progressionCompletionSnapshotJson'];
    if (payload.keys.toSet().difference(fields).isNotEmpty ||
        fields.difference(payload.keys.toSet()).isNotEmpty ||
        payload['id'] != entityKey ||
        !_isUuid(entityKey) ||
        payload['habitId'] is! String ||
        !_isUuid(payload['habitId'] as String) ||
        payload['revision'] != baseRevision + 1 ||
        !_validDateValue(payload['dateString']) ||
        !{'unmarked', 'yes', 'no', 'skip'}.contains(payload['status']) ||
        !_boundedInt(payload['valueCompleted'], 0, 10000000) ||
        !_boundedInt(payload['targetSnapshot'], 0, 1000000) ||
        !_boundedInt(payload['actualDurationMinutes'], 0, 10000000) ||
        !_boundedInt(payload['actualDurationSeconds'], 0, 1000000000) ||
        (completedAt != null &&
            (completedAt is! String ||
                DateTime.tryParse(completedAt)?.isUtc != true)) ||
        payload['source'] is! String ||
        (payload['source'] as String).length > 80 ||
        (note != null && (note is! String || note.length > 5000)) ||
        (snapshot != null &&
            (snapshot is! String || snapshot.length > 20000)) ||
        created == null ||
        !created.isUtc ||
        updated == null ||
        !updated.isUtc) {
      throw const FormatException('Invalid habit-entry operation payload');
    }
  }

  static void _validateTaskPayload(
    Map<String, Object?> payload, {
    required String entityKey,
    required int baseRevision,
    required bool tombstone,
  }) {
    const fields = {
      'id',
      'title',
      'description',
      'importance',
      'deadline',
      'isCompleted',
      'subtasks',
      'createdAtUtc',
      'updatedAtUtc',
      'revision',
    };
    const optionalFields = {
      'location',
      'category',
      'colorValue',
      'symbolKey',
      'activitySyncId',
      'startMinute',
      'endMinute',
      'date',
      'ampmHalf',
    };
    if (tombstone) {
      if (payload.length != 1 ||
          payload['id'] != entityKey ||
          !_isUuid(entityKey)) {
        throw const FormatException('Invalid task tombstone payload');
      }
      return;
    }
    final created = DateTime.tryParse(payload['createdAtUtc'] as String? ?? '');
    final updated = DateTime.tryParse(payload['updatedAtUtc'] as String? ?? '');
    final deadline = payload['deadline'];
    final subtasks = payload['subtasks'];
    final startMinute = payload['startMinute'];
    final endMinute = payload['endMinute'];
    final activitySyncId = payload['activitySyncId'];
    final location = payload['location'];
    final category = payload['category'];
    final colorValue = payload['colorValue'];
    final symbolKey = payload['symbolKey'];
    final date = payload['date'];
    if (payload.keys.toSet().difference({
          ...fields,
          ...optionalFields,
        }).isNotEmpty ||
        fields.difference(payload.keys.toSet()).isNotEmpty ||
        payload['id'] != entityKey ||
        !_isUuid(entityKey) ||
        payload['revision'] != baseRevision + 1 ||
        payload['title'] is! String ||
        (payload['title'] as String).trim().isEmpty ||
        (payload['title'] as String).length > 300 ||
        payload['description'] is! String ||
        (payload['description'] as String).length > 5000 ||
        !_boundedInt(payload['importance'], 0, 1) ||
        (deadline != null && !_validDateValue(deadline)) ||
        (location != null && (location is! String || location.length > 300)) ||
        (category != null && (category is! String || category.length > 120)) ||
        (colorValue != null && !_boundedInt(colorValue, 0, 0xFFFFFFFF)) ||
        (symbolKey != null &&
            (symbolKey is! String || symbolKey.length > 40)) ||
        (activitySyncId != null &&
            (activitySyncId is! String || !_isUuid(activitySyncId))) ||
        ((startMinute == null) != (endMinute == null)) ||
        (startMinute != null &&
            (!_boundedInt(startMinute, 0, 719) ||
                !_boundedInt(endMinute, 1, 720) ||
                (startMinute as int) >= (endMinute as int))) ||
        (date != null && !_validDateValue(date)) ||
        (payload.containsKey('ampmHalf') &&
            !{'am', 'pm'}.contains(payload['ampmHalf'])) ||
        payload['isCompleted'] is! bool ||
        subtasks is! List ||
        subtasks.length > 100 ||
        !subtasks.every(
          (item) => item is String
              ? item.length <= 500
              : item is Map &&
                    item.keys.toSet().difference({
                      'title',
                      'isCompleted',
                    }).isEmpty &&
                    item['title'] is String &&
                    (item['title'] as String).length <= 300 &&
                    item['isCompleted'] is bool,
        ) ||
        created == null ||
        !created.isUtc ||
        updated == null ||
        !updated.isUtc) {
      throw const FormatException('Invalid task operation payload');
    }
  }

  static void _validateReflectionPayload(
    Map<String, Object?> payload, {
    required String entityKey,
    required int baseRevision,
    required bool tombstone,
  }) {
    if (tombstone) {
      if (payload.length != 1 || payload['id'] != entityKey) {
        throw const FormatException('Invalid reflection tombstone payload');
      }
      if (!_validDateValue(entityKey)) {
        throw const FormatException('Invalid reflection tombstone date');
      }
      return;
    }
    const fields = {
      'id',
      'feeling',
      'proudOfToday',
      'note',
      'completedCount',
      'totalCount',
      'updatedAtUtc',
      'revision',
    };
    final updatedText = payload['updatedAtUtc'];
    final updated = updatedText is String
        ? DateTime.tryParse(updatedText)
        : null;
    final revision = payload['revision'];
    if (payload.keys.toSet().difference(fields).isNotEmpty ||
        fields.difference(payload.keys.toSet()).isNotEmpty ||
        payload['id'] != entityKey ||
        !_validDateValue(entityKey) ||
        !{
          'notSatisfied',
          'okay',
          'good',
          'proud',
        }.contains(payload['feeling']) ||
        payload['proudOfToday'] is! String ||
        (payload['proudOfToday'] as String).length > 3000 ||
        payload['note'] is! String ||
        (payload['note'] as String).length > 10000 ||
        !_boundedInt(payload['completedCount'], 0, 1000000) ||
        !_boundedInt(payload['totalCount'], 0, 1000000) ||
        updated == null ||
        !updated.isUtc ||
        revision is! int ||
        revision <= baseRevision ||
        revision != updated.millisecondsSinceEpoch) {
      throw const FormatException('Invalid reflection operation payload');
    }
  }

  static bool _boundedInt(Object? value, int minimum, int maximum) =>
      value is int && value >= minimum && value <= maximum;

  static bool _isUuid(String value) => RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  ).hasMatch(value);

  SyncOperation acknowledge(DateTime time) => SyncOperation._(
    operationId: operationId,
    sourceStoreId: sourceStoreId,
    entityType: entityType,
    entityKey: entityKey,
    baseRevision: baseRevision,
    payload: payload,
    payloadHash: payloadHash,
    updatedAtUtc: updatedAtUtc,
    tombstone: tombstone,
    acknowledgedAtUtc: time.toUtc(),
  );

  Map<String, Object?> encode() => {
    'version': schemaVersion,
    'operationId': operationId,
    'sourceStoreId': sourceStoreId,
    'entityType': entityType,
    'entityKey': entityKey,
    'baseRevision': baseRevision,
    'payload': payload,
    'payloadHash': payloadHash,
    'updatedAtUtc': updatedAtUtc.toIso8601String(),
    'tombstone': tombstone,
    'acknowledgedAtUtc': acknowledgedAtUtc?.toIso8601String(),
  };

  factory SyncOperation.decode(Map<String, dynamic> json) {
    const expectedFields = {
      'version',
      'operationId',
      'sourceStoreId',
      'entityType',
      'entityKey',
      'baseRevision',
      'payload',
      'payloadHash',
      'updatedAtUtc',
      'tombstone',
      'acknowledgedAtUtc',
    };
    if (json.keys.toSet().difference(expectedFields).isNotEmpty ||
        expectedFields.difference(json.keys.toSet()).isNotEmpty ||
        json['version'] != schemaVersion ||
        json['payload'] is! Map) {
      throw const FormatException('Unsupported sync operation version');
    }
    final payload = _normalize(
      Map<String, Object?>.from(json['payload'] as Map),
    );
    final operationId = _requiredText(json['operationId']);
    final sourceStoreId = _requiredText(json['sourceStoreId']);
    final entityType = _supportedType(json['entityType']);
    final entityKey = _requiredText(json['entityKey']);
    final baseRevision = _revision(json['baseRevision']);
    final hash = json['payloadHash'];
    final updated = DateTime.tryParse(json['updatedAtUtc'] as String? ?? '');
    final ackText = json['acknowledgedAtUtc'];
    final acknowledged = ackText == null
        ? null
        : DateTime.tryParse(ackText as String);
    if (updated == null || (ackText != null && acknowledged == null)) {
      throw const FormatException('Invalid sync operation timestamp');
    }
    final normalizedTime = updated.toUtc();
    final tombstone = json['tombstone'];
    if (tombstone is! bool) {
      throw const FormatException('Invalid sync operation tombstone');
    }
    _validatePayload(
      payload,
      entityType: entityType,
      entityKey: entityKey,
      baseRevision: baseRevision,
      tombstone: tombstone,
    );
    if (hash is! String ||
        hash !=
            _contentHash(
              operationId: operationId,
              sourceStoreId: sourceStoreId,
              entityType: entityType,
              entityKey: entityKey,
              baseRevision: baseRevision,
              payload: payload,
              updatedAtUtc: normalizedTime,
              tombstone: tombstone,
            )) {
      throw const FormatException('Sync operation content hash mismatch');
    }
    return SyncOperation._(
      operationId: operationId,
      sourceStoreId: sourceStoreId,
      entityType: entityType,
      entityKey: entityKey,
      baseRevision: baseRevision,
      payload: payload,
      payloadHash: hash,
      updatedAtUtc: normalizedTime,
      tombstone: tombstone,
      acknowledgedAtUtc: acknowledged?.toUtc(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SyncOperation &&
      jsonEncode(encode()) == jsonEncode(other.encode());

  @override
  int get hashCode => Object.hash(operationId, payloadHash, acknowledgedAtUtc);

  static String _hash(Object? value) =>
      sha256.convert(utf8.encode(_canonical(value))).toString();

  static String _contentHash({
    required String operationId,
    required String sourceStoreId,
    required String entityType,
    required String entityKey,
    required int baseRevision,
    required Map<String, Object?> payload,
    required DateTime updatedAtUtc,
    required bool tombstone,
  }) => _hash({
    'version': schemaVersion,
    'operationId': operationId,
    'sourceStoreId': sourceStoreId,
    'entityType': entityType,
    'entityKey': entityKey,
    'baseRevision': baseRevision,
    'payload': payload,
    'updatedAtUtc': updatedAtUtc.toIso8601String(),
    'tombstone': tombstone,
  });

  static String _canonical(Object? value) {
    if (value is Map) {
      final keys = value.keys.cast<String>().toList()..sort();
      return '{${keys.map((key) => '${jsonEncode(key)}:${_canonical(value[key])}').join(',')}}';
    }
    if (value is List) return '[${value.map(_canonical).join(',')}]';
    return jsonEncode(value);
  }

  static Map<String, Object?> _normalize(Map<String, Object?> source) {
    final encoded = jsonEncode(source);
    return _freeze(jsonDecode(encoded)) as Map<String, Object?>;
  }

  static Object? _freeze(Object? value) {
    if (value is Map) {
      return Map<String, Object?>.unmodifiable({
        for (final entry in value.entries)
          entry.key as String: _freeze(entry.value),
      });
    }
    if (value is List) return List<Object?>.unmodifiable(value.map(_freeze));
    return value;
  }

  static String _requiredText(Object? value) {
    if (value is! String ||
        value.trim().isEmpty ||
        value.length > 256 ||
        value.contains('/')) {
      throw const FormatException('Invalid sync operation identifier');
    }
    return value;
  }

  static String _supportedType(Object? value) {
    if (value is! String || !supportedEntityTypes.contains(value)) {
      throw const FormatException('Unsupported sync entity type');
    }
    return value;
  }

  static int _revision(Object? value) {
    if (value is! int || value < 0) {
      throw const FormatException('Invalid sync base revision');
    }
    return value;
  }

  static void _validatePayload(
    Map<String, Object?> payload, {
    required String entityType,
    required String entityKey,
    required int baseRevision,
    required bool tombstone,
  }) {
    if (entityType == 'focusSession') {
      _validateFocusSessionPayload(
        payload,
        entityKey: entityKey,
        baseRevision: baseRevision,
        tombstone: tombstone,
      );
      return;
    }
    if (entityType == 'activity') {
      _validateActivityPayload(
        payload,
        entityKey: entityKey,
        baseRevision: baseRevision,
        tombstone: tombstone,
      );
      return;
    }
    if (entityType == 'habit') {
      _validateHabitPayload(
        payload,
        entityKey: entityKey,
        baseRevision: baseRevision,
        tombstone: tombstone,
      );
      return;
    }
    if (entityType == 'habitEntry') {
      _validateHabitEntryPayload(
        payload,
        entityKey: entityKey,
        baseRevision: baseRevision,
        tombstone: tombstone,
      );
      return;
    }
    if (entityType == 'task' || entityType == 'plannedTask') {
      _validateTaskPayload(
        payload,
        entityKey: entityKey,
        baseRevision: baseRevision,
        tombstone: tombstone,
      );
      return;
    }
    if (entityType == 'reflection') {
      _validateReflectionPayload(
        payload,
        entityKey: entityKey,
        baseRevision: baseRevision,
        tombstone: tombstone,
      );
      return;
    }
    if (entityType == 'dailyNote') {
      const tombstoneFields = {'id'};
      const fields = {'id', 'text', 'revision', 'updatedAtUtc'};
      final isSnapshot = payload['_snapshot'] == true;
      final expected = tombstone
          ? tombstoneFields
          : isSnapshot
          ? {...fields, '_snapshot'}
          : fields;
      if (payload.keys.toSet().length != expected.length ||
          !payload.keys.toSet().containsAll(expected) ||
          payload['id'] != entityKey ||
          !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(entityKey) ||
          (!tombstone &&
              (payload['text'] is! String ||
                  (payload['text'] as String).length > 10000 ||
                  (isSnapshot
                      ? payload['revision'] is! int ||
                            (payload['revision'] as int) < 1
                      : payload['revision'] != baseRevision + 1) ||
                  (payload.containsKey('_snapshot') && !isSnapshot) ||
                  DateTime.tryParse(
                        payload['updatedAtUtc'] as String? ?? '',
                      )?.isUtc !=
                      true))) {
        throw const FormatException('Invalid daily-note payload');
      }
      return;
    }
    const goalFields = {
      'id',
      'title',
      'why',
      'targetDate',
      'pinned',
      'archived',
      'revision',
    };
    final fields = payload.keys.toSet();
    if (tombstone) {
      if (fields.length != 1 ||
          !fields.contains('id') ||
          payload['id'] != entityKey) {
        throw const FormatException('Invalid goal tombstone payload');
      }
      return;
    }
    final isSnapshot = payload['_snapshot'] == true;
    final expected = isSnapshot ? {...goalFields, '_snapshot'} : goalFields;
    if (fields.length != expected.length ||
        !fields.containsAll(expected) ||
        payload['id'] != entityKey ||
        payload['revision'] != baseRevision + 1 ||
        (payload.containsKey('_snapshot') && !isSnapshot) ||
        payload['title'] is! String ||
        (payload['title'] as String).trim().isEmpty ||
        (payload['title'] as String).length > 120 ||
        (payload['why'] != null &&
            (payload['why'] is! String ||
                (payload['why'] as String).length > 500)) ||
        (payload['targetDate'] != null &&
            (payload['targetDate'] is! String ||
                !RegExp(
                  r'^\d{4}-\d{2}-\d{2}$',
                ).hasMatch(payload['targetDate'] as String) ||
                !_isValidDate(payload['targetDate'] as String))) ||
        payload['pinned'] is! bool ||
        payload['archived'] is! bool) {
      throw const FormatException('Invalid goal operation payload');
    }
  }

  static bool _isValidDate(String value) {
    final parsed = DateTime.tryParse(value);
    return parsed != null && parsed.toIso8601String().startsWith(value);
  }
}
