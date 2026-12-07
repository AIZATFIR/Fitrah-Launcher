# Owner preview R73 — Sadar Linux refreshed (8 December 2026)

**Download:** [Focus Clock Ecosystem Owner Preview R73](../../../release_dist/Focus-Clock-Ecosystem-Owner-Preview-R73.zip) · [SHA-256](../../../release_dist/Focus-Clock-Ecosystem-Owner-Preview-R73.zip.sha256)

## What changed

- R73 keeps the R72 Android and Web packages for Fitrah Launcher `0.6.9+8207`, Focus Clock `0.4.34+47`, and Sadar `1.5.21+4042`.
- Rebuilt Sadar Linux x64 at `1.5.21+4042`, replacing R72's older Sadar `1.5.19+4040` Linux bundle. The binary builds with GCC 16.1.1 through temporary compiler-name wrappers because `/usr/bin/clang++` needs the missing `libLLVM.so.23.1`.
- `ldd -r` found no unresolved dynamic symbols. The Linux tarball, R73 package checksums, ZIP integrity, and top-level SHA-256 were verified.
- Production `/version.json` endpoints for Focus Clock, Sadar, and Fitrah were fetched; each matched its bundled Web version.

## Still open

- Windows builds, physical-phone/OEM launcher validation, production cross-app sync, live AI-provider behavior, and sustained owner use remain unverified.
- R73 is a refreshed owner-preview package, not a tagged reproducible source release. The source repositories still have local changes; this packaging refresh does not claim full ecosystem completion.
