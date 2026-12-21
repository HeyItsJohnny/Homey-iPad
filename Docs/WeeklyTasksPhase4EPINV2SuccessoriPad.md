# Phase 4E — Parent PIN V2 successor preparation, iPad

December 13, 2026. **GO for offline successor preparation; NO-GO for S3 cutover or distribution now.** S1/S2 installed and S3 absent are the supplied current backend state, consistent with Phase 4D evidence. No new hosted inspection or application RPC was performed. This task creates an unsigned compile check, not a releasable successor. Homey-iPhone was read-only; existing working-tree changes were retained.

## Current routing and ownership

| Route | Selection and authority |
| --- | --- |
| Personal account → dashboard Admin → `AdminAccessView` / shared `HomeAdminPINEntryView` | Dashboard owns `HomeAdminAccessController`; its default `HomeAdminSessionService` uses `HomeAdminPINContract.installed`. Both ordinary Debug and Release select legacy `unlock_home_admin`. |
| Normal unlocked Admin approvals and Trip reviews | Existing queue/review services remain intact. Chore Approve/Request Redo retains `review_chore_submission_with_admin_session`, requested Home, parent token, original submission ID, decision, explicit nullable admin note/points, and UUID result. No review identity or awarding logic changed. |
| Future restricted Family Hub → Pending Approvals sheet | `RestrictedHubParentPINService` explicitly requests V2, but requires `RestrictedApprovalActivation.available` and matching Home before SDK access. That gate still requires the independently disabled restricted hub/PIN prerequisites. No restricted route is activated by ordinary V2 selection. |
| Debug restricted preview | Existing clearly labeled synthetic service, no hosted requests or real PIN comparison. Unchanged. |

Selection used to be a runtime expression over the immutable `HouseholdHubActivation.pinV2Authoritative=false` constant. It now uses conditional compilation for ordinary personal-account PIN routing. There is no remote selector, persisted preference, SDK probing or fallback. The native transport permits only the selected contract before accessing Auth/RPC. Both RPCs retain exactly `requested_home_id` and `requested_pin`; the shared Supabase client/session remains the transport owner.

The controller accepts only a server-returned session. It holds the parent token in memory, scopes state to Home/requester account/Auth SID and authorization generation, suppresses duplicate unlocks, rejects late/expired/cancelled results, and best-effort revokes late successes. Home/account/SID/logout/background/navigation/dismissal changes clear access through existing dashboard/controller wiring. Local retry deadlines are non-secret UX hints scoped by project/Home/account/SID; they neither reset server counters nor authorize a session. Review activity keeps the original server-confirmed expiry because review responses return no replacement expiry.

Current project: `Homey.xcodeproj`, shared scheme/target `Homey`, Debug/Release, iPad family 2, target minimum iOS 27.0, Swift language mode 5, bundle `JohnnyLaroco.HomeyiPad`, team `JA38J3EZWJ`, **1.0.0 (15)**, pinned Supabase Swift **2.53.0**. Project, entitlements, signing, version/build numbers and dependency pins were not edited in Phase 4E. This identifies source/build settings, not installed-device inventory.

## Explicit successor mechanism and distribution hold

`HOMEY_PARENT_PIN_V2_COMPILE_CHECK` deliberately selects `.v2`; its absence selects `.legacy`. It is absent from every Xcode project configuration and scheme. It does not read or set any hub, QR, Weekly Tasks or approval activation flag. `HouseholdHubActivation.pinV2Authoritative` now belongs only to the restricted activation boundary.

A successor flag in a non-Debug compilation triggers a `#error` explaining that distribution is held pending approved S3 cutover. This prevents an accidental ordinary Release/archive cutover. Normal Release remains legacy. Rather than duplicate configurations/schemes and risk inherited signing/release settings, the explicit check is:

```sh
zsh Scripts/build-parent-pin-v2-compile-check.sh
```

The script accepts **no arguments or build overrides**, fixes Debug/generic physical iOS destination, supplies the flag, disables signing and signing requirements, uses unique temporary DerivedData, enforces resolved package pins, and runs only `build`. It reuses `/private/tmp/homey-ipad-final-build/SourcePackages`; that local pinned package cache must exist. It performs no archive/install/export/upload. The resulting unsigned app is compile evidence only, not a signed installation or distribution artifact. An archive/action override is tested and rejected. No release automation or scheme was added.

