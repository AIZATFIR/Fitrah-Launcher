import 'app_preferences_sheet.dart';
import 'launcher_action_feedback.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/theme.dart';
import '../providers/launcher_settings_provider.dart';
import '../services/app_launcher_service.dart';
import '../services/screen_time_service.dart';
import 'app_icon_widget.dart';
import 'fitrah_settings_screen.dart';
import 'niagara_wave_scrubber.dart';

/// Bookpaper app drawer with warm ink, quiet surfaces, and familiar app icons.
class MinimalistAppDrawer extends ConsumerStatefulWidget {
  const MinimalistAppDrawer({
    super.key,
    this.isActive = false,
    this.onBackToHome,
  });

  final bool isActive;
  final VoidCallback? onBackToHome;

  @override
  ConsumerState<MinimalistAppDrawer> createState() =>
      _MinimalistAppDrawerState();
}

class _MinimalistAppDrawerState extends ConsumerState<MinimalistAppDrawer> {
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final ScrollController _scrollCtrl = ScrollController();
  final Map<String, GlobalKey> _letterKeys = {};

  String _searchQuery = '';
  bool _isSearchOpen = false;
  bool _isScrubbing = false;
  String? _scrubLetter;
  Timer? _clockTicker;
  int _focusRevision = 0;

  static const List<String> _alphabet = [
    '☆',
    '#',
    'A',
    'B',
    'C',
    'D',
    'E',
    'F',
    'G',
    'H',
    'I',
    'J',
    'K',
    'L',
    'M',
    'N',
    'O',
    'P',
    'Q',
    'R',
    'S',
    'T',
    'U',
    'V',
    'W',
    'X',
    'Y',
    'Z',
    '○',
  ];

