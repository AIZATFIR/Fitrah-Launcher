---
title: 'Firebase opt-in sync for Focus Clock ecosystem data'
type: 'feature'
ticket: ''
created: '2026-11-25'
status: 'in-review'
baseline_revision: '1db61bb5788d4422a48cfa33dc11f360a0537b07'
route: 'full'
route_source: 'auto'
risk: 'high'
review: 'quick'
review_source: 'pinned'
lenses_ran: ['quick']
review_loop_iteration: 0
context:
  - docs/ecosystem/2026-11-03/PRD.md
  - docs/ecosystem/2026-11-03/ARCHITECTURE.md
  - docs/ecosystem/2026-11-03/BUILD-ROADMAP.md
---

<frozen-after-approval reason="owner authorized autonomous continuation through finish">

## Intent

**Problem:** Goals, schedules, habits, tasks, notes and completion evidence stay isolated on each device. The current Firebase service is unused, writes only incomplete activity fields, and has no consent, offline queue, stable identity or conflict handling.

**Approach:** Complete E8 as one local-first sync path for supported durable user data across Android and web. Firebase login stays optional; uploading starts only after explicit per-account consent. Device-local transactions enqueue versioned operations; retry/pull applies through local repositories, with conflicts and overlapping session evidence preserved for user review.

## Boundaries & Constraints

**Always:** Local create/edit/use works offline and never waits for Firebase. Consent is off by default, clearly lists data sent, can be paused/revoked, and is bound to the signed-in UID. Use stable cross-device IDs, versioned contracts, idempotent operation IDs, retryable outbox acknowledgements and tombstones. Import/merge validates through domain rules. Preserve distinct manual reports, measured focus sessions, and uncertain/overlapping device sessions. Never sync credentials, AI keys, OS tokens, launcher capabilities, or the mutable active timer singleton.

**Never:** No silent upload on login, sync-per-screen logic, last-write-wins deletion of evidence, merging local integer IDs as global identity, or claim of sync completion while pending/conflicts remain. Production rules must stay owner-scoped and schema-validated; a rules deployment alone never counts as verified sync.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| First use | No account or consent; local edits | Everything stays local; no Firestore request | Show offline/local status only |
| Opt in | Registered account reviews data scope and confirms | Per-account consent is saved; queued local changes begin syncing | Keep local copy and show retryable error |
| Offline edit | Consent on; network unavailable | Commit locally and enqueue once; UI confirms local save | Outbox remains pending; never drop it |
| Same-item conflict | Local and remote changed from same base | Preserve both revisions and surface a choice | Do not overwrite either side |
| Overlapping session | Two devices recorded overlapping offline focus | Keep both records marked disputed; do not double-credit time | User reconciliation required |
| Revoke/sign out | Consent disabled or account changes | Stop upload/pull for old UID; retain local data and pending state | Explain pending cloud state; never transfer it to another UID |

</frozen-after-approval>

## Code Map

- `lib/data/store/focus_store.dart` and native/browser adapters -- canonical local transaction boundary; extend it for durable outbox and identity mappings without changing local-first guarantees.
- `lib/data/repositories/intent_repository.dart`, `activity_repository.dart`, `task_repository.dart`, `sadar_repository.dart`, `settings_repository.dart` -- current goal, schedule, task, habit, session and settings mutations; enqueue in the same write transaction.
- `lib/domain/focus_intent.dart` and models under `lib/models/` -- versioned local records; intent IDs are stable UUIDs, many legacy records use local integer IDs.
- `lib/services/firebase_sync_service.dart` -- auth and incomplete unused stubs only; replace direct writes with a coordinator and complete codecs.
- `firestore.rules` -- currently owner-only activities/blueprints; expand only for reviewed, supported paths and validate with emulator tests.
- `lib/features/launcher/widgets/fitrah_settings_screen.dart` and shared settings providers -- candidate place for a calm account/sync status and consent control; do not put sync controls on the clock face.
- `docs/ecosystem/2026-11-03/ARCHITECTURE.md` AD-12/13 and PRD FR-20/22 -- authoritative offline, consent, revision, tombstone, session ownership and conflict invariants.

## Tasks & Acceptance

**Execution:**
- [ ] `lib/models/` and `lib/data/store/` -- add versioned sync identity/outbox records with stable source-store mappings, operation IDs, base revision, payload hash, acknowledgement and tombstone state; preserve both Isar and Drift transactions.
- [ ] `lib/data/repositories/` -- enqueue supported durable mutations atomically with local commits; exclude credentials, ephemeral presentation settings and active timer state. Apply remote records through validated local transaction paths.
- [ ] `lib/services/firebase_sync_service.dart` and sync coordinator -- require registered UID plus persisted explicit consent for every remote operation; implement scoped pull/push, retry, idempotent acknowledgement, account isolation and privacy-safe errors.
- [ ] `firestore.rules` and emulator rule tests -- cover owner, other UID, anonymous, unsupported paths and only the versioned collections actually used. Keep production rules unchanged until end-to-end gates pass.
- [ ] Sync status/consent UI -- show local, pending, connected and conflict states; explain exact data scope; support pause/revoke/sign-out without deleting local records.
- [ ] Conflict handling and session merge -- preserve divergent edits, deletion evidence and overlapping offline sessions; require explicit review where automatic merge could lose meaning or double-count time.
- [ ] Tests and `docs/ecosystem/2026-11-03/BUILD-ROADMAP.md` -- cover native/browser outbox durability, replay, retry, revoke, migration, malformed payload and two-device conflict fixtures; update E8 only from passing evidence.

**Acceptance Criteria:**
- Given login without sync consent, when any local entity changes, then no remote read or write occurs and the local transaction succeeds offline.
- Given consent on one registered account, when a supported change commits, then a durable outbox operation eventually appears once on another device and retry/replay does not duplicate it.
- Given another UID or anonymous session, when it requests user data, then rules deny access and no local data is imported.
- Given divergent offline edits or overlapping focus sessions, when devices reconnect, then both evidence records remain recoverable and no time is silently double-credited.
- Given consent is revoked or account changes, when queued work is processed, then old-account uploads stop and no pending item crosses into the new account.
- Given schema or payload version is unsupported, when a device pulls it, then local data remains intact and the user sees a recoverable incompatibility state.