This is a preparation hold, not an immutable defense against a developer deliberately changing source or manually signing a Debug app. Do not sign/install/distribute this check. A future **separate approved source/release change** must remove/replace the compile-only hold, select V2 for the reviewed successor, allocate its actual unique distribution build number, validate it, and approve the concrete artifact. This task does not create that artifact or bypass that approval. Current production routing stays legacy.

## V2 response, security and errors

Reviewed the iPhone Phase 3B/4A reports and actual prepared S3 SQL at `Homey-iPhone/supabase/review/weekly-tasks-shared-hub/01_shared_hub_security.review.sql`, read-only. The unlock result has exactly one row with `outcome`, nullable `retry_after`, `session_token`, `admin_user_id`, `admin_role`, `admin_display_name`, `expires_at`.

| Condition | Client behavior |
| --- | --- |
| `ok` | Requires nonblank token/name, UUID parent, Owner/Admin role, no retry deadline and a future server expiry. Only then creates the in-memory session. |
| `incorrect_pin` | Rejects success fields and retry deadline; shows Incorrect PIN. No automatic request replay. |
| `locked` / `retry_after` | Rejects success fields; requires a future valid server deadline; locks and displays the deadline. Subsequent submission is suppressed until that deadline. |
| Missing V2 function (`PGRST202`, `42883`) | New sanitized message: “Parent PIN is temporarily unavailable. Please try again later.” No endpoint probing, fallback or invented session. |
| Legacy retired (`0A000`) | Existing “Update Homey to use Parent PIN.” S3 keeps the old signature but intentionally closes it. |
| Malformed, unknown, empty/multiple rows, expired result | Fails closed. No local successful PIN comparison or Boolean authority. |
| Network uncertainty | Remains locked; generic existing failure message, no automatic retry. A server attempt/session may have committed; the client never pretends it confirmed success. |
| Home/account/SID changes during unlock | Native transport checks current SDK user/SID/expiry after await; controller also rejects superseded Home/requester attempts. |
| Revocation, removed/demoted parent, invalid/expired Auth/session | Server validator checks actual live requester SID, Home/token hash/expiry/revocation and current parent role. Existing review denial handling relocks on `42501`, JWT denial codes or invalid/expired/revoked session errors. A local cached token never overrides that decision. |

The prepared S3 limiter persists incorrect attempts and returns typed outcomes rather than rolling accounting back through exceptions; five failures cause its fifteen-minute lockout. Success expires after five minutes. These are reviewed SQL semantics, **not new live-server proof**. No counters or server sessions were created here. Error copy uses the existing inline PIN message, with existing text styles/accessibility and no technical backend details/new alert or layout.

