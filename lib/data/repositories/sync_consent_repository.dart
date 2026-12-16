import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class SyncConsentStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureSyncConsentStorage implements SyncConsentStorage {
  SecureSyncConsentStorage([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);
  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Consent is stored locally and keyed to one registered Firebase UID.
class SyncConsentRepository {
  SyncConsentRepository(this._storage);
  final SyncConsentStorage _storage;

  static const dataScope = <String>[
    'Focus goals: title, reason, target date, pinned and archived state',
  ];
  static const activityDataScope = <String>[
    'Activities: schedule, description, recurrence, completion and measured duration',
  ];
  static const habitDataScope = <String>[
    'Habits and their progress history: names, targets, plans, completion values, notes and measured focus duration. Allowed-app package lists remain on this device.',
  ];
  static const taskDataScope = <String>[
    'Tasks: title, notes, place, priority, due date, completion, subtasks, planned date and time, and the linked activity.',
  ];
  static const taskDataScopeVersion = 2;
  static const reflectionDataScope = <String>[
    'Daily reflections: feeling, what you were glad about, private note, and completion counts.',
  ];
  static const focusSessionDataScope = <String>[
    'Focus session title, source, linked goal snapshot, start and end times, duration, and completion status. Habit and activity links stay on this device.',
  ];
  static const dailyNoteDataScope = <String>[
    'Daily scratchpad notes: date and text. Notes are private until this separate consent is enabled.',
  ];

  Future<bool> hasConsent(String uid) async {
    if (!_validUid(uid)) return false;
    final raw = await _storage.read(_key(uid));
    if (raw == null) return false;
    try {
      final data = jsonDecode(raw);
      return data is Map<String, dynamic> &&
          (data['version'] == 1 ||
              data['version'] == 2 ||
              data['version'] == 3 ||
              data['version'] == 4 ||
              data['version'] == 5) &&
          data['uid'] == uid &&
          data['goalEnabled'] == true &&
          DateTime.tryParse(data['acceptedAtUtc'] as String? ?? '') != null;
    } catch (_) {
      return false;
    }
  }

  Future<void> grant(String uid, DateTime acceptedAtUtc) async {
    if (!_validUid(uid)) throw ArgumentError.value(uid, 'uid');
    final current = await _read(uid);
    await _write(uid, {
      ...current,
      'goalEnabled': true,
      'acceptedAtUtc': acceptedAtUtc.toUtc().toIso8601String(),
    });
  }

  Future<bool> hasActivityConsent(String uid) async {
    if (!_validUid(uid)) return false;
    final data = await _read(uid);
    return data['uid'] == uid &&
        data['activityEnabled'] == true &&
        DateTime.tryParse(data['activityAcceptedAtUtc'] as String? ?? '') !=
            null;
  }

  Future<void> grantActivity(String uid, DateTime acceptedAtUtc) async {
    if (!_validUid(uid)) throw ArgumentError.value(uid, 'uid');
    final current = await _read(uid);
    await _write(uid, {
      ...current,
      'activityEnabled': true,
      'activityAcceptedAtUtc': acceptedAtUtc.toUtc().toIso8601String(),
    });
  }

  Future<bool> hasHabitConsent(String uid) async {
    if (!_validUid(uid)) return false;
    final data = await _read(uid);
    return data['uid'] == uid &&
        data['habitEnabled'] == true &&
        DateTime.tryParse(data['habitAcceptedAtUtc'] as String? ?? '') != null;
  }

  Future<void> grantHabit(String uid, DateTime acceptedAtUtc) async {
    if (!_validUid(uid)) throw ArgumentError.value(uid, 'uid');
    final current = await _read(uid);
    await _write(uid, {
      ...current,
      'habitEnabled': true,
      'habitAcceptedAtUtc': acceptedAtUtc.toUtc().toIso8601String(),
    });
  }

  Future<bool> hasTaskConsent(String uid) async {
    if (!_validUid(uid)) return false;
    final data = await _read(uid);
    return data['uid'] == uid &&
        data['taskEnabled'] == true &&
        data['taskDataScopeVersion'] == taskDataScopeVersion &&
        DateTime.tryParse(data['taskAcceptedAtUtc'] as String? ?? '') != null;
  }

  Future<void> grantTask(String uid, DateTime acceptedAtUtc) async {
    if (!_validUid(uid)) throw ArgumentError.value(uid, 'uid');
    final current = await _read(uid);
    await _write(uid, {
      ...current,
      'taskEnabled': true,
      'taskDataScopeVersion': taskDataScopeVersion,
      'taskAcceptedAtUtc': acceptedAtUtc.toUtc().toIso8601String(),
    });
  }

  Future<bool> hasReflectionConsent(String uid) async {
    if (!_validUid(uid)) return false;
    final data = await _read(uid);
    return data['uid'] == uid &&
        data['reflectionEnabled'] == true &&
        DateTime.tryParse(data['reflectionAcceptedAtUtc'] as String? ?? '') !=
            null;
  }

  Future<void> grantReflection(String uid, DateTime acceptedAtUtc) async {
    if (!_validUid(uid)) throw ArgumentError.value(uid, 'uid');
    final current = await _read(uid);
    await _write(uid, {
      ...current,
      'reflectionEnabled': true,
      'reflectionAcceptedAtUtc': acceptedAtUtc.toUtc().toIso8601String(),
    });
  }

  Future<bool> hasFocusSessionConsent(String uid) async {
    if (!_validUid(uid)) return false;
    final data = await _read(uid);
    return data['uid'] == uid &&
        data['focusSessionEnabled'] == true &&
        DateTime.tryParse(data['focusSessionAcceptedAtUtc'] as String? ?? '') !=
            null;
  }

  Future<void> grantFocusSession(String uid, DateTime acceptedAtUtc) async {
    if (!_validUid(uid)) throw ArgumentError.value(uid, 'uid');
    final current = await _read(uid);
    await _write(uid, {
      ...current,
      'focusSessionEnabled': true,
      'focusSessionAcceptedAtUtc': acceptedAtUtc.toUtc().toIso8601String(),
    });
  }

  Future<void> revokeFocusSession(String uid) async {
    if (!_validUid(uid)) return;
    final current = await _read(uid);
    current.remove('focusSessionEnabled');
    current.remove('focusSessionAcceptedAtUtc');
    if (!_hasOtherConsent(current)) {
      await _storage.delete(_key(uid));
    } else {
      await _write(uid, current);
    }
  }

  Future<bool> hasDailyNoteConsent(String uid) async {
    if (!_validUid(uid)) return false;
    final data = await _read(uid);
    return data['uid'] == uid &&
        data['dailyNoteEnabled'] == true &&
        DateTime.tryParse(data['dailyNoteAcceptedAtUtc'] as String? ?? '') !=
            null;
  }

  Future<void> grantDailyNote(String uid, DateTime acceptedAtUtc) async {
    if (!_validUid(uid)) throw ArgumentError.value(uid, 'uid');
    final current = await _read(uid);
    await _write(uid, {
      ...current,
      'dailyNoteEnabled': true,
      'dailyNoteAcceptedAtUtc': acceptedAtUtc.toUtc().toIso8601String(),
    });
  }

  Future<void> revokeDailyNote(String uid) async {
    if (!_validUid(uid)) return;
    final current = await _read(uid);
    current.remove('dailyNoteEnabled');
    current.remove('dailyNoteAcceptedAtUtc');
    if (!_hasOtherConsent(current)) {
      await _storage.delete(_key(uid));
    } else {
      await _write(uid, current);
    }
  }

  Future<void> revokeReflection(String uid) async {
    if (!_validUid(uid)) return;
    final current = await _read(uid);
    current.remove('reflectionEnabled');
    current.remove('reflectionAcceptedAtUtc');
    if (!_hasOtherConsent(current)) {
      await _storage.delete(_key(uid));
    } else {
      await _write(uid, current);
    }
  }

  Future<void> revokeTask(String uid) async {
    if (!_validUid(uid)) return;
    final current = await _read(uid);
    current.remove('taskEnabled');
    current.remove('taskDataScopeVersion');
    current.remove('taskAcceptedAtUtc');
    if (!_hasOtherConsent(current)) {
      await _storage.delete(_key(uid));
    } else {
      await _write(uid, current);
    }
  }

  Future<void> revokeHabit(String uid) async {
    if (!_validUid(uid)) return;
    final current = await _read(uid);
    current.remove('habitEnabled');
    current.remove('habitAcceptedAtUtc');
    if (!_hasOtherConsent(current)) {
      await _storage.delete(_key(uid));
    } else {
      await _write(uid, current);
    }
  }

  Future<void> revokeActivity(String uid) async {
    if (!_validUid(uid)) return;
    final current = await _read(uid);
    current.remove('activityEnabled');
    current.remove('activityAcceptedAtUtc');
    if (!_hasOtherConsent(current)) {
      await _storage.delete(_key(uid));
    } else {
      await _write(uid, current);
    }
  }

  Future<void> revoke(String uid) async {
    if (!_validUid(uid)) return;
    await _storage.delete(_key(uid));
  }

  Future<void> revokeGoal(String uid) async {
    if (!_validUid(uid)) return;
    final current = await _read(uid);
    current.remove('goalEnabled');
    current.remove('acceptedAtUtc');
    if (!_hasOtherConsent(current)) {
      await _storage.delete(_key(uid));
    } else {
      await _write(uid, current);
    }
  }

  Future<Map<String, dynamic>> _read(String uid) async {
    final raw = await _storage.read(_key(uid));
    if (raw == null) return {'version': 5, 'uid': uid};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic> && decoded['uid'] == uid) {
        final migrated = Map<String, dynamic>.from(decoded);
        if (migrated['version'] == 1 && migrated['enabled'] == true) {
          migrated['goalEnabled'] = true;
        }
        migrated.remove('enabled');
        migrated['version'] = 5;
        return migrated;
      }
    } catch (_) {}
    return {'version': 5, 'uid': uid};
  }

  Future<void> _write(String uid, Map<String, dynamic> data) => _storage.write(
    _key(uid),
    jsonEncode({...data, 'version': 5, 'uid': uid}),
  );

  bool _hasOtherConsent(Map<String, dynamic> data) =>
      data['goalEnabled'] == true ||
      data['activityEnabled'] == true ||
      data['habitEnabled'] == true ||
      data['taskEnabled'] == true ||
      data['reflectionEnabled'] == true ||
      data['focusSessionEnabled'] == true ||
      data['dailyNoteEnabled'] == true;

  static String _key(String uid) => 'firebase_sync_consent_$uid';
  static bool _validUid(String uid) =>
      uid.trim().isNotEmpty && uid.length <= 256;
}
