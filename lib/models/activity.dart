import 'package:isar_community/isar.dart';
import 'package:uuid/uuid.dart';
import '../core/time_math.dart';

part 'activity.g.dart';

@collection
@Name('Activity81850')
class Activity {
  Id id = Isar.autoIncrement;

  /// Stable cross-device identity; legacy rows are backfilled on store open.
  @Index()
  String syncId = const Uuid().v4();

  /// Monotonic cross-device edit revision; local integer [id] stays device-local.
  int syncRevision = 0;

  /// Explicit source habit; never inferred from the title.
  int? habitId;

  int? presetId;
  String? iconKey; // emoji from preset

  late String title;

  /// Minute within the half-day (0..720). 0 = 12:00 of that half.
  late int startMinute;
  late int endMinute;

  @Enumerated(EnumType.ordinal)
  late AmPmHalf ampmHalf;

  /// Calendar date (time zeroed).
  @Index(name: 'date15200')
  late DateTime date;

  String description = '';

  /// Goal title snapshot shared with Focus Clock.
  String focusGoalLink = '';
  late int colorValue;

  /// Recurrence: 'none' | 'daily' | 'weekly'
  String recurrence = 'none';
  DateTime? recurrenceEndDate;

  /// Segments of one cross-midnight block share a groupId (null = standalone).
  @Index(name: 'groupId210300')
  String? groupId;

  /// Eisenhower importance: 0 = low, 1 = high.
  int importance = 0;

  /// Optional deadline (date only, time zeroed).
  DateTime? deadline;

  /// Whether this activity has been completed.
  bool isCompleted = false;

  /// Measured seconds from the focus timer associated with this activity.
  int actualDurationSeconds = 0;

  /// Whether this activity is locked against accidental edit/drag/delete.
  bool isLocked = false;

  /// Excluded dates for single-day deletions of a recurring activity series.
  List<DateTime> excludedDates = [];

  DateTime createdAt = DateTime.now();
  DateTime updatedAt = DateTime.now();

  /// Urgency: true if deadline is within 3 days or already past.
  bool get isUrgent {
    if (deadline == null) return false;
    return deadline!.difference(DateTime.now()).inDays <= 3;
  }

  /// Eisenhower quadrant index 0-3.
  /// 0 = Do (urgent+important), 1 = Schedule (not urgent+important),
  /// 2 = Delegate (urgent+not important), 3 = Eliminate (not urgent+not important)
  int get eisenhowerQuadrant {
    final u = isUrgent;
    final i = importance >= 1;
    if (u && i) return 0;
    if (!u && i) return 1;
    if (u && !i) return 2;
    return 3;
  }
}
