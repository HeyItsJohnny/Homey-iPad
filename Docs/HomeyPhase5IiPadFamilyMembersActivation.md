# Phase 5I — iPad Family Members activation

December 16, 2026. **Family Members activated in the standard Homey Release.** Fresh hosted read-only verification confirms the reviewed backend is installed and transaction **16040 is committed**. `FamilyMembersActivation.backendInstalled = true`; all nine existing restricted gates remain ON, all five separate personal Weekly Tasks gates and future recurrence editing remain OFF. Photo-required completion/review remain unavailable. **All offline suites and the standard generic physical-device Release build pass.**

The missing-RPC observation and OFF state in `HomeyFamilyMembersiPadImplementation.md` describe the earlier preparation, before installation. **This report supersedes that historical readiness observation.** No hosted mutation, business RPC invocation, Auth/PIN attempt, account/device creation, Debug application, simulator, Xcode Run, signing, archive, upload or installation occurred here. Homey-iPhone was read only; existing working-tree changes were preserved.

## 1. Fresh live SQL and configuration verification

Verified working directory/Git root: `/Users/johnnylaroco/Desktop/Homey-iPad`. Connected project inventory confirms **Homey / czddjigvnliclcjyxqoc / ACTIVE_HEALTHY**, PostgreSQL 17.11. Read the current iPhone implementation, backend installation report, deployment evidence and frozen Family Members SQL package, including the retained S3/S7 compatibility definitions.

Fresh `pg_proc`/`pg_namespace` queries returned the actual installed APIs below. All are postgres-owned, SECURITY DEFINER, empty `search_path`; no PUBLIC/anon/service-role grant appears on these new roster APIs.

| API | Exact named parameter | Return | Execute grants |
| --- | --- | --- | --- |
| `get_family_members` | `requested_home_id uuid` | `jsonb` v1 | postgres, authenticated |
| `get_family_chore_members` | `target_home_id uuid` | Table: membership_id, home_id, user_id, role, joined_at, display_order, first_name, last_name, display_name, email, avatar_url, nullable auth_user_id | postgres, authenticated |
| `get_household_hub_family_members` | `requested_capability text` | `jsonb` v1 | postgres, homey_household_hub |

All three new API catalog rows have xmin **16040**. Independent fresh schema catalog inspection finds `homey_family_private` xmin **16040**, `pg_xact_status = committed`.

Compared **all 66 function source hashes, owners and ACLs** from the unchanged original `02_verify.review.sql` against fresh installed definitions; every record matches. All inspected functions also retain their reviewed security-definer/empty-search-path settings. This includes personal/member validation, S3 completion, capability checks, PIN V2, protected S7 reading/review, and provisioning dependencies. No unexpected drift was found. The original full verifier passed during the separately authorized deployment; this activation independently repeated its function catalog comparisons and relevant structural checks, rather than running business canaries.

Fresh structure checks confirm:

- `home_members.family_member_id` and the six reviewed family fields exist; actual `user_id` is nullable.
- All **nine beneficiary FKs** target `homey_family_private.identities` and are validated. Membership/request/link references are also present.
- The three private tables retain RLS and owner-only ACLs; the private projection view/schema remain owner-only.
- Both Family Members integrity triggers and inspected hub/device birth/email/deletion protections remain enabled with the reviewed function bindings.
- Native `homey_household_hub` remains NOLOGIN/NOINHERIT, nonsuperuser, without BYPASSRLS/CREATEROLE. Only postgres/authenticator memberships were observed; it is not a member of ordinary authenticated/anon roles.
- Parent reviewer/requester, device/enrollment and Daily Task actor FKs still reference **auth.users**, distinct from beneficiary identities.

