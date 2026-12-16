import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/habit.dart';
import '../../../models/timer_session.dart';
import '../../../providers/providers.dart';
import '../../../providers/sadar_providers.dart';
import '../../launcher/widgets/launcher_action_feedback.dart';
import '../../launcher/services/app_launcher_service.dart';
import '../../launcher/services/screen_time_launch_guard.dart';
import '../../../services/chime_service.dart';
import '../../../services/sadar_timer_engine.dart';
import '../../../core/theme.dart';
import '../../../widgets/activity_icon.dart';

class SadarYptFocusView extends ConsumerStatefulWidget {
  const SadarYptFocusView({
    super.key,
    required this.habit,
    required this.onClose,
    this.sessionSourceKind = TimerSessionSourceKind.yptHabit,
    this.sourceIdentity,
  });

  final Habit habit;
  final VoidCallback onClose;
  final TimerSessionSourceKind sessionSourceKind;
  final String? sourceIdentity;

  @override
  ConsumerState<SadarYptFocusView> createState() => _SadarYptFocusViewState();
}

class _SadarYptFocusViewState extends ConsumerState<SadarYptFocusView> {
  bool _isStarting = true;
  bool _hasSessionConflict = false;
  bool _needsUsageAccess = false;
  bool _skipAppGuard = false;
  bool _isSaving = false;
  bool _hasChimed = false;
  String? _actionError;

  Timer? _appGuardTimer;

  // Emergency Exit Hold State
  double _holdProgress = 0.0;
  Timer? _holdTimer;

  static const MethodChannel _channel = MethodChannel('fitrah_launcher/apps');

  @override
  void initState() {
    super.initState();
    _attachSharedTimer();
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _channel
        .invokeMethod('setLockscreenFocus', {'enabled': false})
        .catchError((_) => null);
    _appGuardTimer?.cancel();
    _holdTimer?.cancel();
    super.dispose();
  }

