# Owner preview R66 — Fitrah goal meaning

**Date:** 6 December 2026  
**Status:** Fitrah Android APKs built for three ABIs; Fitrah Web updated on its canonical production site

## Change

The Home goal editor now lets a person write why the goal matters to them. The field is optional and blank for a new goal; editing title or pin state retains any existing reason. Home already shows a saved reason beneath the pinned goal.

## Downloads and web

- [Fitrah Android + Web bundle](../../../release_dist/Focus-Clock-Fitrah-0.6.9-build8205.zip)
- [Complete ecosystem Android + Web bundle](../../../release_dist/Focus-Clock-Ecosystem-Owner-Preview-R66.zip) — Fitrah R66 plus Focus Clock `0.4.32+45` and Sadar `1.5.18+4039` carried forward unchanged from verified R65.
- Android package: `com.aizatfir.fitrah_launcher`, version `0.6.9`, build `8205`.
- APK ABI version codes: ARMv7 `9205`, ARM64 `10205`, x86_64 `12205`.
- All three APKs verify with APK signature v2. Their signer certificate matches R65, so an owner-preview install can upgrade without uninstalling and clearing app data.
- Web bundle passed `scripts/verify_web_bundle.sh` before deployment.
- Canonical production site: [Fitrah Launcher](https://fitrah-web-three-five.vercel.app/). Its `/version.json` returned HTTP 200 and `0.6.9+8205` after the prebuilt production deployment.
- SHA-256 values and install guidance are included in the bundle. Outer ZIP SHA-256: `ad8e19e4d04470d9da8ab4977b157ddf160f2e49a887e339175176731e88e52d`.
- The combined ecosystem archive contains 9 APKs and 3 Web bundles; its SHA-256 is `5b6c3bbaec97a83d23cb60db64a8a0ca3c6f2b107652d4f0800aa698e6b998b5`. Focus Clock and Sadar are R65 builds, not refreshed in R66.

## Sync evidence

Rebuilt the Fitrah browser sync harness from current source and ran it against local Auth/Firestore emulators in isolated Chromium contexts. **12/12 journeys passed**: no-consent local work, opt-in, second-device goal import, offline retry, divergent-goal conflict retention, UID pinning after revoke/account switch, focus-session transfer, task transfer, scheduled activity transfer, habit/completion transfer, daily-note privacy separation, and reflection privacy separation. Schedule replay stayed idempotent and retained the expected fields.

This harness exercises the shared repositories/coordinators in the Fitrah browser build. It does not prove standalone Focus Clock/Sadar Web transport, native activity receive, physical-device behavior, or production-account data transfer. Those remain open; E8 is not marked complete.
