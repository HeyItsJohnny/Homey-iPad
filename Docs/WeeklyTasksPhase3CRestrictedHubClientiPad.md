# Weekly Tasks Phase 3C — restricted iPad hub client and Parent PIN V2

December 11, 2026. **Client foundation implemented locally; all hosted Weekly Tasks/hub gates and PIN V2 cutover remain OFF.** No hosted enrollment, capability issuance, business RPC, SQL mutation, deployment or personal-data query was performed. Homey-iPhone was read only. Existing working-tree changes, including Phase 2, remain preserved.

## Session architecture and enrollment

The dedicated device mode uses the existing `SupabaseManager`/Supabase Auth session. It does not construct another Auth client, sign in as a parent, create an account/Home or treat ordinary `authenticated` Owner/Admin credentials as a completion capability.

`HouseholdHubPrincipal` checks the SDK-issued token context for project issuer, subject, `session_id`, expiry and the exact proposed `homey_household_hub` role. This local parsing is a compatibility check, **not signature verification, enrollment authority or proof of the physical child's identity**. Existing authoritative Auth-user/email verification still runs; every future RPC must independently enforce the reviewed server capability/session/membership checks. User-editable metadata does not grant authority.

A disabled branch in `AuthenticationService.applySession` prepares restricted bootstrap before profile initialization. The corresponding disabled Root branch enters a separate `HouseholdHubRootView`, avoiding normal Home/member/profile/dashboard table reads. Normal account initialization remains on the existing profile path. External Calendar/account setup is not initialized for a future restricted principal. A restricted session cannot silently become a personal Owner/Admin hub when pairing, restoration or a read fails.

The future root owns `HouseholdHubController` and the existing `WeeklyTasksModel`. Enrollment state is distinct from Auth state: needs pairing, enrolled, locked or parent reauthorization required. A server capability binds the account/Auth session to one enrolled Home. Home/account/session-generation changes invalidate pending results before new work. Background clears usable in-memory capability and board state; foreground restores only a compatible, unexpired device record. Logout clears first and schedules best-effort capability lock while normal Auth logout proceeds. Server revocation/live-session checks remain authoritative even if local cancellation or remote lock fails.

Reviewable UI today: **Debug → Home → Chores → Developer Preview → Household Device Setup**. It explains the iPhone-authorized designated-account flow and has a clearly disabled setup button. The original Weekly Tasks sample preview is a separate menu item and unchanged. Normal Release gains no active setup/hub route. The future secure-code form clears the submitted code before awaiting, on background and on disappearance. No code is persisted or copied to logs/pasteboard/URLs.

## Exact prepared API contracts

Read the iPad Phase 0/2 reports, iPhone Phase 3A/3B reports and the complete relevant README/SQL definitions under `supabase/review/weekly-tasks-shared-hub`. Read-only catalog verification on configured project **czddjigvnliclcjyxqoc** returned:

- Restricted role installed: **false**.
- Installed endpoints among the reviewed hub/PIN names: **`unlock_home_admin` only**.
- Existing legacy unlock arguments: `requested_home_id uuid, requested_pin text`; its current result is the five legacy success fields.

The reviewed Phase 3B SQL is the future contract, not evidence that endpoints are deployed. No endpoint was probed by calling it.

| Adapter | Exact request keys | Response decoding |
| --- | --- | --- |
| `claim_household_hub` | `requested_authorization_code` | Exactly one row: `capability_token`, `expires_at`, `home_id` |
| `rotate_household_hub_capability` | `requested_capability` | Exactly one row: replacement `capability_token`, same `expires_at` |
| `lock_household_hub` | `requested_capability` | Void/raw response; local clear does not depend on response |
| `get_household_hub_week` | `requested_capability`, `requested_week_start` | JSON object v1: `home_id`, `week_start`, `timezone`, bounded assignments |
| `complete_household_hub_assignment` | `requested_capability`, `requested_occurrence_id`, `requested_assignee_user_id` | Exactly one row v1: matching occurrence/person IDs, `assignment_status`, `approval_required` |
| `unlock_home_admin_v2` | `requested_home_id`, `requested_pin` | Exactly one outcome row, with nullable retry/session/admin/expiry fields |

The hub transport checks immutable operation gates **before shared-client/Auth/RPC access**. It then obtains the existing session, checks issued restricted context, and rejects a changed account/session after awaiting. There is no `.from` table fallback, management API, ordinary approval RPC, reward redemption or point-adjustment method in the device capability transport. The selected assignee is cooperative request identity, not an authenticated child principal.

Errors have sanitized local messages: missing/expired/restricted-role-unavailable session, invalid/wrong-Home/version/schema response, denied/revoked access, offline and uncertain outcomes. Authorization loss clears board/capability and stops interaction. An offline board failure clears live rows without inventing sample tasks or switching authority. Unknown mutation outcomes are reconciled, not presented as success.

