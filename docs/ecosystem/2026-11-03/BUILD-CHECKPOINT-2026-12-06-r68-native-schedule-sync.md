# R68 native activity handoff — 6 December 2026

## Verified Android flow

On the local API 36 x86_64 AVD, the installed Fitrah Launcher and Focus Clock builds signed into one synthetic Firebase Auth Emulator account. Both apps were routed to the local Auth and Firestore emulators for project `rync432`; no production account or production data was used.

1. Fitrah retained the synthetic goal `LKS_E2Eu`; Focus Clock separately consented to read it and displayed it on its Home cue.
2. In Fitrah, the synthetic daily action `LKS_25_E2E` was scheduled for 15:00–16:00. Denying Android notification permission did not prevent saving the schedule.
3. Activity sync was enabled separately in Fitrah and Focus Clock. Focus Clock imported `LKS_25_E2E`; its dial showed the scheduled sector and Agenda showed the activity at 3:00–4:00 PM.
4. Starting focus from the Fitrah Home action opened the Focus Clock session with the same activity title. Finishing early returned to Fitrah, marked the block complete, and recorded 22 seconds for today's focus. Force-stopping and reopening Fitrah retained the 22-second total.
5. Installed the shipped R68 x86_64 APK (`0.6.9`, build `8206`, Android version code `12206`) over the existing `0.6.9+8205` AVD install without clearing app data. The saved goal, daily action and 22-second total remained. Set Fitrah as the Android Home app; pressing Home returned to Fitrah. No fatal exception, ANR or FlutterError appeared in the sampled install/launch log window.

Screenshots captured from the running apps:

- [Fitrah with the scheduled activity](evidence/r68-native-schedule-sync/Fitrah-scheduled-activity.png)
- [Focus Clock Agenda with the imported activity](evidence/r68-native-schedule-sync/Focus-Clock-imported-activity.png)
- [Focus Clock session started from Fitrah](evidence/r68-native-schedule-sync/Focus-session-started-from-Fitrah.png)
- [Fitrah after reopening with the saved focus total](evidence/r68-native-schedule-sync/Fitrah-after-session-reopen.png)
- [R68 installed as the default Home app with data retained](evidence/r68-native-schedule-sync/Fitrah-R68-upgrade-and-default-Home.png)

## Limits

This proves one native Fitrah → Focus Clock activity import and one Fitrah → Focus Clock → Fitrah timer-return path on one emulator with synthetic local data, plus one R68 x86_64 APK upgrade/default-Home path. It does not prove transfer between devices, production account behavior, Sadar activity sync, uploaded focus-session sync, physical phone or OEM Home behavior, or seven-day usefulness. The local Firebase emulator restarted during the follow-up; the 22-second persistence proof is local only. E8 remains open.
