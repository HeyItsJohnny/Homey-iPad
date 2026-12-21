# Homey-iPad Family Members production implementation

December 16, 2026. Production compatibility source is implemented behind **`FamilyMembersActivation.backendInstalled = false`**. Hosted Family Members support is **not active**. All nine existing Phase 5F restricted gates remain ON; the five personal Weekly Tasks gates, photo-required completion/review and future recurrence replacement remain OFF.

Working directory/Git root verified as `/Users/johnnylaroco/Desktop/Homey-iPad`. Existing working-tree changes preserved. Homey-iPhone was read only. No hosted SQL/Auth/Edge mutation, child account/session creation, real business operation, Debug app, simulator, Xcode Run, archive or upload occurred.

## Permanent person and genuine Auth mapping

The approved `home_members.family_member_id` is the permanent person key. `FamilyMemberRecord.id`, Chores/Rewards `userId`, S3/S7 `assignee_user_id` and `(occurrence_id, assignee_user_id)` assignment identity carry this person key. Account linking changes only optional `auth_user_id`; member, membership, assignment, submission, ledger and redemption IDs do not move.

Actual personal Auth IDs remain the identities for sign-in, native-role/session/project validation, Home permission resolution, Owner/Admin authority and audit actors. The restricted device principal and PIN requester/reviewer IDs remain actual Auth IDs. Selecting a person only filters/selects a beneficiary; it never changes SDK Auth state, grants a parent session or changes reviewer authority.

Personal roster self mapping uses **`response.authUserID == currentUser.id`**, never the assumption that permanent person ID equals Auth ID. Repository self reads and beneficiary comparisons resolve the signed-in Auth account to its permanent identity through the reviewed family service. `created_by`, session scope and parent authorization retain real Auth values.

The existing Auth-only `HomeService.members` cache and `get_home_members` remain intact for Home permissions, Calendar, Trips and unrelated Auth-person consumers. A separate, scoped **assignment roster cache** serves Chores/Daily Tasks/Rewards and selectors through **`get_family_chore_members(target_home_id)`** when ready. No nullable direct `home_members.user_id` value becomes a required person ID. This is a client projection of the existing membership system, not a second membership or points engine.

## Restricted roster and Family Hub

`HouseholdHubRequest.familyMembers` adds exactly **`get_household_hub_family_members(requested_capability)`** to the closed request enum. Its availability requires both the existing restricted readiness checks and the new Family Members condition. No arbitrary RPC name, private table query, email, personal Auth ID or unrestricted fallback is introduced into the restricted roster transport. The transport additionally enforces the expected project before SDK access.

The version 1 response is decoded as `contract_version`, `home_id`, `members[{id,display_name,avatar_base64}]`. Validation enforces the expected Home, version, at most 100 members, unique IDs, nonempty bounded names, raw response at most 2,500,000 bytes and bounded thumbnail text. A board beneficiary absent from the independently authorized roster is rejected rather than invented.

`HouseholdHubController.load` reads the existing S3 board and independently fetches the roster under the same capability, real device principal, Home, epoch and read generation. It merges roster members into the existing projection, including children without logins and people with no assignments. The authoritative roster supplies current household display names. Unknown/duplicate/wrong-Home/oversized/stale results fail closed.

The root displays **Family Members**, individual avatar/name selectors and **All Family Members**. A selected member survives safe board refreshes while present in the authorized roster. Background/logout, Home/account/SID changes, capability rotation, revocation and deadline clear selection/private roster data. Stale asynchronous responses cannot republish them. Expiration is armed at the earlier of Auth-session and capability expiry and is refreshed when the same genuine session renews. Existing error, loading, seven-day, Today, week-navigation and empty states remain.

Private thumbnails accept bounded JPEG data, inspect pixel dimensions, avoid full-source caching and downsample to at most 160 pixels. Stored/generated JPEGs are at most 16 KiB; source picking is bounded and thumbnail generation runs off the main actor. Corrupt/missing images use initials. No public child-avatar upload, new Storage bucket, disk photo cache or URL is created. Private views clear/dismiss on authority changes.

When Family Members readiness is OFF, no roster RPC is attempted and the existing safe assignment-derived Family Hub remains available. The app does not claim that no-login people are supported before backend activation.