## Capability storage and lifetime

`HouseholdHubKeychainStore` has a separate `com.homey.ipad.household-hub.<project>` service and a Home/account/Auth-session account key. The serialized record also binds those identities; restoration rejects another session and optionally a mismatched expected Home. One enrolled record per project is retained. It is separate from Supabase's general session namespace.

Items explicitly use `kSecAttrSynchronizable = false` and `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`. There is no app/extension shared access-group selection, App Group file, UserDefaults bearer storage or logging. Current iPad entitlements have no Keychain sharing group; the app's default private group applies. Signed entitlement/access-group isolation must be rechecked before activation and if a Share Extension or shared group is added. Apple's [Keychain accessibility guidance](https://developer.apple.com/documentation/security/ksecattraccessiblewhenunlockedthisdeviceonly) and [access-group guidance](https://developer.apple.com/documentation/security/ksecattraccessgroup) were consulted. This accessibility class prevents migration to another device; it is not a claim that a same-device backup contains no Keychain material.

A record must be unexpired, match the current project/account/session and have no more than a seven-day absolute lifetime. Rotation must change the token while preserving the exact original server deadline; it cannot renew indefinitely. Clock disagreement fails closed. Expiry, denial/revocation, wrong Home and incompatible scope clear local authorization. Locked/unavailable Keychain operations fail closed; a failed clear marks the controller unusable and is retried before restoration. No ordinary Auth session alone restores enrollment.

Lost claim/rotation responses may have consumed the secret or invalidated the prior token: discard local capability and require a new parent authorization, without blind replay. Parent PINs and privileged parent tokens remain in memory only; neither is stored with the device capability. Secret/request debug descriptions are redacted.

## Weekly data integration and completion

`HouseholdHubController` conforms to the existing weekly reader protocol with `isFixture = false`. The future restricted root supplies this reader, never `HostedWeeklyTasksReader` or the fixture reader. The board response validates version 1, enrolled Home, requested Monday, valid household timezone, logical dates, unique occurrence/person identities and the SQL's 2,000-assignment bound. Conflicting snapshots for a repeated task occurrence are rejected. Explicit `task` classification is shown; `chore` remains distinct. Missing/unknown classification is not inferred.

The board contract intentionally provides no template ID or `due_at`. Its read-only bridge uses occurrence IDs as local grouping keys and household-local midnight as a day bucket for the existing projection. These surrogate fields are never sent as template identity or scheduling data. Original occurrence/person IDs, logical dates, personal statuses, snapshot points and approval/photo flags remain authoritative.

The claim response also contains no timezone. A first board request obtains the server timezone using a Monday logical date; the existing model then selects Today in that timezone and reads its actual local week. Subsequent refresh keeps the selected day for unchanged scope; changed timezone/scope resets through the model. Monday–Sunday navigation, Today shortcut, member grouping and Completed/Awaiting Approval visibility remain. No week read generates occurrences or creates Calendar events.

Complete is prepared as one tap with **no PIN and no extra confirmation**. It accepts only an eligible current task/person pair, blocks photo-required snapshots before sending, suppresses duplicate taps and uses only the scoped completion RPC. Matching v1 response identity and status must agree with approval mode: Completed when off, Awaiting Approval when on. No local points are awarded and another child's state is not changed. A successful result reloads the server board; an uncertain result performs one reconciliation read, never an automatic mutation retry. A failed reconciliation leaves the row blocked until a successful explicit refresh. Stale results after scope/background changes cannot republish data. Client cancellation cannot undo an already committed server transaction.

Photo completion remains unavailable. The endpoint has no photo argument and no upload/bucket path was added. Separate validated upload/reference/cleanup integration remains mandatory before activating photo-required completion.

## Parent PIN V2 compatibility and approval boundaries

`HomeAdminPINContract.installed` explicitly selects **legacy** while `pinV2Authoritative` is false. The live PIN transport permits only the installed contract before RPC access. It never tries V2 and falls back to legacy, probes deployment by submitting a PIN or retries an incorrect PIN automatically. A future authoritative V2 build rejects a legacy selection; the server also closes that endpoint.

The V2 decoder handles all reviewed nullable fields: `outcome`, `retry_after`, `session_token`, `admin_user_id`, `admin_role`, `admin_display_name`, `expires_at`. `ok` requires a nonempty token, actual Owner/Admin role, user/name and a future server expiration. `incorrect_pin` preserves “Incorrect PIN”; `locked` requires the server retry deadline. Failure rows carrying success fields, unknown outcomes, missing success fields and expired success rows cannot unlock.

The existing numeric PIN UI and approve/Request Redo screen remain. A locked response disables submission until its server retry deadline. Only the non-secret deadline is persisted in UserDefaults, scoped to project/Home/requester account/Auth session, so dismissal/relaunch does not erase the displayed limiter state. Clearing this local hint never creates server authority or resets the durable server counter. There is no stored PIN/parent token. Requester identity, Auth generation, Home switch, logout, dismissal/background, expiry and delayed unlock protection clear parent state; a late success is best-effort revoked.

The controller retains the last **server-confirmed parent-session expiry** after review. It no longer invents a later deadline with `Date() + 295`. Because current review responses do not include a refreshed expiry, the client conservatively prompts for PIN by the original deadline even if the server slid its deadline. This applies to the retained personal-account approval screen as well. No privileged permission comes from a local entered PIN or unlocked flag.

`AdminApprovalsView` retains its six-argument `review_chore_submission_with_admin_session` call and approve/redo payloads. Its error mapping and the shared Trip/queue session-expiry helper now also relock on explicit `42501`/JWT authorization denial or revoked-session text, rather than depending only on the old error wording. No PIN-authorized Complete-for-Child method was introduced. The future restricted shell does **not** reuse the entire normal approval screen: its ordinary pending-approval and Trip reads are not granted to the restricted role, and the current board DTO has no submission IDs. A separately reviewed restricted approval-queue read/presentation integration remains a blocker; it must use the retained token-authorized review/redo boundary without broadening role grants or assuming normal table APIs work.

### Precise client/backend dependency

1. Ship/review this compatible client foundation with all hub flags and PIN V2 OFF. Current backend approvals continue through legacy unlock; do not claim the present legacy server has the proposed durable limiter fixes.
2. Inventory supported installed iPad releases. The Phase 3B backend deliberately changes legacy unlock to `0A000 / Parent PIN client update required`; this client displays an update-required error for that result. Old iPad releases cannot unlock after installation. Require an upgrade/maintenance rollout or defer installation; do not restore the unsafe verifier to accommodate them.
3. Separately authorize/reverify/install the existing security/classification prerequisites and Phase 3B package. Recheck full ACL/API-schema exposure, old PIN sessions, actual role/session integration and existing Auth-hook configuration/composition. This task deploys none of them.
4. Coordinate the explicit compatible-client PIN V2 cutover with backend installation while privileged review is unavailable during any mismatch. Backend-first with a still-legacy client fails closed with update-required; client-first V2 against the old backend also fails closed. There is no transparent zero-gap transition or automatic fallback claimed.
5. Configure/verify the hook, revoke/drain the designated account's old normal credentials/JWTs, prove genuinely issued restricted sessions and test bounded authenticated canaries. Only then separately review enrollment/read/completion activation. Changing flags is a new release/deployment decision, not an outcome of these builds.
6. Containment must preserve PIN fixes and restricted-principal mapping; never automatically return a device to personal authenticated/Owner/Admin authority or restore the old PIN endpoint.

## Files changed in Phase 3C

New production files:

- `Homey/Features/Chores/HouseholdHub/HouseholdHubContracts.swift`
- `Homey/Features/Chores/HouseholdHub/HouseholdHubCapabilityStore.swift`
- `Homey/Features/Chores/HouseholdHub/HouseholdHubTransport.swift`
- `Homey/Features/Chores/HouseholdHub/HouseholdHubController.swift`
- `Homey/Features/Chores/HouseholdHub/HouseholdHubRootView.swift`
- `Homey/Features/MainApp/Views/HomeAdminPINContracts.swift`

Existing production files: `AuthenticationService.swift` (disabled restricted bootstrap/reset), `RootView.swift` (disabled route), `HomeyApp.swift` (future restricted external-Calendar exclusion), `HomeDashboardView.swift` (parent account/Auth-session scope), `AdminAccessView.swift` (injected service, retry state, scoped late-result handling and confirmed expiry), `AdminApprovalsView.swift`/`AdminTripReviews.swift` (authorization-denial relocking only), `ChoresHomeHubView.swift` (additional Debug-only unavailable setup sheet).

Tests: new `Tests/RestrictedHouseholdHubChecks.swift` and `Tests/run-restricted-household-hub-checks.py`; updated `Tests/check-email-verification-contracts.py` and `Tests/check-device-unlock-contracts.py` to verify both bootstrap branches rather than assuming every mode initializes a profile. This report is new.

Task-start comparisons preserve the Phase 2 weekly models/readers/sample UI, its generation decoder, active Chores hub view model, Daily Tasks, Rewards, approval/Trip review RPCs and payloads, Calendar source, Home services, recipe work and Xcode project/signing/dependency configuration. The pre-existing Xcode user-interface-state change was left alone. No iPhone file was written.

## Tests and build evidence

- `python3 Tests/run-restricted-household-hub-checks.py`: **109 deterministic assertions in Debug and 109 in optimized Release; 52 source-boundary checks**, passed. The runner compiles actual production hub models/controller/transport/Keychain serialization and PIN service/controller with inert SDK/Security doubles. It never touches a real Keychain, signs in, issues a capability or calls a hosted RPC.
- `python3 Tests/run-weekly-tasks-checks.py`: **65 assertions in each configuration and 72 source checks**, passed; includes existing fixture preview/projection/date/generation-decoder regression coverage.
- Nine existing offline suites passed: Apple sign-in (27 policy checks), Google sign-in, email verification (66 checks), password recovery, account passkeys (31 checks), device unlock (84 checks), household invitations (105 checks), Apple Calendar and Trips hub, including their source/wiring checks. Two old source assumptions initially failed; they were updated to assert authoritative verification and the correct profile/unlock ordering independently for personal and gated restricted modes. Service/policy tests remained passing.

The new suite covers the 27 requested areas: restricted/ordinary principal rejection; exact enrollment/RPC keys; actual Keychain attributes/scoping/clearing and locked-device errors via mocks; seven-day expiry and rotation; wrong Home and version/schema denial; task/person identity; no PIN or optimistic points; direct versus approval-pending status; repeated taps and lost-response reconciliation; stale reads/completions and background/session transitions; original PIN contract, V2 success/incorrect/locked/malformed/expired results, retry restoration and stale unlock revocation; photo denial; existing review boundaries; separate sample data; and disabled gates in both configurations. Source/snapshot checks establish unchanged Chores/Rewards/Daily Tasks boundaries, not new hosted authorization proofs.

Final **Debug** and normal **Release** generic physical iOS device builds both reported **BUILD SUCCEEDED**, with zero warnings from the modified hub/PIN/admin files. Existing unrelated warnings remain. Products retain `JohnnyLaroco.HomeyiPad`, **1.0.0 (15)**, iPad device family and target minimum iOS **27.0**. Existing signing/team/entitlements and pinned dependencies are unchanged. Builds used `CODE_SIGNING_ALLOWED=NO`, so these are compilation checks, not signed-device execution.

The build command used scheme `Homey`, `-destination 'generic/platform=iOS'`, `/tmp/homey-ipad-final-build`, existing SourcePackages, `-disableAutomaticPackageResolution` and `-onlyUsePackageVersionsFromResolvedFile`. Final logs: `/tmp/homey-ipad-weekly-phase3c-debug.log`, `/tmp/homey-ipad-weekly-phase3c-release.log`. Regression logs: `/tmp/homey-ipad-weekly-phase3c-regressions.log` and the final Trips rerun `/tmp/homey-ipad-weekly-phase3c-trips-final.log`. Early compiler checks caught actor-isolated default initializers/import issues, corrected before both final builds. Final preservation audit checked **366 existing files** against the task-start snapshot; review RPC/payload source differs only at the intentional denial classifiers. `git diff --check` passed.

No simulator or physical-device runtime test, archive/export/upload, SQL/Edge Function deployment or paid AI test was performed.

## Remaining blockers and physical checks

The backend role/hook/enrollment/PIN V2 endpoints and hardening/classification prerequisites must be separately installed and verified before any flag changes. Verify actual Auth token issuance, role allowlisting, fresh membership, session deletion/revocation, Gateway denial for ordinary management/reward/approval APIs, Home isolation and all exposed-schema grants. Do not interpret local JWT fixtures or compilation as hosted security evidence.

Complete the restricted parent-approval queue contract/presentation without normal table access, validated photos, generation/lifecycle/date-edit compatibility, mixed legacy ledger handling and older-client editor safeguards. The Phase 3A/3B packages' Calendar, recurrence and Daily Tasks transition blockers remain separate; no Calendar rewrite or Daily Tasks retirement was attempted.

On physical iPad verify signed private Keychain access, locked-device errors and restoration, logout/account/session changes, capability expiry/rotation/revocation/uncertain issuance, no owner session retained, background/foreground and interrupted requests. Exercise parent PIN lockout/retry/expiry/revocation, late successes, approval/redo and repeated Complete taps with explicitly authorized synthetic actors only. Confirm personal approvals and existing Chores/Rewards/Daily Tasks remain usable, with no new Release route while gates are OFF. Check Dynamic Type/VoiceOver, narrow/portrait/landscape layouts, day-control ordering, long names/titles, status announcements, disabled setup/photo actions and no PIN step for child completion. Actual signed-device, Auth-hook/gateway and real server mutation tests remain unperformed and must precede activation.
