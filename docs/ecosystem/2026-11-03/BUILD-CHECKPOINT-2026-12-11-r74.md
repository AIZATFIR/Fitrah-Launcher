# Owner preview R74 — 2026-12-11

Sadar 1.5.22+4043 adds a floating activity panel. Source checkpoint: `AIZATFIR/Sadar@fe55bf6` (pushed). Fitrah and Focus Clock artifacts are carried forward from R73.

## Delivered

- Android native foreground overlay, movable header, 48dp collapsed icon, open-app and close controls.
- Current Sadar focus session or scheduled activity, remaining time, next activity, tasks, pending habits, and notes.
- Both Sadar timer screens publish their actual local state; opening the panel does not start another timer.
- Desktop always-on-top window mode with current app route retained. Browser panel stays within the page.
- APKs: ARMv7 5043, ARM64 6043, x86_64 8043. Linux x64 and Web bundles included.
- Production: https://sadar-web.vercel.app (deployment `dpl_AA3PmhT6tTBFKm37X3XkW7i98gyK`, version endpoint 1.5.22 / 4043).

## Evidence

- Two focused widget tests passed: task date filter/route preservation/collapse, and fallback timer publish/pause/dispose.
- Android API 36 x86_64 upgrade: countdown above Fitrah HOME, moving from 19:50 to 18:58; compact 48dp icon; foreground service running; Fitrah remains HOME role holder.
- All three APK package versions, ABI and signatures verified. ZIP CRC and all bundled hashes passed.
- Linux built with GCC fallback because system clang has a missing LLVM library. Desktop window interaction has not been manually verified.

## Limits

- External Focus Clock countdown is not mirrored live in Sadar yet. Use Play Timer inside Sadar for the panel's live countdown.
- Production Firebase cross-device sync remains open. This is a usable owner checkpoint, not completion of the whole ecosystem.
- Browsers and iOS cannot overlay unrelated apps. Windows/macOS/iOS binaries not included. No physical phone available.
- Android Lint Vital excluded after repeated tool stall. Existing development signing certificate retained.

Artifacts: `/home/aizatfir/Project/Fitrah-Launcher/release_dist/Focus-Clock-Ecosystem-Owner-Preview-R74.zip` and `release_dist/2026-12-11-focus-clock-ecosystem-owner-preview-r74/`.
