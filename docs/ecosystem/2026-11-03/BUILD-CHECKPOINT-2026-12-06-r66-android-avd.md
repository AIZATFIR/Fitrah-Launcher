# Android Home follow-up — Fitrah R66 (0.6.9+8205)

**Environment:** Android 36 x86_64 AVD `FitrahV8153Smoke`.
**Package:** `com.aizatfir.fitrah_launcher`, version code `12205`, version name `0.6.9`.
**Install path:** Upgrade from the previously installed 0.6.9+8202 APK, preserving app data.

## Verified

- APK upgrade succeeded. Fitrah remained the selected Android HOME app; pressing Home opened the launcher.
- Existing goal and task data remained after upgrade.
- The goal editor's optional “Kenapa ini penting bagimu?” field accepted text, displayed it under the goal, and retained it after force-stop and relaunch. The temporary QA text was then cleared.
- A daily task could be selected from Home. The Home action cue showed the task, its associated goal, and “Mulai fokus · 25 mnt”.
- Starting focus opened the timer for the selected task. After force-stop and relaunch, Home showed “Fokus berjalan” and offered “Buka sesi”; reopening restored the running timer.
- Ending the timer returned Home to its idle state and recorded 43 seconds of focus for the day.
- No crash, Flutter error, or ANR was observed during this flow. The first screenshot immediately after launch showed wallpaper while Flutter was still drawing; waiting for startup produced the normal launcher UI.

## Limits

This is an emulator check, not a physical-device/OEM launcher check. It does not establish behavior across vendor battery restrictions, lock-screen variants, or notification settings. No automated test suite was run for this checkpoint.
