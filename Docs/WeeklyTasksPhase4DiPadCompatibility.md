# Weekly Tasks Phase 4D — iPad compatibility and Parent PIN V2 readiness

December 13, 2026. **Implemented in Homey-iPad; all hosted feature gates remain OFF.** S1/S2 are installed; S3/PIN V2 remains undeployed. No hosted mutation, live PIN attempt, task/points record, Auth/Edge change, release, archive or upload occurred. Homey-iPhone was read-only.

**GO:** compatibility source and offline build preparation. **NO-GO:** S3 deployment until a separately approved supported-device upgrade/PIN maintenance transition is concrete. No zero-downtime migration is claimed.

## 1. Classification filtering implementation

Legacy `ChoresRepository` template list/detail, paused/archive reads, template-assignee and recurrence-rule reads now explicitly select **`item_type = chore`**, independently of Weekly Tasks activation. Legacy occurrence range/detail/completed-history/approval-helper reads use an inner relationship to the actual template with the same predicate; the catalog confirms the underlying template foreign key. This prevents task occurrences entering old House Chores surfaces. The generic activity RPC is also filtered before publication: occurrence-backed Task/unknown activity is excluded, while existing non-occurrence Rewards/Daily Tasks financial activity stays intact. Its internal page envelope retains the raw server count so filtered rows do not truncate pagination. Unknown values fail decoding; missing classification stays unknown and is rejected, rather than defaulting to chore. The separately gated Weekly Tasks reader retains its explicit `task` filter and remains disabled.

Legacy save/edit entry points re-fetch the actual classified template before writing; a Task ID or unavailable classification cannot reach the 26-argument save. Room metadata changes and per-occurrence completion/skip/start paths are likewise scoped. This supplements, and does not replace, server membership/assignment/RLS checks. No client Boolean grants database authority.

Home refresh now loads classified House Chore templates and calls the **existing single-template generator**, skipping inactive/archived templates. It does not invoke the unclassified Home-wide generator and accidentally generate Task occurrences. This remains the same Chores engine, not a new scheduler. The still-installed Home-generator wire decoder retains regression coverage.

`is_archived` is now recognized alongside old optional archive timestamps, so the installed schema's archived rows stay excluded from active lists. The original **26 named save parameters, UUID result and RPC name remain unchanged**; no classification argument or Task creation path was added to it.

## 2. Legacy editor safety and field preservation

The actual editor, draft normalization and existing serializer now retain **requiresPhoto, Room, Category, all assignee IDs and supported single/everyone completion**. Existing roomless records remain roomless unless the user deliberately selects a room; loading no longer silently substitutes Other. Hidden category/photo fields survive title/metadata edits. New photos still default OFF.

Unsupported completion semantics, Task/unknown classifications, missing/noncanonical recurrence shapes or invalid dates/zones cannot load into an editable supported record. Inactive hidden recurrence fields are rejected rather than discarded, and existing timed rules retain seconds during metadata-only saves. A member refresh retains existing IDs and blocks an unsafe edit if an assignee is unavailable; it does not silently remove that person. Async room/template loads are checked against the active Home/cancellation/generation. Date-only rules use their stored timezone throughout decode, picker display and serialization.

**Deliberate boundary:** supported existing records can save template metadata without replacing/generating future work. Existing scheduled occurrences/snapshots remain unchanged. Recurrence/assignee changes, retirement, future replacement/refresh and global rescheduling are guarded **before RPC access** by `HouseChoreCompatibility.futureScheduleEditsAvailable=false`; corresponding reschedule/delete controls are disabled. They need reviewed effective-date/retire semantics before activation. This limitation is explained in the existing editor footer; the implementation does not pretend the undeployed recurrence upgrade is available.

Photo-required completion with a nil/blank reference is rejected before the submit RPC, as well as by S1. Existing photo-required Submit/Home-board controls are unavailable with a concise explanation. No fake reference or photo-requirement bypass was introduced. A separately reviewed upload/reference/Storage flow remains required before enabling photo completion.

## 3. Rewards decoder compatibility

`ChorePointTransactionType` and the Rewards labels now support all six actual backend values:

`chore_earned`, `admin_adjustment`, `reward_redemption`, `reward_refund`, **`task_earned`**, **`task_reversal`**.

Fresh read-only enum inspection confirmed these labels. The mixed-history regression decodes actual production transaction DTOs and preserves server-provided positive/negative deltas and totals. No transaction is generated, relabeled, awarded or reversed client-side. Existing reward/redemption/history handling remains. The classification column introduces no ledger values; Weekly Tasks use the existing Chores completion engine, while the two task-specific ledger values already belong to legacy Daily Tasks accounting.

## 4. Calendar fixes and precise isolation

