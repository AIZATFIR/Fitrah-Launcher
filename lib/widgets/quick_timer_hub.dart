import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../core/time_math.dart';
import '../models/activity.dart';
import '../models/timer_session.dart';
import '../providers/providers.dart';
import '../services/sadar_timer_engine.dart';

class QuickTimerHub extends ConsumerStatefulWidget {
  const QuickTimerHub({super.key});

  @override
  ConsumerState<QuickTimerHub> createState() => _QuickTimerHubState();
}

class _QuickTimerHubState extends ConsumerState<QuickTimerHub> {
  final TextEditingController _titleCtrl = TextEditingController();
  int _selectedDuration = 25;
  static const List<int> _durations = [25, 45, 60];

  void _adjustDuration(int amount) {
    HapticFeedback.selectionClick();
    setState(
      () => _selectedDuration = (_selectedDuration + amount)
          .clamp(5, 180)
          .toInt(),
    );
  }

  Widget _durationChoice(int minutes) {
    final selected = _selectedDuration == minutes;
    return ChoiceChip(
      label: Text('$minutes'),
      selected: selected,
      onSelected: (_) {
        HapticFeedback.selectionClick();
        setState(() => _selectedDuration = minutes);
      },
      labelStyle: TextStyle(
        color: selected ? Colors.black : AppPalette.text,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
      ),
      backgroundColor: AppPalette.bg,
      selectedColor: AppPalette.accent,
      visualDensity: VisualDensity.compact,
      side: BorderSide(color: selected ? AppPalette.accent : AppPalette.stroke),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    );
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  Future<void> _startTimer(int minutes, {String? customTitle}) async {
    final engine = ref.read(timerEngineProvider.notifier);
    await engine.waitUntilRestored();
    if (ref.read(timerEngineProvider).isActive ||
        ref.read(timerEngineProvider).isSavePending) {
      return;
    }
    final now = DateTime.now();
    final date = dateOnly(now);
    final is24h = ref.read(settingsProvider).valueOrNull?.is24hDial ?? false;
    final half = halfOfNow(now);

    final startMinute = now.hour * 60 + now.minute;
    final endMinute = (startMinute + minutes).clamp(0, 1440);

    final start24 = is24h
        ? startMinute
        : (startMinute + (half == AmPmHalf.pm ? 720 : 0));
    final end24 = is24h
        ? endMinute
        : (endMinute + (half == AmPmHalf.pm ? 720 : 0));

    final dbHalf = toDbHalf(start24);
    final dbStart = toDbMinute(start24);
    final dbEnd = toDbEndMinute(end24, dbHalf);

    final rawTitle = customTitle?.trim();
    final title = (rawTitle != null && rawTitle.isNotEmpty)
        ? rawTitle
        : 'Fokus $minutes menit';

    final activity = Activity()
      ..title = title
      ..iconKey = 'target'
      ..startMinute = dbStart
      ..endMinute = dbEnd
      ..ampmHalf = dbHalf
      ..date = date
      ..colorValue = AppPalette.accent.toARGB32()
      ..description = 'Quick Focus Session created via Quick Input.'
      ..recurrence = 'none'
      ..createdAt = now
      ..updatedAt = now;

    final repo = ref.read(activityRepoProvider);
    int? activityId;
    var durableStart = false;
    try {
      final bool started;
      if (ref.read(focusStoreProvider)?.isDurable != true) {
        activityId = await repo.upsert(activity);
        started = await engine.startNonHabit(
          title: title,
          targetSeconds: minutes * 60,
          sourceKind: TimerSessionSourceKind.activity,
          activityId: activityId,
        );
      } else {
        started = await engine.startNonHabit(
          title: title,
          targetSeconds: minutes * 60,
          sourceKind: TimerSessionSourceKind.activity,
          activityToCreate: activity,
        );
      }
      durableStart = ref.read(focusStoreProvider)?.isDurable == true && started;
      activityId = durableStart ? engine.currentState.activityId : activityId;
      if (!started) {
        if (activityId != null) await repo.delete(activityId);
        return;
      }
      if (durableStart) {
        // The Activity and timer already committed atomically; notification
        // scheduling is a follow-up and must not roll back the live session.
        try {
          await repo.upsert(activity);
        } catch (_) {}
      }
    } catch (_) {
      if (!durableStart && activityId != null) {
        try {
          await repo.delete(activityId);
        } catch (_) {}
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Timer belum tersimpan. Coba lagi.')),
        );
      }
      return;
    }
    SystemSound.play(SystemSoundType.click);
    HapticFeedback.mediumImpact();
    const MethodChannel('fitrah_launcher/apps')
        .invokeMethod('setLockscreenFocus', {'enabled': true})
        .catchError((_) => null);

    _titleCtrl.clear();
  }