  @override
  void initState() {
    super.initState();
    for (final l in _alphabet) {
      _letterKeys[l] = GlobalKey();
    }
    // Update time every 15 seconds to keep clock fresh
    _clockTicker = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });

    if (widget.isActive) {
      _checkAutoFocus();
    }
  }

  @override
  void didUpdateWidget(covariant MinimalistAppDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive) {
      _checkAutoFocus();
    } else if (oldWidget.isActive && !widget.isActive) {
      _focusRevision++;
      _searchFocusNode.unfocus();
    }
  }

  Future<void> _checkAutoFocus() async {
    final revision = ++_focusRevision;
    final notifier = ref.read(launcherSettingsProvider.notifier);
    await notifier.hydration;
    if (!mounted ||
        revision != _focusRevision ||
        !widget.isActive ||
        !notifier.isLoaded ||
        !ref.read(launcherSettingsProvider).autoFocusSearch ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          revision != _focusRevision ||
          !widget.isActive ||
          !ref.read(launcherSettingsProvider).autoFocusSearch ||
          !(ModalRoute.of(context)?.isCurrent ?? true)) {
        return;
      }
      setState(() => _isSearchOpen = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            revision == _focusRevision &&
            widget.isActive &&
            ref.read(launcherSettingsProvider).autoFocusSearch &&
            (ModalRoute.of(context)?.isCurrent ?? true)) {
          _searchFocusNode.requestFocus();
        }
      });
    });
  }

  @override
  void dispose() {
    _focusRevision++;
    _clockTicker?.cancel();
    _searchCtrl.dispose();
    _searchFocusNode.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  int _navigationRevision = 0;

  String _nearestAvailableLetter(String letter) {
    final apps = ref.read(installedAppsFutureProvider).valueOrNull ?? [];
    final hidden = ref.read(hiddenPackagesProvider);
    final favorites = ref.read(favoritePackagesProvider);
    final available = <String>{
      for (final app in apps)
        if (!hidden.contains(app.packageName)) app.firstLetter,
      if (apps.any(
        (app) =>
            !hidden.contains(app.packageName) &&
            favorites.contains(app.packageName),
      ))
        '☆',
      if (apps.any((app) => !hidden.contains(app.packageName))) '○',
    };
    if (available.isEmpty || available.contains(letter)) return letter;

    final target = _alphabet.indexOf(letter);
    if (target < 0) return letter;
    return available.reduce((closest, candidate) {
      final closestIndex = _alphabet.indexOf(closest);
      final candidateIndex = _alphabet.indexOf(candidate);
      return (candidateIndex - target).abs() < (closestIndex - target).abs()
          ? candidate
          : closest;
    });
  }

  Future<void> _scrollToLetter(String letter) async {
    final revision = ++_navigationRevision;
    if (!_scrollCtrl.hasClients) return;
    if (letter == '☆' || letter == '○') {
      await _scrollCtrl.animateTo(
        letter == '☆' ? 0 : _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
      return;
    }
    final hidden = ref.read(hiddenPackagesProvider);
    final apps = ref.read(installedAppsFutureProvider).valueOrNull ?? [];
    if (!apps.any(
      (app) => !hidden.contains(app.packageName) && app.firstLetter == letter,
    )) {
      return;
    }
    // Walk overlapping viewports until the real header is laid out. This is
    // bounded by the installed list size and cancelled by the next selection.
    _scrollCtrl.jumpTo(0);
    for (var step = 0; step < apps.length * 2 + 4; step++) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted ||
          revision != _navigationRevision ||
          !_scrollCtrl.hasClients ||
          _isSearchOpen) {
        return;
      }
      final target = _letterKeys[letter]?.currentContext;
      if (target != null && target.mounted) {
        await Scrollable.ensureVisible(
          target,
          alignment: 0,
          duration: const Duration(milliseconds: 150),
        );
        return;
      }
      final position = _scrollCtrl.position;
      final next = (position.pixels + position.viewportDimension * .75).clamp(
        0.0,
        position.maxScrollExtent,
      );
      if (next == position.pixels) return;
      _scrollCtrl.jumpTo(next);
    }
  }

  void _launchApp(InstalledApp app) {
    HapticFeedback.lightImpact();
    _launchAfterScreenTimeCheck(app);
  }

  Future<void> _launchAfterScreenTimeCheck(InstalledApp app) async {
    final settings = ref.read(launcherSettingsProvider);
    final screenTime = ScreenTimeService();
    if (settings.gentleLimitEnabled && !app.isSystem && screenTime.supported) {
      final usage = await screenTime.today();
      if (!mounted) return;
      if (usage.available &&
          usage.minutes != null &&
          usage.minutes! >= settings.dailyLimitMinutes) {
        var remaining = settings.gentleWaitSeconds;
        Timer? timer;
        // Android draws this overlay above Flutter dialogs, so suspend it for
        // the limit prompt and restore the user's opt-in in every exit path.
        await screenTime.sync(cueEnabled: false);
        bool? shouldContinue;
        try {
          if (!mounted) return;
          shouldContinue = await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (dialogContext) => StatefulBuilder(
              builder: (context, refresh) {
                timer ??= Timer.periodic(const Duration(seconds: 1), (tick) {
                  if (remaining <= 1) {
                    tick.cancel();
                    refresh(() => remaining = 0);
                  } else {
                    refresh(() => remaining--);
                  }
                });
                return AlertDialog(
                  title: const Text('Saatnya melihat tujuan'),
                  content: Text(
                    'Hari ini sudah ${usage.minutes} menit. Ambil jeda singkat sebelum membuka aplikasi berikutnya.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () {
                        timer?.cancel();
                        Navigator.pop(dialogContext, false);
                      },
                      child: const Text('Lihat tujuan'),
                    ),
                    FilledButton(
                      onPressed: remaining == 0
                          ? () {
                              timer?.cancel();
                              Navigator.pop(dialogContext, true);
                            }
                          : null,
                      child: Text(
                        remaining == 0
                            ? 'Lanjutkan'
                            : 'Lanjut setelah $remaining dtk',
                      ),
                    ),
                  ],
                );
              },
            ),
          );
        } finally {
          timer?.cancel();
          await screenTime.sync(cueEnabled: settings.screenTimeCueEnabled);
        }
        if (shouldContinue != true) {
          widget.onBackToHome?.call();
          return;
        }
      }
    }
    if (!mounted) return;
    runLauncherAction(
      context,
      ref.read(appLauncherServiceProvider),
      (service) => service.launchApp(app.packageName),
    );
  }

  void _showAppOptions(InstalledApp app) {
    showAppPreferences(context, app);
  }

  String _formatHeaderDate(DateTime dt) {
    const days = [
      'Senin',
      'Selasa',
      'Rabu',
      'Kamis',
      'Jumat',
      'Sabtu',
      'Minggu',
    ];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final dayName = days[dt.weekday - 1];
    final monthName = months[dt.month - 1];
    return '$dayName, ${dt.day} $monthName';
  }

  @override
  Widget build(BuildContext context) {
    final appsAsync = ref.watch(installedAppsFutureProvider);
    final favorites = ref.watch(favoritePackagesProvider);
    final hidden = ref.watch(hiddenPackagesProvider);
    ref.watch(launcherSettingsProvider);
    ref.listen(launcherSettingsProvider, (previous, next) {
      if (previous?.autoFocusSearch != next.autoFocusSearch) {
        _focusRevision++;
        if (next.autoFocusSearch && widget.isActive) _checkAutoFocus();
      }
    });
    final preferences = ref.read(launcherSettingsProvider.notifier);

    return PopScope(
      canPop: !_isSearchOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isSearchOpen) {
          setState(() {
            _isSearchOpen = false;
            _searchQuery = '';
          });
          _searchFocusNode.unfocus();
        }
      },
      child: Scaffold(
        backgroundColor: BookpaperPalette.bg,
        body: SafeArea(
          child: Stack(
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 580),
                  child: Column(
                    children: [
                      // Search Bar when Search Mode is Open
                      if (_isSearchOpen)
                        Container(
                          height: 48,
                          margin: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                          decoration: BoxDecoration(
                            color: BookpaperPalette.card,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: BookpaperPalette.stroke),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.search_rounded,
                                size: 20,
                                color: BookpaperPalette.accent,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  controller: _searchCtrl,
                                  focusNode: _searchFocusNode,
                                  onChanged: (val) => setState(
                                    () =>
                                        _searchQuery = val.trim().toLowerCase(),
                                  ),
                                  style: GoogleFonts.outfit(
                                    fontSize: 15,
                                    color: BookpaperPalette.text,
                                  ),
                                  decoration: const InputDecoration(
                                    hintText: 'Cari aplikasi',
                                    hintStyle: TextStyle(
                                      fontSize: 15,
                                      color: BookpaperPalette.textDim,
                                    ),
                                    border: InputBorder.none,
                                    isDense: true,
                                  ),
                                ),
                              ),
                              if (_searchQuery.isNotEmpty)
                                GestureDetector(
                                  onTap: () {
                                    _searchCtrl.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                  child: const Icon(
                                    Icons.clear_rounded,
                                    size: 18,
                                    color: BookpaperPalette.textDim,
                                  ),
                                )
                              else
                                GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      _isSearchOpen = false;
                                      _searchQuery = '';
                                    });
                                    _searchFocusNode.unfocus();
                                  },
                                  child: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: BookpaperPalette.textDim,
                                  ),
                                ),
                            ],
                          ),
                        ),

                      // Main List
                      Expanded(
                        child: !preferences.isLoaded
                            ? ListView(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  4,
                                  44,
                                  90,
                                ),
                                children: [
                                  _buildClockHeader(),
                                  Padding(
                                    padding: const EdgeInsets.all(18),
                                    child: Text(
                                      preferences.loadFailed
                                          ? 'Gagal memuat preferensi.'
                                          : 'Memuat preferensi…',
                                      style: const TextStyle(
                                        color: BookpaperPalette.textDim,
                                      ),
                                    ),
                                  ),
                                  if (preferences.loadFailed)
                                    TextButton(
                                      style: TextButton.styleFrom(
                                        minimumSize: const Size(48, 48),
                                      ),
                                      onPressed: preferences.reload,
                                      child: const Text('Coba lagi'),
                                    ),
                                  _buildFooterSection(),
                                ],
                              )
                            : appsAsync.when(
                                skipLoadingOnRefresh: false,
                                data: (allApps) {
                                  final visible =
                                      {
                                        for (final app in allApps)
                                          if (!hidden.contains(app.packageName))
                                            app.packageName: app,
                                      }.values.toList()..sort((a, b) {
                                        final section = a.firstLetter.compareTo(
                                          b.firstLetter,
                                        );
                                        return section != 0
                                            ? section
                                            : a.appName.toLowerCase().compareTo(
                                                b.appName.toLowerCase(),
                                              );
                                      });
                                  final filtered = visible
                                      .where(
                                        (app) =>
                                            app.appName.toLowerCase().contains(
                                              _searchQuery,
                                            ) &&
                                            (_scrubLetter == null ||
                                                _scrubLetter == '○' ||
                                                (_scrubLetter == '☆'
                                                    ? favorites.contains(
                                                        app.packageName,
                                                      )
                                                    : app.firstLetter ==
                                                          _scrubLetter)) &&
                                            (_scrubLetter != null ||
                                                _isSearchOpen ||
                                                _searchQuery.isNotEmpty ||
                                                !favorites.contains(
                                                  app.packageName,
                                                )),
                                      )
                                      .toList();
                                  final shortcuts = visible
                                      .where(
                                        (a) =>
                                            favorites.contains(a.packageName),
                                      )
                                      .toList();
                                  if (filtered.isEmpty &&
                                      (shortcuts.isEmpty ||
                                          _scrubLetter != null)) {
                                    return ListView(
                                      padding: const EdgeInsets.all(24),
                                      children: [
                                        if (!_isSearchOpen &&
                                            _scrubLetter == null)
                                          _buildClockHeader(),
                                        Text(
                                          _scrubLetter != null
                                              ? 'Tidak ada aplikasi di bagian ini.'
                                              : _searchQuery.isNotEmpty
                                              ? 'Tidak ada aplikasi yang cocok dengan pencarian.'
                                              : allApps.isEmpty
                                              ? 'Tidak ada aplikasi terpasang yang dapat dibuka.'
                                              : 'Semua aplikasi disembunyikan.',
                                          style: const TextStyle(
                                            color: BookpaperPalette.textDim,
                                          ),
                                        ),
                                      ],
                                    );
                                  }

                                  return ListView.builder(
                                    controller: _scrollCtrl,
                                    physics: const BouncingScrollPhysics(),
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      4,
                                      48,
                                      90,
                                    ),
                                    itemCount:
                                        filtered.length +
                                        (_isSearchOpen || _scrubLetter != null
                                            ? 0
                                            : 2), // Header + Apps + Footer
                                    itemBuilder: (context, index) {
                                      // In normal mode, index 0 is Clock/Date Header
                                      if (!_isSearchOpen &&
                                          _scrubLetter == null &&
                                          index == 0) {
                                        return Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            _buildClockHeader(),
                                            if (shortcuts.isNotEmpty) ...[
                                              const Padding(
                                                padding: EdgeInsets.all(18),
                                                child: Text(
                                                  'Favorit',
                                                  style: TextStyle(
                                                    color:
                                                        BookpaperPalette.accent,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                              for (final app in shortcuts)
                                                _buildAppRow(app, isFav: true),
                                            ],
                                          ],
                                        );
                                      }

                                      // Bottom Footer section (Niagara Launcher settings etc.)
                                      final appIndex =
                                          _isSearchOpen || _scrubLetter != null
                                          ? index
                                          : index - 1;
                                      if (!_isSearchOpen &&
                                          _scrubLetter == null &&
                                          appIndex == filtered.length) {
                                        return _buildFooterSection();
                                      }

                                      final app = filtered[appIndex];
                                      final isFirstOfLetter =
                                          appIndex == 0 ||
                                          filtered[appIndex - 1].firstLetter !=
                                              app.firstLetter;

                                      final rowWidget = _buildAppRow(
                                        app,
                                        isFav: favorites.contains(
                                          app.packageName,
                                        ),
                                      );

                                      if (isFirstOfLetter &&
                                          _searchQuery.isEmpty) {
                                        return Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Padding(
                                              key: _letterKeys[app.firstLetter],
                                              padding: const EdgeInsets.only(
                                                left: 18,
                                                top: 20,
                                                bottom: 6,
                                              ),
                                              child: Text(
                                                app.firstLetter,
                                                style: const TextStyle(
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.w700,
                                                  color:
                                                      BookpaperPalette.accent,
                                                ),
                                              ),
                                            ),
                                            rowWidget,
                                          ],
                                        );
                                      }
                                      return rowWidget;
                                    },
                                  );
                                },
                                loading: () => const Center(
                                  child: CircularProgressIndicator(
                                    color: BookpaperPalette.accent,
                                  ),
                                ),
                                error: (e, _) =>
                                    LauncherAppListFailure(error: e),
                              ),
                      ),
                    ],
                  ),
                ),
              ),

              // Alphabet Wave Scrubber Bar (Stable fixed width)
              if (!_isSearchOpen)
                Positioned(
                  right: 0,
                  top: 60,
                  // Keep the final index marker above the floating search action.
                  bottom: 84,
                  width: 48,
                  child: NiagaraWaveScrubber(
                    alphabet: _alphabet,
                    selectedLetter: _scrubLetter ?? '',
                    onLetterSelected: (letter) {
                      if (_isScrubbing) {
                        final selectionRevision = ++_navigationRevision;
                        final availableLetter = _nearestAvailableLetter(letter);
                        if (availableLetter != '○' && _scrollCtrl.hasClients) {
                          _scrollCtrl.jumpTo(0);
                        }
                        setState(() => _scrubLetter = availableLetter);
                        if (availableLetter == '○') {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted &&
                                selectionRevision == _navigationRevision &&
                                _isScrubbing &&
                                _scrubLetter == availableLetter) {
                              _scrollToLetter(availableLetter);
                            }
                          });
                        }
                      } else {
                        _scrollToLetter(_nearestAvailableLetter(letter));
                      }
                    },
                    onScrubStart: () {
                      _navigationRevision++;
                      setState(() {
                        _isScrubbing = true;
                        _scrubLetter = null;
                      });
                    },
                    onScrubEnd: () {
                      final selectedLetter = _scrubLetter;
                      final releaseRevision = ++_navigationRevision;
                      setState(() {
                        _isScrubbing = false;
                        _scrubLetter = null;
                      });
                      if (selectedLetter != null) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted &&
                              releaseRevision == _navigationRevision) {
                            _scrollToLetter(selectedLetter);
                          }
                        });
                      }
                    },
                  ),
                ),

              // Bookpaper search action at Bottom Right
              if (!_isSearchOpen)
                Positioned(
                  right: 22,
                  bottom: 24,
                  child: GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      setState(() => _isSearchOpen = true);
                      _searchFocusNode.requestFocus();
                    },
                    child: Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: BookpaperPalette.accent,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.4),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.search_rounded,
                          color: Color(0xFF2A2115),
                          size: 24,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildClockHeader() {
    final now = DateTime.now();
    final hourStr = now.hour.toString().padLeft(2, '0');
    final minStr = now.minute.toString().padLeft(2, '0');
    final timeStr = '$hourStr:$minStr';
    final dateStr = _formatHeaderDate(now);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => runLauncherAction(
                    context,
                    ref.read(appLauncherServiceProvider),
                    (service) => service.launchClock(),
                  ),
                  onLongPress: () {
                    HapticFeedback.mediumImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const FitrahSettingsScreen(),
                      ),
                    );
                  },
                  child: Text(
                    timeStr,
                    style: GoogleFonts.outfit(
                      fontSize: 32,
                      fontWeight: FontWeight.w300,
                      color: BookpaperPalette.text,
                      letterSpacing: -0.6,
                      height: 1.1,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Aplikasi tersembunyi',
                onPressed: () => showHiddenApps(context),
                icon: const Icon(Icons.visibility_off_outlined),
                color: BookpaperPalette.textDim,
              ),
            ],
          ),
          const SizedBox(height: 2),
          GestureDetector(
            onTap: () => runLauncherAction(
              context,
              ref.read(appLauncherServiceProvider),
              (service) => service.launchCalendar(),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  dateStr,
                  style: GoogleFonts.outfit(
                    fontSize: 16,
                    fontWeight: FontWeight.w400,
                    color: BookpaperPalette.textDim,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppRow(InstalledApp app, {bool isFav = false}) {
    return RepaintBoundary(
      child: InkWell(
        onTap: () => _launchApp(app),
        onLongPress: () => _showAppOptions(app),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 34),
            child: Row(
              children: [
                if (ref.read(launcherSettingsProvider).showAppIcons) ...[
                  AppIconWidget(
                    packageName: app.packageName,
                    appName: app.appName,
                    size: 44,
                  ),
                  const SizedBox(width: 16),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        app.appName,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.outfit(
                          fontSize: 16,
                          fontWeight: FontWeight.w400,
                          color: BookpaperPalette.text,
                          letterSpacing: 0,
                        ),
                      ),
                      if (_isSearchOpen) ...[
                        const SizedBox(height: 1),
                        Text(
                          isFav ? 'Favorit' : app.packageName,
                          style: GoogleFonts.outfit(
                            fontSize: 11,
                            color: BookpaperPalette.textDim,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFooterSection() {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(left: 18, bottom: 8),
            child: Text(
              'Fitrah Launcher',
              style: GoogleFonts.outfit(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: BookpaperPalette.text,
              ),
            ),
          ),
          InkWell(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const FitrahSettingsScreen()),
              );
            },
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: BookpaperPalette.cardHigh,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.settings_outlined,
                      color: BookpaperPalette.accent,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      'Pengaturan Launcher',
                      style: GoogleFonts.outfit(
                        fontSize: 15,
                        fontWeight: FontWeight.w400,
                        color: BookpaperPalette.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