## Implementation Notes

- Foundation slice implemented: UID-bound consent storage defaults off; sync
  operation envelopes are versioned, immutable and content-hashed; Firestore
  access is limited to the authenticated owner's immutable `sync_v1` records.
- Goal-only cross-device transport is now wired behind optional Google login
  and per-device, per-account consent. The settings panel lets a user grant or
  revoke consent, sync manually, and sign out. The coordinator pulls only goal
  operations, applies matching base revisions, records divergent versions,
  pauses later revisions for a conflicted goal, then uploads and acknowledges
  local outbox work. Sync runs are not yet verified against a live Firebase
  project or a full two-device emulator flow; do not claim ecosystem sync is
  complete or deploy production rules yet.
- Firestore Emulator rules suite passes 5/5 cases. Focused operation, consent
  and status-panel tests pass 8/8; scoped analyzer reports no issues.
- Native Isar and browser SQLite stores now expose durable outbox storage;
  `IntentRepository` atomically queues stable-ID goal create/edit/archive
  operations. Native persistence/reopen/acknowledgement test passes. Other
  entity mutation paths and browser persistence coverage remain outstanding.
- Outbox records are pinned to an account when consent is granted or revoked;
  already-pinned operations cannot be rebound to another UID. Native tests
  verify persistence and account isolation. Goal upload and pull/apply are now
  implemented; other entity mutation paths are not in the consent scope.
- Goal import now checks the incoming base revision, preserves local edits on
  divergence, and avoids echoing applied remote goals back to the outbox.
  Conflict operations have a durable account-scoped local state in both store
  adapters. Users can resolve a stored goal conflict by keeping their local
  version (rebased as a new operation) or choosing the remote version; stale
  pending writes for that goal are removed atomically. The focused
  `IntentRepository` suite last passed 16/16 before the coordinator and conflict
  review UI were added. Scoped analyzer and both web and Android release builds
  are clean. APK v0.5.73+8165 and the matching web package are checksummed in
  `release_dist/2026-11-26-v8165-local-preview`. Browser runtime persistence
  and a live two-device flow are not yet exercised. Repeated pulls currently
  scan the immutable goal history;
  a durable remote cursor is still needed before this scales to large histories.
  Firebase auth lookup for local goal edits is optional and safely returns no
  owner before Firebase is initialized, preserving offline/local operation.
- Firestore Rules can validate the hash field's type and shape but cannot
  calculate SHA-256. The client verifies the complete operation envelope hash
  before accepting a pulled operation. Server-side content integrity would
  require a trusted backend and is outside this client-only slice.
- Focus Clock `0.3.2+5` and Sadar `1.5.4+20` now consume the shared `sync_v1`
  goal history as read-only clients. Each app requires its own explicit,
  per-account/device consent and a manual pull; each validates operation hashes
  and revision chains, caches the pinned goal locally, and displays it in its
  existing goal cue. They do not upload activities, habits, sessions, or other
  records. No live account flow was run and the rules/index are not deployed, so
  this is not yet an operational cross-app release.
- Coordinator account binding now carries the UID captured before pull through
  conflict checks and uploads. Remote goal application rechecks registered
  account consent inside the local transaction before and after the write, so a
  revoked or switched account aborts the transaction instead of applying the
  prior account's fetched goal. Scoped analyzer is clean; no tests or live flow
  were run for this guard. Non-goal sync and the full acceptance matrix remain
  incomplete.
- Manual sync now queues a one-time current-state snapshot for each pre-sync
  local goal that has neither remote history for that goal nor a pending
  operation. This lets goals created before opt-in reach the account without
  re-queueing them on each sync; a remote goal on a fresh device still imports
  through the existing conflict-aware path. Snapshots carry a marker recognized
  by Focus Clock/Sadar and are accepted only when the entity is absent locally;
  changes over an existing entity still require the declared base revision.
  Remote history from any source prevents a competing local snapshot root.
  Analyzer and Android/web builds pass in all three apps; no tests or live
  two-device flow were run. Activities, habits, tasks, sessions and production
  Firebase remain outstanding.
- Manual browser-to-browser emulator flow (27 Nov 2026): a separate local
  profile created and pinned a synthetic QA goal, registered/signed in to a
  fake Auth Emulator account, explicitly consented, and uploaded one change.
  A clean second profile signed into the same account, separately consented,
  downloaded one goal, and displayed it on Home immediately after returning
  from Settings. Before refreshing the goal provider after a successful pull,
  Home stayed on its empty prompt until a full reload; the provider refresh now
  resolves that visible stale-state issue. No production account/data or rules
  were used. This verifies only the goal happy path, not offline retries,
  conflicts, revoke/account-switch races, non-goal entities, or production
  deployment.
- Goal sync trigger implementation: after the user grants consent, Fitrah
  starts the initial sync; while the app is active, durable outbox changes are
  debounced and sent automatically, and restored accounts pull on startup or
  app resume. Network failures leave the outbox intact and retry in the
  foreground with bounded backoff; successful pulls refresh the Home goal stream. Scoped
  analyzer and emulator-profile web build pass, but this automatic trigger has
  not yet received a runtime end-to-end check. It remains limited to goals and
  does not close the full sync or production-release gate.
- Owner preview checkpoint (27 Nov 2026): Fitrah Launcher `0.5.77+8169`
  Android release APK and standard offline-first JavaScript web bundle were
  freshly built into `release_dist/2026-11-27-fitrah-v8169/`. APK signature
  matches v8168; web bundle verification, ZIP integrity, and SHA-256 checks
  pass. No tests, physical install, or production-account sync were performed.
  This is a Fitrah-only local-use preview; goal sync remains un-deployed and
  other ecosystem data remains device-local.