Fresh supported CLI **config diff** readbacks verify the live custom hook enabled at `pg-functions://postgres/homey_hub_private/access_token_hook` and native OTP lifetime **3600**. A READ ONLY configuration SELECT verifies the singleton S5 control remains `enabled=true`, `hook_verified=true`, with the same URI and body MD5 **c76f85ee03f826be653d12323f131361**, matching the actual private hook body. No reset/admin entry point or configuration push was run; only whitelisted read-only helper definitions were used. A sandbox-only CLI telemetry write initially required local execution permission; the actual configuration verification completed successfully.

Fresh Edge inventory confirms **homey-provision-household-device / ACTIVE v1 / verify_jwt=true**. Its bundle hash `48d84593e8943b7804535ab6f8619c7d8606d63c90526214b9e23e277ce728d8` and source-package hash `b03257fb5b833e3531b90107f94db6a4c23e7d1489a2a7012f9b266a1e4f329c` match the approved deployed payload. Auth configuration, SQL and Edge sources were not modified.

Evidence: [InstalledCatalog.json](HomeyPhase5IEvidence/InstalledCatalog.json), [AuthDependencies.json](HomeyPhase5IEvidence/AuthDependencies.json), [LiveConfiguration.json](HomeyPhase5IEvidence/LiveConfiguration.json), [ProvisioningService.json](HomeyPhase5IEvidence/ProvisioningService.json). These contain metadata/configuration only, without household/person records or credentials.

Frozen installer SHA-256: `19e8596b3448b118438d4c919ad1d2745d83d98ab02a12954c787ad7c71af884`. Frozen verifier SHA-256: `76b8d13654283f0456e5d740c5714209cad0f97d84a136ab4eb1a9bc02c94c91`. Neither was changed or redeployed.

## 2. Exact activation and Release guard

Changed **only the Family Members production readiness value** to true. It is deterministic and unconditional in the existing standard app configuration.

| Gate group | Required current state |
| --- | --- |
| `FamilyMembersActivation.backendInstalled` | **ON** |
| `HouseholdHubActivation.authHookVerified/enrollmentEnabled/boardReadsEnabled/completionEnabled/pinV2Authoritative` | All five **ON**, unchanged |
| `FamilyHubQRActivation.signInEnabled` | **ON**, unchanged |
| `RestrictedApprovalActivation.readContractInstalled/queueReadsEnabled/reviewEnabled` | All three **ON**, unchanged |
| `WeeklyTasksActivation.classificationInstalled/hostedReadsEnabled/completionEnabled/approvalsEnabled/photoCompletionReady` | All five **OFF**, unchanged |
| `HouseChoreCompatibility.futureScheduleEditsAvailable` | **OFF**, unchanged |

The official Release validator now requires Family Members ON. Its mutation test flips that declaration OFF and proves rejection. All other guard checks remain, including the inverse checks for every supported/unsupported declaration, normal Homey scheme/configurations, physical destination, optimization, PIN V2/no legacy fallback, project/bundle/team, entitlements, callbacks, source inputs and fixture/developer exclusion. No transport permission or unrestricted fallback was added.

## 3. Production Family Hub roster

The existing closed transport invokes exactly `get_household_hub_family_members(requested_capability)`. The separate S3 board and roster responses are loaded/validated independently under the same genuine device session, capability/Home scope, epoch and read generation. Roster merging shows all Family Members, including no-login children and people without assignments. The roster carries permanent ID, display name and private thumbnail only—no member email or personal Auth ID.

Existing controls reject wrong Home/version, duplicate IDs, oversized responses/thumbnails, unexpected board beneficiaries and stale asynchronous results. Private JPEGs remain bounded to 16 KiB and safely downsampled, with initials fallback. Safe refresh retains selection; background/logout, session/Home/account/capability changes, expiration and revocation clear private roster/selection state. Capability storage remains device-only scoped Keychain. No production implementation change was needed to activate these prepared paths.

## 4. Permanent identity and assignment compatibility

`home_members.family_member_id` / `FamilyMemberRecord.id` is the permanent person. Chores/Weekly Tasks/Rewards beneficiary UUIDs and S3/S7 `assignee_user_id` carry that value, retaining the exact occurrence/assignee composite identity. Personal “You” mapping uses nullable **auth_user_id**. Later genuine account connection preserves the same person/membership/assignments/history/ledger IDs.

