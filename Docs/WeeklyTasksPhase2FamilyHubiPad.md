# Weekly Tasks Phase 2 — iPad family hub presentation foundation

December 11, 2026. Implemented locally in Homey-iPad. **Debug-only sample preview; production reads, completion, approval and photo submission remain disabled.** Daily Tasks and the active Chores board remain available.

## View and navigation

In a Debug build, an Owner/Admin can open **Home → Chores → overflow (Developer Preview) → Weekly Tasks Preview**. The sheet clearly states “Preview · Sample data” and uses invented Sample Child A/B responsibilities. Normal Release has no preview entry. This is a family-view foundation, with no task editor or scheduling/setup flow; parents will configure tasks on iPhone.

The Sky and Sand presentation contains the week range, Previous/Today/Next controls, seven Monday–Sunday day buttons with dates, selected-day member cards, personal statuses, snapshot points, optional photo indicators and a selected-day approval section. Today has both text and an outline; selection has a fill and VoiceOver selected trait. The adaptive grid wraps vertically at narrow widths and accessibility text sizes, avoiding a horizontal seven-button strip. Titles and explanatory text can expand vertically. Controls have 44-point minimum targets. Actual accessibility/layout acceptance remains a physical-device check.

The model uses a Gregorian Calendar with the selected Home's explicitly validated timezone. It selects today's household-local date on initial entry; previous/next uses calendar days rather than fixed seconds, preserving the selected weekday across DST. Ordinary refresh and foreground/local-midnight refresh preserve selection. Today returns to the current week/day. Home ID, user ID, Home/account generation, timezone and role form the scope; changes reset data and selection. Departure invalidates the model. Request identities, scope and week checks prevent old async responses or errors from publishing into a newer context.

## Classification and read contract

Read the iPad Phase 0 report and iPhone Phase 0, Phase 1 and Phase 1B classification reports, plus the current iPhone classification model/repository. The intended shared contract is **`chore_templates.item_type`: `task` or `chore`**, with missing legacy classification treated as `chore`. There is no inference from title, room, category, recurrence, points or approval/photo settings.

Read-only catalog checks against configured project **czddjigvnliclcjyxqoc** confirmed that `item_type` and the proposed `save_classified_chore_template` wrapper are absent. The home-generation function result is `TABLE(template_id uuid, occurrence_id uuid)`. No household, member, auth, task, points or storage business records were selected, and no business RPC was called.

`HostedWeeklyTasksReader` is a prepared, unreachable read-only adapter. Immutable classification/read gates are checked **before shared-client access, auth access, member lookup or query construction**. No initializer can enable them. The preview exclusively uses the deterministic fixture reader; it cannot select real hosted task data. The future adapter compiles against pinned Supabase Swift 2.53.0 but has not been exercised against hosted business records.

When separately activated after contract verification, its intended reads are:

- Home-scoped explicitly task-classified templates, including historical/paused definitions needed to identify existing occurrences.
- Existing `chore_occurrences` in the household-local week's half-open UTC timestamp interval `[Monday start, next Monday start)`; explicit existing snapshot fields only.
- `chore_occurrence_assignees` for those occurrence IDs, joined to supplied current member display information.

The reader validates authenticated user identity and the caller's current Home/account scope before/after awaits. It uses stable ordered 200-row pages, occurrence-ID chunks of 100, and caps of 1,000 classified templates, 2,000 occurrences and 5,000 assignee rows. Exceeding a cap fails without publishing partial data. Future activation must verify RLS/authorization, page-size behavior, fresh membership and current catalog compatibility. The occurrence cap includes all Chores occurrences returned for that Home/week before local classification filtering. No generation runs during reading, and no new recurrence engine or task tables exist.

## Per-person occurrence handling

Projection retains each materialized occurrence and joins each personal assignment using **occurrence ID + assignee user ID** as the stable row identity. Duplicate joins do not create duplicate cards. A template scheduled on seven dates remains seven occurrences. One child's Completed status does not change another child's To Do status for the same occurrence.

To Do, In Progress, Awaiting Approval, Completed, Needs Redo, Skipped and Cancelled remain representable and visible. An aggregate occurrence status is not substituted for a child's personal status. Rows/templates/members from another Home are excluded. Local date strings remain strings rather than being decoded into UTC midnight. The fixtures include weekday-only responsibilities, daily responsibilities on weekends, independent children, approval snapshots, an explicit photo requirement, a House Chore and an unclassified legacy definition. Only explicitly classified tasks project into the weekly view.

## Completion, approval, points and photos

