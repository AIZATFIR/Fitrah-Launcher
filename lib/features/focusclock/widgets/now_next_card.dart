import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme.dart';
import '../../../core/time_math.dart';
import '../../../models/activity.dart';
import '../../../providers/providers.dart';
import '../../../widgets/activity_icon.dart';
import '../../activity_detail/activity_detail_sheet.dart';
import 'focus_session_view.dart';

class NowNextCard extends ConsumerWidget {
  const NowNextCard({
    super.key,
    required this.activities,
    required this.now,
    required this.date,
  });

  final List<Activity> activities;
  final DateTime now;
  final DateTime date;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = this.now;
    final date = this.date;
    final activities = this.activities;
    final is24h = ref.watch(
      settingsProvider.select((s) => s.valueOrNull?.is24hTime ?? false),
    );
    final half = halfOfNow(now);
    final nowMinOfHalf = minuteOfHalf(now);
    final isToday = dateOnly(date) == dateOnly(now);
    final futureDate = dateOnly(date).isAfter(dateOnly(now));

    Activity? currentActivity;
    Activity? nextActivity;

    if (isToday) {
      for (final a in activities) {
        if (a.ampmHalf == half &&
            nowMinOfHalf >= a.startMinute &&
            nowMinOfHalf < a.endMinute) {
          currentActivity = a;
          break;
        }
      }
    }

    if (isToday || futureDate) {
      final upcoming =
          activities.where((a) {
            if (a.isCompleted) return false;
            if (futureDate) return true;
            if (a.ampmHalf == half) return a.startMinute > nowMinOfHalf;
            return half == AmPmHalf.am && a.ampmHalf == AmPmHalf.pm;
          }).toList()..sort((a, b) {
            final halfOrder = a.ampmHalf.index.compareTo(b.ampmHalf.index);
            return halfOrder != 0
                ? halfOrder
                : a.startMinute.compareTo(b.startMinute);
          });

      if (upcoming.isNotEmpty) nextActivity = upcoming.first;
    }

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 620),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: BookpaperPalette.card.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Row 1: Current Focus & Next Item
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Left: Current State
              Expanded(
                child: currentActivity != null
                    ? _buildCurrentFocusPill(currentActivity, nowMinOfHalf)
                    : _buildAgendaPill(nextActivity, is24h),
              ),

              const SizedBox(width: 12),

              // Start the current activity or open the day planner.
              if (currentActivity != null)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Color(
                      currentActivity.colorValue,
                    ).withValues(alpha: 0.2),
                    foregroundColor: Color(currentActivity.colorValue),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: Color(
                          currentActivity.colorValue,
                        ).withValues(alpha: 0.5),
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.play_circle_fill_rounded, size: 18),
                  label: const Text(
                    'Mulai Fokus',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    Navigator.of(context).push(
                      PageRouteBuilder(
                        pageBuilder: (_, __, ___) => FocusSessionView(
                          activity: currentActivity!,
                          onClose: () => Navigator.of(context).pop(),
                        ),
                        transitionsBuilder: (_, a, __, c) =>
                            FadeTransition(opacity: a, child: c),
                      ),
                    );
                  },
                )
              else
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: BookpaperPalette.accent,
                    foregroundColor: BookpaperPalette.bg,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text(
                    'Tambah kegiatan',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  onPressed: () async {
                    HapticFeedback.selectionClick();
                    final start = snap5(minuteOfHalf(now)).clamp(0, 715);
                    final createdAt = DateTime.now();
                    final activity = Activity()
                      ..title = ''
                      ..startMinute = start
                      ..endMinute = (start + 30).clamp(start + 5, 720)
                      ..ampmHalf = halfOfNow(now)
                      ..date = date
                      ..colorValue = BookpaperPalette.accent.toARGB32()
                      ..description = ''
                      ..recurrence = 'none'
                      ..createdAt = createdAt
                      ..updatedAt = createdAt;
                    await showActivityDetailSheet(
                      context,
                      activity: activity,
                      mode: DetailMode.create,
                    );
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCurrentFocusPill(Activity a, int nowMin) {
    final remainingMins = (a.endMinute - nowMin).clamp(0, 720);
    final color = Color(a.colorValue);

    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.18),
            shape: BoxShape.circle,
            border: Border.all(color: color.withValues(alpha: 0.4)),
          ),
          alignment: Alignment.center,
          child: ActivityIcon(iconKey: a.iconKey, size: 18, color: color),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                a.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: BookpaperPalette.text,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Fokus Sekarang • ${remainingMins}m tersisa',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAgendaPill(Activity? next, bool is24h) {
    return Row(
      children: [
        const Icon(
          Icons.schedule_rounded,
          size: 22,
          color: BookpaperPalette.accent,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Agenda',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: BookpaperPalette.text,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                next != null
                    ? 'Berikutnya ${formatMinuteOfHalf(next.startMinute, next.ampmHalf, is24h: is24h)} · ${next.title}'
                    : 'Belum ada kegiatan terjadwal',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: BookpaperPalette.textDim,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
