# Owner preview R65 — native goal cue path

**Date:** 6 December 2026
**Status:** Android owner-preview bundle built locally; all three Web builds deployed to their canonical production domains

## Product value

The problem to solve is the gap between a direction someone chose and the next useful action that fits their real day. Focus Clock should keep that direction visible, make the day's commitments and actual time legible, and shorten the move from intention to starting. Fitrah returns the goal to the phone Home; Focus Clock turns it into a time block and a session; Sadar lets repeated practice stay visible. The app supplies a cue and a record, not a judgment about the user's worth or success.

The meaningful check is: can the user name what matters, choose a concrete action, place it in the day, begin it, and later tell what actually happened? More features, time-on-app, or timer minutes do not prove value.

## Builds

- Fitrah Launcher `0.6.9+8204`: three Android ABIs and a fresh Web build. Includes the small sign-in status correction so an old failure message clears after a successful sign-in.
- Focus Clock `0.4.32+45`: three current Android ABIs and a fresh standalone Web build.
- Sadar `1.5.18+4039`: three Android ABIs and a fresh Web build.
- Download [R65 Android + Web bundle](../../../release_dist/Focus-Clock-Ecosystem-Owner-Preview-R65.zip); outer archive checksum is in the adjacent `.sha256` file. Individual files have checksums in the release folder's `SHA256SUMS`.
- All nine APKs report the expected package/version/ABI version code and verify with APK v2 signatures. Certificate SHA-256 matches the established owner-preview certificate.
- Live `/version.json` checks returned Fitrah `0.6.9 / 8204` at `fitrah-web-three-five.vercel.app`, Focus Clock `0.4.32 / 45` at `focus-clock-web.vercel.app`, and Sadar `1.5.18 / 4039` at `sadar-web.vercel.app`.

## Native sync evidence

On an Android x86_64 emulator connected to local Firebase Auth and Firestore emulators, Fitrah created the synthetic goal `QA focus native sync`. Focus Clock and Sadar each signed into the same synthetic account, granted goal access separately, manually refreshed, and displayed the same goal. This is an emulator check only; production data was not read or written.

## Android Home upgrade check

- A local x86_64 QA build of the same source (`0.6.9+20002`, built only to
  upgrade the emulator's higher `versionCode`) installed over Fitrah
  `0.6.2+20001` without uninstalling or clearing app data. Its APK signer
  matches the R65 owner-preview certificate.
- Android still reports `com.aizatfir.fitrah_launcher` as the `HOME` role
  holder after upgrade. Sending the system Home key resumed Fitrah's
  `MainActivity`; the captured Home view retained the saved QA goal and paused
  session cue. The sampled logcat window contained no fatal exception, ANR, or
  FlutterError.
- Screenshot: [QA Home capture](../../../release_dist/2026-12-06-r65-home-qa/QA_Home_v20002.png).
  This is API 36 x86_64 AVD evidence,
  not physical-phone/OEM evidence. The QA version code is not part of the R65
  download; the owner download remains `0.6.9+8204`.

## Native schedule share attempt

- In a local-emulator debug build, created `Belajar LKS 25 menit` from the
  Home action, used **Atur waktu** to make a 09:00–09:30 block, and opted in to
  activity sync only. A local Auth Emulator account was used. The Firestore
  Emulator REST check with that account's local token found exactly one
  `activity` operation, confirming the source upload.
- Focus Clock launched on the same AVD, and its Settings exposed the separate
  activity-sync consent. The AVD went offline during a follow-up Flutter-run
  reinstall before account sign-in/consent there. Cross-app import and the
  receiving schedule display remain unverified; no claim of native schedule
  sharing completion is made.
- Safety correction: an earlier release-mode QA signup attempt did not use the
  emulator because release mode intentionally ignores emulator defines. Firebase
  production Auth rejected it because email/password sign-in is disabled; the
  synthetic account was not created. No production Firestore write was made.
  Subsequent QA used debug builds and confirmed the emulator route in the
  Flutter runner before account creation.

## Still open

- Physical phone/OEM behavior, production-account transfer, Google sign-in, and
  cross-app import of schedules, habits, sessions, or reflections remain open.
- Sadar Web uses persistent SQLite WASM through Drift, with `drift_worker.js` and `sqlite3.wasm` included in R65. A local browser walkthrough created a disposable habit, opened the same build in a fresh tab at the same origin, and confirmed the habit remained after reload; the QA record was then deleted. This verifies one local-browser persistence path only. Browser quota/eviction, other browser engines, offline reopen, backup recovery, and cross-device sync still need their own evidence.
- Live AI provider conversation and real user feedback remain to be tried. Windows/Linux desktop packages are carried forward, not rebuilt here.
- This checkpoint is an owner preview, not a Play Store release or a claim that the full ecosystem is finished.