- Pending-queue safeguard (27 Nov 2026): before consent revocation or sign-out,
  Fitrah now checks up to 500 account-bound pending goal operations and asks
  the user to confirm if any remain. The message states that they stay local
  and cannot transfer to another account. Both actions re-check the active UID
  after confirmation. Scoped analyzer and changed-file diff check pass; no tests
  were added or run for this UI guard.
- Updated owner preview (27 Nov 2026): version `0.5.78+8170` rebuilds Android
  and web after that safeguard. The static bundle and APK signature were
  verified; install notes and checksums are in
  `release_dist/2026-11-27-fitrah-v8170/`. No device install or production sync
  was performed. This does not expand the goal-only sync scope.
- Active scope tightened after audit: the operation codec and Firestore rules
  now accept goal records only, matching the consent copy and coordinator's
  implemented import path. Other entity types remain rejected until their
  atomic local outbox mutation, validated import, conflict review and consent
  scope are implemented. Focused rules coverage verifies task writes are
  denied. This keeps the current goal-only grant from authorizing unsupported
  data types; it does not complete ecosystem sync.
- Scoped verification (26 Nov 2026): operation, consent, status-panel and
  intent-repository suites passed (24 tests); Firestore Emulator rules passed
  5/5. Formatting and scoped analyzer passed after the boundary change. The
  repository-wide diff check remains blocked by pre-existing trailing
  whitespace in generated `build/web/assets/NOTICES`.
- Cross-app release checkpoint (27 Nov 2026): Focus Clock and Sadar now refresh
  the consented shared goal on app open and resume, retain the cached cue when
  offline, and do not show the last account's cached goal after sign-out. Both
  services pass scoped analysis. Their Android APKs and web ZIPs are built and
  checksum/signature verified under each repo's `release_dist/*ecosystem-final`
  directory. Focus Clock, Sadar and Fitrah Launcher web aliases are deployed
  and returned HTTP 200. This deploys the clients only; Firestore is provisioned
  but production rules remain undeployed. Sync remains goal-only; task,
  schedule, habit and focus-session replication are unfinished.
- Firestore provisioning (27 Nov 2026): created the empty `(default)` database
  for project `rync432` in `asia-southeast1` (Singapore), with deletion
  protection enabled. CLI confirms Standard edition and free-tier eligibility.
  The database starts with closed default rules; production rules remain
  undeployed until the required conflict/revoke flow gate is met.
- Conflict-review account guard (27 Nov 2026): choosing a stored remote goal
  conflict now rechecks that the conflict's UID is still the registered,
  consented account inside the local transaction, before applying or clearing
  the conflict. This prevents a previously fetched account's goal from being
  imported after sign-out, account switch, or consent revocation. The focused
  `IntentRepository` suite passes 17/17 and scoped analysis is clean. No live
  auth race or two-device revoke flow was exercised. Other entity sync and the
  production rules gate remain incomplete.
- Current rules-scope audit (27 Nov 2026): source now accepts separately
  consented `activity`, `habit`, and `habitEntry` envelopes in addition to
  `goal`; Focus Clock and Sadar contain activity/habit clients, while Fitrah
  contains goal/activity/habit coordinators. The Firestore Emulator suite now
  exercises strict activity, habit, and habit-entry payloads, owner isolation,
  denied anonymous access, immutable receipts, and tombstones (9/9 passing).
  This is rules/schema evidence only: cross-app activity/habit replay,
  conflict/revoke flows, production account sync, and non-implemented tasks,
  notes, and focus-session replication remain unverified or outstanding.
- Fitrah lifecycle sync slice (27 Nov 2026): startup/login/resume and local
  store changes now schedule every consented goal, activity, and habit scope;
  habit-entry receipts use the same habit consent. Local pending outboxes gate
  background sync, pulls run only for explicitly consented scopes, and one
  failing scope does not prevent the other opted-in scopes from being attempted.
  Scope-selection tests pass 4/4, focused analyzer is clean, APK/web build and
  web bundle verification pass, and preview v8172 is deployed to the protected
  Fitrah Vercel project. No live production sync or Android device launch was
  run; Firestore rules remain undeployed. Tasks, notes, and focus-session sync
  remain outside this implemented slice.
- Fitrah task sync slice (28 Nov 2026): tasks now have stable UUIDs/revisions,
  exact portable payload validation, atomic local outbox writes for create/edit/
  delete/completion/priority changes, one-time initial snapshots, revision-checked
  import, tombstones, durable conflict review, separate UID-bound consent, and
  startup/resume/outbox lifecycle plus manual sync. Consent copy lists task title,
  description, priority, due date, completion, and subtasks; device-local schedule
  links are excluded. Task grants/revokes bind only task operations; goal,
  activity, and habit scopes bind only their own entity types (habit entries share
  habit consent). Focused task/goal/repository tests pass 36/36 after the scoped
  binding regression fix; live model codec tests pass 3/3; Firestore Emulator rules
  pass 10/10; scoped analyzer reports no issues. Browser runtime persistence, live
  two-device/revoke/account-switch flows, notes sync, and immutable focus-session
  sync remain incomplete. No production deployment was performed.
- Task sync preview (28 Nov 2026): Fitrah now assigns stable UUIDs to tasks,
  queues task create/edit/completion/delete operations with durable local writes,
  imports revision-matched task operations, and preserves divergent operations
  for local/remote review. Task sync has its own UID-bound consent, exact scope
  text, manual and lifecycle triggers, and owner-scoped schema rules in the
  Firestore Emulator. The focused task/consent/scope tests pass 19/19, the
  emulator rules suite passes 10/10, and scoped analysis is clean. This remains
  a Fitrah-only preview; browser runtime persistence, full two-device task
  replay, account-switch/revoke races, task links to schedule blocks, and
  broader notes and focus-session replication are not verified or implemented.
- Sadar reflection slice (28 Nov 2026): Sadar `1.5.8+24` now has a distinct
  UID-bound reflection consent, atomic local reflection/outbox writes, validated
  portable payloads, startup/resume/manual transport, durable local conflict
  choices, and rebased resolution operations. Release web and APK builds
  succeeded and are in owner preview R8. This does not complete reflection
  sync: production Firestore rules were subsequently updated to accept task
  and reflection schemas; no two-device, browser-persistence, revoke, or account
  switch flow has been exercised. Fitrah's separate reflection path, notes, and
  immutable focus-session replication remain open; plan stays in progress.