All activation flags are immutable and false: classification installed, hosted reads, completion, approvals and photo completion. Complete, Approve and Request Redo are visibly disabled with empty actions. There is no local completion success state, point award, RPC mutation, parent-completion bypass, upload or Storage bucket. Snapshot points describe the task; they are not awarded by the preview. Approval-required cards explain that points follow parent approval.

Inspected `AdminAccessView` and `AdminApprovalsView`: the established system obtains a server-issued, Home-scoped expiring admin-session token, handles lock/revocation and calls `review_chore_submission_with_admin_session` with that token. The preview creates no second PIN system and derives no authority from a client unlocked flag. Its text reserves parent PIN for approve/redo. Eventual own-child Complete must require no PIN and use the hardened existing backend, with direct completion/points when approval is off and pending/no points when approval is on. None of that mutation behavior is activated here.

Photo requirements are explicit existing occurrence snapshots; ordinary sample tasks have photos off. The single photo-required sample displays “Photo required” and still cannot complete. Activation requires a validated authenticated upload/reference/cleanup workflow and enforced missing-evidence rejection. No fake upload or evidence bypass was added.

## Generation response correction and Calendar boundaries

`generateHomeOccurrences` now decodes object rows through `GeneratedHomeChoreOccurrenceRow` and passes their `occurrence_id` values to the existing occurrence fetch. `template_id` is also decoded explicitly. Public method arguments, RPC name/parameter keys, household-local through-date serialization, authentication, error mapping and return type remain unchanged. The single-template `generate_chore_occurrences` UUID-array decoder is unchanged.

The offline test extracts and compiles the actual repository method, parameter struct and response DTO with an inert RPC/fetch double. It verifies object rows with multiple dates for one template, requested IDs, correct RPC and Home/date parameters, empty results and rejection of the stale UUID-only response shape. No generation RPC was invoked on the server.

Weekly reads never call the legacy Calendar enrichment/synchronization/generation paths and never create events or use `calendar_event_id`, occurrence `due_time` or occurrence `timezone`. The legacy missing-column/field assumptions and Calendar ownership remain a separate follow-up. There is no Calendar redesign or duplicate event path. Legacy Daily Task tables/RPCs, their completion calls and shared point transactions are untouched.

## Files changed

New:

- `Homey/Features/Chores/WeeklyTasks/WeeklyTasksModels.swift` — classification, immutable gates, scope/week and read projections.
- `Homey/Features/Chores/WeeklyTasks/WeeklyTasksModel.swift` — scoped loading, selection and stale-result guards.
- `Homey/Features/Chores/WeeklyTasks/WeeklyTasksReader.swift` — gated future read-only adapter.
- `Homey/Features/Chores/WeeklyTasks/WeeklyTasksFixtures.swift` — sample materialized occurrences.
- `Homey/Features/Chores/WeeklyTasks/WeeklyTasksPreviewView.swift` — disabled-action family presentation.
- `Tests/WeeklyTasksChecks.swift` and `Tests/run-weekly-tasks-checks.py` — offline executable and source-boundary checks.
- This report.

Existing:

- `Homey/Features/Chores/ChoresHomeHubView.swift` — additive Debug-only Owner/Admin preview menu/sheet and scope-change dismissal only.
- `Homey/Features/Chores/Models/ChoreModels.swift` — generation result-row DTO only.
- `Homey/Features/Chores/Data/ChoresRepository.swift` — home-generation decoder only.

Compared all existing Homey, Tests and Xcode-project files with the task-start snapshot. The above three Swift files are the only intentionally changed existing source files. The entire active `ChoresHomeHubViewModel` is byte-identical. Calendar, DailyTaskModels/Service, admin access/approvals, Rewards, authentication, Home services, recipes, signing, entitlements, schemes and resolved dependencies are unchanged. The pre-existing Phase 0 report and Xcode user-interface-state working-tree change were preserved; no iPhone file was edited.

## Verification

`python3 Tests/run-weekly-tasks-checks.py`: **65 deterministic executable assertions in Debug and 65 in optimized Release**, plus **72 source-boundary checks**, passed. It compiles the production models/model/fixture reader and gated hosted reader (only the Supabase import is replaced by an inert SDK double), plus the actual generation method/DTO/parameters. The hosted gate test asserts zero client/auth/query access; it does not simulate deployment by enabling gates.

Coverage for the requested areas:

