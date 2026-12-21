# Homey-iPad Phase 5F — Family Hub Release activation

December 15, 2026. **Nine reviewed restricted gates ON; five personal Weekly Tasks gates and future recurrence editing OFF.** Standard **Homey / Release**, **1.0.0 (16)**, generic physical iOS build **PASS**. Source is prepared for one coordinated TestFlight acceptance. No Debug application, simulator, Xcode Run, hosted mutation, real account/device/task operation, PIN attempt, archive, upload, signing or installation occurred.

## Scope and backend evidence

Working directory and Git root both verified as `/Users/johnnylaroco/Desktop/Homey-iPad`. Existing uncommitted work preserved; Homey-iPhone read only. Read the Phase 5B, official PIN V2, QR and protected approvals reports/current implementations, plus iPhone Phase 5D and Phase 5E reports and their final execution evidence.

The Phase 5B report remains historical: its Auth-hook/canary/provisioning blockers were subsequently resolved by the separately authorized iPhone backend work. No SQL stage remains pending.

| Evidence | Verified state / limit |
| --- | --- |
| Fresh connected project inventory | `czddjigvnliclcjyxqoc`, Homey, ACTIVE_HEALTHY, PostgreSQL 17.11.0.003. |
| Fresh Edge inventory | `homey-provision-household-device`, ACTIVE v1, `verify_jwt=true`. Bundle `48d84593e8943b7804535ab6f8619c7d8606d63c90526214b9e23e277ce728d8`, source package `b03257fb5b833e3531b90107f94db6a4c23e7d1489a2a7012f9b266a1e4f329c`; both match the approved deployed Phase 5E evidence. |
| Reviewed Phase 5D genuine Auth evidence | Restricted and ordinary native first tokens, server `/user`, refresh, replay rejection and restricted ordinary-profile denial passed. Exact composed hook enabled and actual invocation observed. Canary accounts quarantined; no canary repeated here. |
| Reviewed final Phase 5E Auth configuration | Hook enabled, exact URI `pg-functions://postgres/homey_hub_private/access_token_hook`, native OTP 3600 seconds; verified readback and preserved providers/settings. Device namespace `devices.homeyfamilyapp.com`. |
| Reviewed Phase 5E committed controls | Existing S5 `enabled=true`, `hook_verified=true`, committed transaction 15848, unchanged hook URI/body/SQL protections. This task reviewed recorded independent readback; it did not select live control/business/Auth records or issue a fresh Management API configuration request. |
| Fresh routine catalog | Fourteen relevant S3–S7/helper/hook/S6 routines: exact signatures, results, security-definer/search path, grants and source hashes. All overlapping Phase 5B routine hashes unchanged; S6/hook evidence matches Phase 5E. |

Fresh metadata is retained in [HomeyPhase5FInstalledContracts.json](HomeyPhase5FInstalledContracts.json). Read-only hosted activity was limited to inventories and bounded `pg_proc`/`pg_namespace` metadata. No application RPC was called. No secrets, Auth users, family profiles or device/task records were retrieved.

## Exact activation

The immutable declarations below are **true** in production source, identically for the standard Debug tooling and Release build. No environment switch, remote master switch, alternate scheme or local JWT privilege grant was introduced.

| Type | Enabled declarations |
| --- | --- |
| `HouseholdHubActivation` | `authHookVerified`, `enrollmentEnabled`, `boardReadsEnabled`, `completionEnabled`, `pinV2Authoritative` |
| `FamilyHubQRActivation` | `signInEnabled` |
| `RestrictedApprovalActivation` | `readContractInstalled`, `queueReadsEnabled`, `reviewEnabled` |

All five `WeeklyTasksActivation` declarations remain **false**: `classificationInstalled`, `hostedReadsEnabled`, `completionEnabled`, `approvalsEnabled`, `photoCompletionReady`. The restricted root uses `WeeklyTasksModel(reader: hub)` and the S3 capability reader, not `HostedWeeklyTasksReader`. `HouseChoreCompatibility.futureScheduleEditsAvailable` remains **false**. Photo-required completion and protected photo review remain denied.

## Real entry, authentication and pairing