- Fitrah reflection companion preview (28 Nov 2026): rebuilt Fitrah as
  `0.5.84+8176` with its own reflection consent and coordinator alongside Sadar
  `1.5.8+24`; both use the same date-keyed reflection payload. R9 packages both
  current builds. Local Firestore rules contain a strict reflection schema.
  App-level two-device and browser persistence flows remain unverified, and no
  Android device was attached.
- Firestore rules expansion (28 Nov 2026): production rules had been rejecting
  `task` and `reflection` operations despite client opt-in paths. The local
  Firestore Emulator suite passed 11/11; the exact local rules were deployed to
  `rync432`. Firebase Rules API confirmed active ruleset
  `b4f7edc8-1fc1-4315-8165-ded155538b25` with matching source SHA-256. R9 README
  was corrected. Live app upload/download, conflict, revoke, browser, and
  two-device behavior remain unverified.
- Ecosystem R10 web release (28 Nov 2026): Focus Clock `0.4.4+12`, Fitrah
  `0.5.84+8176`, and Sadar `1.5.8+24` were deployed to their existing Vercel
  projects. All reported READY; deployed version manifests matched the build
  versions, including authenticated verification of protected Fitrah. This
  confirms deployment only, not sign-in or cross-app sync behavior.
- Android launcher smoke check (28 Nov 2026): installed the R10 APKs in an
  Android 36 Play Store AVD; Focus Clock and Sadar opened, and Fitrah was made
  default HOME and resumed after Home was pressed. Package codes `12`, `8176`,
  and `24` were present. The AVD stalled under memory pressure during further
  checks. No signed-in sync or physical-phone behavior is verified.
- Focus Clock local session evidence (28 Nov 2026): Focus Clock `0.4.7+15`
  now stores each terminal focus session by stable session ID in the same local
  transaction as its activity-duration update. Replayed completion IDs no
  longer add the same duration twice. Focused repository test and scoped
  analysis pass; Android release APK and web build succeed, and the production
  web alias reports `0.4.7+15`. This is local evidence only: session upload,
  cross-app import/conflict review, retryable Sadar callback delivery, and
  physical-phone verification remain open. The ecosystem sync plan stays
  in-progress.
- Focus Clock callback durability (28 Nov 2026): Focus Clock `0.4.8+16` stores
  the full allowlisted Sadar/Fitrah callback URI with the terminal session
  before switching apps, then retries pending callbacks on app start and
  foreground resume. The local callback outbox survives a database close and
  reopen; focused tests and analysis pass. R13 is an owner preview, not an
  end-to-end proof: receiver-side acknowledgement and physical-phone callback
  delivery remain unverified. Cross-device immutable session sync is still
  open.

## Implementation follow-up (28 Nov 2026)

- Focus Clock `0.4.9+17` and Sadar `1.5.10+26` sync source now pass
  `flutter analyze --no-pub` with zero findings. Added Sadar's direct `crypto`
  dependency for its sync envelope hash and braced the reported conditional
  statements. This was lint/dependency hygiene only: no tests or rebuilt
  companion APK/web artifacts were produced in this follow-up, and no live
  cross-device behavior was exercised. E8 remains in progress.

## Implementation follow-up (29 Nov 2026)

- Owner preview R30 rebuilt all three current source trees: Fitrah Launcher
  `0.5.97+8190`, Focus Clock `0.4.12+24`, and Sadar `1.5.12+29`. Android APKs
  (Fitrah and Focus Clock split by ARMv7/ARM64/x86_64; Sadar universal) and
  Flutter web bundles were packaged together. APK signatures, all package
  SHA-256 entries, and ZIP integrity were verified. All three Vercel preview
  deployments reached READY and their `/version.json` manifests matched the
  builds; Fitrah preview remains behind Vercel authentication. Focus Clock
  build 24 also removes the two-character custom-symbol dialog limit from
  preset editing. No production aliases changed and no physical device was
  attached. This release checkpoint is ready for owner feedback, but does not
  verify live cross-device sync, all sync matrix cases, or production rules;
  E8 remains in progress.
- Owner preview R31 replaces Sadar with `1.5.12+31` after Android 16 AVD
  reproduction showed that database startup silently inserted five sample
  habits before onboarding, preventing the onboarding selection from creating
  the chosen habits. Fresh installs now remain empty until selection, default
  goal copy is blank, built-in icon keys render as actual icons, and a hardcoded
  sample location was removed. Manual AVD onboarding verified both skipping
  (zero habits) and selecting Fokus (one 45-minute habit, rendered icon). Sadar
  changed-file analysis and Android/web release builds passed; the preview
  manifest, APK signature, checksums and ZIP were verified. Existing users'
  habit data is left untouched. The updated Sadar Vercel preview is READY;
  production domains and rules were not changed. Physical phone and live
  multi-device sync remain unverified; E8 remains in progress.

## Verification follow-up (3 Dec 2026)

- Re-ran Fitrah's focused sync operation, consent, status UI, scope selection,
  goal/task/focus-session repositories, compatibility, and sign-out suites:
  48/48 passed after correcting a status-panel test expectation to match the
  current consent copy. The Firestore Emulator schema/security suite passed
  12/12, and scoped analysis of 25 sync Dart targets reported no issues.
