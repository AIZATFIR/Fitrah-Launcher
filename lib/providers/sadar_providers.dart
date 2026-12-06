import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/sadar_repository.dart';
import '../models/habit.dart';
import '../models/habit_entry.dart';
import '../models/daily_reflection.dart';
import '../models/timer_session.dart';
import '../models/terminal_focus_session.dart';
import '../services/firebase_sync_service.dart';
import 'providers.dart';

final sadarRepoProvider = Provider<SadarRepository>((ref) {
  final sync = ref.watch(firebaseSyncServiceProvider);
  return SadarRepository.store(
    ref.watch(focusStoreProvider),
    currentOwnerUid: () => sync.isAuthenticated ? sync.currentUser?.uid : null,
  );
});

final habitsStreamProvider = StreamProvider<List<Habit>>((ref) {
  return ref.watch(sadarRepoProvider).watchHabits();
});

final sadarSelectedDateProvider = StateProvider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
});

/// Number of days displayed in the horizontal timeline strip (e.g. 14 days)
final sadarDateRangeDaysProvider = StateProvider<int>((ref) => 14);

/// Date range query record helper
class DateRangeQuery {
  final String start;
  final String end;

  const DateRangeQuery({required this.start, required this.end});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DateRangeQuery &&
          runtimeType == other.runtimeType &&
          start == other.start &&
          end == other.end;

  @override
  int get hashCode => start.hashCode ^ end.hashCode;
}

final habitEntriesStreamProvider =
    StreamProvider.family<List<HabitEntry>, DateRangeQuery>((ref, range) {
      return ref
          .watch(sadarRepoProvider)
          .watchEntriesForDateRange(range.start, range.end);
    });

final dailyFulfillmentProvider =
    FutureProvider.family<DailyFulfillmentSummary, String>((ref, dateString) {
      return ref.watch(sadarRepoProvider).getDailyFulfillment(dateString);
    });

final awarenessStatsProvider = FutureProvider<AwarenessStats>((ref) {
  return ref.watch(sadarRepoProvider).getAwarenessStats();
});

final whatIRepeatProvider = FutureProvider<List<RepetitionStat>>((ref) {
  return ref.watch(sadarRepoProvider).getWhatIRepeat();
});

final dailyReflectionProvider = FutureProvider.family<DailyReflection?, String>(
  (ref, dateString) {
    return ref.watch(sadarRepoProvider).getDailyReflection(dateString);
  },
);

final activeTimerSessionProvider = FutureProvider<TimerSession?>((ref) {
  return ref.watch(sadarRepoProvider).getActiveTimerSession();
});

final terminalFocusSessionsForDateProvider =
    StreamProvider.family<List<TerminalFocusSession>, String>((ref, date) {
      return ref
          .watch(sadarRepoProvider)
          .watchTerminalFocusSessionsForDate(date);
    });
