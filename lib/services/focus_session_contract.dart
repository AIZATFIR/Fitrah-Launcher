import 'package:uuid/uuid.dart';

/// Versioned link contract between Sadar and Focus Clock.
class FocusSessionRequest {
  final int habitId;
  final String title;
  final int targetMinutes;
  final DateTime requestedAt;
  final String sessionId;
  final String? callbackUrl;

  const FocusSessionRequest({
    required this.habitId,
    required this.title,
    required this.targetMinutes,
    required this.requestedAt,
    this.sessionId = '',
    this.callbackUrl = 'sadar://completed',
  });

  Map<String, dynamic> toJson() => {
    'version': FocusSessionContract.version,
    'habitId': habitId,
    'title': title,
    'targetMinutes': targetMinutes,
    'requestedAt': requestedAt.toIso8601String(),
    'sessionId': sessionId,
    'callbackUrl': callbackUrl,
  };

  factory FocusSessionRequest.fromJson(Map<String, dynamic> json) =>
      FocusSessionRequest(
        habitId: json['habitId'] as int? ?? 0,
        title: json['title'] as String? ?? '',
        targetMinutes: json['targetMinutes'] as int? ?? 20,
        requestedAt:
            DateTime.tryParse(json['requestedAt'] as String? ?? '') ??
            DateTime.now(),
        sessionId: json['sessionId'] as String? ?? '',
        callbackUrl: json['callbackUrl'] as String?,
      );
}

class FocusSessionResult {
  final String sessionId;
  final int habitId;
  final DateTime startedAt;
  final DateTime endedAt;
  final int actualDurationMinutes;
  final int actualDurationSeconds;
  final String status;

  const FocusSessionResult({
    required this.sessionId,
    required this.habitId,
    required this.startedAt,
    required this.endedAt,
    required this.actualDurationMinutes,
    required this.status,
    int? actualDurationSeconds,
  }) : actualDurationSeconds =
           actualDurationSeconds ?? actualDurationMinutes * 60;

  bool get isCompleted => status == 'completed';

  Map<String, dynamic> toJson() => {
    'version': FocusSessionContract.version,
    'sessionId': sessionId,
    'habitId': habitId,
    'startedAt': startedAt.toIso8601String(),
    'endedAt': endedAt.toIso8601String(),
    'actualDurationMinutes': actualDurationMinutes,
    'actualDurationSeconds': actualDurationSeconds,
    'status': status,
  };

  factory FocusSessionResult.fromJson(Map<String, dynamic> json) {
    final minutes = json['actualDurationMinutes'] as int? ?? 0;
    return FocusSessionResult(
      sessionId: json['sessionId'] as String? ?? '',
      habitId: json['habitId'] as int? ?? 0,
      startedAt:
          DateTime.tryParse(json['startedAt'] as String? ?? '') ??
          DateTime.now(),
      endedAt:
          DateTime.tryParse(json['endedAt'] as String? ?? '') ?? DateTime.now(),
      actualDurationMinutes: minutes,
      actualDurationSeconds:
          json['actualDurationSeconds'] as int? ?? minutes * 60,
      status: json['status'] as String? ?? 'completed',
    );
  }
}

class FocusSessionContract {
  static const String version = 'v1';
  static const String schemeFocusClock = 'focusclock';
  static const String schemeSadar = 'sadar';

  static Uri buildFocusClockUri(FocusSessionRequest request) => Uri(
    scheme: schemeFocusClock,
    host: 'timer',
    queryParameters: {
      'version': version,
      'habitId': request.habitId.toString(),
      'title': request.title,
      'minutes': request.targetMinutes.toString(),
      'timestamp': request.requestedAt.millisecondsSinceEpoch.toString(),
      'sessionId': request.sessionId.isEmpty
          ? const Uuid().v4()
          : request.sessionId,
      'callback': request.callbackUrl ?? 'fitrah://completed',
    },
  );

  static FocusSessionRequest? parseFocusClockUri(Uri uri) {
    if (uri.scheme != schemeFocusClock || uri.host != 'timer') return null;
    final q = uri.queryParameters;
    if (q['version'] != null && q['version'] != version) return null;
    final habitId = int.tryParse(q['habitId'] ?? '');
    final minutes = int.tryParse(
      q['minutes'] ?? q['duration'] ?? q['targetMinutes'] ?? '',
    );
    final title = q['title']?.trim() ?? '';
    final ts = int.tryParse(q['timestamp'] ?? '');
    final sessionId = q['sessionId']?.trim() ?? '';
    final callback = q['callback'];
    if (habitId == null ||
        habitId <= 0 ||
        minutes == null ||
        minutes < 1 ||
        minutes > 720 ||
        title.isEmpty ||
        sessionId.isEmpty) {
      return null;
    }
    if (callback != null &&
        callback != 'sadar://completed' &&
        callback != 'fitrah://completed') {
      return null;
    }
    return FocusSessionRequest(
      habitId: habitId,
      title: title,
      targetMinutes: minutes,
      requestedAt: ts == null
          ? DateTime.now()
          : DateTime.fromMillisecondsSinceEpoch(ts),
      sessionId: sessionId,
      callbackUrl: callback,
    );
  }

  static Uri buildSadarCompletedUri(FocusSessionResult result) => Uri(
    scheme: schemeSadar,
    host: 'completed',
    queryParameters: {
      'version': version,
      'sessionId': result.sessionId,
      'habitId': result.habitId.toString(),
      'startedAt': result.startedAt.millisecondsSinceEpoch.toString(),
      'endedAt': result.endedAt.millisecondsSinceEpoch.toString(),
      'duration': result.actualDurationMinutes.toString(),
      'durationSeconds': result.actualDurationSeconds.toString(),
      'status': result.status,
    },
  );

  static FocusSessionResult? parseSadarCompletedUri(Uri uri) {
    if ((uri.scheme != schemeSadar && uri.scheme != 'fitrah') ||
        uri.host != 'completed') {
      return null;
    }
    final q = uri.queryParameters;
    if (q['version'] != null && q['version'] != version) return null;
    final id = int.tryParse(q['habitId'] ?? '');
    final sessionId = q['sessionId']?.trim() ?? '';
    final start = int.tryParse(q['startedAt'] ?? '');
    final end = int.tryParse(q['endedAt'] ?? '');
    final seconds = int.tryParse(q['durationSeconds'] ?? '');
    final minutes = int.tryParse(q['duration'] ?? '');
    final status = q['status'];
    if (id == null ||
        id <= 0 ||
        sessionId.isEmpty ||
        start == null ||
        end == null ||
        (seconds == null && minutes == null) ||
        status == null ||
        !const {'completed', 'interrupted', 'cancelled'}.contains(status)) {
      return null;
    }
    final resolvedSeconds = seconds ?? minutes! * 60;
    if (resolvedSeconds < 0 || resolvedSeconds > 720 * 60) return null;
    return FocusSessionResult(
      sessionId: sessionId,
      habitId: id,
      startedAt: DateTime.fromMillisecondsSinceEpoch(start),
      endedAt: DateTime.fromMillisecondsSinceEpoch(end),
      actualDurationMinutes: resolvedSeconds ~/ 60,
      actualDurationSeconds: resolvedSeconds,
      status: status,
    );
  }
}