Actual Auth IDs remain requesters, parent reviewers, PIN principals, device accounts, session subjects and audit actors. Member selection never replaces an Auth identity or grants parent authority. The genuine shared Supabase Auth client and Phase 5B restricted-first bootstrap remain unchanged.

The restricted projection supports reviewed task/chore assignments. Eligible completion stays PIN-free and capability-scoped; sibling completion is independent. Approval-required work remains pending. Points and Rewards remain server-authoritative; duplicate/uncertain mutation protections and authoritative refresh remain intact. No task-point snapshot is converted into a fake Rewards balance. Personal Rewards/history use the permanent beneficiary mappings already implemented.

## 5. Personal route and PIN integrity

Existing **Home Settings → Family Members** navigation leads to the prepared family list/details. Owner/Admin Add exposes **Add Without Email** and preserves **Invite by Email** with its genuine invitation workflow. Existing role restrictions and verified, scoped save/revision/request handling remain. The full management roster uses `get_family_members`; assignment selectors use `get_family_chore_members`.

The separate Auth-only `get_home_members` cache remains the source for Home permissions, Calendar and Trips. Those client contracts/sources were not changed by this activation and no no-login person ID is sent to Auth-only participant fields.

PIN selection remains unconditionally `.v2`, invoking only `unlock_home_admin_v2`. S7 keeps its four existing named arguments: `requested_session_token`, `requested_page_size`, `requested_after_submitted_at`, `requested_after_submission_id`. Queue details require a genuine parent session; Approve/Request Redo retains the original submission/beneficiary and actual reviewer scope. Selection/capability cannot replace PIN authority. Photo-required completion and review remain denied despite private profile thumbnails being supported.

## 6. Offline regression results

All **21 suite commands PASS**, plus Release guard/cleanup/diff checks. Tests compile actual production cores with inert SDK/camera/Keychain boundaries; no Debug application or simulator runs. Family Members now compiles its unchanged production **ON** policy rather than substituting readiness. An isolated OFF-policy variant remains to prove pre-SDK denial.

| Suite | Result |
| --- | --- |
| Family Members | **33 assertions per Debug/optimized Release mode** plus boundaries and isolated OFF denial: no-login children/adults, zero assignments, exact identity/self mapping, avatars, task/chore projection, stable selection, stale/background/revoked/wrong-Home/project/limit denial. |
| Restricted bootstrap | **47 per mode**, actual applySession and routing/server-verification boundaries. |
| PIN V2 successor | **27 per mode**, V2 outcomes, missing/failed V2 and no fallback. |
| Restricted Hub | **114 per active mode / 115 disabled Release**, 52 boundaries; pairing, Keychain, eligible completion, sibling/pending status, uncertain/duplicate handling and lifecycle. Fixtures now supply the independent roster required by active production loading. |
| QR | **113 per active mode / disabled Release**, 104 boundaries, current iPhone serialization included read-only. |
| S7 approvals | **67 per mode / disabled Release**, 63 boundaries; protected identity, PIN scope, review/redo, pagination, refresh and revocation. |
| Weekly Tasks | **65 per mode**, 54 boundaries; separate personal gates remain OFF. |
| Chores/Rewards/Calendar compatibility | **91 Phase 4D assertions per mode**, 49 boundaries. |
| Ordinary Auth/Home | Apple, Google, email verification, password recovery, passkey, device unlock and household invitation suites all **PASS**. |
| Unrelated modules | Apple Calendar, Google Calendar OAuth, Trips, Recipe V2, Community visibility and cookbook ingredient suites all **PASS**. |
| Official Release guard / cleanup | **41** environment/source mutation cases plus real shell entry; **2,901** source/privacy checks. `git diff --check` passes. |

The previous disposable SQL test's 52 assertions/four concurrent sessions remain prior evidence; they were not rerun or presented as a new hosted business test here. This activation has fresh catalog/config verification and fresh client regression/compile results. No security-negative test was removed.

