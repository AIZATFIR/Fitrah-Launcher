import 'dart:io';

const _wideIdRadix = 10000;
final _maxSafeJavascriptInteger = BigInt.parse('9007199254740991');
final _schemaIdPattern = RegExp(r'(\bid:\s*)(-?\d+)(\s*,)');
const _preservedPropertyIds = <String, Map<String, int>>{
  'habit_entry.g.dart': {
    'actualDurationMinutes': 0,
    'actualDurationSeconds': 1,
    'completedAt': 2,
    'createdAt': 3,
    'dateString': 4,
    'habitId': 5,
    'note': 6,
    'source': 7,
    'status': 8,
    'targetSnapshot': 9,
    'updatedAt': 10,
    'valueCompleted': 11,
    'progressionCompletionSnapshotJson': 12,
    'syncId': 13,
    'syncRevision': 14,
  },
  'timer_session.g.dart': {
    'accumulatedDurationSeconds': 0,
    'activityId': 1,
    'attributionLocalDate': 2,
    'clockBootCount': 3,
    'clockElapsedRealtimeMillis': 4,
    'habitId': 5,
    'habitName': 6,
    'habitTargetSnapshot': 7,
    'pausedAt': 8,
    'runningSince': 9,
    'sessionId': 10,
    'sourceColorValue': 11,
    'sourceIdentity': 12,
    'sourceKindIndex': 13,
    'startedAt': 14,
    'status': 15,
    'targetSeconds': 16,
    'updatedAt': 17,
    'goalId': 18,
    'goalTitleSnapshot': 19,
    'hybridRestSeconds': 20,
    'hybridSetCount': 21,
    'hybridWorkSeconds': 22,
    'revision': 23,
  },
  'terminal_focus_session.g.dart': {
    'activityId': 0,
    'actualDurationSeconds': 1,
    'completedAt': 2,
    'habitId': 3,
    'sessionId': 4,
    'sourceIdentity': 5,
    'sourceKind': 6,
    'startedAt': 7,
    'status': 8,
    'titleSnapshot': 9,
    'goalId': 10,
    'goalTitleSnapshot': 11,
  },
};

String transformSchemaIds(String source) {
  return source.replaceAllMapped(_schemaIdPattern, (match) {
    final value = BigInt.parse(match.group(2)!);
    if (value.abs() <= _maxSafeJavascriptInteger) return match[0]!;

    final absolute = value.abs();
    final quotient = absolute ~/ BigInt.from(_wideIdRadix);
    final remainder = absolute % BigInt.from(_wideIdRadix);
    final expression = '$quotient * $_wideIdRadix + $remainder';
    final signedExpression = value.isNegative ? '-($expression)' : expression;
    return '${match.group(1)}$signedExpression${match.group(3)}';
  });
}

