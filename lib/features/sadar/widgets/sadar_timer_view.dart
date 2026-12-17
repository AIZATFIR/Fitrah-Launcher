import 'dart:io' show Platform;
import '../../../core/theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../widgets/activity_icon.dart';
import '../../../models/habit.dart';
import '../../../providers/sadar_providers.dart';
import '../../../services/sadar_timer_engine.dart';
import 'web_floating_timer_overlay.dart';
import '../../launcher/services/screen_time_service.dart';

class SadarTimerView extends ConsumerStatefulWidget {
  const SadarTimerView({
    super.key,
    required this.habit,
    required this.onClose,
    this.goalId,
    this.goalTitle,
  });

  final Habit habit;
  final String? goalId;
  final String? goalTitle;
  final VoidCallback onClose;

  @override
  ConsumerState<SadarTimerView> createState() => _SadarTimerViewState();
}

class _SadarTimerViewState extends ConsumerState<SadarTimerView>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseCtrl;
  bool _isLoadingSession = true;
  bool _hasSessionConflict = false;
  bool _couldNotStart = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    // Enable immersive fullscreen on mobile for total focus
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat(reverse: true);

    _attachToSession();
  }

  Future<void> _attachToSession() async {
    if (mounted && !_isLoadingSession) {
      setState(() {
        _isLoadingSession = true;
        _couldNotStart = false;
        _hasSessionConflict = false;
      });
    }
    try {
      if (kIsWeb) {
        ref.read(webTimerMinimizedProvider.notifier).state = false;
      }
      final engine = ref.read(timerEngineProvider.notifier);
      final attached = await engine.start(
        widget.habit,
        goalId: widget.goalId,
        goalTitle: widget.goalTitle,
      );
      if (!mounted) return;
      setState(() {
        _isLoadingSession = false;
        _hasSessionConflict = !attached && !engine.currentState.isSavePending;
        _couldNotStart = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingSession = false;
        _couldNotStart = true;
      });
    }
  }

  Future<void> _togglePause() async {
    HapticFeedback.selectionClick();
    final messenger = ScaffoldMessenger.of(context);
    final engine = ref.read(timerEngineProvider.notifier);
    try {
      if (engine.currentState.isPaused) {
        await engine.resume();
      } else {
        await engine.pause();
      }
    } catch (_) {
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Perubahan belum tersimpan. Coba lagi.'),
          ),
        );
      }
    }
  }

  Future<void> _finish() async {
    if (_isSaving) return;
    HapticFeedback.mediumImpact();
    setState(() => _isSaving = true);
    try {
      await ref.read(timerEngineProvider.notifier).finishEarly();
      _refreshSadarSummaries();
    } catch (_) {
      // The engine keeps the session and exposes a retry action.
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _retryCompletion() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      await ref.read(timerEngineProvider.notifier).retryCompletion();
      _refreshSadarSummaries();
    } catch (_) {
      // Keep the pending state visible until the transaction succeeds.
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _refreshSadarSummaries() {
    ref.invalidate(habitsStreamProvider);
    ref.invalidate(dailyFulfillmentProvider);
    ref.invalidate(whatIRepeatProvider);
    ref.invalidate(awarenessStatsProvider);
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  String _formatTime(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  Widget _buildMessageCard({
    required IconData icon,
    required String title,
    required String message,
    required String actionLabel,
    required VoidCallback? onAction,
    bool showBackButton = true,
  }) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 420),
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: BookpaperPalette.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: BookpaperPalette.stroke),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: BookpaperPalette.accent, size: 34),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              color: BookpaperPalette.textDim,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: onAction, child: Text(actionLabel)),
          if (showBackButton) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: widget.onClose,
              child: const Text('Kembali ke Hari Ini'),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<TimerState>(timerEngineProvider, (previous, next) {
      if (next.isCompleted &&
          !next.isSavePending &&
          (previous?.isCompleted != true || previous?.isSavePending == true)) {
        _refreshSadarSummaries();
      }
    });
    final timer = ref.watch(timerEngineProvider);
    final color = Color(widget.habit.colorValue);

    return Scaffold(
      backgroundColor: BookpaperPalette.bg,
      body: SafeArea(
        child: Stack(
          children: [
            // Exit Top Left
            Positioned(
              top: 16,
              left: 20,
              child: IconButton(
                icon: const Icon(
                  kIsWeb ? Icons.remove_rounded : Icons.close_rounded,
                  color: BookpaperPalette.textDim,
                  size: 24,
                ),
                tooltip: kIsWeb && timer.isActive ? 'Kecilkan timer' : 'Keluar',
                onPressed: () {
                  HapticFeedback.selectionClick();
                  if (kIsWeb && timer.isActive) {
                    ref.read(webTimerCompactProvider.notifier).state = true;
                    ref.read(webTimerMinimizedProvider.notifier).state = true;
                  }
                  widget.onClose();
                },
              ),
            ),

            // Floating timer on desktop and Android.
            if (!kIsWeb &&
                (Platform.isAndroid ||
                    Platform.isWindows ||
                    Platform.isLinux ||
                    Platform.isMacOS) &&
                !timer.isCompleted)
              Positioned(
                top: 16,
                right: 20,
                child: IconButton(
                  icon: const Icon(
                    Icons.picture_in_picture_alt_rounded,
                    color: BookpaperPalette.textDim,
                    size: 22,
                  ),
                  tooltip: 'Tampilkan timer di atas',
                  onPressed: () async {
                    HapticFeedback.selectionClick();
                    final messenger = ScaffoldMessenger.of(context);
                    final screenTime = ScreenTimeService();
                    if (Platform.isAndroid &&
                        !await screenTime.hasOverlayAccess()) {
                      final opened = await screenTime.openOverlaySettings();
                      if (mounted) {
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              opened
                                  ? 'Izinkan tampil di atas aplikasi, lalu ketuk lagi.'
                                  : 'Izin overlay Android tidak dapat dibuka.',
                            ),
                          ),
                        );
                      }
                      return;
                    }
                    final engine = ref.read(timerEngineProvider.notifier);
                    final started = await engine.start(
                      widget.habit,
                      goalId: widget.goalId,
                      goalTitle: widget.goalTitle,
                    );
                    if (!started) {
                      if (mounted) {
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text('Sesi fokus lain masih berjalan.'),
                          ),
                        );
                      }
                      return;
                    }
                    if (Platform.isAndroid) {
                      final shown = await engine.showAndroidFloatingTimerCue();
                      if (!shown) {
                        if (mounted) {
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('Timer mengambang belum tersedia.'),
                            ),
                          );
                        }
                        return;
                      }
                    } else {
                      await engine.makeFloatingWindow();
                    }
                    widget.onClose();
                  },
                ),
              ),

            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: _isLoadingSession
                    ? const CircularProgressIndicator()
                    : _hasSessionConflict
                    ? _buildMessageCard(
                        icon: Icons.timer_off_outlined,
                        title: 'Sesi lain masih berjalan',
                        message:
                            'Selesaikan atau jeda sesi yang aktif sebelum memulai habit ini.',
                        actionLabel: 'Kembali ke Hari Ini',
                        onAction: widget.onClose,
                        showBackButton: false,
                      )
                    : _couldNotStart
                    ? _buildMessageCard(
                        icon: Icons.cloud_off_outlined,
                        title: 'Timer belum dimulai',
                        message:
                            'Penyimpanan belum siap. Coba lagi setelah koneksi penyimpanan pulih.',
                        actionLabel: 'Coba lagi',
                        onAction: _attachToSession,
                      )
                    : timer.isSavePending
                    ? _buildMessageCard(
                        icon: Icons.sync_problem_rounded,
                        title: 'Catatan belum tersimpan',
                        message:
                            'Sesi tetap tersimpan. Coba lagi untuk memasukkan hasilnya ke riwayat.',
                        actionLabel: _isSaving
                            ? 'Menyimpan…'
                            : 'Coba simpan lagi',
                        onAction: _isSaving ? null : _retryCompletion,
                      )
                    : timer.isCompleted
                    ? _buildCompletionView(color, timer)
                    : _buildActiveTimer(color, timer),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveTimer(Color color, TimerState timer) {
    final isPaused = timer.isPaused;
    final progress = timer.progress;
    final phaseLabel = timer.isHybrid
        ? '${isPaused ? 'JEDA · ' : ''}SET ${timer.hybridCurrentSet}/${timer.hybridSetCount} · ${timer.hybridIsRest ? 'ISTIRAHAT' : 'FOKUS'}'
        : isPaused
        ? 'JEDA'
        : 'SADAR';
    final displayedSeconds = timer.isHybrid
        ? timer.hybridPhaseRemainingSeconds
        : timer.remainingSeconds;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (timer.recoveryUncertain) ...[
          Text(
            timerRecoveryNotice,
            textAlign: TextAlign.center,
            style: const TextStyle(color: BookpaperPalette.sand, height: 1.4),
          ),
          const SizedBox(height: 16),
        ],
        // Intention Badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.4)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ActivityIcon(
                iconKey: widget.habit.iconKey,
                size: 20,
                color: color,
              ),
              const SizedBox(width: 10),
              Text(
                widget.habit.name,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: color,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),
        Text(
          'Satu hal pada satu waktu. Lanjut sesuai energimu.',
          style: TextStyle(
            fontSize: 13,
            color: BookpaperPalette.textDim,
            fontWeight: FontWeight.normal,
            letterSpacing: 0.4,
          ),
        ),

        const SizedBox(height: 36),

        // Breathing Circle Dial
        AnimatedBuilder(
          animation: _pulseCtrl,
          builder: (context, child) {
            final scale = 1.0 + (_pulseCtrl.value * 0.02);
            return Transform.scale(
              scale: scale,
              child: SizedBox(
                width: 260,
                height: 260,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Background track
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: 1.0,
                        strokeWidth: 4,
                        valueColor: AlwaysStoppedAnimation(
                          BookpaperPalette.stroke.withValues(alpha: 0.3),
                        ),
                      ),
                    ),
                    // Progress arc
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 6,
                        strokeCap: StrokeCap.round,
                        valueColor: AlwaysStoppedAnimation(color),
                      ),
                    ),
                    // Digits
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _formatTime(displayedSeconds),
                          style: TextStyle(
                            fontSize: 54,
                            fontWeight: FontWeight.w300,
                            letterSpacing: -1.0,
                            color: BookpaperPalette.text,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          phaseLabel,
                          style: TextStyle(
                            fontSize: timer.isHybrid ? 9 : 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: timer.isHybrid ? 0.8 : 3.0,
                            color: isPaused ? BookpaperPalette.textDim : color,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),

        const SizedBox(height: 44),

        // Controls
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 14,
                ),
                side: const BorderSide(color: BookpaperPalette.stroke),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: Icon(
                isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                size: 20,
                color: BookpaperPalette.text,
              ),
              label: Text(
                isPaused ? 'Lanjutkan' : 'Jeda',
                style: const TextStyle(color: BookpaperPalette.text),
              ),
              onPressed: _togglePause,
            ),
            const SizedBox(width: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: color.withValues(alpha: 0.2),
                foregroundColor: color,
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: color.withValues(alpha: 0.5)),
                ),
              ),
              icon: const Icon(Icons.check_rounded, size: 20),
              label: Text(
                _isSaving ? 'Menyimpan…' : 'Selesai',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              onPressed: _finish,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCompletionView(Color color, TimerState timer) {
    final completionSummary = timer.isHybrid
        ? 'Selesai ${timer.hybridCompletedSetCount} dari ${timer.hybridSetCount} set.\nWaktu fokus ${_formatTime(timer.hybridWorkElapsedSeconds)} dari ${_formatTime(timer.hybridSetCount * timer.hybridWorkSeconds)}; istirahat tidak dihitung sebagai fokus.'
        : 'Kamu fokus selama ${_formatTime(timer.actualDurationSeconds)} dari target ${_formatTime(timer.targetSeconds)}.';
    return Container(
      constraints: const BoxConstraints(maxWidth: 420),
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: BookpaperPalette.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: BookpaperPalette.stroke),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.check_rounded, color: color, size: 30),
          ),
          const SizedBox(height: 20),
          Text(
            widget.habit.name,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '$completionSummary\nCatatan ini sudah tersimpan.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              color: BookpaperPalette.textDim,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF22C55E).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFF22C55E).withValues(alpha: 0.4),
              ),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  size: 16,
                  color: Color(0xFF22C55E),
                ),
                SizedBox(width: 8),
                Text(
                  'Tersimpan di riwayat',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF22C55E),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: BookpaperPalette.accent,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: widget.onClose,
            child: const Text(
              'Kembali ke Hari Ini',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}