  Future<void> _attachSharedTimer({bool skipUsageAccess = false}) async {
    if (!skipUsageAccess &&
        defaultTargetPlatform == TargetPlatform.android &&
        widget.habit.allowedPackages.isNotEmpty) {
      var usageAccessGranted = false;
      try {
        usageAccessGranted =
            await _channel.invokeMethod<bool>('checkUsageStatsPermission') ??
            false;
      } catch (_) {
        usageAccessGranted = false;
      }
      if (!usageAccessGranted) {
        if (mounted) {
          setState(() {
            _needsUsageAccess = true;
            _isStarting = false;
          });
        }
        return;
      }
    }

    try {
      final engine = ref.read(timerEngineProvider.notifier);
      final attached = widget.sessionSourceKind == TimerSessionSourceKind.preset
          ? await engine.startNonHabit(
              title: widget.habit.name,
              targetSeconds: widget.habit.target * 60,
              sourceKind: TimerSessionSourceKind.preset,
              sourceIdentity: widget.sourceIdentity,
              sourceColorValue: widget.habit.colorValue,
            )
          : await engine.startYpt(widget.habit);
      if (!mounted) return;
      final timer = ref.read(timerEngineProvider);
      setState(() {
        _hasSessionConflict =
            !attached &&
            !(timer.isSavePending &&
                timer.sourceKind == widget.sessionSourceKind &&
                timer.habitId == widget.habit.id &&
                timer.habitName == widget.habit.name);
        _isStarting = false;
      });
      if (attached) {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
        _channel
            .invokeMethod('setLockscreenFocus', {'enabled': true})
            .catchError((_) => null);
        _startAppGuard();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _actionError = 'Timer belum tersimpan: $error';
        _isStarting = false;
      });
    }
  }

  void _startAppGuard() {
    if (kIsWeb || _skipAppGuard || widget.habit.allowedPackages.isEmpty) {
      return;
    }
    _appGuardTimer?.cancel();
    _appGuardTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      final timer = ref.read(timerEngineProvider);
      if (!mounted ||
          timer.isPaused ||
          timer.isCompleted ||
          _hasSessionConflict) {
        return;
      }
      try {
        final currentFgApp = await _channel.invokeMethod<String>(
          'getForegroundApp',
        );
        if (currentFgApp != null && currentFgApp.isNotEmpty) {
          // Check if foreground app is allowed
          final allowed = widget.habit.allowedPackages;
          final isAllowed =
              allowed.contains(currentFgApp) ||
              currentFgApp == 'com.aizatfir.sadar' ||
              currentFgApp == 'com.aizatfir.focus_clock' ||
              currentFgApp.contains('launcher');

          if (!isAllowed) {
            // Bring back to Sadar with gentle haptic
            await _channel.invokeMethod('bringAppToFront');
            if (mounted) {
              HapticFeedback.lightImpact();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  backgroundColor: BookpaperPalette.card,
                  duration: const Duration(seconds: 2),
                  content: Text(
                    'Mode fokus aktif: ${widget.habit.name}',
                    style: const TextStyle(
                      color: BookpaperPalette.text,
                      fontSize: 13,
                    ),
                  ),
                ),
              );
            }
          }
        }
      } catch (_) {}
    });
  }

  Future<void> _retryUsageAccess() async {
    setState(() {
      _needsUsageAccess = false;
      _isStarting = true;
      _actionError = null;
    });
    await _attachSharedTimer();
  }

  Future<void> _openUsageAccessSettings() async {
    try {
      final opened = await _channel.invokeMethod<bool>(
        'openUsageStatsSettings',
      );
      if (!mounted || opened == true) return;
      setState(() => _actionError = 'Pengaturan Android tidak dapat dibuka.');
    } catch (_) {
      if (mounted) {
        setState(() => _actionError = 'Pengaturan Android tidak dapat dibuka.');
      }
    }
  }

  Future<void> _startWithoutAppGuard() async {
    setState(() {
      _skipAppGuard = true;
      _needsUsageAccess = false;
      _isStarting = true;
      _actionError = null;
    });
    await _attachSharedTimer(skipUsageAccess: true);
  }

  Future<void> _togglePause() async {
    HapticFeedback.selectionClick();
    final engine = ref.read(timerEngineProvider.notifier);
    try {
      if (engine.currentState.isPaused) {
        await engine.resume();
      } else {
        await engine.pause();
      }
      if (mounted) setState(() => _actionError = null);
    } catch (error) {
      if (mounted) {
        setState(() => _actionError = 'Perubahan belum tersimpan: $error');
      }
    }
  }

  Future<void> _finish() async {
    if (_isSaving) return;
    HapticFeedback.mediumImpact();
    setState(() => _isSaving = true);
    final engine = ref.read(timerEngineProvider.notifier);
    try {
      if (engine.currentState.isSavePending) {
        await engine.retryCompletion();
      } else if (engine.currentState.isCompleted) {
        widget.onClose();
        return;
      } else {
        await engine.finishEarly();
      }
      ref.invalidate(habitsStreamProvider);
      ref.invalidate(dailyFulfillmentProvider);
      ref.invalidate(whatIRepeatProvider);
      ref.invalidate(awarenessStatsProvider);
      if (mounted && !engine.currentState.isSavePending) widget.onClose();
    } catch (error) {
      if (mounted) {
        setState(() => _actionError = 'Sesi belum tersimpan: $error');
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _cancelAndClose() async {
    try {
      final engine = ref.read(timerEngineProvider.notifier);
      if (engine.currentState.isSavePending) {
        throw StateError('Sesi selesai menunggu penyimpanan.');
      }
      await engine.cancel();
      if (mounted) widget.onClose();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Sesi belum bisa dibatalkan. Coba lagi.'),
          ),
        );
      }
    }
  }

  void _startHoldExit() {
    HapticFeedback.lightImpact();
    _holdTimer?.cancel();
    _holdTimer = Timer.periodic(const Duration(milliseconds: 50), (timer) {
      setState(() {
        _holdProgress += 0.05 / 3.0; // 3 seconds to complete
        if (_holdProgress >= 1.0) {
          _holdProgress = 1.0;
          timer.cancel();
          HapticFeedback.heavyImpact();
          _cancelAndClose();
        }
      });
    });
  }

  void _cancelHoldExit() {
    _holdTimer?.cancel();
    setState(() {
      _holdProgress = 0.0;
    });
  }

  String _formatTime(int secs) {
    final m = secs ~/ 60;
    final s = secs % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final timer = ref.watch(timerEngineProvider);
    ref.listen<TimerState>(timerEngineProvider, (previous, next) {
      if (previous?.remainingSeconds != 0 && next.isOverdue && !_hasChimed) {
        _hasChimed = true;
        ChimeService().playTwingChime();
        HapticFeedback.heavyImpact();
        ref
            .read(notificationServiceProvider)
            .showNotification(
              id: widget.habit.id,
              title: 'Waktu selesai',
              body:
                  'Target "${widget.habit.name}" tercapai. Waktu ekstra tetap dihitung.',
            );
      }
    });
    final installedAppsAsync = ref.watch(installedAppsFutureProvider);

    if (_isStarting) {
      return const Scaffold(
        backgroundColor: BookpaperPalette.bg,
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (_needsUsageAccess) {
      return Scaffold(
        backgroundColor: BookpaperPalette.bg,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.shield_outlined,
                      color: BookpaperPalette.accent,
                      size: 40,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Akses penggunaan belum aktif',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: BookpaperPalette.text,
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Android memerlukan Usage Access agar Fitrah bisa membatasi aplikasi yang kamu pilih selama sesi fokus. Fitrah hanya memeriksa aplikasi aktif ketika sesi ini berjalan.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: BookpaperPalette.textDim,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _openUsageAccessSettings,
                        child: const Text('Buka pengaturan akses'),
                      ),
                    ),
                    TextButton(
                      onPressed: _retryUsageAccess,
                      child: const Text('Sudah diizinkan — coba lagi'),
                    ),
                    TextButton(
                      onPressed: _startWithoutAppGuard,
                      child: const Text('Mulai tanpa batas aplikasi'),
                    ),
                    TextButton(
                      onPressed: widget.onClose,
                      child: const Text('Kembali'),
                    ),
                    if (_actionError != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _actionError!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: BookpaperPalette.accent),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    if (_hasSessionConflict ||
        (_actionError != null &&
            !timer.isActive &&
            !timer.isSavePending &&
            !timer.isCompleted)) {
      return Scaffold(
        backgroundColor: BookpaperPalette.bg,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _actionError ??
                        timer.restoreError ??
                        'Sesi lain sedang berjalan. Selesaikan atau jeda dulu.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: BookpaperPalette.textDim),
                  ),
                  TextButton(
                    onPressed: widget.onClose,
                    child: const Text('Tutup'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: BookpaperPalette.bg,
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 16,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            // Top Bar: Habit Pill & Emergency Exit Indicator
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                // Habit badge
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: BookpaperPalette.card,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: BookpaperPalette.stroke,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      ActivityIcon(
                                        iconKey: widget.habit.iconKey,
                                        size: 18,
                                        color: BookpaperPalette.accent,
                                      ),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          widget.habit.name,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: BookpaperPalette.text,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                // YPT Tag
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: BookpaperPalette.cardHigh,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.lock_clock_rounded,
                                        color: BookpaperPalette.accent,
                                        size: 14,
                                      ),
                                      SizedBox(width: 5),
                                      Text(
                                        'MODE FOKUS',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: BookpaperPalette.accent,
                                          letterSpacing: 1.0,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),

                            // Center: remaining session time
                            Column(
                              children: [
                                if (timer.recoveryUncertain) ...[
                                  const Text(
                                    timerRecoveryNotice,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: BookpaperPalette.bookpaperText,
                                      height: 1.4,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                ],
                                Text(
                                  timer.isOverdue
                                      ? '+${_formatTime((timer.actualDurationSeconds - timer.targetSeconds).clamp(0, 999999))}'
                                      : _formatTime(
                                          timer.isHybrid
                                              ? timer
                                                    .hybridPhaseRemainingSeconds
                                              : timer.remainingSeconds,
                                        ),
                                  style: TextStyle(
                                    fontSize: 76,
                                    fontWeight: FontWeight.w800,
                                    color: timer.isOverdue
                                        ? BookpaperPalette.accent
                                        : BookpaperPalette.text,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                    letterSpacing: -2.0,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  timer.isHybrid && !timer.isOverdue
                                      ? timer.hybridRoutineComplete
                                            ? 'Semua set tercapai. Alhamdulillah.'
                                            : timer.hybridIsRest
                                            ? 'Set ${timer.hybridCurrentSet} dari ${timer.hybridSetCount} · Istirahat'
                                            : 'Set ${timer.hybridCurrentSet} dari ${timer.hybridSetCount} · Fokus'
                                      : timer.isCompleted &&
                                            !timer.isSavePending
                                      ? 'Target tercapai. Alhamdulillah.'
                                      : (timer.isPaused
                                            ? 'Sesi dijeda'
                                            : (timer.isOverdue
                                                  ? 'Waktu tambahan'
                                                  : 'Tetap fokus & sadar')),
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: timer.isOverdue
                                        ? BookpaperPalette.accent
                                        : BookpaperPalette.textDim,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),

                            // Whitelisted / Allowed Apps Bar
                            if (widget.habit.allowedPackages.isNotEmpty) ...[
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Padding(
                                    padding: EdgeInsets.only(
                                      left: 4,
                                      bottom: 8,
                                    ),
                                    child: Text(
                                      'APLIKASI YANG DAPAT DIBUKA',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: BookpaperPalette.textDim,
                                        letterSpacing: 1.2,
                                      ),
                                    ),
                                  ),
                                  installedAppsAsync.when(
                                    skipLoadingOnRefresh: false,
                                    data: (apps) {
                                      final allowed = apps
                                          .where(
                                            (a) => widget.habit.allowedPackages
                                                .contains(a.packageName),
                                          )
                                          .toList();
                                      if (allowed.isEmpty) {
                                        return const Text(
                                          'Aplikasi yang diizinkan tidak tersedia di perangkat ini. Pilihan tersimpan tetap aman.',
                                          style: TextStyle(
                                            color: BookpaperPalette.textDim,
                                          ),
                                        );
                                      }
                                      return SizedBox(
                                        height: 48,
                                        child: ListView.separated(
                                          scrollDirection: Axis.horizontal,
                                          itemCount: allowed.length,
                                          separatorBuilder: (_, __) =>
                                              const SizedBox(width: 10),
                                          itemBuilder: (ctx, idx) {
                                            final app = allowed[idx];
                                            return InkWell(
                                              onTap: () {
                                                HapticFeedback.lightImpact();
                                                launchAppWithScreenTimeGuard(
                                                  context: context,
                                                  ref: ref,
                                                  packageName: app.packageName,
                                                  isSystem: app.isSystem,
                                                );
                                              },
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 14,
                                                      vertical: 8,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: BookpaperPalette.card,
                                                  borderRadius:
                                                      BorderRadius.circular(14),
                                                  border: Border.all(
                                                    color:
                                                        BookpaperPalette.stroke,
                                                  ),
                                                ),
                                                child: Row(
                                                  children: [
                                                    const Icon(
                                                      Icons.open_in_new_rounded,
                                                      size: 14,
                                                      color: BookpaperPalette
                                                          .textDim,
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Text(
                                                      app.appName,
                                                      style: const TextStyle(
                                                        fontSize: 13,
                                                        color: BookpaperPalette
                                                            .text,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      );
                                    },
                                    loading: () => const Center(
                                      child: CircularProgressIndicator(),
                                    ),
                                    error: (e, _) =>
                                        LauncherAppListFailure(error: e),
                                  ),
                                ],
                              ),
                            ],

                            // Bottom Controls: Pause, Finish, & 3s Safety Exit
                            Column(
                              children: [
                                Row(
                                  children: [
                                    // Pause / Resume
                                    Expanded(
                                      child: InkWell(
                                        onTap: _isSaving || timer.isCompleted
                                            ? null
                                            : _togglePause,
                                        borderRadius: BorderRadius.circular(16),
                                        child: Container(
                                          constraints: const BoxConstraints(
                                            minHeight: 52,
                                          ),
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: BookpaperPalette.card,
                                            borderRadius: BorderRadius.circular(
                                              16,
                                            ),
                                            border: Border.all(
                                              color: BookpaperPalette.stroke,
                                            ),
                                          ),
                                          child: Center(
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Icon(
                                                  timer.isPaused
                                                      ? Icons.play_arrow_rounded
                                                      : Icons.pause_rounded,
                                                  color: BookpaperPalette.text,
                                                  size: 22,
                                                ),
                                                const SizedBox(width: 8),
                                                Flexible(
                                                  child: Text(
                                                    timer.isPaused
                                                        ? 'Lanjutkan'
                                                        : 'Jeda',
                                                    style: const TextStyle(
                                                      fontSize: 15,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color:
                                                          BookpaperPalette.text,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 14),

                                    // Selesai (Finish)
                                    Expanded(
                                      child: InkWell(
                                        onTap: _isSaving ? null : _finish,
                                        borderRadius: BorderRadius.circular(16),
                                        child: Container(
                                          constraints: const BoxConstraints(
                                            minHeight: 52,
                                          ),
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              colors: [
                                                BookpaperPalette.accent,
                                                BookpaperPalette.accentDim,
                                              ],
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              16,
                                            ),
                                          ),
                                          child: Center(
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Icon(
                                                  Icons.check_rounded,
                                                  color: Theme.of(
                                                    context,
                                                  ).colorScheme.onPrimary,
                                                  size: 22,
                                                ),
                                                SizedBox(width: 8),
                                                Flexible(
                                                  child: Text(
                                                    timer.isSavePending
                                                        ? 'Coba lagi'
                                                        : 'Selesai',
                                                    style: TextStyle(
                                                      fontSize: 15,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: Theme.of(
                                                        context,
                                                      ).colorScheme.onPrimary,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (_actionError != null) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    _actionError!,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: BookpaperPalette.accent,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 16),

                                // Emergency Exit (Hold 3 seconds - 100% Anti-Brick/Nyangkut Guarantee)
                                GestureDetector(
                                  onTapDown: (_) => _startHoldExit(),
                                  onTapUp: (_) => _cancelHoldExit(),
                                  onTapCancel: () => _cancelHoldExit(),
                                  child: Container(
                                    constraints: const BoxConstraints(
                                      minHeight: 48,
                                    ),
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: Colors.transparent,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: BookpaperPalette.danger
                                            .withOpacity(0.35),
                                      ),
                                    ),
                                    child: Stack(
                                      children: [
                                        // Fill progress
                                        if (_holdProgress > 0)
                                          Positioned.fill(
                                            child: FractionallySizedBox(
                                              widthFactor: _holdProgress,
                                              child: Container(
                                                decoration: BoxDecoration(
                                                  color: BookpaperPalette.danger
                                                      .withOpacity(0.3),
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                ),
                                              ),
                                            ),
                                          ),
                                        Center(
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              const Icon(
                                                Icons.shield_outlined,
                                                size: 16,
                                                color: BookpaperPalette.danger,
                                              ),
                                              const SizedBox(width: 8),
                                              Flexible(
                                                child: Text(
                                                  _holdProgress > 0
                                                      ? 'Menahan... (${((1.0 - _holdProgress) * 3).toStringAsFixed(1)}s)'
                                                      : 'Tahan 3 Detik untuk Keluar Darurat',
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w500,
                                                    color:
                                                        BookpaperPalette.danger,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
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
            ),
          ],
        ),
      ),
    );
  }
}
