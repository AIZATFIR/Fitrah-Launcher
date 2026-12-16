import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/launcher_settings_provider.dart';
import '../widgets/launcher_action_feedback.dart';
import 'app_launcher_service.dart';
import 'screen_time_service.dart';

/// Applies the optional daily screen-time pause to every app-launch surface.
Future<bool> launchAppWithScreenTimeGuard({
  required BuildContext context,
  required WidgetRef ref,
  required String packageName,
  required bool isSystem,
  VoidCallback? onReturnToGoal,
}) async {
  final settings = ref.read(launcherSettingsProvider);
  final screenTime = ScreenTimeService();

  if (settings.gentleLimitEnabled && !isSystem && screenTime.supported) {
    final usage = await screenTime.today();
    if (!context.mounted) return false;

    if (usage.available &&
        usage.minutes != null &&
        usage.minutes! >= settings.dailyLimitMinutes) {
      var remaining = settings.gentleWaitSeconds;
      Timer? timer;
      await screenTime.sync(cueEnabled: false);
      bool? shouldContinue;
      try {
        if (!context.mounted) return false;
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
        onReturnToGoal?.call();
        return false;
      }
    }
  }

  if (!context.mounted) return false;
  return runLauncherAction(
    context,
    ref.read(appLauncherServiceProvider),
    (service) => service.launchApp(packageName),
  );
}

bool isSystemShortcutPackage(String packageName) {
  const emergencyPackages = {
    'com.android.dialer',
    'com.android.phone',
    'com.google.android.dialer',
    'com.android.camera',
    'com.google.android.camera2',
  };
  return packageName.startsWith('com.android.') ||
      emergencyPackages.contains(packageName);
}
