import '../models/focus_intent_document.dart';
import 'package:flutter/foundation.dart';
import 'package:isar_community/isar.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../models/activity.dart';
import '../models/app_settings.dart';
import '../models/preset.dart';
import '../models/task.dart';
import '../models/habit.dart';
import '../models/habit_entry.dart';
import '../models/daily_reflection.dart';
import '../models/daily_note.dart';
import '../models/timer_session.dart';
import '../models/terminal_focus_session.dart';
import '../models/sync_outbox_record.dart';

class IsarService {
  IsarService._(this.isar);
  IsarService.fallback() : isar = null;
  final Isar? isar;

  static List<CollectionSchema<dynamic>> get schemas => [
    FocusIntentDocumentSchema,
    PresetSchema,
    ActivitySchema,
    AppSettingsSchema,
    TaskSchema,
    HabitSchema,
    HabitEntrySchema,
    DailyReflectionSchema,
    DailyNoteSchema,
    TimerSessionSchema,
    TerminalFocusSessionSchema,
    SyncOutboxRecordSchema,
  ];

  static Future<IsarService> open() async {
    if (kIsWeb) {
      await Isar.initializeIsarCore(download: true);
      final isar = await Isar.open(schemas, directory: '', inspector: false);
      await _seed(isar);
      return IsarService._(isar);
    }

    final dir = await getApplicationDocumentsDirectory();
    return openAt(dir.path, inspector: true);
  }

  /// Open a native Isar store at an explicit path.
  /// Used by migration and reopen checks that must not touch the user's store.
  static Future<IsarService> openAt(
    String directory, {
    bool inspector = false,
  }) async {
    if (kIsWeb) {
      throw UnsupportedError(
        'An explicit directory is only available natively.',
      );
    }
    final isar = await Isar.open(
      schemas,
      directory: directory,
      inspector: inspector,
    );
    await _seed(isar);
    return IsarService._(isar);
  }

  static Future<void> _seed(Isar isar) async {
    final legacyActivities = await isar.activitys
        .filter()
        .syncIdEqualTo('')
        .findAll();
    if (legacyActivities.isNotEmpty) {
      await isar.writeTxn(() async {
        for (final activity in legacyActivities) {
          activity.syncId = const Uuid().v4();
        }
        await isar.activitys.putAll(legacyActivities);
      });
    }
    final legacyTasks = (await isar.tasks.where().findAll())
        .where((task) => task.syncId.isEmpty)
        .toList();
    if (legacyTasks.isNotEmpty) {
      await isar.writeTxn(() async {
        for (final task in legacyTasks) {
          task.syncId = const Uuid().v4();
        }
        await isar.tasks.putAll(legacyTasks);
      });
    }
    final legacyHabits = (await isar.habits.where().findAll())
        .where((habit) => habit.syncId.isEmpty)
        .toList();
    final legacyEntries = (await isar.habitEntrys.where().findAll())
        .where((entry) => entry.syncId.isEmpty)
        .toList();
    if (legacyHabits.isNotEmpty || legacyEntries.isNotEmpty) {
      await isar.writeTxn(() async {
        for (final habit in legacyHabits) {
          habit.syncId = const Uuid().v4();
        }
        for (final entry in legacyEntries) {
          entry.syncId = const Uuid().v4();
        }
        await isar.habits.putAll(legacyHabits);
        await isar.habitEntrys.putAll(legacyEntries);
      });
    }
    final hasSettings = await isar.appSettings.count() > 0;
    if (!hasSettings) {
      await isar.writeTxn(() async {
        await isar.appSettings.put(AppSettings());
      });
    }
  }
}
