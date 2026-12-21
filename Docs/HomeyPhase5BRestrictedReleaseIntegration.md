# Homey-iPad Phase 5B — restricted Auth and official Release integration

December 14, 2026. Source correction complete in **Homey-iPad**. Standard **Homey / Release / 1.0.0 (16)** compiles for a generic physical iOS device. All 14 rollout flags and future recurrence editing remain OFF. No app launch, simulator, Xcode Run, live PIN/QR/restricted operation, hosted mutation, archive, upload or installation occurred. Homey-iPhone was read only; task-start working-tree changes were preserved.

## Bootstrap correction

Previously, restricted-principal detection was inside the Auth-hook/enrollment activation condition. With either flag OFF, a genuine restricted session could proceed into ordinary `initializeProfile`, profile recovery and personal Home onboarding. A failed optional principal parse also could lose the distinction between an invalid restricted identity and an ordinary account.

`AuthenticationService.applySession` now classifies every candidate before personal initialization, independently of activation. It verifies the user through the existing Supabase Auth `user(jwt:)` request, then checks candidate/current SDK user IDs, JWT subjects, project issuer, Auth session IDs, role consistency and expiry. Restricted sessions additionally require the **native server User.role** to equal `homey_household_hub`. Mutable user metadata is never an authority source. The pinned supabase-swift 2.53.0 `User.role` API was checked locally; no SDK upgrade or new Auth system was introduced.

JWT inspection provides routing isolation and scope comparisons, not signature verification or server authorization. Auth user verification does not itself prove that a database capability or live Auth SID remains authorized: the installed restricted RPCs independently enforce live-session/device/capability boundaries.

Verified restricted sessions return before personal profile/Home initialization. With readiness gates OFF they enter **Family Hub Unavailable**, offering only retry and sign-out. Invalid, expired, revoked/rejected, mismatched or unknown contexts cannot enter personal profile recovery. Root navigation checks the restricted principal before personal profile completion even when authenticated. Personal Home state clears on the unavailable transition. Refresh, restoration, local-device-unlock validation and passkey account-management guards retain the same isolation. Revisions and active SDK SID checks reject stale results after awaits, including role changes while a personal profile request is in flight.

Ordinary Apple, Google, email, passkey, email-verification and personal profile recovery flows remain on their existing services. No source classification, ordinary Chores/Rewards, Meals, Trips or Calendar API was changed.

## Installed backend and client parity

Read the requested Phase 3C/3H/3I/4D/4J/official Release reports and the current **read-only** Homey-iPhone `Docs/HomeyPhase5FullBetaIntegration.md`. Older reports describing undeployed SQL stages are historical: **S1–S7 are installed**.

Safe hosted verification targeted **czddjigvnliclcjyxqoc** only: project inventory, PostgreSQL function/role catalog SELECTs and Edge Function inventory. No Auth/session/business records or secrets were selected and no operational RPC was invoked. Evidence:

- [InstalledContracts.json](HomeyPhase5BEvidence/InstalledContracts.json): 17 routine signatures, results, security settings, ACLs and source hashes.
- [SourceParity.json](HomeyPhase5BEvidence/SourceParity.json): all 12 inspected security/operational routine bodies match the reviewed iPhone SQL byte for byte. Paths in this evidence are relative to the read-only Homey-iPhone repository.
- [ProvisioningMetadata.json](HomeyPhase5BEvidence/ProvisioningMetadata.json): S4/S6 inventory/reservation/consumption signatures and deployed Edge Function inventory, without function secrets.

`homey_household_hub` is NOLOGIN, NOINHERIT, nonsuperuser, cannot create roles/databases and has no BYPASSRLS. It has no authenticated/anon membership. Authenticator can assume it. Inspected security-definer routines have an empty search path. Restricted claim/rotate/lock/week/completion and S7 reader grants are confined to the owner and restricted role; V2/review retain their deliberately shared contracts. No permission fallback was added.