  Future<void> _stopTimer() async {
    SystemSound.play(SystemSoundType.click);
    HapticFeedback.lightImpact();
    try {
      final engine = ref.read(timerEngineProvider.notifier);
      if (ref.read(timerEngineProvider).isSavePending) {
        await engine.retryCompletion();
      } else {
        await engine.finishEarly();
      }
      const MethodChannel('fitrah_launcher/apps')
          .invokeMethod('setLockscreenFocus', {'enabled': false})
          .catchError((_) => null);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Sesi belum tersimpan. Tekan coba lagi.'),
          ),
        );
      }
    }
  }

  Future<void> _rescheduleTimer(int shiftMinutes) async {
    SystemSound.play(SystemSoundType.click);
    HapticFeedback.selectionClick();
    try {
      await ref.read(timerEngineProvider.notifier).extendBy(shiftMinutes * 60);
    } on StateError catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Durasi timer belum tersimpan.')),
        );
      }
    }
  }

  void _showRescheduleDialog() {
    final recoveryUncertain = ref.read(timerEngineProvider).recoveryUncertain;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppPalette.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.schedule_rounded,
                    color: AppPalette.accent,
                    size: 20,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Reschedule Aktivitas',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Geser atau tambahkan durasi fokus saat ini:',
                style: TextStyle(fontSize: 12, color: AppPalette.textDim),
              ),
              if (recoveryUncertain) ...[
                const SizedBox(height: 10),
                const Text(
                  'Lanjutkan sesi dulu sebelum menambah durasi.',
                  style: TextStyle(fontSize: 12, color: AppPalette.sand),
                ),
              ],
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppPalette.bg,
                      foregroundColor: AppPalette.accent,
                      side: const BorderSide(color: AppPalette.stroke),
                    ),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('+15 Menit'),
                    onPressed: recoveryUncertain
                        ? null
                        : () {
                            Navigator.pop(ctx);
                            _rescheduleTimer(15);
                          },
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppPalette.bg,
                      foregroundColor: AppPalette.accent,
                      side: const BorderSide(color: AppPalette.stroke),
                    ),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('+30 Menit'),
                    onPressed: recoveryUncertain
                        ? null
                        : () {
                            Navigator.pop(ctx);
                            _rescheduleTimer(30);
                          },
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppPalette.bg,
                      foregroundColor: AppPalette.accent,
                      side: const BorderSide(color: AppPalette.stroke),
                    ),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('+60 Menit'),
                    onPressed: recoveryUncertain
                        ? null
                        : () {
                            Navigator.pop(ctx);
                            _rescheduleTimer(60);
                          },
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(timerEngineProvider);
    final title = session.habitName;
    final totalSecs = session.targetSeconds;
    final isPaused = session.isPaused;

    if (session.restoreError != null) {
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppPalette.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppPalette.stroke),
        ),
        child: Text(
          session.restoreError!,
          style: const TextStyle(color: AppPalette.textDim, fontSize: 13),
        ),
      );
    }

    // ACTIVE ONGOING TIMER STATE
    if (session.isActive) {
      final remainingSecs = session.remainingSeconds;

      if (remainingSecs <= 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _stopTimer();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Row(
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    color: AppPalette.accent,
                  ),
                  SizedBox(width: 8),
                  Text('Sesi fokus selesai. Pekerjaan bermakna tercatat.'),
                ],
              ),
            ),
          );
        });
      }

      final mins = (remainingSecs.clamp(0, 86400) ~/ 60).toString().padLeft(
        2,
        '0',
      );
      final secs = (remainingSecs.clamp(0, 86400) % 60).toString().padLeft(
        2,
        '0',
      );
      final progress = totalSecs > 0
          ? (1.0 - (remainingSecs / totalSecs)).clamp(0.0, 1.0)
          : 0.0;

      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: AppPalette.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppPalette.stroke),
        ),
        child: Row(
          children: [
            // Active Progress Indicator
            SizedBox(
              width: 36,
              height: 36,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 3.5,
                    backgroundColor: AppPalette.accent.withValues(alpha: 0.2),
                    color: AppPalette.accent,
                  ),
                  const Center(
                    child: Icon(
                      Icons.flash_on_rounded,
                      size: 18,
                      color: AppPalette.accent,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppPalette.accent.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'Fokus berjalan',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppPalette.textDim,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '$mins:$secs tersisa',
                    style: const TextStyle(
                      color: AppPalette.accent,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
            // Reschedule Button
            IconButton(
              icon: const Icon(
                Icons.edit_calendar_rounded,
                size: 18,
                color: AppPalette.accent,
              ),
              tooltip: 'Reschedule',
              onPressed: _showRescheduleDialog,
            ),
            // Pause / Resume
            IconButton(
              icon: Icon(
                isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                size: 20,
              ),
              tooltip: isPaused ? 'Lanjutkan' : 'Jeda',
              onPressed: () {
                final engine = ref.read(timerEngineProvider.notifier);
                final messenger = ScaffoldMessenger.of(context);
                (isPaused ? engine.resume() : engine.pause()).catchError((_) {
                  if (mounted) {
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text('Perubahan timer belum tersimpan.'),
                      ),
                    );
                  }
                });
              },
            ),
            // Stop Button
            IconButton(
              icon: const Icon(
                Icons.stop_rounded,
                size: 20,
                color: AppPalette.danger,
              ),
              tooltip: 'Stop / Selesai',
              onPressed: _stopTimer,
            ),
          ],
        ),
      );
    }

    if (session.isSavePending) {
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppPalette.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppPalette.danger),
        ),
        child: Row(
          children: [
            const Icon(Icons.sync_problem_rounded, color: AppPalette.danger),
            const SizedBox(width: 10),
            Expanded(child: Text('${session.habitName} belum tersimpan')),
            TextButton(onPressed: _stopTimer, child: const Text('Coba lagi')),
          ],
        ),
      );
    }

    // Quick focus: one action, one duration choice, no required title.
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppPalette.card.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppPalette.stroke),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Text(
                'Fokus cepat',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppPalette.text,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            runSpacing: 0,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ..._durations.map(_durationChoice),
              IconButton(
                tooltip: 'Kurangi 5 menit',
                visualDensity: VisualDensity.compact,
                onPressed: () => _adjustDuration(-5),
                icon: const Icon(Icons.remove_rounded),
              ),
              Text(
                '$_selectedDuration menit',
                style: const TextStyle(
                  color: AppPalette.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              IconButton(
                tooltip: 'Tambah 5 menit',
                visualDensity: VisualDensity.compact,
                onPressed: () => _adjustDuration(5),
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          const SizedBox(height: 4),

          // Title Input & Instant Start Button
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _titleCtrl,
                  onSubmitted: (val) =>
                      _startTimer(_selectedDuration, customTitle: val),
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Yang ingin dikerjakan',
                    filled: true,
                    fillColor: AppPalette.bg,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppPalette.accent,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => _startTimer(
                  _selectedDuration,
                  customTitle: _titleCtrl.text,
                ),
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: Text(
                  'Mulai ${_selectedDuration}m',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
