# Owner preview R69 — 6 December 2026

**Download:** [Focus Clock Ecosystem Owner Preview R69](../../../release_dist/Focus-Clock-Ecosystem-Owner-Preview-R69.zip)

**Individual files, install notes, and SHA-256 list:** [R69 package folder](../../../release_dist/2026-12-06-focus-clock-ecosystem-owner-preview-r69/INSTALL.txt)

## What is in this build

- Fitrah Launcher `0.6.9+8206`, carried forward from R68, including APKs for armv7, arm64, and x86_64 and its web bundle.
- Focus Clock `0.4.34+47`, freshly built from the current local source for Android, Linux x64, and Web.
- Sadar `1.5.19+4040`, freshly built from the current local source for Android, Linux x64, and Web.
- Three Linux bundles were built for Fitrah Launcher `0.6.9+8206`, Focus Clock, and Sadar. Nine APKs and three web bundles remain in the package. Windows is not refreshed.

The app source worktrees are still dirty: Focus Clock HEAD `cede5ef` had 147 changed paths, and Sadar HEAD `9025f74` had 102 changed paths at Android/Web build time. Those Android/Web builds are not reproducible from Git commits alone yet. Linux identity fixes are committed separately: Fitrah `966dd7a`, Sadar `b2ef1ab`.

## Verification completed

- `flutter analyze --no-pub` reported no issues in Focus Clock and Sadar.
- Release APK builds completed for all three Android ABIs in Focus Clock and Sadar.
- Linux x64 release builds completed for all three apps. Fitrah and Sadar Linux binary names, application IDs, and window titles now match their app identities. `ldd` found no missing shared libraries on this build machine.
- APK package IDs, version names and version codes match the manifest. All nine APKs verify with APK Signature Scheme v2 and the same preview certificate SHA-256: `b8af9d95bd72793e817c2bec78f3e1360d96456ef47db5260ed0d5a19934fe3e`.
- Focus Clock and Sadar web builds completed and deployed to their canonical production aliases. Their live `/version.json` responses report `0.4.34+47` and `1.5.19+4040` respectively.
- Individual artifact checksums and the combined archive checksum were generated; archive integrity was checked.
- Linux builds used the installed GCC toolchain because the system Clang cannot load `libLLVM.so.23.1`.
- R68 emulator evidence remains the latest Fitrah Home evidence: Fitrah retained its saved data through upgrade and remained the Android Home app on an API 36 x86_64 AVD.

## Still open

This preview is ready for owner feedback; it does not finish the ecosystem. Physical-device/OEM Home behavior, production account and cross-device sync, broader cross-app activity/session sync, live AI-provider behavior, Windows build, and multi-day real-use feedback remain unverified or incomplete. The R68 emulator sync used a synthetic account and local Firebase emulators only.

**Confirmed Web sync bug:** Sadar Web stores data in browser SQLite and exposes Habit/Reflection sync controls, but those sync services only receive Isar. `isarProvider` is null on Web. Manual sync therefore fails, while background sync catches the failure silently. Port these services and conflict review to `BrowserPersistence` before calling Sadar Web sync usable.

No test suite was run for this checkpoint.
