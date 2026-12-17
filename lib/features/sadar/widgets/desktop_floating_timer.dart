import 'package:flutter/material.dart';
import '../../../core/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/sadar_timer_engine.dart';

class DesktopFloatingTimer extends ConsumerStatefulWidget {
  const DesktopFloatingTimer({super.key});

  @override
  ConsumerState<DesktopFloatingTimer> createState() =>
      _DesktopFloatingTimerState();
}

class _DesktopFloatingTimerState extends ConsumerState<DesktopFloatingTimer> {
  late bool _compact;

  @override
  void initState() {
    super.initState();
    _compact = ref.read(timerEngineProvider.notifier).isFloatingCompact;
  }

  String _format(int sec) {
    final m = sec ~/ 60;
    final s = sec % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final timer = ref.watch(timerEngineProvider);
    final engine = ref.read(timerEngineProvider.notifier);

    if (_compact) {
      final remainingMinutes = (timer.remainingSeconds / 60).ceil();
      return Scaffold(
        backgroundColor: BookpaperPalette.bg,
        body: Center(
          child: Tooltip(
            message: 'Perbesar timer',
            child: Semantics(
              button: true,
              label: 'Perbesar timer, sisa $remainingMinutes menit',
              child: InkWell(
                borderRadius: BorderRadius.circular(36),
                onTap: () async {
                  if (await engine.setFloatingCompact(false) && mounted) {
                    setState(() => _compact = false);
                  }
                },
                child: Container(
                  width: 64,
                  height: 64,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: BookpaperPalette.card,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: BookpaperPalette.accent.withValues(alpha: 0.55),
                    ),
                  ),
                  child: Text(
                    '$remainingMinutes′',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: BookpaperPalette.text,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: BookpaperPalette.bg,
      body: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: BookpaperPalette.card,
          border: Border.all(
            color: BookpaperPalette.accent.withValues(alpha: 0.6),
            width: 1.5,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Title & Expand button
            Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        timer.habitName,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: BookpaperPalette.text,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (timer.goalTitleSnapshot?.trim().isNotEmpty == true)
                        Text(
                          timer.goalTitleSnapshot!,
                          style: const TextStyle(
                            fontSize: 10,
                            color: BookpaperPalette.textDim,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Kecilkan timer',
                  onPressed: () async {
                    if (await engine.setFloatingCompact(true) && mounted) {
                      setState(() => _compact = true);
                    }
                  },
                  icon: const Icon(Icons.remove_rounded, size: 18),
                  color: BookpaperPalette.textDim,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints.tightFor(
                    width: 40,
                    height: 40,
                  ),
                ),
                InkWell(
                  onTap: () => engine.restoreNormalWindow(),
                  child: const Icon(
                    Icons.open_in_full_rounded,
                    size: 14,
                    color: BookpaperPalette.textDim,
                  ),
                ),
              ],
            ),
            if (timer.recoveryUncertain) ...[
              const SizedBox(height: 4),
              const Text(
                timerRecoveryNotice,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: BookpaperPalette.sand,
                  fontSize: 10,
                  height: 1.15,
                ),
              ),
            ],
            const SizedBox(height: 6),

            // Big readable timer
            Text(
              _format(timer.remainingSeconds),
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w300,
                letterSpacing: -0.5,
                color: BookpaperPalette.text,
              ),
            ),
            const SizedBox(height: 6),

            // Controls
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                InkWell(
                  onTap: () async {
                    HapticFeedback.selectionClick();
                    try {
                      if (timer.isRunning) {
                        await engine.pause();
                      } else {
                        await engine.resume();
                      }
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Perubahan belum tersimpan. Coba lagi.',
                            ),
                          ),
                        );
                      }
                    }
                  },
                  child: Icon(
                    timer.isRunning
                        ? Icons.pause_circle_filled_rounded
                        : Icons.play_circle_fill_rounded,
                    size: 26,
                    color: BookpaperPalette.accent,
                  ),
                ),
                const SizedBox(width: 16),
                InkWell(
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    engine.finishEarly();
                    engine.restoreNormalWindow();
                  },
                  child: const Icon(
                    Icons.check_circle_rounded,
                    size: 24,
                    color: Color(0xFF22C55E),
                  ),
                ),
                const SizedBox(width: 16),
                InkWell(
                  onTap: () async {
                    HapticFeedback.selectionClick();
                    try {
                      await engine.cancel();
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Sesi belum bisa dihapus. Coba lagi.',
                            ),
                          ),
                        );
                      }
                    }
                  },
                  child: const Icon(
                    Icons.stop_circle_outlined,
                    size: 24,
                    color: BookpaperPalette.textDim,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