The installed occurrence table has **no `calendar_event_id`**. Legacy linked-event lookups now return no linkage without querying the absent column; the link/update payloads and SQL requests that wrote unavailable columns are removed. Optional old decoding fields may remain for response compatibility; they do not initiate transport calls.

`ChoreCalendarSyncService` now leaves authoritative dated Chore occurrences unchanged and creates/deletes **no Calendar events**. Unsupported occurrence/event rescheduling fails before either side is written. This removes the prior create-event → failed-link → orphan/retry-duplicate sequence. Nonempty repeated synchronization and failed-reschedule cases are tested with inert services.

**Unavailable:** automatic Chore-to-Calendar mirroring, resolving old Calendar IDs back into Chore occurrences, linked-event rescheduling, and unreviewed future-schedule replacement/retirement. Existing Calendar objects are preserved; no automatic orphan cleanup is attempted. If atomic linking/mirroring is required later, it needs an approved authoritative server contract, not another client column workaround.

**Preserved:** standalone Homey Calendar event operations and Apple/Google Calendar integrations. Their source is unchanged and existing synthetic adapter/lifecycle/DST/privacy regression suites pass. Chore dates remain visible in Chores through the existing occurrence engine. No global Calendar removal or new database column/recurrence engine was introduced.

## 5. Home-local date results

Recurrence date strings now decode strictly using the rule's Home timezone before conversion to editable Date values. The editor's calendar, picker environment, local-time composition, summaries and save payload use that same calendar, including when the selected Home's current zone differs from an existing stored rule. Invalid zones/dates fail closed rather than substituting the device zone. New Chore generation horizons use calendar-day arithmetic in the Home timezone.

Occurrence/detail/card due dates and activity-history timestamps use selected Home/stored-rule timezone context. Existing occurrence `due_local_date` remains a logical transport date; it is not fed through a device-zone Calendar to rewrite a rule. The shared standalone Calendar date parser was not globally changed.

Deterministic tests cover four zones (Los Angeles, New York, Tokyo, Auckland), midnight/year boundaries, invalid dates/zones, Home/device or stored-rule-zone differences, date-only decode/edit/save round trips, Weekdays/Weekends and multiple assignees. DST tests require **23-hour and 25-hour calendar days**, not fixed 86400-second stepping. Optional recurrence effective-date SQL remains undeployed and all related editing stays gated.

## 6. Parent PIN V2 preparation

Reused **HomeAdminSessionService, HomeAdminAccessController and the existing accessible PIN entry UI**. No second PIN implementation or new authentication system was created. Current production remains:

```swift
HomeAdminPINContract.installed == .legacy
HouseholdHubActivation.pinV2Authoritative == false
```

The service already implements exact typed one-row V2 outcomes **ok / incorrect_pin / locked**, nullable fields, durable retry deadlines, valid owner/admin roles and server expiry. This phase additionally rejects whitespace-only successful tokens/display names. Synthetic tests cover these outcomes, malformed/expired responses, lockout restoration, Home/account/Auth-session changes, stale responses, revoked/expired authorization, relock on permission failure and no locally invented expiry extension. The local store contains only non-secret retry deadlines; the server remains authoritative for lockout and review authorization.

The existing transport gates V2 before SDK access while undeployed, binds requests to the actual current Auth session and never retries a denied/failed V2 request via legacy. Normal Approve/Request Redo retain their server-issued admin-session RPC. Restricted reads/review and QR routes remain separately gated. No child-completion capability or client Boolean becomes parent authority.

Fresh catalog reads confirm `unlock_home_admin(uuid,text)` still exists with its original definition MD5 **46abdb034cf8478b45ded1dfce5d2339** and typed legacy result, while `unlock_home_admin_v2` is absent. The retained six-argument token-authorized review contract remains installed. These are metadata observations, **not real PIN/issued-user runtime success**; no live PIN was submitted.

## 7. Concrete older-client and PIN transition plan

**Observed source/build identity:** current project advertises **1.0.0 (15)**, bundle `JohnnyLaroco.HomeyiPad`; both current compiled configurations still choose legacy. Tracked HEAD also directly calls legacy unlock. No App Store Connect/TestFlight or installed-device release inventory was accessed, so an exact list of distributed older builds cannot honestly be asserted. Treat every supported build without a verified V2 selector as legacy; the developer must inventory installed build numbers before authorizing S3.

The selector is a **compile-time constant**, with no remote switch or runtime RPC discovery. Current builds cannot switch to V2 without a new signed build. The existing coupling to `pinV2Authoritative` must be reviewed explicitly in the future cutover; enabling ordinary PIN V2 does not authorize enabling board/enrollment/QR/restricted-review gates.

