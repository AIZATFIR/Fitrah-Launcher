import '../models/terminal_focus_session.dart';

bool hasPortableFocusSessionId(String value) => RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
).hasMatch(value);

Map<String, Object?> encodeFocusSessionSyncPayload(
  TerminalFocusSession session,
) => {
  'id': session.sessionId,
  'sourceKind': session.sourceKind,
  'titleSnapshot': session.titleSnapshot,
  'goalId': session.goalId,
  'goalTitleSnapshot': session.goalTitleSnapshot,
  'startedAtUtc': session.startedAt.toUtc().toIso8601String(),
  'completedAtUtc': session.completedAt.toUtc().toIso8601String(),
  'actualDurationSeconds': session.actualDurationSeconds,
  'status': session.status.name,
};

TerminalFocusSession decodeFocusSessionSyncPayload(
  Map<String, dynamic> payload,
) => TerminalFocusSession()
  ..sessionId = payload['id'] as String
  ..sourceKind = payload['sourceKind'] as String
  ..titleSnapshot = payload['titleSnapshot'] as String
  ..goalId = payload['goalId'] as String?
  ..goalTitleSnapshot = payload['goalTitleSnapshot'] as String?
  ..startedAt = DateTime.parse(payload['startedAtUtc'] as String).toLocal()
  ..completedAt = DateTime.parse(payload['completedAtUtc'] as String).toLocal()
  ..actualDurationSeconds = payload['actualDurationSeconds'] as int
  ..status = TerminalSessionStatus.values.byName(payload['status'] as String);
