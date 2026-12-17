import 'dart:ui';
import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme.dart';
import 'core/app_identity.dart';
import 'data/store/focus_store.dart';
import 'data/store/store_factory.dart';
import 'data/storage_unavailable_app.dart';
import 'features/focusclock/focus_clock_standalone.dart';
import 'features/launcher/fitrah_launcher_shell.dart';
import 'features/launcher/widgets/goal_sync_lifecycle.dart';
import 'features/sadar/widgets/web_floating_timer_overlay.dart';
import 'firebase_options.dart';
import 'providers/providers.dart';
import 'services/notification_service.dart';
import 'services/firebase_sync_service.dart';
import 'services/focus_session_contract.dart';
import 'providers/sadar_providers.dart';

// Keep the Focus Clock deployment's widget tree independent from the launcher.
// Because this is compile-time for `build:focus`, the web bundle can omit the
// launcher Home and app drawer entirely.
const _focusClockDeployment = String.fromEnvironment('APP_MODE') == 'focus';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  configureBundledFonts();
  runApp(_LauncherBootstrap(appLinks: AppLinks()));
}

typedef _BootstrapResult = ({
  FocusStore store,
  NotificationService notifications,
  FirebaseStartupState firebaseStartupState,
  Future<void> firebaseInitialization,
});

class _LauncherBootstrap extends StatefulWidget {
  const _LauncherBootstrap({required this.appLinks});
  final AppLinks appLinks;

  @override
  State<_LauncherBootstrap> createState() => _LauncherBootstrapState();
}

class _LauncherBootstrapState extends State<_LauncherBootstrap> {
  late Future<_BootstrapResult> _startup;

  @override
  void initState() {
    super.initState();
    _startup = _open();
  }

  Future<_BootstrapResult> _open() async {
    final firebaseStartupState = FirebaseStartupState(ready: false);
    final firebaseInitialization = _initializeFirebase(firebaseStartupState);

    debugPrint('Opening Focus Clock storage');
    final storeInitialization = openFocusStore();

    final notifications = NotificationService();
    unawaited(
      notifications.init().catchError((Object error) {
        debugPrint('Notification init: $error');
      }),
    );

    final store = await storeInitialization;
    debugPrint('Focus Clock storage opened');
    debugPrint('Local launcher bootstrap ready');

    return (
      store: store,
      notifications: notifications,
      firebaseStartupState: firebaseStartupState,
      firebaseInitialization: firebaseInitialization,
    );
  }

  Future<void> _initializeFirebase(FirebaseStartupState startupState) async {
    final initializationTime = Stopwatch()..start();
    const useFirebaseEmulators = bool.fromEnvironment(
      'USE_FIREBASE_EMULATORS',
      defaultValue: false,
    );
    if (kReleaseMode && useFirebaseEmulators) {
      debugPrint(
        'Firebase disabled: emulator routing cannot be requested in a release build.',
      );
      return;
    }

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
    } catch (e) {
      debugPrint('Google account services unavailable; continuing locally: $e');
      return;
    }

    if ((kDebugMode || kProfileMode) &&
        useFirebaseEmulators &&
        Firebase.apps.isNotEmpty) {
      const emulatorHost = String.fromEnvironment(
        'FIREBASE_EMULATOR_HOST',
        defaultValue: 'localhost',
      );
      try {
        await FirebaseAuth.instance.useAuthEmulator(emulatorHost, 9099);
        FirebaseFirestore.instance.useFirestoreEmulator(emulatorHost, 8080);
        debugPrint('Firebase Auth and Firestore emulators enabled.');
      } catch (e) {
        debugPrint(
          'Firebase emulator setup unavailable; continuing locally: $e',
        );
        return;
      }
    }

    startupState.markReady();
    debugPrint(
      'Firebase services ready after ${initializationTime.elapsedMilliseconds} ms.',
    );
  }

  Future<void> _retry() async {
    setState(() => _startup = _open());
    try {
      await _startup;
    } catch (_) {
      // The FutureBuilder shows the same recovery view after a failed retry.
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_BootstrapResult>(
      future: _startup,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          debugPrint('Storage open failed: ${snapshot.error}');
          return StorageUnavailableApp(onRetry: _retry);
        }

        final result = snapshot.data;
        if (result == null) return const _StorageLoadingApp();

        return ProviderScope(
          overrides: [
            focusStoreProvider.overrideWithValue(result.store),
            notificationServiceProvider.overrideWithValue(result.notifications),
            firebaseStartupStateProvider.overrideWithValue(
              result.firebaseStartupState,
            ),
            firebaseInitializationProvider.overrideWithValue(
              result.firebaseInitialization,
            ),
          ],
          child: FitrahLauncherApp(appLinks: widget.appLinks),
        );
      },
    );
  }
}

class _StorageLoadingApp extends StatelessWidget {
  const _StorageLoadingApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: appDisplayNameForMode(initialAppMode),
      debugShowCheckedModeBanner: false,
      theme: buildBookpaperTheme(),
      home: Scaffold(
        backgroundColor: BookpaperPalette.bg,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                label: 'Membuka data lokal',
                child: SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
              SizedBox(height: 16),
              Text('Membuka ${appDisplayNameForMode(initialAppMode)}…'),
            ],
          ),
        ),
      ),
    );
  }
}

class FitrahLauncherApp extends ConsumerStatefulWidget {
  const FitrahLauncherApp({super.key, required this.appLinks});
  final AppLinks appLinks;

  @override
  ConsumerState<FitrahLauncherApp> createState() => _FitrahLauncherAppState();
}

class _FitrahLauncherAppState extends ConsumerState<FitrahLauncherApp> {
  StreamSubscription<Uri>? _linkSubscription;

  @override
  void initState() {
    super.initState();
    _linkSubscription = widget.appLinks.uriLinkStream.listen(_handleLink);
    widget.appLinks
        .getInitialLink()
        .then((uri) {
          if (uri != null) _handleLink(uri);
        })
        .catchError((Object error) {
          debugPrint('Fitrah initial link unavailable: $error');
        });
  }

  @override
  void dispose() {
    _linkSubscription?.cancel();
    super.dispose();
  }

  Future<void> _handleLink(Uri uri) async {
    final result = FocusSessionContract.parseSadarCompletedUri(uri);
    if (result == null) return;
    try {
      final recorded = await ref
          .read(sadarRepoProvider)
          .recordExternalFocusSession(result);
      if (recorded) debugPrint('Focus Clock session recorded in Fitrah.');
    } catch (error) {
      debugPrint('Could not record Focus Clock session in Fitrah: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final appMode = ref.watch(selectedAppModeProvider);
    return MaterialApp(
      title: appDisplayNameForMode(appMode),
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.light,
      theme: buildBookpaperTheme(),
      builder: (context, child) =>
          WebFloatingTimerOverlay(child: child ?? const SizedBox.shrink()),
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        dragDevices: {
          PointerDeviceKind.mouse,
          PointerDeviceKind.touch,
          PointerDeviceKind.trackpad,
          PointerDeviceKind.stylus,
        },
      ),
      home: GoalSyncLifecycle(
        child: _focusClockDeployment
            ? const FocusClockStandalone()
            : const FitrahLauncherShell(),
      ),
    );
  }
}