| Situation | Expected behavior / required action |
|---|---|
| This compatibility build installed before S3 | Continues legacy PIN routing; no premature V2 call |
| Future V2-enabled successor installed before S3 | V2 endpoint is absent; unlock must fail locked/unavailable, with no legacy fallback. Prevent early rollout |
| S3 commits while a supported iPad still uses legacy | Legacy unlock intentionally raises `0A000`; this prepared service shows Update Required. Older releases may show a generic failure. Do not restore unsafe legacy unlock |
| S3 succeeds but successor delivery is delayed | Parent approvals remain unavailable on affected devices until upgraded. Other independently compatible features remain separate |
| V2 authorization/network/response failure | Remain locked or show failure; never switch RPCs or manufacture parent authority |
| Need to contain a failed transition | Stop affected parent actions, keep restricted/Task gates OFF, retain S1/S2/S3 security, distribute the verified successor. No automatic SQL rollback or unsafe unlock restoration |

Required future sequence:

1. Review/install this legacy-routed compatibility release on designated physical iPads and complete normal Chores/Calendar/PIN acceptance under separate release/testing authorization. No release was produced here.
2. Inventory all supported devices/builds; agree an upgrade requirement or explicitly approved parent-approval maintenance window. No verified mandatory-update enforcement exists in this work, so do not claim old installations can be forced offline by this client patch.
3. Separately prepare/review S3's exact guarded SQL and a successor signed build with **only the approved PIN V2 selector change**, retaining other gates OFF. Stage distribution timing; a compiled V2 selector cannot be remotely delayed after installation. Do not archive/upload or flip it in this task.
4. During the approved window, stop parent-approval use, install/verify S3, then distribute/install the V2 successor and verify every supported device. App delivery delays make a guaranteed short/zero-downtime transition unproven.
5. Under separate explicit live-test approval, verify genuine personal-account PIN success/incorrect/lockout, requester/Home/session binding, expiry/revocation and Approve/Redo. Restricted authorization and device provisioning require their own later staged approvals/canaries.
6. Reopen only verified actions. If supported older devices cannot be upgraded/excluded and the outage is not accepted, **stop before S3 deployment**.

## 8. Files modified

Intentional changes relative to task-start working files (earlier edits were preserved):

- `Tests/WeeklyTasksChecks.swift`
- `Tests/RestrictedHouseholdHubChecks.swift`
- `Tests/run-weekly-tasks-checks.py`
- `Homey/Features/Chores/ChoreEditorView.swift`
- `Homey/Features/Chores/ChoreHistoryView.swift`
- `Homey/Features/Chores/ChoresHomeHubView.swift`
- `Homey/Features/Chores/MyRewardsView.swift`
- `Homey/Features/Chores/ChoreOccurrenceDetailView.swift`
- `Homey/Features/Chores/HouseChoresView.swift`
- `Homey/Features/Chores/ChoreQuickSetupView.swift`
- `Homey/Features/Chores/MyChoresView.swift`
- `Homey/Features/MainApp/Views/HomeAdminPINContracts.swift`
- `Homey/Features/Chores/WeeklyTasks/WeeklyTasksReader.swift`
- `Homey/Features/Chores/WeeklyTasks/WeeklyTasksModels.swift`
- `Homey/Features/Chores/Drafts/ChoreTemplateDraft.swift`
- `Homey/Features/Chores/Models/ChoreModels.swift`
- `Homey/Features/Chores/Models/ChoreEnums.swift`
- `Homey/Features/Chores/Support/ChoreRepositoryError.swift`
- `Homey/Features/Chores/Support/ChoreDateFormatters.swift`
- `Homey/Features/Chores/Data/ChoreCalendarSyncService.swift`
- `Homey/Features/Chores/Data/ChoresRepository.swift`

Added `Homey/Features/Chores/Support/HouseChoreCompatibility.swift`, `Tests/Phase4DCompatibilityChecks.swift`, `Tests/run-phase4d-compatibility-checks.py`, this report and `Docs/WeeklyTasksPhase4DEvidence/`.

The existing 26-argument payload type is internally testable rather than file-private; it is not a new remote API. No Xcode project, identifier, signing/team setting, marketing/build number, Info.plist, camera entitlement or package pin was changed. Supabase Swift remains pinned at **2.53.0**. Existing iPad dirty/untracked changes were preserved. No Homey-iPhone file was intentionally written; final hash comparison is recorded in evidence. Xcode's preexisting UI-state file changed during builds and was retained, not reverted.

## 9. Regression tests actually executed

All tests used invented fixtures/inert transports or synthetic calendar adapters. No hosted business records, real PIN, Auth provider flow, EventKit permission or paid AI call was used.

