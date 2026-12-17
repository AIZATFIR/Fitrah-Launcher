import 'dart:async';
import 'dart:io' show Platform;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

import 'core/theme.dart';
import 'data/store/focus_store.dart';
import 'data/store/store_factory.dart';
import 'data/storage_unavailable_app.dart';
import 'features/sadar/sadar_home_screen.dart';
import 'features/sadar/widgets/web_floating_timer_overlay.dart';
import 'features/launcher/widgets/goal_sync_lifecycle.dart';
import 'firebase_options.dart';
import 'providers/providers.dart';
import 'services/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  configureBundledFonts();

  const useFirebaseEmulators = bool.fromEnvironment(
    'USE_FIREBASE_EMULATORS',
    defaultValue: false,
  );
  if (kReleaseMode && useFirebaseEmulators) {
    debugPrint(
      'Firebase disabled: emulator routing cannot be requested in a release build.',
    );
  } else {
    // Initialize Firebase (if configured)
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    } catch (e) {
      debugPrint('Firebase init warning: $e');
    }

    if (!kReleaseMode && useFirebaseEmulators && Firebase.apps.isNotEmpty) {
      const emulatorHost = String.fromEnvironment(
        'FIREBASE_EMULATOR_HOST',
        defaultValue: 'localhost',
      );
      try {
        await FirebaseAuth.instance.useAuthEmulator(emulatorHost, 9099);
        FirebaseFirestore.instance.useFirestoreEmulator(emulatorHost, 8080);
        debugPrint('Firebase Auth and Firestore emulators enabled for Sadar.');
      } catch (e) {
        debugPrint('Firebase emulator setup unavailable in Sadar: $e');
      }
    }
  }

  // Initialize Desktop Window Manager
  if (!kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
    await windowManager.ensureInitialized();
    const windowOptions = WindowOptions(
      size: Size(820, 720),
      minimumSize: Size(540, 600),
      center: true,
      backgroundColor: BookpaperPalette.bg,
      title: 'Sadar — Way of Life',
    );
    await windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  late final FocusStore store;
  try {
    store = await openFocusStore();
  } catch (e) {
    debugPrint('Storage open failed: $e');
    runApp(StorageUnavailableApp(onRetry: main));
    return;
  }

  final notifier = NotificationService();
  unawaited(
    notifier.init().catchError((Object error) {
      debugPrint('NotificationService init error: $error');
    }),
  );

  runApp(
    ProviderScope(
      overrides: [
        focusStoreProvider.overrideWithValue(store),
        notificationServiceProvider.overrideWithValue(notifier),
      ],
      child: const GoalSyncLifecycle(child: SadarStandaloneApp()),
    ),
  );
}

class SadarStandaloneApp extends StatelessWidget {
  const SadarStandaloneApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sadar — Way of Life',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.light,
      theme: buildBookpaperTheme(),
      builder: (context, child) =>
          WebFloatingTimerOverlay(child: child ?? const SizedBox.shrink()),
      home: const SadarHomeScreen(),
    );
  }
}