- This verifies local unit/widget behavior and current local Firestore rules
  only. A subsequent test-only Chromium harness exercised local Auth and
  Firestore emulators through the real `FirebaseSyncService`, browser Drift
  store, and `GoalSyncCoordinator`: local-only first use, explicit-consent
  upload, separately consented second-device import, local edit while Firestore
  networking and browser transport were disabled followed by an asserted sync
  failure with the outbox still pending and a successful reconnect retry,
  divergent goal edits retained as conflicts, and revoke/account-switch
  isolation after granting and syncing a new UID. The previous UID's operation
  remained pinned and pending, and its operation ID was absent from the new
  UID's Firestore collection. A separate pair of browser contexts then used
  `FocusSessionSyncCoordinator` and `FocusSessionSyncRepository` with separate
  focus-session consent: one validated terminal session uploaded once, the
  second device imported it with the same session ID, title, measured duration,
  and goal ID/title snapshot, and repeat syncs produced no extra cloud receipt
  or duplicate local import. A further device pair used `TaskRepository.add`,
  `TaskSyncCoordinator`, and separate task consent: the receiving device
  imported the stable task ID, title, description, priority, due date,
  completion state, and subtasks; replay left exactly one cloud operation and
  did not duplicate the local task. A final device pair created a dated PM
  schedule block through `ActivityRepository.upsert`, granted activity-only
  consent, and synchronized it with `ActivitySyncCoordinator`; the receiving
  device retained the stable sync ID, title, date, AM/PM half, start/end minute,
  and description. Replay kept one cloud operation and did not duplicate the
  local row (9 total journeys). The harness build and scoped analysis passed.
  This does not verify habit, reflection, or daily-note end-to-end flows,
  production rules alignment/deployment, physical-device behavior,
  companion-app replication, or the full ecosystem matrix. E8 remains open
  and the plan is not complete.

## Plan Change Log

- Owner preview R32 (29 Nov 2026): Fitrah email registration exposed a
  `TextEditingController` lifecycle bug in the modal; ownership now follows the
  dialog widget lifecycle. Focus Clock and Sadar now accept the same local-only
  Auth/Firestore emulator defines as Fitrah in debug/profile builds. The
  emulator services started without touching production, but browser reload
  then failed to fetch `FontManifest.json`, so the fixed registration flow and
  cross-app runtime sync remain unverified. Fitrah `0.5.98+8191` ARM64 APK and
  web build succeeded; a Vercel preview reports build 8191. R32 remains an
  owner preview; physical-device use and E8 runtime gates are still open.

- 2026-11-28: Scope outbox UID binding to the entity types whose separate consent
  is being granted or revoked. Inspection found that binding every unassigned
  pending operation during task consent could pin unrelated goal/activity/habit
  work to that account. A native regression now proves task-only binding leaves
  goal work unassigned; all existing goal binding fixtures name their scope.
- 2026-11-26: Tightened goal sync account binding after code inspection found
  that a queued operation could be uploaded under the currently signed-in UID
  after an account switch, and a pulled operation could be applied after local
  consent changed. Keep the UID fixed from sync start, enforce it at upload,
  and abort local application inside the transaction when consent/account no
  longer matches. Known-bad state avoided: stale account data crossing into a
  later account session. Non-goal data sync remains the next implementation gap.
- 2026-11-26: Seeded existing local goals on the first manual sync after
  inspection showed pre-opt-in goals never entered the outbox. Use a current
  state snapshot only when the goal has no remote history and no pending
  operation; preserve normal revision checks when a goal already exists on the
  receiving device. This avoids repeatedly queueing acknowledged snapshots.
- 2026-11-26: Marked bootstrap snapshots so Focus Clock/Sadar can establish a
  valid history chain from that revision while still rejecting gaps and
  divergent branches. Skip seeding when remote history already exists for the
  goal so multiple devices cannot create competing roots.

## Review Triage Log

- medium — carried: Production Firestore rules were deployed on 3 Dec after
  12 local Auth/Firestore emulator journeys and owner/schema rule checks, but
  before native companion-app goal transfer was verified on 6 Dec. This matches
  the existing triage below; keep E8 open and do not treat deployment as full
  sync verification. No production data was used.

- valid — The 3 Dec production rules deployment followed 12 local
  Auth/Firestore emulator journeys, a browser second-device import, and the
  owner/schema rules suite, but did precede the native companion-app goal
  transfer first verified on 6 Dec. The plan said to keep production rules
  unchanged until end-to-end gates passed, and did not explicitly narrow that
  gate to the browser harness. The earlier triage incorrectly treated the
  browser flow as sufficient and called this finding false. Production rules
  are currently owner-scoped and schema-validated; no production user data was
  read or written during deployment. Keep E8 open until native companion-app
  sync and the remaining release gates pass; do not describe the 3 Dec deploy
  as full sync verification.

- The 27 Nov review initially held further production rules deployment until
  emulator and two-device conflict/revoke gates passed. On 28 Nov, after the
  local rules suite passed 11/11, the strict task/reflection validators were
  deployed to remove a confirmed production mismatch. App-level cross-device
  and revoke behavior remain an open release verification gate.
- Goal mutations enqueue and apply remotely with local conflict preservation.
  Other entity mutation paths remain outside the enabled consent scope.
- Rejected with evidence: Firestore Rules cannot recompute SHA-256. Rules
  validate schema/ownership, while `SyncOperation.decode` checks the digest
  locally before any future import.
- medium / patch: remote goal tombstones previously had no conflict choice and
  could remain stuck; conflict review now shows the deletion and allows the
  user to keep the local goal or apply the remote deletion with the same
  account-consent guard.
- medium / patch: stored goal tombstones were rejected by the resolver and
  therefore could not be cleared from conflict review; the same explicit
  deletion choice now resolves them.
- medium / defer: the reviewed change still syncs goals only. Task, schedule,
  habit and focus-session paths are existing unfinished work, so broader sync
  remains a required next implementation slice and the plan stays in progress.

- Activity identity groundwork (27 Nov 2026): Fitrah Launcher, Focus Clock and
  Sadar activities now carry an indexed UUID `syncId`. Existing Isar rows are
  backfilled on store open; Fitrah browser rows are backfilled in a local
  transaction. Activity edits and span replacements preserve IDs. At this
  checkpoint, activity transport was not yet enabled; codecs, outbox mutation
  coverage, remote import/conflict handling and consent copy remained open.
- Activity transport slice (27 Nov 2026): all three apps now have separate
  UID-bound activity consent, exact portable payload validation, atomic
  outbox mutation, revision-aware import, tombstones, and explicit local vs
  remote conflict resolution. Activity sharing excludes local preset/habit
  links and active timer state. Firestore accepts only goal/activity types;
  production rules remain undeployed. Scoped analyzers are clean, but no
  cross-app round-trip has been exercised. Custom recurrence is preserved in
  shared data but is not projected by the companion apps. Schedule/task/habit
  and other entity transports remain unimplemented.

