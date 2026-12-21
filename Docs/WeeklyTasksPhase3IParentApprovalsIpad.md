# Weekly Tasks Phase 3I — PIN-protected restricted parent approvals

December 12, 2026. **Production SwiftUI/client preparation complete; all hosted gates remain OFF.** No SQL, hosted Auth/PIN/session operation, point/reward transaction, deployment, migration or hook change was performed. Homey-iPhone was read only. The missing read RPC is an explicit proposal for the iPhone-owned backend package, not an installed or already reviewed endpoint.

## Existing architecture and contract gap

Reviewed the iPad Phase 2/3C/3H reports and current Root/hub/weekly/PIN/approval source, the iPhone Phase 3A/3B reports, shared-hub README/SQL, and captured Chores schema metadata. Normal-account `AdminApprovalsView` calls `get_pending_chore_approvals` and the established six-argument `review_chore_submission_with_admin_session`; its model also handles normal Trip reviews. Those ordinary list/Trip/table APIs are not available to the prepared restricted role.

Phase 3B prepares `unlock_home_admin_v2`, live requester/session/Home validation, current parent Owner/Admin authorization, expiry/revocation and token-authorized review/redo. Its week-board response lacks submission IDs. A completion capability authorizes cooperative child completion only; it cannot authorize parental reads or decisions. A secure restricted approval-list endpoint is therefore still required.

No existing hosted state was inspected by SQL in this phase. Prior reports/captures establish the intended contracts, not fresh hosted deployment or genuine-session evidence.

## Restricted approval presentation

The prepared restricted Family Hub now has a small **Pending Approvals** button. It is disabled while the new gates are false. Its accompanying count describes only already-visible **task assignments awaiting approval this week**, calculated from the existing week projection; it does not query or reveal protected submission details or claim to count every submission in the protected queue.

Once separately activated, tapping opens a private sheet with the existing Homey numeric PIN entry. Only a successful server-issued parent session can load the protected queue. Each rounded Sky and Sand card shows title, assigned member, household-local submitted time, Awaiting Approval, snapshot points, and Approve / Request Redo. House Chores remain explicitly labeled. No management, scheduling, bulk-completion or PIN-authorized Complete-for-Child action was added.

Approve uses Homey's blue primary/white-text button style. Redo is a native bordered secondary action. Text wraps, cards are full width, actions have spoken title/member labels and minimum targets, and the protected sheet scrolls. The shared keypad has an adaptive vertical layout for the sheet/narrow/accessibility cases and scaled title/digit metrics while retaining its normal regular-layout baseline. Actual physical layout/VoiceOver acceptance remains pending.

There is no fake empty queue before an authoritative response: `hasLoaded` distinguishes loading/unavailable/error from a confirmed empty result. Read failures clear protected rows and show a sanitized error; the live path never substitutes sample data. A valid read with no items shows the normal empty state.

### Clearly separate Debug preview

Existing Debug path: **Home → Chores → Developer Preview → Household Device Setup → Preview Parent Approvals · Sample Data**. The active legacy Chores view/model is untouched.

The preview labels itself **Sample data · No server access** and explains that any four digits explore a simulated server result. It uses the actual PIN service's V2 decoder/controller with an inert PIN transport; it does not compare a locally stored PIN or check a real PIN. Two invented children share a sample task with distinct submission/assignee identities. Fixture Approve/Redo only changes the mock server's pending responses and reloads the view; no ledger, point balance or real task is changed. The preview service/entry compile only under DEBUG. No new functional approval action is exposed in normal Release.

## PIN reuse and compatibility

Extracted the existing keypad into `HomeAdminPINEntryView`; both normal `AdminAccessView` and the new protected sheet use it. There is still one `HomeAdminAccessController`, PIN-format policy, V2 decoder and server-session service. Incorrect PIN, nullable V2 failures, locked/retry-after, durable non-secret deadline hints and confirmed server expiry remain the Phase 3C implementation.

The controller gained a non-secret authorization-generation UUID and `hasSession` scope check. These only reject stale work; they grant no server authority. A late callback with an earlier generation cannot reopen protected data, even if a fixture reused the same token string. Home/requester change, lock/dismissal/background and a new unlock invalidate old operations. Plaintext PIN input is cleared on submission, state/Home change and disappearance. No PIN or privileged parent token is persisted or logged.