Signed-out **Set Up as Family Hub → Scan QR Code** now becomes available through the existing Release route. `FamilyHubQRScanner` uses actual AVFoundation camera permission/capture/QR metadata; no preview or fixture exists in the app target. Malformed, stale, replayed, wrong-project and wrong-target payloads are rejected. Camera cancellation/backgrounding stops capture and clears temporary state.

Redemption uses the existing shared Supabase client and pinned supabase-swift 2.53.0 `verifyOTP(tokenHash:type: .email)` path. The one-attempt protocol intercepts only the trusted project's QR verification request during its exclusive lease; ordinary Auth/PKCE requests retain their normal transport handling. It prevents silent replay of a possibly consumed hash. No SDK upgrade or new API was needed.

The entry requires no published or SDK personal session. The Phase 5B unconditional bootstrap remains intact: fresh server user/native restricted role, project, subject, live SDK user/SID/role and expiry must match before restricted routing. Invalid/unknown contexts never enter personal profile recovery or Home onboarding. Local claim parsing remains isolation/scope checking, not server authentication proof. The server independently validates live session, device and capability authority on each protected operation.

QR sign-in does **not** authorize completion. The separate household authorization code must be claimed through `claim_household_hub`; the result must match the expected Home before storage. Capability storage remains project/Home/user/SID scoped, nonsynchronizing, `WhenUnlockedThisDeviceOnly`, outside extension/shared credential storage. Personal Owner/Admin sessions are never retained as the hub's operating identity.

## Weekly Family view and points boundary

Existing server-backed Monday–Sunday navigation, Home timezone/logical dates, Today shortcut, member-specific rows and independent statuses remain. Child completion submits the selected occurrence/assignee pair under the cooperative shared-device capability; it does not claim the tapped member is the authenticated operator. No PIN is requested for eligible completion.

- Approval OFF: existing S3/private engine completes and credits once; client reconciles from a fresh board.
- Approval ON: `awaiting_approval`; no local points credit, then protected parent review and authoritative refresh.
- Photo required: completion remains disabled; no nil-photo bypass.
- Loading/errors remain visible. Added explicit **No tasks this week** and **No tasks for this day** messages for successful empty results. No sample tasks or invented members were added.

**Contract limitation:** installed `get_household_hub_week` returns assignment status and `points_value_snapshot`, not point-ledger balances or awarded-point totals. The iPad displays these returned task point values and reconciles server status after completion/review. It does not sum snapshots into a fabricated Rewards balance or optimistically increment points. A requirement for a separate authoritative balance/earned-total display is **not satisfied by this RPC**; it needs an approved restricted server contract exposing actual ledger totals. No unrestricted Rewards/table access or backend change was introduced here. Final acceptance must verify real once-only credit in the existing authoritative Rewards surfaces, and must not mistake task point labels for an account balance.

## Protected parent approvals and RPC parity

**Pending Approvals** opens the existing PIN V2 controller. Protected item details require a valid server-issued parent session before S7 read. `HomeAdminPINContract.installed` remains unconditionally `.v2`, calling only `unlock_home_admin_v2`; failures never probe or retry legacy.

| Operation | Exact installed boundary retained |
| --- | --- |
| Claim/rotate/lock | `claim_household_hub(requested_authorization_code)`; rotate/lock `requested_capability`; reviewed result token/deadline/Home shapes. |
| Board | `get_household_hub_week(requested_capability, requested_week_start)` JSON v1; seven local days, bounded unique occurrence/member assignments. |
| Complete | `complete_household_hub_assignment(requested_capability, requested_occurrence_id, requested_assignee_user_id)` v1 identity/status/approval result; capability has no parent review authority. |
| PIN | `unlock_home_admin_v2(requested_home_id, requested_pin)` typed ok/incorrect/locked outcomes, retry-after, scoped parent identity/token/deadline. |
| S7 queue | `get_household_hub_parent_approvals(requested_session_token, requested_page_size, requested_after_submitted_at, requested_after_submission_id)` JSON v1; exact requester/Home/SID/admin identity, deadline, bounded pagination and timestamp/submission cursor. Restricted-role grant retained. |
| Approve / Request Redo | Existing `review_chore_submission_with_admin_session` six arguments: Home/token/original submission/decision plus explicit null note/points. Correct member/submission identity retained; points stay server-owned. |