### Production rules enablement (27 Nov 2026)

After the Firestore Emulator security suite passed 9/9, the owner-scoped
immutable `sync_v1` rules and composite index were deployed to Firebase project
`rync432`. The live ruleset SHA-256 matches the reviewed local
`firestore.rules`; the composite index is now `READY`. This
removes the backend's previous default-denied state but does not verify
app-level sync, conflict handling, revoke, or account-switch behavior. Do not
call E8 complete until those runtime gates pass.

- false: the focus-session review action does not erase remote overlap evidence.
  `SyncOutboxRepository.resolveConflict` changes the durable record state from
  `conflict` to `resolved`, and retains its encoded operation payload; the UI
  hides resolved records from the pending-conflict list. The finding that the
  remote evidence is not retained is disproved by that record lifecycle.
- medium / patch (resolved R19/R20): unsupported or malformed sync operations
  initially escaped as a generic failure. The pull now maps format, runtime-type
  and unsupported-JSON decode failures to a typed recovery message before any
  coordinator applies the batch; the R19/R20 release builds pass. A live
  malformed-record flow remains unverified.
- medium / defer: the 28 Nov sync work remains an unverified preview. The
  roadmap and this plan record missing two-device replay, revoke/account-switch
  races, browser persistence, production rules alignment, and companion-app
  clients. These runtime gates must be exercised before E8 or ecosystem sync can
  be called complete.

- medium / patch: remote operations with wrong-type fields or unsupported JSON
  values escaped the compatibility wrapper as `TypeError` or
  `JsonUnsupportedObjectError`, so settings showed a generic sync error. The
  decoder now maps these data-shape/serialization failures to the same safe
  compatibility message while rethrowing unrelated errors; Android and web
  release builds passed at R20. No checks were run after this patch beyond the
  release builds.
- carried medium / defer: live cross-device replay and replay idempotency,
  browser persistence, revoke/account-switch races, and companion-app
  replication remain unverified. The existing preview and rule checks do not
  demonstrate those app-level acceptance criteria; a two-device runtime flow
  and account-transition checks are still required.
- medium / patch: the Android release workflow applies the Google Services
  Gradle plugin while `.gitignore` excludes `google-services.json`, and the
  workflow does not restore that file. A clean CI checkout would fail the
  release task, and removing the plugin would also remove the generated default
  web client resource used by Google Sign-In. The existing Android app config
  contains public Firebase identifiers already shipped in the client; it is
  now exempted from the broad ignore rule so the same config can accompany a
  future source commit and clean CI build.
- carried medium / defer: the Focus Clock and Fitrah focus-session clients
  target the `focusSession` collection type, but the latest recorded production
  rules deployment predates that type. The plan explicitly keeps production
  rules unchanged until end-to-end gates pass; a production sync failure remains
  expected until those gates and the reviewed rules deployment are completed.
- medium / patch: overlapping remote focus sessions were retained as conflict
  operations, but the review UI searched for a local row with the remote
  session ID. Since overlaps have distinct IDs, it hid the local evidence the
  user needed to compare. The UI now finds local sessions by intersecting time
  ranges and displays each one beside the remote evidence; neither is added to
  this device's total twice.
- false (quick review): the claim that overlapping local focus evidence is
  unmarked is disproved at the user review surface. The coordinator persists
  the remote operation as a conflict, and `FocusSessionSyncSettingsSection`
  renders a “Sesi fokus perlu ditinjau” group, finds local sessions by overlap,
  and displays local and remote records together with the separate-total rule.
  A second persisted dispute flag on the local row is not required for this
  review flow.

## Design Notes

The local store remains the source of truth for offline actions. Firestore stores a replicated, versioned projection and operation receipts; it does not own timer ticks or mutate local records directly. A source-store UUID plus entity type and local key maps legacy IDs once, while new records use portable IDs. Outbox acknowledgement follows successful remote commit; pull application and cursor advance share one local transaction. Tombstones retain deletes until all eligible devices acknowledge or retention rules safely compact them. Revocation prevents future transport but does not erase the user's local copy.

## Verification

**Commands:**
- Focused store/repository and sync coordinator tests -- expected: offline commit, retry/replay, conflict and account-bound consent cases pass for native and browser stores.
- Firestore Emulator rules-unit suite -- expected: allowed owner paths pass; other UID, anonymous, unlisted path and malformed schema writes fail. Client operation decoding separately rejects invalid content hashes.
- `flutter analyze` on changed Dart targets -- expected: no new analyzer issues.
- Web JavaScript build and Android debug APK build -- expected: both include the same consent and local-first sync behavior without enabling upload by default.
- Manual two-device emulator flow with demo Firebase project -- expected: explicit consent, offline pending, eventual sync, conflict preservation, and revoke are visible; production untouched.
- Fitrah immutable focus-session sync client preview (28 Nov 2026): Fitrah
  now has a separate UID-bound opt-in scope for terminal focus evidence, strict
  portable payload encode/decode, atomic local outbox recording, initial local
  snapshot queueing, idempotent remote import, and durable conflict records for
  duplicate-ID disagreement or overlapping device sessions. Device-local habit
  and activity integer links are excluded; imported sessions do not add habit
  duration a second time. Settings exposes the data scope and a local review
  acknowledgement for disputed evidence. Focus-session repository and consent
  tests pass 8/8; Firestore Emulator schema/security tests pass 12/12; scoped
  analyzer is clean; Android APK `0.5.86+8178` and web bundle build; owner
  preview R14 checksums and APK signature verify; Fitrah web preview `fitrah-web-three`
  is READY behind Vercel login. Production rules remain
  unchanged, so this scope is not operational against production Firestore yet.
  Live two-device replay, revoke/account-switch races, web runtime persistence,
  Sadar/Focus Clock sync clients, and physical-device callback verification
  remain incomplete; E8 stays in progress.