Error-code reference: [PostgREST errors](https://docs.postgrest.org/en/stable/references/errors.html). [Supabase changelog](https://supabase.com/changelog.md) was checked; no dependency upgrade or new SDK API is used.

## Exact operational transition and inventory

1. **A — now, S3 absent:** retain supported legacy-compatible installed iPads and current default build behavior. Keep all activation gates OFF. Preparation is not permission to deploy.
2. Before authorizing a window, inventory supported physical devices: responsible operator, platform/OS, installed app version/build, current legacy/V2 contract, update channel, ability to obtain/install the approved successor, expected update delay, acceptance owner, and devices that will remain out of service. Obtain actual evidence from operators/distribution records. No exact installed/older-device counts are established here. Coordinate the corresponding iPhone owners and approved backend package fingerprint/preflight.
3. **B — approved successor held:** separately review the distributable V2-only source/configuration, allocate a unique build, build/sign/test it under the appropriate authorization, and arrange a controlled release hold. Do not distribute V2 to supported devices while S3 is absent. The compile-only artifact from this task cannot fill this step.
4. Agree a maintenance window with a named operator and explicit pause/hold/resume criteria. Confirm the approved artifact's distribution readiness and every supported device's upgrade plan before proceeding. Pause affected Parent PIN approval/review operations and secure/relock active clients before S3 work; an operational announcement alone is not a server enforcement mechanism. Separately approve any necessary enforcement and genuine acceptance actions.
5. **C — install and verify S3 during the pause:** separately authorize the exact backend package; run its reviewed preflight/install/catalog/ACL/API verification, preserve S1/S2, verify the V2 shape and closed legacy endpoint. This task performs none of these actions. Do not activate restricted Auth, enrollment, QR or tasks as part of personal-account PIN cutover.
6. **D — distribute/upgrade:** after S3 verification, release the approved V2 successor and explicitly confirm installation/build identity on each supported device. TestFlight/App Store review, propagation, manual updates and offline devices can extend the outage beyond the planned window. Updates are not instantaneous or guaranteed. Legacy devices stay unavailable for affected parent operations after S3; do not restore the unsafe legacy verifier or add fallback. If readiness cannot be guaranteed, defer S3 before installation; after installation, contain/continue the pause.
7. **E — genuine acceptance under separate authorization:** on designated physical devices verify genuine correct PIN, durable incorrect/lockout/retry behavior, expiry/revocation, changed Home/account/SID, removed/demoted parent, normal Chore Approve/Request Redo identity and once-only results, and ordinary Trip/Chores/Daily Tasks nonregression. Restricted PIN/QR/task acceptance waits for its own backend/activation prerequisites; it is not granted by this personal-account cutover.
8. **F — resume:** resume affected parent operations only after server checks and each supported device's required upgrade/acceptance evidence pass. Explicitly isolate unsupported/not-upgraded devices. If verification fails, keep affected operations paused and contain using the approved package; do not roll back PIN defenses or manufacture client authority.

No date, duration, supported-device list or distribution SLA is invented. Those are required inputs to a separately approved window, not evidence this task can infer.

## Files changed in Phase 4E

- `Homey/Features/MainApp/Views/HomeAdminPINContracts.swift`: independent ordinary selector, compile-only successor/Release guard, missing-V2 error mapping.
- `Homey/Features/MainApp/Views/AdminAccessView.swift`: sanitized service-unavailable error case/copy only.
- `Scripts/build-parent-pin-v2-compile-check.sh`: fixed unsigned check.
- `Tests/ParentPINSuccessorChecks.swift`, `Tests/run-parent-pin-successor-checks.py`: actual service/transport/controller build modes and failures, denied Release and action overrides.
- `Tests/run-restricted-household-hub-checks.py`, `Tests/run-phase4d-compatibility-checks.py`: replace obsolete coupling assertion with independent selection/default-project safeguards.
- `Tests/run-restricted-parent-approval-checks.py`: additionally run unchanged protected queue/PIN core under successor flag, proving restricted gates still deny before SDK access.
- This report.

## Tests and builds

### PIN and activation checks

| Check | Result |
| --- | --- |
| `python3 Tests/run-parent-pin-successor-checks.py` | PASS: 24 default Debug + 24 optimized default Release + 27 successor assertions; successor Release compile denied; project flag absence and script action rejection checked. |
| `python3 Tests/run-restricted-household-hub-checks.py` | PASS: 112 assertions per Debug/Release; 52 source boundaries. |
| `python3 Tests/run-restricted-parent-approval-checks.py` | PASS: 67 assertions each in Debug, Release **and successor**; 68 source boundaries. Restricted PIN/queue/review still deny before SDK access. |
| `python3 Tests/run-family-hub-qr-checks.py` | PASS: 112 assertions per Debug/Release; 104 source boundaries; iPhone QR serializer read-only. |
| `python3 Tests/run-weekly-tasks-checks.py` | PASS: 65 assertions per Debug/Release; 72 source boundaries. |

New tests execute the actual native PIN transport/service/controller with synthetic SDK responses, including selected RPC/request keys, wrong-contract pre-SDK denial, missing/retired/denied backend, timeout, expired/empty responses, account/SID/logout change during await, duplicate suppression, late Home-switch revocation, V2 incorrect/locked/deadline and no fallback. Existing PIN/queue suites cover nullable/malformed outcomes, expiry, revoked/denied sessions, requester changes, retry restoration and selected approval/redo identity. No local Boolean can generate a successful production PIN session.

### Chores, Calendar and Auth regressions

- `python3 Tests/run-phase4d-compatibility-checks.py`: PASS, **91 actual model/editor/Calendar/ledger/date assertions per Debug/Release**, 49 source boundaries. Preserves House Chores classification/editor safety, hidden metadata, multiple assignees, dates, disabled future edits/photo completion and Calendar isolation.
- `zsh Tests/run-apple-calendar-checks.sh`, `zsh Tests/run-google-calendar-oauth-checks.sh`: PASS, provider selection/lifecycle/scoping/privacy/date/DST and transport/wiring checks.
- `zsh Tests/run-apple-sign-in-checks.sh`, `zsh Tests/run-google-sign-in-checks.sh`, `zsh Tests/run-email-verification-checks.sh`, `zsh Tests/run-password-recovery-checks.sh`, `zsh Tests/run-account-passkey-checks.sh`, `zsh Tests/run-household-invitation-checks.sh`: PASS.
- `zsh Tests/run-device-unlock-checks.sh`: PASS, **84 actual service checks** plus source contracts. Initial sandboxed runs failed only the cross-process UserDefaults restoration check; the same unchanged test passed with permission to persist/remove its randomly named synthetic preference suite. No live biometric/Auth account was used.
- `zsh Tests/run-trips-hub-checks.sh`: PASS, existing Trip/Calendar intent, identity, duplicate/retry/reconciliation and scope regressions.
- `git diff --check`: PASS.

Normal approval services/payloads, Daily Tasks, Chores/Calendar/Auth production sources, all 14 iPad activation constants, project settings and dependency pins are unchanged against the **404-file task-start snapshot**. Only the five intended existing source/test files changed, plus the already-dirty Xcode UI-state file observed changing during work and left untouched. Four new deliverable files were added. Existing earlier work was not reverted. Daily Tasks preservation is source comparison/existing wiring coverage, not new physical runtime proof.

### Generic physical-device builds

Default **Debug** and **Release**: PASS, exit 0, Xcode 27.2 / iOS 27.2 SDK, scheme `Homey`, generic physical iOS destination, unsigned (`CODE_SIGNING_ALLOWED=NO`). Both retain legacy selection. Command:

```sh
xcodebuild -project Homey.xcodeproj -scheme Homey -configuration Debug \
  -destination 'generic/platform=iOS' -derivedDataPath /private/tmp/homey-ipad-final-build \
  -clonedSourcePackagesDirPath /private/tmp/homey-ipad-final-build/SourcePackages \
  -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile \
  CODE_SIGNING_ALLOWED=NO build
```

Release substitutes `-configuration Release`. Logs: `/private/tmp/homey-phase4e-debug.log`, `/private/tmp/homey-phase4e-release.log`. Initial sandbox cache denial was resolved through approved Xcode cache access. Existing project isolation/deprecation warnings remain; no unrelated warning cleanup occurred.

Successor unsigned Debug app build: **PASS, exit 0**, `BUILD SUCCEEDED`, separate DerivedData `/private/tmp/homey-pin-v2-compile.Eh2NMh`. Uses the fixed script above and its separate temporary DerivedData, with inherited package compilation conditions retained. The initial fresh build omitted `$(inherited)` when supplying the flag and could not resolve C package modules; corrected the script without changing dependencies or project settings. Log: `/private/tmp/homey-phase4e-successor.log`.

Regression logs: `/private/tmp/homey-phase4e-pin-tests.log`, `/private/tmp/homey-phase4e-regressions.log`, `/private/tmp/homey-phase4e-device-unlock.log`. Synthetic tests compile production logic with inert SDK/security dependencies; they do not prove hosted authorization or physical-device behavior. No live PIN, personal record query, SQL mutation, Auth account, paid test, archive, IPA or upload is involved. Remaining physical checks include signed installation, keypad accessibility/Dynamic Type/VoiceOver, background/relock and genuine scoped server PIN/lockout/review acceptance during the separately authorized window. No simulator runtime was required or attempted.

## Remaining blockers and decision

**GO: controlled successor preparation. NO-GO: actual S3 cutover/distribution now.** Required next evidence: supported-device inventory and accepted maintenance/update delay, separately reviewed shippable successor/artifact identity, exact S3 deployment authorization and verification, genuine authorized server/physical acceptance, and documented resume owner. All restricted hub/QR/Weekly Tasks/parent approval activation flags remain OFF; photo and recurrence safety gates remain OFF. Existing House Chores compatibility work and Daily Tasks are preserved. This report is not deployment or activation approval.
