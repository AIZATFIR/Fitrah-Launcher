# Focus Clock · Fitrah Launcher

Focus Clock helps you keep a meaningful goal in view, see today's plan, and begin the next activity. Fitrah Launcher brings that flow to Android Home. The current app keeps the clock face and bookpaper themes alongside the goal-first **Hari Ini** screen.

## Current app

The main navigation has three destinations:

- **Jam** — plan and review the day on the analog clock.
- **Hari Ini** — see the pinned goal, current/next action, agenda, and habits.
- **Aplikasi** — search and open installed Android apps; favorites and hidden apps are managed here.

Focus sessions, goals, schedules, habits, and backup are available in the app. From Jam's **Menu Fokus**, **Susun langkah tujuan** opens the goal companion with your pinned goal, so it can help you think through a next step. Any schedule proposal stays reviewable before it is applied. The companion needs your own AI provider and API key; its conversation is not saved in the app. Screen-time overlay and waiting features are optional and off by default.

Try [Focus Clock](https://focus-clock-web.vercel.app/), [Fitrah Launcher](https://fitrah-web-three-five.vercel.app/?app=fitrah), or [Sadar](https://sadar-web.vercel.app/). Data stays local on Android and in the browser. Login is optional; only data scopes the user approves are sent through Firebase sync. This is not a full backup. The installed-app drawer and default Home role are Android-only. Current versions are Focus Clock `0.4.32+45`, Fitrah `0.6.9+8204`, and Sadar `1.5.18+4039`.

## Try the owner preview

The current owner preview is [R65](docs/ecosystem/2026-11-03/BUILD-CHECKPOINT-2026-12-06-r65.md). Download the [Android and Web bundle](release_dist/Focus-Clock-Ecosystem-Owner-Preview-R65.zip), with all three apps for ARMv7, ARM64, and x86_64 Android, offline Web bundles, install notes, and checksums. R65 carries Fitrah `0.6.9+8204`, Focus Clock `0.4.32+45`, and Sadar `1.5.18+4039`. Native cross-app goal sync was exercised on an Android emulator with local Firebase emulators; physical-phone/OEM and production-account sync are still unverified. Sadar Web uses temporary browser memory, so it is not the only copy of your Sadar data. Windows/Linux desktop builds are not refreshed. The APKs use the stable owner-preview key, not a Play Store distribution key.

## Run from source

Requirements: Flutter 3.41.9 / Dart 3.11.5, Android SDK, and JDK 17 or newer for Android builds. The checked-in lockfile is the dependency source of truth.

```sh
git clone https://github.com/AIZATFIR/Fitrah-Launcher.git
cd Fitrah-Launcher
flutter pub get
flutter run
```

Useful release commands:

```sh
flutter build apk --release
flutter build web --release
```

The Android app ID is `com.aizatfir.fitrah_launcher` (minimum Android API 24). To make it the Home app, install and launch it, then select **Fitrah Launcher** in Android's Home app/default apps settings. You can use the app without making it the default launcher.

## Project status and license

This repository is under active development; R65 is an installable owner preview, not completion of the ecosystem. Physical-device/OEM verification, sustained daily-use review, public distribution signing, desktop refresh, production-account cross-app sync, durable Sadar Web data, and live AI provider behavior remain open. Later agent/WhatsApp/MCP milestones are also open. Track implementation gates in the [build roadmap](docs/ecosystem/2026-11-03/BUILD-ROADMAP.md).

There is currently no `LICENSE` file. Until the owner selects and adds a license, do not assume the source may be redistributed or reused under MIT or another open-source license.