| Client boundary | Installed contract and parity |
| --- | --- |
| QR exchange | Existing one-attempt SDK `verifyOTP` token-hash/email flow; trusted project/envelope, expiry, cancellation, server user and exact expected Home/SID checks retained. Auth claims never substitute for the separate household authorization code. Genuine native issuance still requires the canary below. |
| Enrollment/capability | `claim_household_hub(requested_authorization_code)` returns token/deadline/Home; rotate and lock use `requested_capability`. Keychain remains project/Home/user/SID scoped, nonsynchronizing, `WhenUnlockedThisDeviceOnly`, separate from Supabase storage. |
| Weekly board | `get_household_hub_week(capability, week_start)` JSON v1: Monday-based seven-day Home-timezone board, member/occurrence identity, status, points, approval/photo requirements. Current DTOs match. |
| Completion | `complete_household_hub_assignment(capability, occurrence_id, assignee_user_id)` returns v1 assignment status/approval requirement. Member completion is PIN-free; approval-required submissions remain pending; authoritative board refresh follows. No photo bypass or client-created points. |
| Parent PIN | Existing unconditional V2 transport calls only `unlock_home_admin_v2(home_id, pin)`. Success/incorrect/locked and nullable retry/deadline/session fields match. Missing/failed V2 never retries legacy. |
| Protected approvals | S7 `get_household_hub_parent_approvals(session_token, page_size, after_submitted_at, after_submission_id)` JSON v1 matches exact Home/requester/SID/admin scope, deadlines, timezone, item/cursor identities and ascending timestamp/submission order. Client asks 25; server maximum 50. Microsecond timestamps and response-size bounds fit the existing decoder. Photo evidence remains unavailable. |
| Approve / Request Redo | Existing six-argument `review_chore_submission_with_admin_session` uses the exact submission, decision, Home and server-issued admin session. No unrestricted approvals reader substituted. Server status/points reconciliation retained. Client does not directly invoke private validation helpers. |
| Lifetime and revocation | Existing epoch/scope guards, expiry, background memory clearing, relock, account/Home/SID change rejection and live server capability/device checks remain. Synthetic tests cover late responses and revocation; real device/server acceptance remains pending. |
| S4–S6 | Inventory, device-operation reservation and consumption catalog signatures agree with reviewed provisioning contracts. They belong to the personal-admin/provisioning boundary, not an alternative unrestricted transport for the hub. |

No DTO/RPC mismatch required a transport or backend change. The S7 source comment/test expectation was corrected from “not deployed” to installed but activation held.

## Release activation mapping

Every entry below remains **false**. These are independent readiness claims, not an unconditional master switch.

| Activation flag | Actual consumer / required evidence before enabling |
| --- | --- |
| `HouseholdHubActivation.authHookVerified` | Restricted transport, QR and approval availability: genuine native restricted-at-birth canary, correct deployed Auth hook and ordinary-account control verified. |
| `HouseholdHubActivation.enrollmentEnabled` | Restricted root/transport/QR/approvals: S4–S6 controls, device provisioning service, separate authorization-code claim, device/Home/SID binding and revocation verified. |
| `HouseholdHubActivation.boardReadsEnabled` | Capability-scoped S3 seven-day reader; also prerequisite for completion. Requires genuine enrolled restricted session. |
| `HouseholdHubActivation.completionEnabled` | S3 capability/member/occurrence-scoped completion and authoritative refresh; requires board readiness. |
| `HouseholdHubActivation.pinV2Authoritative` | Restricted parent approval availability; genuine restricted V2 session scope verified. Ordinary personal-account PIN V2 already works independently of this flag. |
| `FamilyHubQRActivation.signInEnabled` | Real QR redemption; also requires hook and enrollment gates. Verify native OTP type/lifetime, trusted project and expected Home/SID. |
| `RestrictedApprovalActivation.readContractInstalled` | S7 installation/ACL parity verified here; leave false until coordinated restricted activation. |
| `RestrictedApprovalActivation.queueReadsEnabled` | S7 protected reader plus valid V2 parent session; also requires hook/enrollment/PIN readiness. |
| `RestrictedApprovalActivation.reviewEnabled` | Adds protected existing Approve/Redo mutation after queue readiness; authoritative reconciliation required. |
| `WeeklyTasksActivation.classificationInstalled` | Separate personal-account `HostedWeeklyTasksReader` readiness, coupled with hosted reads. Not used by the restricted root's capability reader; no root currently instantiates that personal reader. Keep OFF for the minimal restricted rollout. |
| `WeeklyTasksActivation.hostedReadsEnabled` | Same separate personal-reader boundary; requires separately approved classification/read permissions. Keep OFF for this rollout. |
| `WeeklyTasksActivation.completionEnabled` | Retained future personal Weekly Tasks readiness; no restricted-root operation consumes this flag. Keep OFF. |
| `WeeklyTasksActivation.approvalsEnabled` | Retained future personal Weekly Tasks readiness; restricted approvals use their own gates. Keep OFF. |
| `WeeklyTasksActivation.photoCompletionReady` | Photo completion/evidence pipeline unsupported in this activation. Keep OFF. |