## Assignments, Chores and Rewards

Chore editors/quick setup, Home board, My Chores, history, Reward Center and My Rewards consume the permanent assignment roster. Personal self selection uses the optional Auth link; repository balance/history/redemption checks compare permanent beneficiaries while retaining genuine Auth authorization. Member edit notifications refresh current selectors without replacing their existing draft IDs. Assignment cache/request generations and async mapping guards reject old Home/account results and clear prior scoped work.

The S3 board and completion result shapes are unchanged. The future restricted projection includes both reviewed task and chore assignments when Family Members readiness is enabled; the separate personal Weekly Tasks reader remains task-only and OFF. Eligible completion submits the exact occurrence and selected permanent assignee ID under the genuine restricted capability, without PIN. Independent sibling status, pending approval, duplicate/uncertain completion handling and authoritative reconciliation remain in the existing engine.

Rewards continue reading permanent-recipient ledger/history records. No balance or awarded total is computed from task point snapshots. The shared S3 board still does not supply a Rewards wallet balance; this implementation does not invent one or bypass the restricted contract to query private Rewards tables.

## Personal Family Members screens

Existing member/settings navigation is retained with **Family Members**, **Add Family Member**, **Family Member Details**, **Login Connected** and **No Login Connected** terminology. The existing list uses the reviewed full management roster only when ready. Owner/Admin Add offers **Add Without Email** and the existing **Invite by Email** flow. The new add/edit form uses approved named fields, optional private thumbnail, revision and stable request ID; uncertain save retries retain the original payload rather than issuing another creation. Role/Auth email/credentials are not edited by the form.

The new details/editor dismiss on selected Home/account generation changes. Normal invitation/cancellation, Owner/Admin controls, genuine personal sign-in and Home permission resolution remain on their existing implementations. With readiness OFF, Add Without Email is disabled and ordinary invitations remain available. Later verified account connection remains the approved iPhone connection/claim workflow; iPad reloads the same permanent person and maps its optional Auth link. This task does not introduce an alternative account-linking or authentication system.