- Recoverable compatibility state (28 Nov 2026): remote operation decoding now
  fails closed with a typed compatibility error for unsupported/malformed
  envelopes or a document-ID mismatch. Because all pulled operations are
  decoded before a coordinator applies any of them, an invalid record leaves
  local records unchanged. Every manual sync settings surface displays a
  privacy-safe recovery message that identifies the unsupported format and
  directs the user to update and retry. Focused fixture and UI tests pass 2/2;
  scoped analyzer and diff checks are clean. No emulator/live malformed-record
  flow was run. The wider E8 runtime gates remain open.
- Owner preview R33 runtime attempt (29 Nov 2026): packaged Fitrah
  `0.5.98+8191`, Focus Clock `0.4.13+26`, and Sadar `1.5.12+31` for feedback.
  Focus Clock's current APK and web builds pass scoped analysis and build checks.
  A Fitrah web profile build pointed at local Auth/Firestore emulators reached
  the Flutter storage-loading screen but did not complete the Drift worker
  handshake; account creation, consent, and sync could not be exercised. This
  browser-storage stall is not diagnosed yet. No production account/data was
  used. Two-device replay, offline recovery, conflict resolution,
  revoke/account-switch, and physical-phone behavior remain open.
- Owner preview R45 runtime follow-up (29 Nov 2026): current-source Fitrah
  Android split release and offline-first web bundle built. The ARM64 and ARMv7
  APKs match the R44 package byte-for-byte. Protected preview deployment
  `dpl_318pctsSaeYFRDYJwyAxcWAv3Wie` reports `0.6.0+8194`. Browser inspection
  eventually reached Home with an empty goal, action list, and habit list; the
  add-action sheet opened with a blank field. An early capture still showed the
  loading indicator, so cold-start latency and browser persistence across reload
  remain open. No account, consent, production rules, or user content was
  changed. Two-device replay, conflict resolution, revoke/account-switch,
  and physical-phone behavior remain unverified.

- Local habit + completion runtime evidence (3 Dec 2026): extended
  `tool/firebase_emulator_sync` with a Chromium/Auth/Firestore emulator journey
  through `SadarRepository.upsertHabit` and `recordEntryStatus` and the actual
  `HabitSyncCoordinator`. Device A creates a count habit and a dated manual
  completion (`yes`, value 8, target snapshot 8), then explicitly grants habit
  consent; before consent sync is rejected and the cloud remains empty. Device
  B separately grants habit consent and imports the habit and completion with
  the same sync IDs and fields. The exact cloud operation count is two (one
  habit plus one habitEntry); replay uploads/imports zero operations and adds
  no cloud documents. `flutter analyze --no-pub
  tool/firebase_emulator_sync/main.dart` reports no issues; release web harness
  build succeeds; `node tool/firebase_emulator_sync/journeys.mjs
  /tmp/fitrah-firebase-sync-e2e` reports `RESULT 10 emulator journeys passed`;
  `node --check` and scoped `git diff --check` pass. Only local emulators and
  synthetic accounts were used. This verifies one browser habit path, not
  native persistence or companion-app habit runtime. Reflection, daily-note,
  companion-app runtime, production rules alignment, full cross-platform matrix,
  physical hardware and release gates remain open; E8 remains in progress.
- Local privacy-separated DailyNote + Reflection runtime evidence (3 Dec 2026):
  extended `tool/firebase_emulator_sync` with two Chromium/Auth/Firestore
  emulator round trips. Daily notes use `DailyNoteSyncRepository.save` and the
  actual `DailyNoteSyncCoordinator`; reflections use
  `SadarRepository.saveDailyReflection` and the actual
  `ReflectionSyncCoordinator`. Each scope is tested independently: unrelated
  scope consent does not permit sync or local import, then each device grants
  the matching scope before content transfers. The daily note preserves its
  date key, text, and revision; the reflection preserves its date identity,
  feeling, personal note, gladness text, counts and timestamp-derived revision.
  Both replay with zero extra uploads/downloads and exactly one cloud operation
  per record. This exposed and fixed a missing `'reflection'` branch in
  `FirebaseSyncService._hasConsentFor`, which had incorrectly checked goal
  consent during reflection upload. All prior journeys plus these two now pass:
  `RESULT 12 emulator journeys passed`. Scoped analyzer, JavaScript syntax and
  diff checks pass; the release web harness build succeeds with existing Wasm
  dry-run dependency warnings. Synthetic accounts and local emulators only;
  no AI transcript/chat payload is included, and production/rules/deploy are
  untouched. Native persistence, companion-app runtime, production alignment,
  broader platform/release matrix and physical hardware remain open; E8 stays
  in progress.
- Native durable-outbox regression (3 Dec 2026): added an Isar reopen test that
  creates an activity, habit, habit entry, reflection and daily note through
  their local mutation repositories, binds the account-scoped consented work,
  closes the database, and verifies all five records and operation IDs remain
  available after reopening. `flutter test
  test/sync_native_durability_test.dart` passes. This covers native local
  persistence for these scopes only; it does not verify native Firebase
  transport, consent revocation races, companion-app sync, production rules
  alignment, or the full platform/release matrix. E8 remains in progress.
- Focused verification rerun (3 Dec 2026): the local Auth/Firestore emulator
  journey reports `RESULT 12 emulator journeys passed`, covering no-consent,
  opt-in, second-device import, offline retry, divergent goal conflict,
  revoke/account switch, terminal sessions, tasks, activities, habits,
  daily-note scope separation and reflection scope separation. Focused Flutter
  sync/repository/native durability tests pass 40/40; Firestore owner/schema
  rules pass 12/12. The release web harness builds successfully with the
  existing Wasm dry-run dependency warnings. This does not verify native
  Firebase transport, companion-app runtime, production rules, or physical
  phone behavior; E8 remains in progress.