String transformPreservedPropertyIds(String source, String fileName) {
  final desiredIds = _preservedPropertyIds[fileName];
  if (desiredIds == null) return source;

  final propertiesStart = source.indexOf('  properties: {');
  if (propertiesStart < 0) return source;
  final propertiesEnd = source.indexOf('\n  },', propertiesStart);
  if (propertiesEnd < 0) return source;
  var properties = source.substring(propertiesStart, propertiesEnd);
  final generatedIds = <String, int>{};
  final propertyPattern = RegExp(r"r'([^']+)': PropertySchema\(\s*id:\s*(\d+)");
  final propertyMatches = propertyPattern.allMatches(properties).toList();
  final propertyEntries = <(String, int)>[];
  for (var index = 0; index < propertyMatches.length; index++) {
    final match = propertyMatches[index];
    final name = match.group(1)!;
    generatedIds[name] = int.parse(match.group(2)!);
    final end = index + 1 < propertyMatches.length
        ? propertyMatches[index + 1].start
        : properties.length;
    propertyEntries.add((
      properties.substring(match.start, end).trimRight(),
      desiredIds[name]!,
    ));
  }
  if (generatedIds.keys
          .toSet()
          .difference(desiredIds.keys.toSet())
          .isNotEmpty ||
      desiredIds.keys
          .toSet()
          .difference(generatedIds.keys.toSet())
          .isNotEmpty) {
    throw StateError('Unexpected Isar properties in $fileName.');
  }

  final stableIds = desiredIds.values.toSet();
  if (stableIds.length != desiredIds.length ||
      stableIds.any((id) => id < 0 || id >= desiredIds.length)) {
    throw StateError(
      'Stable Isar property IDs must be contiguous in $fileName.',
    );
  }
  // Isar serializes the property map in insertion order; keep it aligned with
  // the stable IDs so native query offsets and generated accessors agree.
  propertyEntries.sort((a, b) => a.$2.compareTo(b.$2));
  final propertyPrefix = properties.substring(0, propertyMatches.first.start);
  properties =
      '$propertyPrefix${propertyEntries.map((entry) {
        final name = propertyPattern.firstMatch(entry.$1)!.group(1)!;
        return entry.$1.replaceFirstMapped(RegExp("(r'${RegExp.escape(name)}': PropertySchema\\(\\s*id:\\s*)\\d+"), (match) => '${match.group(1)}${entry.$2}');
      }).join('\n    ')}';
  var transformed =
      source.substring(0, propertiesStart) +
      properties +
      source.substring(propertiesEnd);

  final functionName = switch (fileName) {
    'habit_entry.g.dart' => '_habitEntryDeserializeProp',
    'timer_session.g.dart' => '_timerSessionDeserializeProp',
    _ => '_terminalFocusSessionDeserializeProp',
  };
  final remappedIds = {
    for (final entry in generatedIds.entries)
      entry.value: desiredIds[entry.key]!,
  };
  final modelPrefix = switch (fileName) {
    'habit_entry.g.dart' => '_habitEntry',
    'timer_session.g.dart' => '_timerSession',
    _ => '_terminalFocusSession',
  };
  final modelType = switch (fileName) {
    'habit_entry.g.dart' => 'HabitEntry',
    'timer_session.g.dart' => 'TimerSession',
    _ => 'TerminalFocusSession',
  };
  for (final functionSuffix in ['Serialize', 'Deserialize']) {
    final signature = functionSuffix == 'Serialize'
        ? 'void $modelPrefix$functionSuffix('
        : '$modelType $modelPrefix$functionSuffix(';
    final start = transformed.indexOf(signature);
    if (start < 0) continue;
    final bodyStart = transformed.indexOf('{', start);
    final end = transformed.indexOf('\n}', bodyStart) + 2;
    if (bodyStart < 0 || end < 2) continue;
    var body = transformed.substring(bodyStart, end);
    body = body.replaceAllMapped(RegExp(r'offsets\[(\d+)\],\s*object\.(\w+)'), (
      match,
    ) {
      final stableId = desiredIds[match.group(2)];
      return stableId == null
          ? match[0]!
          : 'offsets[$stableId], object.${match.group(2)}';
    });
    body = body.replaceAllMapped(
      RegExp(r'object\.(\w+)\s*=[^;]*?reader\.[^;]*?offsets\[(\d+)\][^;]*;'),
      (match) {
        final stableId = desiredIds[match.group(1)];
        return stableId == null
            ? match[0]!
            : match[0]!.replaceFirst(
                'offsets[${match.group(2)}]',
                'offsets[$stableId]',
              );
      },
    );
    transformed =
        transformed.substring(0, bodyStart) + body + transformed.substring(end);
  }

  // Offset rewrites above can change string lengths, so locate this function
  // only after the earlier edits are complete.
  final functionStart = transformed.indexOf('P $functionName<P>');
  if (functionStart < 0) return transformed;
  final functionEnd = transformed.indexOf('\n}\n', functionStart) + 2;
  if (functionEnd < 2) return transformed;
  var function = transformed.substring(functionStart, functionEnd);
  function = function.replaceAllMapped(RegExp(r'case (\d+):'), (match) {
    final oldId = int.parse(match.group(1)!);
    return 'case ${remappedIds[oldId] ?? oldId}:';
  });
  return transformed.substring(0, functionStart) +
      function +
      transformed.substring(functionEnd);
}

void main() {
  final models = Directory('lib/models');
  if (!models.existsSync()) {
    stderr.writeln('Run this script from the project root.');
    exitCode = 1;
    return;
  }

  var changed = 0;
  for (final entity in models.listSync()) {
    if (entity is! File || !entity.path.endsWith('.g.dart')) continue;
    final source = entity.readAsStringSync();
    final transformed = transformPreservedPropertyIds(
      transformSchemaIds(source),
      entity.uri.pathSegments.last,
    );
    if (source == transformed) continue;
    entity.writeAsStringSync(transformed);
    changed++;
  }

  stdout.writeln('Rewrote wide schema IDs in $changed generated file(s).');
}