Future recurrence editing is a separate fifteenth OFF guard. The smallest future restricted client activation comprises the **first nine individually verified flags**, leaving all five personal Weekly Tasks flags OFF. This task intentionally changes none of them: installed SQL alone is insufficient evidence to enable live enrollment or restricted operations.

The official Release validator currently enforces all fifteen OFF. Final coordinated activation must narrowly update its expected gate allowlist and negative tests for the individually approved nine; do not disable the validator, remove its source inputs or weaken photo/recurrence checks. Standard scheme, Release configuration, signing, callbacks, entitlements, Supabase project and bundle identity stay intact.

## Remaining actual Auth dependencies

1. Genuine restricted-at-birth Auth canary and ordinary-account control have not been run. Native `User.role`, token role/issuer/SID, email OTP type and lifetime must agree with installed S5/S6 boundaries. Do not use an existing ordinary account or edited local JWT as a substitute.
2. Auth hook URI/enabled state and native OTP lifetime have not been independently established by this task. Reviewed SQL and Auth-admin hook grants do not prove deployed Auth configuration.
3. Controlled device email namespace/domain remains an operator dependency in the reviewed full-beta handoff.
4. Fresh Edge Function inventory confirms **`homey-provision-household-device` is absent**. S5/S6 provisioning/control readiness remains unverified; the phone handoff reports controls disabled/hook not yet verified. This task did not query or change control rows. A real reviewed provisioning deployment/control verification is required before iPad enrollment can be activated.
5. Signed TestFlight acceptance has not occurred. No additional SQL stage is listed as pending; these are Auth/provisioning/runtime dependencies.

## Offline regression and Release result

All final affected checks pass. Standalone synthetic executables compile the actual production cores in Debug and optimized Release modes; **no Debug app or simulator was tested**. Bootstrap checks extract the actual `applySession` implementation and use inert SDK/profile spies, covering all gate combinations, absent/incorrect server role, bad issuer/subject/SID/expiry, server rejection/revocation, cancellation/revision races, downgrade rejection and preserved personal verification/profile recovery.

| Suite / command under `Tests/` | Final result |
| --- | --- |
| `run-auth-bootstrap-checks.py` | 47 assertions per mode plus unconditional routing/source boundaries. |
| `run-parent-pin-successor-checks.py` | 27 per mode: V2 decoding, failure and no legacy fallback. |
| `run-restricted-household-hub-checks.py` | 115 per mode + 52 boundaries. |
| `run-restricted-parent-approval-checks.py` | 67 per mode + 63 boundaries, including installed S7 evidence. |
| `run-family-hub-qr-checks.py` | 113 per mode + 104 boundaries; read-only iPhone serialization parity. |
| `run-weekly-tasks-checks.py` | 65 per mode + 54 boundaries. |
| `run-phase4d-compatibility-checks.py` | 91 per mode + 49 boundaries: Chores/Rewards ledger, Calendar, editor, scope/date and future gates. |
| `check-release-cleanup-contracts.py`; `check-official-release-contracts.py` | 2,835 source/privacy checks; 31 actual guard/mutation cases. |
| Apple, Google, email verification, password recovery, account passkey, device unlock, household invitation shell runners | All pass; email 66, passkey 31, device unlock 84, invitation 105 assertions plus source contracts. |
| Apple Calendar, Google Calendar OAuth, Trips Hub shell runners | All pass, including Home/account switching, stale results, background/revocation and preserved normal Auth routing. |
| `run-recipe-v2-checks.py`; `run-community-visibility-checks.py`; `run-cookbook-ingredient-checks.py` | 81 / 52 / 237 assertions plus source contracts. |

Initial QR/Recipe/Cookbook reruns identified stale string-based assertions about the previous bootstrap guards. Those expectations were updated to the stronger new guard; final reruns pass without changing their production transports or payloads. The new bootstrap source assertion also excludes actual metadata access rather than rejecting a security comment that mentions metadata.