`RestrictedHubParentPINService` delegates to `HomeAdminSessionService(contract: .v2)` only after the protected-read/hook/enrollment/PIN-V2 prerequisites pass and the actual SDK requester matches the restricted principal. It cannot fall back to an ordinary personal account or the old unlock RPC. All prerequisites are false, so the new restricted interface cannot send a real PIN today.

Normal-account services, approval/Trip RPCs and legacy PIN selection are unchanged. `HomeAdminPINContract.installed` still chooses legacy until an explicit coordinated V2 cutover. The existing server-confirmed expiry is never extended locally; protected read responses can shorten it, and the earlier deadline wins. The Phase 3B backend deliberately closes legacy unlock with an update-required error; supported iPad releases and deployment/cutover still require coordination. No premature PIN V2 activation or unsafe fallback was introduced.

## Proposed protected read and backend handoff

See **[WeeklyTasksPhase3IParentApprovalReadContract.md](/Users/johnnylaroco/Desktop/Homey-iPad/Docs/WeeklyTasksPhase3IParentApprovalReadContract.md)** for the exact proposal, JSON schema, permissions, cursor semantics, photo boundary and backend test requirements. Backend owner is the existing Homey-iPhone shared-hub review package. There is no competing SQL package or migration in iPad.

Proposed `get_household_hub_parent_approvals` returns JSON v1 and accepts exactly:

- `requested_session_token` — parent PIN/admin session token.
- `requested_page_size` — iPad sends 25, proposed server range 1…50.
- `requested_after_submitted_at`, `requested_after_submission_id` — both explicit null for page one, then the unchanged last-returned tuple.

There is no client Home selector or completion capability. The server must resolve enabled registered device Home, require a live restricted Auth session/current requester and authorizer memberships, and call `validate_home_admin_session` with that Home/token and `requested_touch := false`. Current parent Owner/Admin authorization, requester Auth-session binding, expiry and revocation must be checked before private selection. No general table/private-helper/API grants or ordinary pending-list fallback is allowed.

The JSON echoes Home, requester/account session, parent identity/role/expiry and household timezone, then returns only necessary current pending assigned single/everyone submissions: original submission/occurrence/assignee IDs, display name/title, explicit task/chore classification, pending/awaiting states, snapshot points/requirements and original submitted timestamp. Cursor pagination is oldest-first by `(submitted_at, submission_id)` and preserves timestamp precision. Client checks version, scope/role/expiry, pending/approval state, duplicate identities/cursors, page size and a 512-KiB response bound. It holds at most 200 rows and presents an explicit review/refresh limit instead of silently claiming completeness.

`readContractInstalled`, `queueReadsEnabled` and `reviewEnabled` are immutable false. The native adapter throws unavailable **before shared-client/Auth/RPC access** until the required read/hook/enrollment/PIN deployment is available. Missing-function responses also fail closed. No SQL or genuine permission test is claimed by these checks.

## Review lifecycle, uncertainty and points

The client reuses canonical `ChoreApprovalDecision` and `ChoreSubmissionStatus`, not another lifecycle. It invokes the existing `review_chore_submission_with_admin_session` with:

1. Current enrolled `requested_home_id`.
2. Confirmed `requested_session_token`.
3. Exact selected `requested_submission_id`.
4. `requested_decision = approved` or `needs_redo`.
5. Explicit NULL `requested_admin_note`.
6. Explicit NULL `requested_points_awarded`.

The existing UUID result and server engine are retained. There is no local point award, balance adjustment, optimistic child-state update or direct table mutation. The model tracks selected submission and per-ID processing before awaiting, suppressing rapid Approve/Redo duplicates. It only accepts a currently loaded pending row; another child sharing an occurrence keeps its own submission identity.

A confirmed result reloads the protected queue and existing restricted week reader. An uncertain result also reconciles through reads without automatically repeating review. Failed reconciliation clears rows and leaves that submission blocked; a successful explicit refresh can expose a still-authoritatively-pending item for a deliberate retry. Client suppression is not proof of server idempotency: pending-state, lock, membership and single-credit enforcement remain requirements of the existing backend and must be verified in the backend-owned harness before activation.