Every inspected security-definer/search-path/grant/hash boundary matches reviewed installation evidence. No DTO, RPC signature, SQL, grant or unrestricted transport substitution was needed. Queue and board reconcile after successful results; uncertain mutations are not blindly retried. Missing function, denial, invalid session, lockout, expiry, device revoke, scope changes, background and logout continue to relock/clear protected state and reject late responses. Photo evidence remains unavailable and photo decisions are denied before mutation.

## Official Release guard

`Scripts/validate-release-build.py` now has an explicit per-file/per-declaration expected-value map: precisely nine true and six false, including recurrence. A disabled required restricted gate fails the guard just as an enabled unsupported gate does. No folder-wide activation or enable-all runtime switch was added.

All existing protections remain: only Homey scheme, only standard Debug/Release configurations, Release Archive/Profile, optimization/whole-module compilation, physical destination, no Debug/fixture/obsolete selector flags, unconditional PIN V2/no legacy fallback, exact project/bundle/team/version settings, entitlements/callbacks/privacy descriptions, app source inputs and developer/fixture exclusion. Script sandboxing remains ON.

Guard mutation coverage now checks **every one of the 15 declarations independently in the wrong state**, alongside all prior identity/SDK/fixture/scheme/selector negative cases. Disabled-gate SDK-denial tests remain as isolated test-copy variants; production constants are never made mutable.

## Regressions and standard Release build

All final checks **PASS**, entirely offline/synthetic. Standalone Swift production-core tests run Debug and optimized Release executables on the host; these are not Debug app/simulator tests. Fixtures remain in Tests/temporary files outside the app. The hub, QR and approval runners also compile an isolated optimized `ReleaseDisabled` variant to preserve the old pre-SDK denial negatives without changing production declarations.

| Suite | Result |
| --- | --- |
| Restricted bootstrap | 47 assertions per mode plus unconditional server-verified routing/isolation boundaries. |
| PIN V2 successor | 27 assertions per mode, missing V2/incorrect/locked/expiry/no fallback. |
| Restricted hub / pairing / Keychain / completion / lifecycle | 114 assertions per active mode, 115 disabled, 52 source boundaries; exact transport keys, invalid SDK identity, member-specific completion, photo denial, once-only/uncertain handling, scope/storage/lifecycle negatives retained. |
| QR | 113 assertions in each active mode and disabled Release variant, 104 source boundaries; current read-only iPhone QR serialization included. Active setup/inert SDK failure, replay, personal-session rejection, narrow network protocol and normal-Auth exclusion covered. |
| Restricted approvals | 67 per mode/disabled variant, 63 boundaries: protected parent identity, missing session, expired token, S7 pagination, Approve/Redo, photo denial, refresh/revocation. |
| Weekly Tasks / Phase 4D | 65 per mode + 54 boundaries; 91 per mode + 49 boundaries. Chores classification, Daily Tasks/Rewards compatibility, Calendar, scope/date and unsupported gates retained. |
| Official Release guard / cleanup | 40 guard/environment/source-mutation cases plus actual shell entry point; 2,835 cleanup/privacy/source checks. |
| Normal Auth/Home | Apple, Google, email verification, recovery, passkey, device unlock and household invitation runners all pass. |
| Existing modules | Apple Calendar, Google Calendar OAuth, Trips, Recipe V2, Community visibility and cookbook ingredient runners all pass. |

Initial test failures were stale all-OFF expectations in the successor/QR tests and a historical QR clock reaching the newly active adapter. Corrected the planned expected activation and gave that inert adapter case a current synthetic envelope; expiry tests remain. One local metadata-comparison parser initially treated the evidence wrapper as an array; corrected to its `routines` field, then hash/deployment comparisons passed. No hosted retry or production security bypass resulted.

Build command (unsigned compilation only):

```sh
xcodebuild -project Homey.xcodeproj -scheme Homey -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath /private/tmp/homey-ipad-phase5f-release \
  -clonedSourcePackagesDirPath /private/tmp/homey-ipad-final-build/SourcePackages \
  -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile \
  CODE_SIGNING_ALLOWED=NO build
```

