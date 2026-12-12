import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';

import 'package:fitrah_launcher/core/time_math.dart';
import 'package:fitrah_launcher/data/isar_service.dart';
import 'package:fitrah_launcher/data/repositories/activity_repository.dart';
import 'package:fitrah_launcher/data/repositories/daily_note_sync_repository.dart';
import 'package:fitrah_launcher/data/repositories/sadar_repository.dart';
import 'package:fitrah_launcher/data/repositories/sync_outbox_repository.dart';
import 'package:fitrah_launcher/data/store/native_focus_store.dart';
import 'package:fitrah_launcher/models/activity.dart';
import 'package:fitrah_launcher/models/daily_reflection.dart';
import 'package:fitrah_launcher/models/habit.dart';
import 'package:fitrah_launcher/models/habit_entry.dart';
import 'package:fitrah_launcher/services/notification_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    if (Platform.isLinux) {
      final config =
          jsonDecode(
                await File('.dart_tool/package_config.json').readAsString(),
              )
              as Map<String, dynamic>;
      final package = (config['packages'] as List)
          .cast<Map<String, dynamic>>()
          .firstWhere(
            (entry) => entry['name'] == 'isar_community_flutter_libs',
          );
      await Isar.initializeIsarCore(
        libraries: {
          ffi.Abi.current():
              '${Uri.parse(package['rootUri'] as String).path}/linux/libisar.so',
        },
      );
    }
  });

  late Directory directory;
  late NativeFocusStore store;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('sync_native_durable_');
    store = NativeFocusStore((await IsarService.openAt(directory.path)).isar!);
  });

  tearDown(() async {
    await store.close();
    await directory.delete(recursive: true);
  });

  test(
    'supported local mutations and their outbox survive Isar reopen',
    () async {
      final ownerUid = 'native-owner';
      final sadar = SadarRepository.store(
        store,
        currentOwnerUid: () => ownerUid,
      );

      final activity = Activity()
        ..title = 'Plan the day'
        ..date = DateTime(2026, 12, 3)
        ..startMinute = 60
        ..endMinute = 90
        ..ampmHalf = AmPmHalf.am
        ..colorValue = 0xff123456;
      await ActivityRepository.store(
        store,
        NotificationService(),
      ).upsert(activity);

      final habit = Habit()
        ..name = 'Read'
        ..colorValue = 0xff654321
        ..createdAt = DateTime(2026, 12, 3);
      final habitId = await sadar.upsertHabit(habit);
      await sadar.recordEntryStatus(
        habitId: habitId,
        dateString: '2026-12-03',
        status: HabitStatus.yes,
        valueCompleted: 8,
        targetSnapshot: 8,
      );

      await sadar.saveDailyReflection(
        DailyReflection()
          ..dateString = '2026-12-03'
          ..feeling = ReflectionFeeling.good
          ..proudOfToday = 'Finished the reading'
          ..note = 'Keep the pace'
          ..completedCount = 1
          ..totalCount = 2
          ..updatedAt = DateTime.utc(2026, 12, 3),
      );
      await DailyNoteSyncRepository(
        store,
      ).save('2026-12-03', 'Remember this idea', ownerUid: ownerUid);
      final outbox = SyncOutboxRepository();
      for (final entityType in {
        'activity',
        'habit',
        'habitEntry',
        'reflection',
      }) {
        await outbox.bindUnassigned(store, ownerUid, entityTypes: {entityType});
      }

      final beforeClose = await outbox.pendingFor(store, ownerUid, limit: 20);
      expect(beforeClose.map((operation) => operation.entityType).toSet(), {
        'activity',
        'habit',
        'habitEntry',
        'reflection',
        'dailyNote',
      });
      final operationIds = beforeClose
          .map((operation) => operation.operationId)
          .toSet();
      expect(operationIds, hasLength(5));

      await store.close();
      store = NativeFocusStore(
        (await IsarService.openAt(directory.path)).isar!,
      );

      final afterReopen = await outbox.pendingFor(store, ownerUid, limit: 20);
      expect(
        afterReopen.map((operation) => operation.operationId).toSet(),
        operationIds,
      );
      expect(await store.activitys.count(), 1);
      expect(await store.habits.count(), 1);
      expect(await store.habitEntrys.count(), 1);
      expect(await store.dailyReflections.count(), 1);
      expect(await store.dailyNotes.count(), 1);
      expect((await store.activitys.all()).single.title, 'Plan the day');
      expect((await store.habits.all()).single.name, 'Read');
      final storedEntry = (await store.habitEntrys.all()).single;
      expect(storedEntry.status, HabitStatus.yes);
      expect(storedEntry.valueCompleted, 8);
      final reflection = (await store.dailyReflections.all()).single;
      expect(reflection.proudOfToday, 'Finished the reading');
      expect(reflection.note, 'Keep the pace');
      expect((await store.dailyNotes.all()).single.text, 'Remember this idea');
    },
  );
}
