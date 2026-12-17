import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme.dart';
import '../../../services/sadar_timer_engine.dart';

final webTimerMinimizedProvider = StateProvider<bool>((ref) => false);
final webTimerCompactProvider = StateProvider<bool>((ref) => true);

class WebFloatingTimerOverlay extends ConsumerWidget {
  const WebFloatingTimerOverlay({super.key, required this.child});

  final Widget child;

  String _format(int seconds) {
    final minutes = seconds ~/ 60;
    final remainder = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${remainder.toString().padLeft(2, '0')}';
  }

  int _remainingMinutes(int seconds) => math.max(0, (seconds / 60).ceil());

  Future<void> _toggleTimer(
    BuildContext context,
    SadarTimerEngine engine,
    bool isRunning,
  ) async {
    try {
      if (isRunning) {
        await engine.pause();
      } else {
        await engine.resume();
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Perubahan belum tersimpan. Coba lagi.'),
          ),
        );
      }
    }
  }

  Future<void> _finishTimer(
    BuildContext context,
    SadarTimerEngine engine,
  ) async {
    try {
      await engine.finishEarly();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Timer belum selesai tersimpan. Coba lagi.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<TimerState>(timerEngineProvider, (previous, next) {
      if (!next.isActive && ref.read(webTimerMinimizedProvider)) {
        ref.read(webTimerMinimizedProvider.notifier).state = false;
      }
    });

    if (!kIsWeb) return child;

    final timer = ref.watch(timerEngineProvider);
    final minimized = ref.watch(webTimerMinimizedProvider);
    if (!timer.isActive || !minimized) return child;

    final compact = ref.watch(webTimerCompactProvider);
    final engine = ref.read(timerEngineProvider.notifier);
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        Positioned(
          right: 16,
          bottom: 16,
          child: SafeArea(
            child: compact
                ? Tooltip(
                    message:
                        '${timer.habitName}, ${_remainingMinutes(timer.remainingSeconds)} menit tersisa',
                    child: Semantics(
                      button: true,
                      label:
                          'Timer ${timer.habitName}, ${_remainingMinutes(timer.remainingSeconds)} menit tersisa. Ketuk untuk melihat tujuan dan kontrol.',
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () =>
                            ref.read(webTimerCompactProvider.notifier).state =
                                false,
                        child: Container(
                          width: 64,
                          height: 64,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: BookpaperPalette.card,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.16),
                                blurRadius: 18,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Text(
                            '${math.max(0, (timer.remainingSeconds / 60).ceil())}′',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                              color: BookpaperPalette.text,
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                : ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: math.min(
                        340,
                        MediaQuery.sizeOf(context).width - 32,
                      ),
                    ),
                    child: Material(
                      color: BookpaperPalette.card,
                      elevation: 8,
                      borderRadius: BorderRadius.circular(20),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        timer.habitName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                          color: BookpaperPalette.text,
                                        ),
                                      ),
                                      if (timer.goalTitleSnapshot
                                              ?.trim()
                                              .isNotEmpty ==
                                          true)
                                        Text(
                                          timer.goalTitleSnapshot!,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            color: BookpaperPalette.textDim,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  _format(timer.remainingSeconds),
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                    color: BookpaperPalette.text,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Kecilkan timer',
                                  onPressed: () =>
                                      ref
                                              .read(
                                                webTimerCompactProvider
                                                    .notifier,
                                              )
                                              .state =
                                          true,
                                  icon: const Icon(Icons.remove_rounded),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                TextButton.icon(
                                  onPressed: () async {
                                    await _toggleTimer(
                                      context,
                                      engine,
                                      timer.isRunning,
                                    );
                                  },
                                  icon: Icon(
                                    timer.isRunning
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                  ),
                                  label: Text(
                                    timer.isRunning ? 'Jeda' : 'Lanjut',
                                  ),
                                ),
                                const Spacer(),
                                TextButton(
                                  onPressed: () =>
                                      _finishTimer(context, engine),
                                  child: const Text('Selesai'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}