UI uses existing Sky and Sand components, wrapping text, native fields, accessibility labels and initials. Reference research: [UI by Made Good Designs — member profile](https://madegooddesigns.com/inspiration/ui/profile-mobile-minimal-4b82faa4d0b4). No reference palette/fonts/dependencies were imported. Physical Dynamic Type/VoiceOver/photo picking remain acceptance checks, not claims from compilation.

## PIN V2 and approvals

Unconditional `HomeAdminPINContract.installed = .v2` and its sole `unlock_home_admin_v2` transport remain unchanged. No legacy fallback, selected-child Auth identity or capability-based approval was added.

S7 retains exactly its four named arguments: `requested_session_token`, `requested_page_size`, `requested_after_submitted_at`, `requested_after_submission_id`. Its assignee UUID is the permanent person; requester/SID/admin IDs retain genuine Auth semantics. Protected queue details still require a valid parent session. Approve/Request Redo retains the original submission and beneficiary; null points/note and authoritative refresh remain. Selection provides no PIN bypass. Photo-required review remains unavailable.

## Backend verification and fail-closed activation

Read the iPhone implementation/handoff, actual DTO/service/editor, the complete frozen `supabase/review/family-members` package and its S3/S7 compatibility inputs. Nothing in that repository was edited. The reviewed installer SHA-256 matches its approval report:

`19e8596b3448b118438d4c919ad1d2745d83d98ab02a12954c787ad7c71af884`

Fresh **read-only `pg_proc`/`pg_namespace` metadata** on `czddjigvnliclcjyxqoc` returned `get_home_members(target_home_id uuid)` and did **not** return `get_family_members`, `get_family_chore_members` or `get_household_hub_family_members`. Therefore the new backend readiness declaration remains false. No business/Auth/control records or operational RPCs were queried to test availability.

The normal Release guard now independently requires **Family Members backend OFF** in addition to its nine existing restricted ON and six existing unsupported/recurrence OFF expectations. Its new negative case rejects enabling the Family Members declaration prematurely. No master switch, alternate scheme, debug selector or runtime probing/fallback was added. The sandboxed source-input list includes the new production files.

Evidence: [RegressionResults.json](HomeyFamilyMembersiPadEvidence/RegressionResults.json), [Readiness.json](HomeyFamilyMembersiPadEvidence/Readiness.json), [LocalSQLResults.json](HomeyFamilyMembersiPadEvidence/LocalSQLResults.json). Readiness is based on verified installation, not merely the existence of review SQL or passing local tests.

## Verification results

All checks below are offline or read-only unless explicitly described as disposable local SQL. No application runtime or hosted business canary occurred.

| Check | Result |
| --- | --- |
| `python3 Tests/run-family-member-checks.py` | **33 production-core assertions per Debug/optimized Release mode**, plus source boundaries. Two children/adults, zero assignments, canonical identity before/after connection, self mapping, exact parameters/nulls, raw roster limits, duplicate/wrong-Home/version denial, actual ImageIO JPEG downsampling/corrupt fallback, stable selection, late roster after background and revoked capability. Test-only readiness is changed in temporary copies; a separate actual-OFF executable also proves pre-SDK denial. App declaration remains false. |
| Reviewed Family Members SQL harness, copied to `/private/tmp/homey-ipad-family-sql` | **52 assertions, four concurrent sessions, PASS**, actual guarded installer and independent verifier. Exercises real local beneficiary/actor separation, S3 completion/duplicate credit, pending approval/PIN/S7/redo, Rewards, immutable identity, verified later connection/replay/concurrency, cross-Home guards and revoked device. Private Unix socket, no hosted DSN; cluster stopped. |
| Restricted bootstrap | **47 assertions per mode** plus unchanged server verification/personal-isolation boundaries. |
| PIN V2 successor | **27 per mode**, sole V2 endpoint, missing/failed V2 and no fallback. |
| Restricted hub | **114 per active mode / 115 disabled Release**, 52 boundaries. Pairing, Keychain, exact beneficiary, completion/photo denial, rotation, expiry, scope and lifecycle. |
| QR | **113 per active mode and isolated disabled Release**, 104 boundaries; current iPhone serialization parity. |
| Restricted approvals | **67 per mode/disabled variant**, 63 boundaries; exact requester/reviewer/submission, protected details, redo, pagination and revocation. |
| Weekly Tasks | **65 per mode**, 54 boundaries; personal gates remain OFF. |
| Chores/Rewards/Calendar compatibility | **91 Phase 4D assertions per mode**, 49 boundaries; existing scheduling, ledger/classification/Calendar isolation and future gates. |
| Normal Auth/Home | Apple, Google, email verification, recovery, passkey, device unlock and household invitation suites **PASS**. |
| Existing modules | Apple Calendar, Google Calendar OAuth, Trips, Recipe V2, Community visibility and cookbook ingredient suites **PASS**. |
| Official Release guard / cleanup | **41** environment/source mutation cases plus real shell entry; **2,901** source/privacy checks. `git diff --check` passes. |

Initial compile caught a local mapped-variable redeclaration and was corrected. A lifecycle regression caught rotation retaining its busy state after generation replacement; explicit cleanup fixed it while preserving stale-response rejection. Existing standalone test runners gained the new policy/model dependencies. The Recipe V2 source assertion was updated for stronger Home-change cache invalidation; V2 behavior/payloads are unchanged. The first disposable SQL run lacked a copied final-verifier input; the complete copied package/evidence run passed. No hosted action was retried and no negative authorization assertion was removed.

## Standard Release build

The standard **Homey / Release / generic physical iOS** build passed after the source/expiry corrections (`/private/tmp/homey-ipad-family-release-complete.log`). Final source and terminology verification also **SUCCEEDED**: `/private/tmp/homey-ipad-family-release-final.log`.

```sh
xcodebuild -project Homey.xcodeproj -scheme Homey -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath /private/tmp/homey-ipad-family-release \
  -clonedSourcePackagesDirPath /private/tmp/homey-ipad-final-build/SourcePackages \
  -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile \
  CODE_SIGNING_ALLOWED=NO build
```

Final source build: **BUILD SUCCEEDED**. Final compiler invocation verified `-O -whole-module-optimization`, physical arm64 and no DEBUG condition; the generated Info.plist verified the identity below and no code signature was present. Existing project identity, version **1.0.0 (16)**, bundle **JohnnyLaroco.HomeyiPad**, team **JA38J3EZWJ**, signing/entitlements/Auth callbacks and pinned dependencies are preserved. Compilation uses Release optimization/whole-module physical arm64; signing is disabled only for this command. No signed installation or hosted Family Members success is claimed. Existing unrelated warnings remain.

## Files modified

New production files:

- `Homey/Features/HomeOnboarding/Models/FamilyMembersActivation.swift`, `FamilyMemberContracts.swift`.
- `Homey/Features/HomeOnboarding/Services/FamilyMemberService.swift`.
- `Homey/Features/Chores/HouseholdHub/HouseholdHubFamilyMembers.swift`.
- `Homey/Features/MainApp/Views/FamilyMemberEditorView.swift`, `FamilyMemberDetailsView.swift`.

Existing production changes:

- `HouseholdHubContracts.swift`, `HouseholdHubController.swift`, `HouseholdHubTransport.swift`, `HouseholdHubRootView.swift`, `WeeklyTasksModels.swift`: narrow roster, scoped projection/selection/private cleanup and gated restricted chore compatibility.
- `HomeMemberDisplay.swift`, `HomeService.swift`: canonical management projection, separate Chores assignment cache, optional Auth self mapping, scoped refresh/order preservation; Auth-only cache remains separate.
- `ChoreEditorView.swift`, `ChoreHistoryView.swift`, `ChoreOccurrenceDetailView.swift`, `ChoresHomeHubView.swift`, `ChoresView.swift`, `HouseChoresView.swift`, `MyChoresView.swift`, `MyRewardsView.swift`, `RewardCenterView.swift`, `Data/ChoresRepository.swift`: permanent selectors/self-beneficiaries and stale mapping guards, with original service/points engine preserved.
- `HomeMembersView.swift`, `HomeDashboardView.swift`, `HomeSelectionView.swift`: existing member list/settings/count labels, gated management/detail/editor and private avatars.
- `Scripts/validate-release-build.py`, `ReleaseValidationInputs.xcfilelist`: independent readiness guard and declared new source inputs.

Tests: new `FamilyMembersChecks.swift` and `run-family-member-checks.py`; dependency updates in hub/QR/approval/Weekly Tasks/PIN runners, guard negative case and stronger Recipe V2 Home-change assertion. This report and metadata/local test evidence. No intentional project, Auth bootstrap, Calendar/Trips source, backend, package, signing or version edit.

## Exact coordinated activation handoff

1. Obtain separate approval for the frozen Family Members installer above in `czddjigvnliclcjyxqoc`. Verify current project, package checksums, source/ACL/RLS/FK/trigger baseline, dependency integrity and writer quiescence. Do not run review fixtures against hosted Homey.
2. Execute the approved original transaction once through the approved backend workflow, preserving every guard and timeout. Independently verify commit and run the frozen `02_verify.review.sql`. Verify private registry protections, nullable Auth linkage, nine beneficiary FKs, retained S3/S7 shapes/grants, new roster grants, integrity triggers and actor/beneficiary behavior. Stop on drift or uncertainty; do not blindly rerun.
3. After successful hosted installation verification and coordinated client review, change only `FamilyMembersActivation.backendInstalled` and its exact Release-guard expectation in the approved iPhone/iPad clients. Re-run these offline tests and the normal physical Release build. Keep all previously approved Phase 5F/unsupported gate values intact.
4. Under separate archive/upload/distribution authorization, confirm a unique TestFlight build, sign/archive standard Homey Release and coordinate the two clients. No release distribution was performed here.
5. Perform one physical TestFlight acceptance: two no-email children plus adults/zero-task people; private photo/initials; assignments and independent completion; pending approval/PIN/redo/once-only ledger credit; later genuine login connection preserving IDs/history; wrong-Home/expired/revoked device/session denial; background/relaunch/account/Home switching; Dynamic Type/VoiceOver; ordinary Auth/Home/Calendar/Trips/Meals/Rewards nonregression. Verify actual hosted behavior rather than inferring it from local SQL/compilation. Photo-required completion and future recurrence remain unavailable.
