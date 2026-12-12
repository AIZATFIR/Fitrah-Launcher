# Owner preview R67 — Focus Clock activity sheet

**Date:** 6 December 2026
**Status:** Focus Clock Android/Web built; canonical production Web updated

## Change

The create/edit activity sheet previously expanded to the full phone height while its controls stayed near the bottom, leaving a large empty area above the form. The sheet now shrink-wraps its content, stays aligned to the bottom edge, and keeps scrolling available when the optional details expand. The analog clock and Bookpaper colors are unchanged.

## Release

- Focus Clock `0.4.33+46`; split APKs built for ARMv7, ARM64 and x86_64. Version codes: `1046`, `2046`, `4046`.
- APK package is `com.aizatfir.focus_clock`. All three verify with APK v2 and the established preview signing certificate `b8af9d95bd72793e817c2bec78f3e1360d96456ef47db5260ed0d5a19934fe3e`.
- Web bundle built from the same source; `version.json` reports `0.4.33+46`, and includes `drift_worker.js` and `sqlite3.wasm`.
- Production deployment is READY at [focus-clock-web.vercel.app](https://focus-clock-web.vercel.app/). The canonical `/version.json` returned HTTP 200 and `0.4.33+46` after explicitly assigning the production alias.
- [Download ecosystem owner preview R67](../../../release_dist/Focus-Clock-Ecosystem-Owner-Preview-R67.zip) — includes 9 APKs and 3 Web bundles. Fitrah `0.6.9+8205` carries forward from R66; Sadar `1.5.18+4039` carries forward from R65.

## UI evidence

Opened the production page at `390 × 844` in Chromium, tapped **Tambah kegiatan**, and confirmed the fitted sheet shows the blank activity-name field, start/end times, duration presets and stepper, notes, and Save action without the previous empty upper half-screen. This is a browser viewport check, not a physical Android screen.

## Limits

No physical phone was connected. The dedicated Android AVD failed to finish booting its package manager, so this release has no fresh Android visual walkthrough. No cross-app data, production account, Windows/Linux package, or live AI-provider behavior was verified in R67. The app still requires a device owner to confirm Fitrah as Android Home.
