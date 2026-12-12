# Owner preview R72 — offline fonts and fresh Home use (8 December 2026)

**Download:** [Focus Clock Ecosystem Owner Preview R72](../../../release_dist/Focus-Clock-Ecosystem-Owner-Preview-R72.zip) · [SHA-256](../../../release_dist/Focus-Clock-Ecosystem-Owner-Preview-R72.zip.sha256)

## What changed

- Fitrah Launcher remains `0.6.9`, build `8207`. Bundled Outfit, Montserrat, and Satisfy files now use the variant names expected by `google_fonts`, so their preloaded fonts work offline.
- Fresh Android APKs cover ARMv7 (9207), ARM64 (10207), and x86_64 (12207). The existing preview signing certificate is unchanged.
- Fresh Fitrah Web and Linux x64 builds are included. Fitrah Web production is live at `https://fitrah-web-three-five.vercel.app/`; `/version.json` reports build `8207`.
- Focus Clock `0.4.34+47` and Sadar `1.5.21+4042` carry forward from R71.

## Evidence

- The focused bundled-font lookup test failed against the old filenames and passes with the variant-named assets.
- Updated x86_64 APK installed over R71 (`12206` → `12207`) on the API 36 x86_64 QA AVD. Fitrah remained Android's HOME handler, the saved QA goal survived the update, and sampled logs contained no Google Fonts runtime error, Flutter error, fatal exception, or ANR.
- Cleared only Fitrah's synthetic QA app data, confirmed the first-run goal/action fields were blank, then created and saved a local QA goal from Home.
- Android split APK metadata, ABI codes, signatures, font assets, Linux bundle dependencies, Web bundle requirements, and production `/version.json` were checked.

## Still open

- `lintVitalRelease` did not finish after 14 minutes and was excluded from the Android release build. The standalone Android Lint gate remains unverified.
- Linux x64 was built with GCC because `/usr/bin/clang++` cannot load `libLLVM.so.23.1`. Windows was not rebuilt. No physical phone/OEM test was available.
- Production Firebase transfer across all three clients, live AI provider behavior, and sustained owner use remain open. Source repos still contain uncommitted changes; R72 is an owner preview, not a reproducible tagged release.