| Requested checks | Evidence |
| --- | --- |
| 1–5: Monday–Sunday, Today, previous/next, household timezone, DST | Executable date tests, including UTC/local day difference, year boundary, 167/169-hour weeks and local-midnight preservation |
| 6–7: seven-day read, no first-occurrence collapse | Seven materialized daily occurrence identities and full 30 task/person rows projected; hosted paging/range wiring checked in source only |
| 8–11: per-person, multiple children, Completed, Awaiting Approval | Shared occurrence with independent statuses; selected-day queue, Completed and In Progress retained |
| 12–15: weekday/weekend schedules, classification, no inference | Weekday-only samples excluded on weekends; daily samples retained; explicit chore/missing/unknown classification checks |
| 16: no undeployed-column query | Hosted gate throws before any mocked client/auth/query/member/scope access in both configurations |
| 17–20: unsafe completion/duplicate points/PIN/photo | Disabled empty actions, no write/points/upload paths, immutable false gates, PIN text limited to review, explicit photo indicator; no claim of hosted authorization tests |
| 21: generation decoder | Actual method/DTO/parameter extraction executed against inert object-row RPC double |
| 22–24: Calendar/Daily Tasks/current hub | No Calendar/generation path in weekly reader; source boundaries plus task-start byte comparison of existing active model/services |
| 25–26: Home/account changes, stale async results | Scope reset, same-account generation and role changes, new Home/user/timezone, reordered success/error/week responses, departure and cancellation |
| 27–28: no new writes, Rewards/Approvals | Source-boundary checks plus unchanged service/view snapshots; no hosted mutating tests or server authorization assertions |

Existing offline regression suites also passed:

- `Tests/run-apple-calendar-checks.sh` — Calendar selection, read-only projections, Home/account/lifecycle isolation, bounded ranges, dates/DST and wiring checks.
- `Tests/run-household-invitation-checks.sh` — 105 mocked workflow checks and Home/session/security wiring checks.
- `Tests/run-device-unlock-checks.sh` — 84 actual service checks with mocked auth/biometrics and routing/security wiring checks.
- `Tests/run-trips-hub-checks.sh` — Home/account isolation, Calendar submission/deduplication/recovery, date/DST and wiring checks.

Both Xcode **Debug** and normal **Release** builds succeeded for scheme `Homey`, destination `generic/platform=iOS`, using `CODE_SIGNING_ALLOWED=NO`. Built products retain bundle `JohnnyLaroco.HomeyiPad`, version **1.0.0 (15)**, iPad device family and target minimum iOS **27.0**. Project/team/signing configuration and dependency pins match the task-start snapshot; no new Weekly Tasks warnings appeared. Existing unrelated Calendar/Trips/concurrency/deprecation warnings remain.

Builds used `/tmp/homey-ipad-final-build` and existing pinned package checkouts with `-disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile`. Logs: `/tmp/homey-ipad-weekly-phase2-debug.log` and `/tmp/homey-ipad-weekly-phase2-release.log`. The first Debug attempt found a missing Supabase import in the new reader; it was corrected before the successful builds. `git diff --check` passed.

No simulator runtime or physical-device runtime testing was performed. No hosted SQL/Edge Function deployment, migrations, new task tables, paid AI tests, archive, IPA export or upload occurred.

## Before activation

1. Separately review/deploy/verify iPhone's classification proposal and shared security hardening, then reconfirm actual schema/RPC/grants/RLS and API decoding. Do not flip flags merely because a column exists.
2. Verify shared-iPad actor authorization, fresh Home membership, per-child completion/duplicate/retry races, approval-off points, approval-on pending/no points and authorized parent review/redo with session expiry/revocation. Resolve documented reward balance and legacy ledger compatibility risks.
3. Establish a trusted existing-engine generation strategy so weekly reads see scheduled dates without member-side generation. Resolve effective-date editing and older-client task/chore editor safeguards across platforms.
4. Finish authenticated optional-photo evidence handling before enabling any photo-required completion. Keep all affected controls gated until this is verified.
5. On physical iPad, check all text sizes and VoiceOver, portrait/landscape and narrow multitasking widths, long names/titles, day-control focus/order, disabled-action announcements, scrolling and sample labeling. Verify Home/account/role changes, sign-out, foreground/local-midnight refresh, rapid week switching and sheet dismissal. Check slow/error/empty/loading states and no cross-Home stale content.
6. Run separately authorized iPhone/iPad authenticated canaries for classification, materialized weekday/weekend occurrences, independent assignees, points, review and photos. Verify the normal Release has no preview route and the existing Daily Tasks/Chores/Rewards/Approvals behavior remains available. Calendar ownership and any eventual Daily Tasks retirement require separate tasks.