**Standard Release build: PASS**, Xcode 27.2 / iOS 27.2 SDK, generic physical destination:

```sh
xcodebuild -project Homey.xcodeproj -scheme Homey -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath /private/tmp/homey-ipad-phase5b-release \
  -clonedSourcePackagesDirPath /private/tmp/homey-ipad-final-build/SourcePackages \
  -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile \
  CODE_SIGNING_ALLOWED=NO build
```

Initial log: `/private/tmp/homey-ipad-phase5b-release.log`; final source build log: `/private/tmp/homey-ipad-phase5b-release-final.log` (both succeeded). Final compiler invocation verified physical arm64, `-O -whole-module-optimization`, no `DEBUG` condition; product Info.plist verified the identity below. Signing disabled only for this compile invocation; project automatic signing/team **JA38J3EZWJ** remain unchanged. Bundle **JohnnyLaroco.HomeyiPad**, version **1.0.0 (16)**, V2-only PIN, Release optimization and source guard preserved. This is compile/contract validation, not a claim of signed installation or genuine restricted Auth success. Existing unrelated compiler warnings remain.

## Files modified in this task

- `Homey/Features/Authentication/Models/HomeyAuthBootstrap.swift` (new): verified role/scope routing policy.
- `AuthenticationState.swift`, `AuthenticationService.swift`: unavailable state and unconditional bootstrap/restore/refresh/local-unlock/passkey isolation.
- `Homey/Core/Routing/RootView.swift`: restricted-first routing, Home cleanup and real unavailable screen.
- `HouseholdHub/Approvals/RestrictedApprovalContracts.swift`: installed-S7 comment only; flags unchanged.
- `Scripts/ReleaseValidationInputs.xcfilelist`: declare the new production policy for the existing sandboxed guard.
- `Tests/AuthBootstrapChecks.swift`, `Tests/run-auth-bootstrap-checks.py` (new); updated email/device-unlock source contracts and restricted-hub/QR/approvals/Recipe V2 runner expectations.
- This report and `Docs/HomeyPhase5BEvidence/` metadata evidence.

Xcode also normalized project-file formatting/order; parsed project settings/objects remain identical to the task-start snapshot. Existing unrelated source and Xcode UI state were retained. No iPhone, backend, SDK package, signing or official scheme/configuration was changed.

## Exact coordinated TestFlight handoff

1. In the separately authorized backend/Auth work, verify the hook, device-email namespace, OTP lifetime, bounded genuine Auth canary and ordinary-account control. Deploy/verify the reviewed provisioning service and S5/S6 controls. If any boundary fails, stop; keep gates OFF and do not retry with an unrestricted personal RPC.
2. Record that evidence, then make one reviewed iPad activation change for the supported nine independent gates above and their narrow Release-guard expectations. Keep photo, future recurrence and separate personal Weekly Tasks readiness OFF. Re-run these synthetic regressions and the standard generic physical Release build. No new scheme or Auth system is needed.
3. Recheck actual ASC/TestFlight build availability and automatic internal tester distribution before a separately authorized archive/upload. Build 16 was confirmed unused earlier today; that does not reserve it. Preserve bundle/team/callbacks/entitlements and select the next unique build if needed. Hold tester availability until both backend and client activation are approved; if automatic distribution cannot be held, do not upload yet.
4. Under separate release authorization, use **Homey → Archive → Release**, sign/upload through the existing workflow and distribute only to the controlled audience. This task authorizes/prepares no archive or upload.
5. Perform **one comprehensive physical TestFlight acceptance**: native QR sign-in and separate authorization code; restricted Home/member isolation and seven-day board; PIN-free member completion; pending approval; genuine V2 success/incorrect/lockout/expiry; S7 queue and exact-person Approve/Request Redo; authoritative status/once-only points; background/relaunch, expiry, Home/account/SID changes and device revocation. Verify ordinary Auth, Chores, Daily Tasks, Calendar, Rewards, Meals and Trips alongside it. Confirm photo/future recurrence remain unavailable.
6. If Auth, enrollment or device acceptance fails, halt distribution and restricted operations, relock/revoke through approved controls and preserve diagnostics without credentials. Keep affected parent operations paused where necessary. Do not restore legacy PIN, widen grants or use personal RPCs as a bypass. Resume the full beta only after the controlled acceptance passes.