**BUILD SUCCEEDED.** Log `/private/tmp/homey-ipad-phase5f-release.log`. Physical arm64, `-O -whole-module-optimization`, no DEBUG condition. Product verified **JohnnyLaroco.HomeyiPad / 1.0.0 (16)**, no code signature. Existing automatic signing/team **JA38J3EZWJ**, entitlements, Auth callbacks and package pins unchanged. Existing unrelated warnings remain. Final incremental build also **SUCCEEDED**: `/private/tmp/homey-ipad-phase5f-release-final.log`, covering the explicit map refinement after the full compile. Final suite manifests: `/private/tmp/homey-ipad-phase5f-final-core-results.json` and `/private/tmp/homey-ipad-phase5f-compat-results.json`; all 20 commands pass, plus guard/cleanup checks. Task-start hash audit found only the files listed below changed, no removed files, and no project/signing/Auth-bootstrap edits.

## Files modified in this phase

- `HouseholdHubContracts.swift`, `QR/FamilyHubQRContract.swift`, `Approvals/RestrictedApprovalContracts.swift`: exactly nine immutable activation declarations and readiness comment.
- `HouseholdHubRootView.swift`: current-root comment and explicit successful empty-board/day messages.
- `QR/FamilyHubQRSetupView.swift`: genuine camera action label **Scan QR Code**.
- `Scripts/validate-release-build.py`, `Tests/check-official-release-contracts.py`: exact reviewed gate values and all 15 inverse-state negative checks.
- `Tests/run-restricted-household-hub-checks.py`, `run-family-hub-qr-checks.py`, `run-restricted-parent-approval-checks.py`, `run-phase4d-compatibility-checks.py`; `RestrictedHouseholdHubChecks.swift`, `FamilyHubQRChecks.swift`, `RestrictedParentApprovalChecks.swift`, `ParentPINSuccessorChecks.swift`: active expectations plus retained disabled/security cases.
- This report and `Docs/HomeyPhase5FInstalledContracts.json`.

Paths above are under the existing `Homey/Features/Chores/HouseholdHub` and `Tests` directories as applicable. No Auth bootstrap/service, normal modules, backend, iPhone source, package lock, project configuration, version or signing change was required. Task-start file hashes/snapshots: `/private/tmp/homey-ipad-phase5f-before`.

## One coordinated physical TestFlight acceptance

No fresh Auth/provisioning deployment or further architecture phase is required by this iPad activation. Remaining runtime assertions are real Owner/Admin provisioning/server credential availability, native unused-hash expiry, ordinary cross-user HTTP denial and enrolled-device revoke/disable, alongside the comprehensive acceptance below. Prior synthetic/compile evidence is not physical success.

1. Coordinate with the supported iPhone Release activation. Before any separately authorized archive/upload, verify current ASC build availability and internal-group automatic distribution. Local build 16 remains the previously selected value, not a reservation or a fresh ASC confirmation. Choose the next unused build consistently if 16 has since been consumed.
2. Under separate release authorization only, archive **Homey → Release**, verify signed identity/guard/compiler evidence, upload and hold tester distribution until the controlled paired releases are ready. Nothing was archived/uploaded here. No Debug scheme, simulator or Xcode Run workflow is involved.
3. On controlled TestFlight iPhone/iPad devices, provision the real restricted device, scan with the real camera, verify expired/malformed/project-mismatched/replayed QR rejection, personal-session exclusion and separate code pairing. Confirm no personal Home/profile fallback.
4. Exercise Monday–Sunday/Today/week navigation, Home-local dates, independent multiple-member assignments, PIN-free cooperative completion, approval OFF once-only points and approval ON pending/no credit. Confirm empty/loading/error behavior and photo denial. Verify true ledger totals in existing Rewards surfaces; do not treat snapshot task values as balances.
5. Exercise genuine V2 success/incorrect/locked/retry-after/expiry; protected S7 details; original-person Approve/Request Redo; refreshed statuses and once-only points; rapid taps, lost response, offline recovery, background/relaunch, Home/account/SID changes, device disable/revoke and no late data publication. Confirm photo review/future recurrence remain unavailable.
6. Smoke-check ordinary Apple/Google/email/passkey restoration, Home switching, House Chores, Daily Tasks, Rewards, Calendar, Meals and Trips. If acceptance fails, hold distribution and affected restricted operations, relock/clear client state and use separately approved scoped revocation/containment as needed. Do not widen permissions, restore legacy PIN or bypass through personal RPCs.