Parent review/redo does not replace child Complete. The child completion path still sends only the device capability and selected occurrence/assignee, with no PIN. Approval-off direct completion and approval-on pending/no points remain server behavior; new review preparation does not activate either.

## Security, scope and lifecycle

`RestrictedApprovalModel` is scoped by enrolled Home, restricted principal/account/Auth session, account/enrollment generations, server-issued parent session and its authorization generation. It clears rows/selection/cursors/errors and invalidates asynchronous publications on scope changes. Attempting to reuse the same parent authorization across account/enrollment/session changes relocks before reading. New-generation callbacks cannot be overwritten by old ones.

Every load/review checks the actual PIN controller's current Home, token, generation and deadline. The native adapter rechecks the actual restricted SDK session before and after awaiting. Wrong-Home/parent/role/requester echoes, expiry, revocation and authorization failures relock and erase protected local presentation. A denial for the same parent authorization cannot be hidden by a newer successful read; an error from a different invalidated scope cannot lock the new one. Reads/reviews have request/epoch guards; stale success cannot refresh a newly selected Home's board.

The protected sheet invalidates and locks on inactive scene state, dismissal, explicit Lock and context changes. Root also dismisses it on enrollment/background/logout changes. Parent tokens remain separate from the device capability/Keychain and are never included in view task IDs, URLs, logs, UserDefaults or queue cursors. `.privacySensitive()` is applied; this is not a promise of screenshot prevention or secure erasure of platform/in-flight network buffers. Cancellation cannot undo a committed server transaction; server authorization/revocation ordering remains authoritative.

## Photo handling

Ordinary photo-free tasks require no evidence prompt and can be reviewed after valid PIN authorization. Version 1 intentionally returns only `requires_photo` and `evidence_status`, with **no photo path/URL/reference**. A photo-required item is labeled unavailable for photo review, and both decisions are disabled. No image fetch, upload, new bucket, fake evidence viewer or missing-photo bypass was introduced. The existing ordinary iPhone/personal photo workflow is untouched; a separately reviewed protected evidence read is required before enabling those decisions here.

## Files changed

New production files under `Homey/Features/Chores/HouseholdHub/Approvals/`:

- `RestrictedApprovalContracts.swift` — proposed DTO/params, canonical decisions/statuses and disabled gates.
- `RestrictedApprovalService.swift` — guarded native read/review adapter and existing-PIN wrapper.
- `RestrictedApprovalModel.swift` — scoped protected loading, pagination, review/reconciliation and expiry.
- `RestrictedApprovalView.swift` — PIN-protected queue and cards.
- `RestrictedApprovalPreview.swift` — DEBUG-only inert sample transports/presentation.

New shared UI: `Homey/Features/MainApp/Views/HomeAdminPINEntryView.swift`.

Existing files: `AdminAccessView.swift` (shared keypad extraction and non-secret generation/scope helper), `HouseholdHubController.swift` (read-only enrollment-generation accessor), `HouseholdHubRootView.swift` (gated indicator/sheet, board-refresh callback, context identity and lifecycle dismissal; Debug preview entry inside the existing unavailable-setup view).

New tests: `Tests/RestrictedParentApprovalChecks.swift`, `Tests/run-restricted-parent-approval-checks.py`. New documents: this report and the separate protected-read contract handoff.

The active legacy Chores view/model, Daily Tasks, Rewards, normal approval/Trip services and payloads, QR/Auth implementation, weekly sample/models/readers, capability store, Calendar, Home services, recipe work and project/signing/dependency settings remain preserved against the task-start snapshot. No iPhone file was written. Existing working-tree changes and Xcode user-interface state were left in place.

## Tests and builds

- New protected queue/PIN core: **67 deterministic assertions in Debug and 67 in optimized Release**, plus **68 source-boundary checks**, passed.
- Existing restricted hub/PIN suite: **110 assertions per configuration + 52 boundaries**, passed.
- Existing QR suite: **112 assertions per configuration + 104 boundaries**, passed, including the read-only current iPhone serializer round-trip.
- Existing Weekly Tasks suite: **65 assertions per configuration + 72 source checks**, passed.
- Nine existing offline regression suites passed: Apple/Google sign-in, email verification, password recovery, account passkeys, device unlock, household invitations, Apple Calendar and Trips hub.