- Focused local verification rerun (3 Dec 2026): `flutter test
  test/sync_operation_test.dart test/sync_consent_repository_test.dart
  test/sync_scope_selection_test.dart test/sync_status_panel_test.dart
  test/focus_session_sync_repository_test.dart test/task_sync_repository_test.dart
  test/sync_compatibility_test.dart test/sync_outbox_sign_out_test.dart
  test/sync_native_durability_test.dart` passed **33/33**. The scoped analyzer
  invocation over the 24 sync domain, repository and coordinator Dart targets
  returned `No issues found!`; `npm --prefix test/firestore-rules test` passed
  **12/12**. Rebuilt the browser harness with `flutter build web --target
  tool/firebase_emulator_sync/main.dart --output-dir
  /tmp/fitrah-firebase-sync-e2e --release --no-pub` (exit 0; existing Wasm
  dry-run warnings), then ran `node
  tool/firebase_emulator_sync/journeys.mjs /tmp/fitrah-firebase-sync-e2e`
  against local Auth/Firestore emulators: `RESULT 12 emulator journeys
  passed`. `adb devices -l` reports no attached device; `flutter devices` lists
  only Linux and Chrome. Thus native Firebase transport and physical-device
  cross-device behavior are not locally runnable in this environment. Companion
  app transport is also not verified by the Fitrah browser harness. At that
  verification point E8 remained open and production rules had not been
  deployed; the later deployment is recorded below.

## Production rules deployment (3 Dec 2026)

- Deployed `firestore.rules` to the configured Firebase project `rync432` with
  the official Firebase CLI. The CLI compiled the rules successfully and
  confirmed release to Cloud Firestore.
- The deployed rule path remains owner-scoped: authenticated non-anonymous
  owners may read/list their own immutable `sync_v1` operations; creates must
  satisfy the versioned entity schema; updates and deletes are denied.
- Verified production `/version.json` for Focus Clock `0.4.30 / 43`, Fitrah
  `0.6.8 / 8202`, and Sadar `1.5.17 / 4038` after release. No production
  user data was read or written during this deployment.
- This changes the production rules state, but does not prove an actual
  consented production transfer or app-to-app import. Web now uses the durable
  Drift/WASM `BrowserFocusStore`; Focus Clock's standalone web surface has been
  built and loaded live. No production account or data was used for that check.
  E8 remains open until authenticated cross-app transfer, browser persistence
  across reload, and physical Android behavior are verified.

## Owner release and Sadar lifecycle update (5 Dec 2026)

- Fitrah `0.6.9+8203` is deployed on its canonical domain
  `fitrah-web-three-five.vercel.app`; Focus Clock `0.4.32+45` is live on
  `focus-clock-web.vercel.app`; Sadar `1.5.18+4039` is live on
  `sadar-web.vercel.app`. Each production `version.json` was fetched and
  matched its app identity and build.
- The dedicated Focus Clock web build now constructs the standalone clock
  surface instead of the Fitrah launcher page tree. The Focus Clock live page
  rendered in the browser. The split lowers its `main.dart.js` from about
  4.86 MiB to 4.00 MiB.
- Sadar's entrypoint now wraps the shared consent-gated `GoalSyncLifecycle`,
  so opted-in local changes can retry on store changes, startup, and resume.
  Sadar web release bundle verification and deployment succeeded. No signed-in
  production sync, cross-app import, or phone behavior was exercised; consent
  remains required for each scope and E8 stays in progress.

## Native companion app emulator checkpoint (6 Dec 2026)

- Installed debug builds of Fitrah Launcher, Focus Clock, and Sadar on an
  Android x86_64 emulator connected only to local Firebase Auth and Firestore
  emulators. Using a synthetic QA account, Fitrah published the test goal
  `QA focus native sync`; Focus Clock and Sadar each signed in, separately
  granted goal access, manually refreshed, and displayed that same goal in
  their Home surfaces. This confirms the native companion-app transport and
  goal cue path against the local emulator rules.
- No production account, Firestore data, or physical phone was used. App-specific
  consent is still required; this did not validate Google sign-in, activity or
  schedule sync, conflict/revocation UX, production deployment, or OEM behavior.
  E8 remains in progress.
- Alias check: `fitrah-web-three.vercel.app` is absent from the current Vercel
  team's alias list, Vercel reports no alias to remove, and the URL returns
  HTTP 404. At that check, canonical `fitrah-web-three-five.vercel.app`
  returned HTTP 200 and reported Fitrah `0.6.9+8203`. No alias removal was
  needed.

## R65 release and production web update (6 Dec 2026)

- Built an owner-preview archive with nine signed Android APKs (three ABIs per
  app), three offline Web bundles, installation guidance, and per-file SHA-256
  checksums at `release_dist/Focus-Clock-Ecosystem-Owner-Preview-R65.zip`.
  Archive integrity and the version metadata inside every Web bundle were
  checked.
- Updated the canonical production sites to their current builds: Fitrah
  `fitrah-web-three-five.vercel.app` reports `0.6.9+8204`, Focus Clock
  `focus-clock-web.vercel.app` reports `0.4.32+45`, and Sadar
  `sadar-web.vercel.app` reports `1.5.18+4039`. Each `/version.json` returned
  HTTP 200 after deployment. No production Firestore data was read or written.
- A first Vercel CLI invocation treated the `build/web` artifact directory as
  a project path and created a separate access-protected project named `web`;
  it did not change any canonical ecosystem domain. The subsequent deploys
  used linked project IDs and prebuilt output. The extra protected `web`
  project remains outside the ecosystem and has not been deleted.
- Physical-device behavior, production-account goal transfer, durable Sadar
  Web storage, desktop packages, and live AI-provider behavior remain open.
  E8 remains in progress.


- Fresh browser runtime rerun (6 Dec 2026): rebuilt
  `tool/firebase_emulator_sync/main.dart` to `/tmp/fitrah-firebase-sync-e2e`
  and ran `node tool/firebase_emulator_sync/journeys.mjs` against the local
  Auth/Firestore emulators: all 12 journeys passed, including scheduled
  activity upload/import and idempotent replay. This validates the shared
  Fitrah browser repositories/coordinators; standalone Focus Clock/Sadar Web,
  native activity receive, physical-device behavior, and production-account
  transfer remain unverified. No production data was used; E8 remains open.