## 7. Standard Release build and modified files

**BUILD SUCCEEDED**, normal **Homey / Release**, generic physical iOS destination, Xcode 27.2 / iOS 27.2 SDK. Verified physical arm64, `-O -whole-module-optimization`, no DEBUG condition, generated product **JohnnyLaroco.HomeyiPad / 1.0.0 (16)** and no code signature. Existing project settings, team **JA38J3EZWJ**, automatic signing, entitlements, Auth callbacks, package pins and build identity remain unchanged. Existing unrelated compiler warnings remain.

```sh
xcodebuild -project Homey.xcodeproj -scheme Homey -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath /private/tmp/homey-ipad-phase5i-release \
  -clonedSourcePackagesDirPath /private/tmp/homey-ipad-final-build/SourcePackages \
  -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile \
  CODE_SIGNING_ALLOWED=NO build
```

Build log: `/private/tmp/homey-ipad-phase5i-release.log`. Regression logs/manifests: `/private/tmp/homey-ipad-phase5i-core-results.json`, `/private/tmp/homey-ipad-phase5i-compat-results.json`; retained summary [RegressionResults.json](HomeyPhase5IEvidence/RegressionResults.json).

Files modified in this phase:

- `Homey/Features/HomeOnboarding/Models/FamilyMembersActivation.swift`: verified readiness ON/comment.
- `Scripts/validate-release-build.py`: require ON and report active Family Members.
- `Tests/check-official-release-contracts.py`: inverse OFF mutation must fail.
- `Tests/run-family-member-checks.py`, `FamilyMembersChecks.swift`: test actual ON declaration, retain isolated OFF denial and current test labels.
- `Tests/RestrictedHouseholdHubChecks.swift`: supply independently scoped roster fixtures for actual ON loading; completion/security assertions retained.
- This report and `Docs/HomeyPhase5IEvidence/` read-only verification/regression evidence.

Task-start hashes/snapshot: `/private/tmp/homey-ipad-phase5i-before`. No source redesign, new permission, server mutation or iPhone edit was needed.

## 8. Remaining real-device TestFlight checks

The installed backend prerequisite is resolved and the iPad client is activated. Metadata/offline/compile success does not claim genuine authenticated PostgREST or physical acceptance. Under the coordinated separately authorized release workflow:

1. Coordinate compatible iPhone/iPad builds. Verify current App Store Connect build availability and tester automatic-distribution settings before any separately authorized archive/upload; local build 16 is not a reservation or fresh ASC history check.
2. On controlled TestFlight devices, verify native QR setup and separate authorization-code pairing using the genuine restricted device session. Confirm no personal-profile/Home fallback, wrong-project/expired/replayed QR denial and no personal session reuse.
3. Add two children without email plus existing adults. Verify zero-assignment people, names/private thumbnails/initials, correct permanent IDs, Home-local seven-day board, Today/week/member selection and secure background/relaunch cleanup.
4. Assign task/chore work independently to siblings. Verify eligible PIN-free completion; approval OFF once-only ledger credit; approval ON pending/no credit; genuine V2 success/incorrect/lockout/expiry; S7 protected details, exact-person Approve/Request Redo and authoritative status/Rewards/history refresh.
5. Verify later genuine account linking preserves member/membership/assignment/submission/ledger/redemption identities; optional Auth self mapping changes without creating another person. Exercise actual device revoke/disable, capability/session expiration/rotation, wrong Home/account, network uncertainty and late-response rejection.
6. Verify Owner/Admin management/invitations and ordinary Auth/Home/Calendar/Trips/Meals/Rewards behavior, Dynamic Type/VoiceOver and actual photo picking. Keep photo evidence completion/review, personal Weekly Tasks activation and future recurrence replacement unavailable. Hold distribution/affected operations on acceptance failure; do not restore legacy PIN, widen grants or add an unrestricted fallback.