| Command | Actual result |
|---|---|
| `python3 Tests/run-phase4d-compatibility-checks.py` | **91 actual production-core/editor/serializer assertions in Debug and 91 in Release; 49 source boundaries**, PASS |
| `python3 Tests/run-weekly-tasks-checks.py` | **65 Debug + 65 Release; 72 source boundaries**, PASS. Updated missing-type expectations to fail safe; retained home-generator object-shape coverage and added scoped House generation |
| `python3 Tests/run-restricted-household-hub-checks.py` | **112 Debug + 112 Release; 52 source boundaries**, PASS, including legacy PIN and V2 malformed-success additions |
| `python3 Tests/run-restricted-parent-approval-checks.py` | **67 Debug + 67 Release; 68 source boundaries**, PASS |
| `python3 Tests/run-family-hub-qr-checks.py` | **112 Debug + 112 Release; 104 source boundaries**, PASS |
| `zsh Tests/run-apple-calendar-checks.sh` | Synthetic production-core/provider privacy/lifecycle/all-day DST checks and source contracts, PASS |
| `zsh Tests/run-google-calendar-oauth-checks.sh` | Synthetic OAuth/selection/Calendar lifecycle and source contracts, PASS |
| `git diff --check` | PASS |

The new harness compiles the **actual ChoreEditorViewModel, models, draft, serializer, compatibility policy and isolated Calendar service** with inert repository/Calendar dependencies. It verifies actual editor hidden-field and nil-room retention, unsupported/task editor denial, preserved assignees, member-removal blocking, metadata-only saving, no future generation/retirement, seconds-preserving timed rules, rejection of hidden fields the editor cannot retain, classification-filtered history with raw pagination counts, nonempty repeated mirror no-op and failed reschedule without Calendar writes. It does not replace production normalization with a test copy.

Existing suites retain normal PIN/approval, restricted/QR gates, Home/session changes and Daily Tasks wiring checks. No Daily Tasks source or engine was changed. Source-boundary checks and fake transports are not real gateway authorization proof. Physical iPhone/iPad interaction, accessibility and signed-install acceptance remain **pending**; simulator runtime/sign-in is neither required nor attempted.

## 10. Final Debug and Release build results

Both final builds succeeded, exit **0**, Xcode **27.2 (27B52)**, `Homey.xcodeproj` / `Homey`, **generic physical iOS device**, `CODE_SIGNING_ALLOWED=NO`. Pinned package resolution was enforced with automatic resolution disabled. DerivedData/package caches stayed under `/private/tmp/homey-ipad-final-build`.

```sh
xcodebuild -project Homey.xcodeproj -scheme Homey -configuration Debug \
  -destination 'generic/platform=iOS' -derivedDataPath /private/tmp/homey-ipad-final-build \
  -clonedSourcePackagesDirPath /private/tmp/homey-ipad-final-build/SourcePackages \
  -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile CODE_SIGNING_ALLOWED=NO build
```

Release used the same command with `-configuration Release`. Final logs: `/private/tmp/homey-phase4d-debug.log`, `/private/tmp/homey-phase4d-release.log`; durable summary: `WeeklyTasksPhase4DEvidence/BuildResults.json`. These are unsigned compile builds, not archives or signed-device installation proof. Project actor-isolation/deprecation warnings remain under current settings; no Swift 6 migration or unrelated warning cleanup was performed.

An intermediate build found an unhandled new ledger enum in the Rewards label switch; it was fixed and both final configurations passed. The new offline harness initially needed the app's bare-slash-regex compiler flag; that was corrected without changing production validation. One edit batch was rejected before execution because it inherited the iPhone working directory; explicit iPad cwd/path checks resolved the review issue and the batch then ran in the authorized repository. No iPhone changes resulted.

## 11. Remaining blockers before S3

- Actual supported/installed iPad build inventory and a concrete accepted upgrade/maintenance window.
- Separately approved S3 package preflight/deployment and separately reviewed signed V2-selector successor. Current production selector intentionally remains legacy.
- Designated physical-device compatibility/PIN/approval acceptance and genuine-session authorization/lockout checks, under separate live-PIN authorization. No simulator requirement is introduced.
- Photo upload/reference authorization and atomic Calendar mirroring remain unavailable; keep those operations disabled. They are not a reason to weaken S1 or add schema workarounds.
- Future recurrence/retire editing semantics remain separately unapproved; keep their compatibility gate OFF even if S3 is later installed.
- Restricted device Auth/provisioning/QR/parent-read gates stay independently OFF and require their own later contracts/tests/approvals.

## 12. GO / NO-GO recommendation

**GO for client compatibility preparation and a separate S3 preparation stage.** Source fixes and deterministic regressions are complete, with Debug/Release builds passing. **NO-GO for S3 installation/cutover now:** supported legacy devices would lose PIN access if S3 were installed without the separately coordinated successor/maintenance transition. This task authorizes no deployment or activation.

S1/S2 remain unchanged hosted; all **24 existing cross-platform gates remain OFF** (14 iPad, 10 iPhone). No new accounts/Homes, task/points records, live PIN attempts, data deletion/reset, Auth/Edge change or release artifact was produced. Existing application/repository work remains preserved.