The new tests compile actual production queue/PIN DTOs, service/model and existing controller/service with inert SDK and synthetic server responses. They cover the 28 requested areas through format/V2 and state tests, exact request/response contracts, denied/missing-backend paths, explicit pagination/nulls/bounds/precision, child/submission identity, both decisions, duplicate suppression, photo blocking, authoritative removal/reloads, no optimistic points, unknown responses/reconciliation, scope changes, background/late results/expiry and existing-code/gate preservation. They include a same-token delayed denial racing a newer read. PIN limiter/V2 malformed/expired/incorrect/locked coverage also comes from the unchanged existing restricted hub/PIN suite.

These are **client tests and wiring/snapshot evidence**, not executed database authorization/race tests, genuine PIN checks, proof of new deployed permissions, actual point credits or physical UI verification. Backend-owned local SQL and later approved genuine-session/gateway canaries remain mandatory. No SQL was executed in this task.

Final **Debug** and normal **Release** generic physical iOS device builds both reported **BUILD SUCCEEDED**, with zero warnings from modified approval/PIN files. Products retain `JohnnyLaroco.HomeyiPad`, **1.0.0 (15)**, iPad family and target minimum iOS **27.0**. Existing unrelated warnings remain. Builds used `CODE_SIGNING_ALLOWED=NO`; signed-device execution is not claimed.

Builds used scheme `Homey`, `generic/platform=iOS`, existing `/tmp/homey-ipad-final-build`/SourcePackages, `-disableAutomaticPackageResolution` and `-onlyUsePackageVersionsFromResolvedFile`. Logs: `/tmp/homey-ipad-weekly-phase3i-debug.log`, `/tmp/homey-ipad-weekly-phase3i-release.log`, and `/tmp/homey-ipad-weekly-phase3i-regressions.log`.

The final task-start audit checked **385 existing files**. Only the three intended existing Swift files and preserved Xcode UI state differ. Normal approval/PIN service and unlocked-page source, Chores/Daily Tasks/Rewards, QR/Auth, weekly source, capability storage, Calendar/Home, project/signing/entitlements/version settings and dependency pins remain unchanged. `git diff --check` passed.

No simulator/physical runtime, archive, IPA export, App Store Connect upload or paid AI test was performed.

## Before activation

1. Homey-iPhone owner implements/reviews the handoff in the original backend package, including all API allowlists/upgrades/verification/containment and fingerprint/grant drift checks. Keep iPad gates false. Do not weaken the old package's closed role-exposure checks to make a new RPC install.
2. Separately authorize deployment and coordinated PIN V2/older-iPad transition. Verify actual hook/role/gateway/session binding, requester/parent/authorizer membership removal, expiry/revocation, wrong Home, capability-token substitution and ordinary/anonymous denial. Preserve the existing review/redo/points engine.
3. Run isolated actual-function paging/status/permission/concurrency tests, then separately authorized bounded genuine-session canaries with synthetic actors. Verify one credit per pending review and uncertain-result recovery, including another parent's concurrent decision. No service-role substitute or real-family-data testing is implied.
4. Complete the protected photo evidence path before changing version-1 photo restrictions. Child photo-required completion remains independently gated. Recurrence/generation, Calendar ownership, legacy ledger compatibility and Daily Tasks retirement remain separate work.
5. On physical iPad test the shared PIN UI in normal and restricted contexts, Dynamic Type/VoiceOver, narrow/portrait/landscape sheets, long names/titles, 4-digit clearing, incorrect/locked/retry UI, background/dismissal/relock and session/Home/account changes at every await. Verify no protected details before PIN, no fake empty/live sample fallback, stable selection, pagination limit/refresh, rapid decisions and expired/revoked tokens.
6. Verify restricted QR/enrollment/capability/child Complete, ordinary personal approvals/Trips, Daily Tasks/House Chores/Rewards and existing week navigation remain working in their authorized modes. Confirm normal Release has no functional new approval route while gates are false. Only then separately consider individual feature gates; this task authorizes no activation or deployment.
