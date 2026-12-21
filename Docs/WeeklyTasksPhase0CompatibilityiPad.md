# Weekly Tasks Phase 0 — iPad compatibility audit

December 11, 2026. **Read-only analysis. No implementation, test records, business RPC calls, point transactions or hosted mutations.**

## 1. Decision and readiness

**Use Weekly Tasks as another dated presentation of the existing Chores engine. Do not create a parallel task engine or new task tables.** The hosted model supports weekday recurrence, dated occurrences, multiple assignees, individual completion/submission state, optional approval, snapshot points and rewards.

**The present iPad client is not ready for a drop-in production cutover.** Read-only inspection confirmed important client/backend mismatches, cross-platform editor restrictions and date/authorization risks. Phase 1 can be scoped against the existing infrastructure, but should first resolve the compatibility gates below. Keep Calendar integration and Daily Tasks retirement out of that initial implementation until their separate decisions are made.

Priority gates:

1. Resolve the legacy Calendar ownership mismatch separately; do not add `calendar_event_id` merely to satisfy an outdated caller.
2. Correct the iPad home-wide generation response decoder before reusing it. It expects `[UUID]`; the hosted RPC returns rows with `template_id` and `occurrence_id`.
3. Preserve date-only recurrence values, household timezone, existing completion modes and photo requirements during editing.
4. Coordinate iPhone multi-assignee editing and an uncollapsed weekly reader; iPad-created Everyone chores are not currently editable there.
5. Decide and enforce completion authorization, including the Home-board “act for another member” RPC and fresh membership checks.
6. Address legacy Daily Task ledger decoding before relying on iPad points/reward views; retain the shared points/reward infrastructure.

No change described in this report has been implemented.

## 2. Evidence and verification boundaries

The configured repository and connected project agree on Supabase **`czddjigvnliclcjyxqoc`**, project **Homey**. Inspection used read-only queries over `information_schema.columns`, `pg_proc` function definitions/signatures/ACLs, `pg_policies`, `pg_class`, `pg_namespace`, `pg_constraint`, `pg_enum`, `pg_type` and `pg_trigger`. Function definitions were inspected, not invoked. No household/member/auth/task/Calendar/storage business rows were selected. The membership and point-table references in this report come from metadata/function source, not personal data.

Both app repositories were read for source evidence; only this report is created in iPad. No production Swift, tests, configuration or iPhone files were edited. No build or runtime test was necessary or performed for this analysis. “Supported” below means established by inspected client code and/or live contract definitions, **not a successful signed-device or hosted business-operation test**. Actual data, runtime behavior, deployed client versions and cross-device propagation were not exercised.

The earlier iPhone report, `Homey-iPhone/Docs/DailyTasksToWeeklyTasksAnalysisiPhone.md`, was consulted as context. Its table-metadata findings were independently checked here against live function bodies, grants and policies; its unverified RPC/security assumptions were not treated as verified behavior.

## 3. iPad architecture and actual navigation

| Area | Source and finding |
| --- | --- |
| Active Chores entry | [HomeDashboardView.swift](/Users/johnnylaroco/Desktop/Homey-iPad/Homey/Features/MainApp/Views/HomeDashboardView.swift:79) selects `ChoresHomeHubView`. |
| Active day/member board | [ChoresHomeHubView.swift](/Users/johnnylaroco/Desktop/Homey-iPad/Homey/Features/Chores/ChoresHomeHubView.swift:287) reads legacy Daily Tasks and Chores in parallel for the selected household day, then bulk-loads occurrence assignees. It groups by member and retains occurrence/member identity and personal status. |
| Persistence | [ChoresRepository.swift](/Users/johnnylaroco/Desktop/Homey-iPad/Homey/Features/Chores/Data/ChoresRepository.swift:674) uses the shared Supabase client, typed named-argument RPCs, authenticated reads and Home filters. Templates/rules/assignees are saved through `save_chore_template`; generation, submission, review, points and rewards use existing infrastructure. |
| Editor infrastructure | [ChoreEditorView.swift](/Users/johnnylaroco/Desktop/Homey-iPad/Homey/Features/Chores/ChoreEditorView.swift:982), `Drafts/ChoreTemplateDraft.swift` and `Models/ChoreModels.swift` load templates, recurrence rules, rooms, members and template assignees, then save/generate/refresh a series. |
| Older Chores shell | `ChoresView.swift` hosts My Chores, House Chores, rewards/history, editor and quick setup. **No production instantiation of this shell was found from the active root/Chores hub.** Editor/detail/setup/history code presence is not proof that the current root exposes those screens. The active hub has no creation/editor navigation. |
| Active Calendar | [CalendarHomeHubView.swift](/Users/johnnylaroco/Desktop/Homey-iPad/Homey/Features/Calendar/Views/CalendarHomeHubView.swift:70), selected through the Home dashboard, loads Calendar events/categories and external projections. It does not call the Chores generation/sync helper. |
| Older Calendar/Chores integration | `CalendarView.swift` hosts `HomeCalendarAllView` / `HomeCalendarChoresView`; their models call `refreshChoreSchedule`. No active-root launch of that older Calendar screen was found. Its enrichment service also queries the missing Chores link. |
| Completion | The active hub invokes `submit_chore_from_home_board(occurrence, intended member, nil note, nil photo)`, then reloads Chores. `ChoreOccurrenceDetailView` additionally exposes start/claim/submit/review workflows in the older shell. |
| Approvals/rewards/history | Chores submissions/approvals and `chore_point_transactions` remain shared. `AdminApprovalsView` is a separate active admin route; older Chore History/Rewards views exist in the older shell. PIN/admin-session authorization is a separate hosted path, not equivalent to the authenticated account having an Owner/Admin role. |

Navigation distinction matters: the invalid sync helper is real and called by existing editor/setup/reschedule/older Calendar code, but this audit does **not** claim it runs every time the current Chores hub or current Home Calendar opens. Reusing those older helpers for Weekly Tasks would reactivate its problems.

## 4. Hosted Chores data model

The relevant existing tables are sufficient for the planned task identity/lifecycle:

| Table | Relevant authoritative data |
| --- | --- |
| `chore_templates` | Home, title/content, assignment/completion mode, points, approval/photo requirements, active/paused/archived state and optional room-cleaning contribution. |
| `chore_recurrence_rules` | One rule per template; frequency, positive interval, date-only start/end, time/duration/all-day, weekdays, monthly/yearly fields and timezone. |
| `chore_template_assignees` | Composite key `(template_id, user_id)`; multiple default assignees. |
| `chore_occurrences` | Dated snapshot, `due_at`, `end_at`, `due_local_date`, aggregate status, requirements/points/modes and optional claimant. **No `calendar_event_id`, `due_time` or `timezone` columns.** |
| `chore_occurrence_assignees` | Composite key `(occurrence_id, user_id)`, personal status and started/submitted/completed timestamps. |
| `chore_submissions`, `chore_approvals` | Individual submitter, attempts, approval/needs-redo, reviewer, points and timestamps. |
| `chore_point_transactions` | Shared ledger for Chores, adjustments, rewards **and legacy Tasks**; occurrence/approval references plus optional `task_completion_id`. |
| `chore_rewards`, `chore_reward_redemptions` | Reward definitions, cost snapshots, debit/refund transactions and fulfillment state. |
| `chore_rooms`, `chore_categories` | Existing grouping/room-cleaning metadata; not a new task system. |

`generate_chore_occurrences` uses `UNIQUE(template_id, scheduled_key)` with conflict-ignore insertion, inserts occurrence-assignee rows for assigned templates, and returns **newly inserted occurrence UUIDs only**. It uses the rule timezone to compute UTC instants; all-day end is next local midnight, not a fixed 24-hour assumption. Repeated generation does not return existing occurrence IDs. No Calendar event insertion occurs in this function.

Both generation RPCs require Owner/Admin membership. A normal member reader cannot be assumed to generate missing future dates. The current repository generation horizon is 90 days; a future weekly view needs an explicit, existing-engine generation strategy, not a second scheduler or silent member-side mutation.

## 5. Weekday recurrence and preservation

The iPad editor's weekday choices, `ChoreWeekdayMapping`, hosted `weekdays` constraint and `EXTRACT(DOW FROM candidate_date)` in the generator agree:

| Day | Stored weekday |
| --- | ---: |
| Sunday | 0 |
| Monday | 1 |
| Tuesday | 2 |
| Wednesday | 3 |
| Thursday | 4 |
| Friday | 5 |
| Saturday | 6 |

The live array constraint accepts only `0…6`; weekly rules require a nonempty weekday array. `ChoreTemplateDraft.weekdays` is a `Set<Int>`, the editor toggles independently, loaded arrays become a set, and the save parameters encode the same domain. No weekday column/contract extension is needed.

Future presets can be shallow choices over the existing rule:

| Preset for a new/simple routine | Existing representation |
| --- | --- |
| Daily | `frequency=daily`, `interval_value=1`; weekdays do not filter a daily rule. |
| Weekdays | `frequency=weekly`, `interval_value=1`, weekdays `[1,2,3,4,5]`. |
| Weekends | `frequency=weekly`, `interval_value=1`, weekdays `[0,6]`. |
| Custom Days | `frequency=weekly`, existing interval and chosen nonempty subset of `0…6`. |

Do not flatten an existing every-N-days/weeks rule into an interval-1 preset. The generator's weekly interval is anchored to seven-day blocks from `start_date`, not automatically to a Monday-based display week. Monday–Sunday display boundaries must be a separate decision.

**Do not mix the weekday domains:** Foundation weekdays and `homes.week_starts_on`/room preferred-cleaning weekdays use `1…7`; recurrence arrays use `0…6`. `ChoreWeekdayMapping` subtracts one when converting a Foundation/room weekday. A Monday display calendar uses Foundation `firstWeekday=2`, not stored recurrence value `1`.

The editor loads interval, weekdays, monthly day/yearly month, start, end type, end date/count, due time and selected assignees. Frequency values include none/daily/weekly/monthly/yearly; the six-month UI option maps to monthly interval 6. Backend end conditions are never/on_date/after_count, with validated corresponding fields. **Storage compatibility is good, but full edit preservation cannot currently be certified:**

- `derivedCompletionMode` forces open/one-assignee to single and multiple assignees to everyone. After applying a loaded chore, normalization runs again; an existing `any_assignee` rule can be changed unintentionally on save.
- `makeDraft()` explicitly sets `requiresPhoto: false`, even for a loaded photo-required chore. Future simplified presets must preserve this hidden requirement rather than clear it.
- Existing interval editing is limited by a `1…99` Stepper while the backend accepts positive intervals. Preserve out-of-range legacy rules rather than clamp them through a new preset UI.
- Date-only decoding uses UTC-midnight `Date`, while saving formats that instant in the rule/Home timezone. For example, UTC `2026-12-07 00:00` formats as **2026-12-06** in America/Los_Angeles. This is a reproducible static conversion risk, not a hosted mutation test. `Calendar.current` is also used for editor start-of-day and time/month/day extraction; configured Home timezone can differ from device timezone. The editor configures its timezone from Home, rather than restoring an arbitrary different saved rule timezone during apply.

Required future correction: preserve a logical date independently of UTC instants, use an explicitly household/rule-scoped calendar for editor conversions and week ranges, and keep loaded custom recurrence/completion/photo fields until a user deliberately changes them.

## 6. Multiple members, approval and points

**The shared backend supports the two-child model.** For an assigned Everyone template, each due date is one occurrence with two assignee rows. Each child's submission updates only their row. With approval disabled, submission directly completes that person and awards positive snapshot points at most once for occurrence/user; the aggregate occurrence completes after all assignees complete. With approval enabled, each person can have a pending submission and personal awaiting-approval state; an awaiting aggregate does not prevent another assigned child from submitting. Review completes/needs-redo the intended member, awards snapshot points, and recomputes aggregate state.

The active iPad board correctly uses `assignee.status.personalOccurrenceStatus` before aggregate status and identifies rows by occurrence ID + user ID. It allows account Owner/Admin actions for family members or a member's own row. Awaiting approval is not safely reversible: the hub explicitly reports that no safe unsubmit/reopen RPC is available. Do not reuse the legacy Task complete/undo toggle for Chores. The hub sends no photo/note; photo-required or richer completion workflows need the existing full submission experience and verified enforcement, not a blind checkbox.

Live `review_chore_submission` authenticates the actor and delegates to a restricted helper that verifies Owner/Admin role in the occurrence's Home. `requested_points_awarded` remains in the signature for compatibility but **does not override snapshot points** in the inspected implementation. Needs Redo awards zero. The admin-session review wrapper validates a Home admin session and uses its verified reviewer; client UI/PIN state alone cannot authorize review.

**iPhone discrepancy:** [AddChoreWizardView.swift](/Users/johnnylaroco/Desktop/Homey-iPhone/Homey-iPhone/Features/Chores/AddChoreWizardView.swift) creates a single-assignee Chore. [ChoreDetailView.swift](/Users/johnnylaroco/Desktop/Homey-iPhone/Homey-iPhone/Features/Chores/ChoreDetailView.swift) permits safe editing only for assigned + exactly one assignee; [EditChoreView.swift](/Users/johnnylaroco/Desktop/Homey-iPhone/Homey-iPhone/Features/Chores/EditChoreView.swift:373) enforces that guard and saves one assignee. iPad can create multiple-assignee Everyone definitions through its editor infrastructure, but iPhone currently presents such definitions as viewable, not safely editable. Both read the same dated occurrences and personal assignee statuses; no automatic duplication of definitions per device is needed.

## 7. Calendar mismatch — confirmed, with reachability boundaries

### Actual order and failure modes

[ChoreCalendarSyncService.swift](/Users/johnnylaroco/Desktop/Homey-iPad/Homey/Features/Chores/Data/ChoreCalendarSyncService.swift:16) filters occurrences whose optional decoded `calendarEventId` is nil. Missing JSON fields decode to nil, so ordinary hosted rows look unsynced.

It resolves a Chore category, calls `CalendarService.createEvent`, receives an event UUID, **then** updates `chore_occurrences.calendar_event_id` through `linkCalendarEvent`. The live schema has no such column. This is an invalid client contract, not a missing policy that should be bypassed.

These are **Homey Supabase Calendar events**, created through `create_calendar_event`, **not writes to Apple's EventKit calendar**. The create RPC inserts a Calendar row and returns its ID; it has no chore occurrence identity/idempotency argument. The source order confirms event creation precedes attempted linking.

On link/refetch failure the client tries `delete_calendar_event`. This is best-effort compensation, not an atomic transaction:

- Link fails against the missing column; cleanup can also fail or be interrupted.
- A crash/lost create reply before cleanup can leave an orphan event.
- Concurrent callers or retries can create fresh events for the same unlinked occurrence, since there is no authoritative stored link/unique occurrence key.
- Successful cleanup can leave no Calendar event while templates/occurrences are already saved.
- Retrying the editor generates only newly inserted IDs; existing generated occurrences may yield an empty list, so a retry can appear successful without repairing the missing Calendar projection.

There are two additional mismatches:

1. `fetchOccurrence(calendarEventId:)`, `fetchOccurrences(calendarEventIds:)` and Calendar enrichment filter by the same nonexistent field.
2. `UpdateOccurrenceSchedulePayload` writes `due_time` and `timezone` on `chore_occurrences`, neither of which exists. Those belong to recurrence rules, and the occurrence model itself currently derives timezone from the **device** and returns nil due time. The current reschedule update can fail before any subsequent Calendar update; its intended multi-step rollback is also only best effort.

### Source of truth and where it runs

`ChoreEditorView` saves the template, generates occurrences, then invokes this sync service. Quick Setup and the older reschedule UI also call it. `refreshChoreSchedule` calls it for Owner/Admin after home-wide generation; members only read occurrences.

**Another blocker precedes some sync calls:** `generateHomeOccurrences` decodes the hosted `TABLE(template_id uuid, occurrence_id uuid)` result as `[UUID]`. A nonempty result has the wrong JSON element shape for that decoder; generation can commit before decoding fails. Therefore not every failing admin refresh necessarily reaches Calendar creation. This does not make the later create/link path safe. The single-template generator's `SETOF uuid` return does match its `[UUID]` caller.

The active day-based Chores hub uses plain range readers and does not call this sync service. The active Calendar hub uses `get_calendar_events`, categories and external projections. The older Calendar All/Chores models use the invalid refresh/link path; their broader Calendar enrichment catches missing-link failures and returns no linked Chore presentations. The active root does not currently navigate to that older Calendar shell.

Live `get_calendar_events` reads `calendar_events`, recurrence expansion, exceptions and member assignments; it **does not union Chores occurrences**. The occurrence/rule/template triggers inspected only update timestamps. A bounded catalog search found no stored function body referencing both `chore_occurrences` and `calendar_events`. **No alternative authoritative automatic Chores-to-Calendar bridge was identified in the inspected source/catalog surface.** This is not a claim to have inspected every external job/service or existing row.

iPhone's misleadingly named `ChoreCalendarSyncService.swift` currently implements `ChoreRecurringEditCoordinator`: template save, future occurrence replacement/generation and assignment refresh. Its Chores files contain no `calendar_event_id` or Calendar-event creation bridge. Its Calendar reader also consumes `get_calendar_events`. Do not infer Calendar mirroring on iPhone from the filename.

### Specific recommended correction

Keep `chore_occurrences` authoritative for dated task work. **Do not use the iPad `refreshChoreSchedule` helper in Weekly Tasks.** Reuse the raw range/assignee readers and existing generation contract, with generation treated separately and its row decoder corrected in an authorized client task.

Separately authorize removal/replacement of the obsolete client create/link/query/reschedule assumptions. The smallest contract-preserving Calendar approach is a **read-only Chores projection in the Calendar presentation**, keyed by stable occurrence identity, with Chores actions routed back to Chores. It would not insert `calendar_events` or write EventKit events, and must handle status, timezone, deletion, scope and duplicate presentation explicitly. This is a recommendation, not a change made here; Calendar behavior must remain outside the Weekly Tasks implementation until this ownership decision is approved.

If a durable Calendar link is actually required, it needs a separately approved, atomic/idempotent server-owned contract with unique chore identity, updates/deletes/reconciliation and authorization. Merely adding the missing column would leave duplicate/orphan/race and timezone problems unresolved.

## 8. Weekly readers to reuse

| Existing reader/presentation | Suitability for Monday–Sunday Weekly Tasks |
| --- | --- |
| `ChoresRepository.fetchOccurrences(homeId:from:through:)` | Best core reader: Home-scoped `due_at >= start` and `< end`, ordered, no status collapse and no generation/Calendar writes. Its `through` name is misleading: end is exclusive. |
| Bulk `fetchOccurrenceAssignees(occurrenceIds:)` | Preserves personal state. Join by occurrence/user, never use aggregate completion as each child's status. |
| Active hub `groupChores` / `MemberChoreRow` | Reuse its joins and identity; it does not collapse multiple dates by template. Currently fetches one local day, so a weekly presentation needs a full seven-day range and date grouping. Unclaimed open chores have no member row in this board; decide whether/how Weekly Tasks shows them. |
| `MyChoresViewModel` / `ChoreWeekRange` | Existing older-shell weekly infrastructure reads a date range and assignees, retains dated occurrences and personal states. Calendar uses Home timezone and configurable first weekday. Reuse underlying readers/transforms, not its reschedule/Calendar side effects or an assumption that configured week start is always Monday. |
| `fetchMyOccurrences` | Preserves occurrences but performs per-occurrence assignee reads. Suitable semantics for own/open work; use the existing bulk assignee reader when possible to avoid N+1 requests. |
| Actionable/badge/completed readers | Intentionally filter states; not a complete weekly grid. `fetchMyActionableOccurrences` excludes awaiting/completed. Completed-history uses personal state. Awaiting-approval occurrence reader filters aggregate state, so supplement with assignee/submission identity. |
| Chore History | Activity stream/pagination, not a seven-day assignment source. Needed for audit/points, not to manufacture occurrences. |
| Legacy Daily Tasks reader | Only a date-specific legacy Task API; do not reuse it as the new recurrence engine. |
| iPhone Chores list reader | Collapses sorted occurrences to `firstOccurrenceByTemplate` in `ChoresSectionViews.swift:590`; unsuitable unchanged for a full week. It must retain every date/person occurrence for the new experience. |

Construct `[Monday local midnight, next Monday local midnight)` with a Home/rule-scoped calendar; advance seven calendar days rather than 604800 seconds across DST. Group by household logical date / local `due_at`, not by a device-local interpretation of UTC-decoded `due_local_date`. Preserve completed and awaiting-approval rows in the week; distinguish those states from “not done.” Use stable `(home, occurrence, user)` identity, not the legacy Task `(task,user)` identity reused across seven dates.

The active hub already has load IDs/Home/date checks, cancellation and Home-scoped reconfiguration. Carry those guards and current membership/role state into any weekly reader and async completion path. No explicit paging is present in the raw range/bulk readers: verify configured API row limits and add appropriate paging in Phase 1 before promising complete large-household weeks.

## 9. Legacy Daily Tasks inventory and removal plan

**Daily Tasks is a separate engine**, not Chores with a different label. Its tables are `daily_tasks`, `daily_task_assignees`, `daily_task_completions`; the shared ledger links Task completions via `task_completion_id`.

Current iPad dependencies:

- `DailyTaskModels.swift`: `DailyTaskRow`, `MemberDailyTask`, date formatting and parameter DTOs.
- `DailyTaskService.swift`: `get_daily_tasks`, `complete_daily_task`, `undo_daily_task_completion`; no iPad caller of save/retire Daily Task RPCs was found.
- `ChoresHomeHubView.swift`: Tasks column, task completion counts/progress/sort, selected date, member task rows, complete/undo actions and refresh coupling. Its initial parallel load can fail the combined screen if the legacy Task read fails.
- `homeyDailyTasksDidChange` is posted by the hub and Home Settings. No iPad listener for that exact notification was found; the hub refreshes its own Task rows directly and separately listens for `homeyChoresDidChange`.
- `HomeSettingsView.swift`: Clear Chores/Tasks invokes `clear_home_chores`, whose live return includes legacy Task definition/assignee/completion/point counters. Do not invoke that destructive operation as a migration/retirement shortcut.
- `ChoreHistoryView` reads only `get_chore_history`; it does not call or merge the dedicated Daily Task history RPCs, despite generic task-history wording. The live Chore history definition explicitly excludes Task earned/reversal ledger rows. iPhone History separately fetches and merges Task history; coordinate its removal there.
- Points/Rewards depend on `chore_point_transactions`. **Live enum includes `task_earned` and `task_reversal`, while iPad `ChorePointTransactionType` has only four Chore/reward cases.** iPad balance fetching decodes full transaction rows before summing; a legacy Task-kind row can fail the entire balance decode. iPhone's corresponding point-sum DTO reads only `points`, avoiding that enum dependency. This is a confirmed static decoder incompatibility, not a finding about whether any particular member has such rows.

Future removal sequence, not performed:

1. Agree that Weekly Tasks is the Chores occurrence presentation, and implement/verify it on both platforms without changing Calendar.
2. Verify shared weekday generation, per-person statuses, consent/approval/photo/points expectations, role and timezone behavior. Resolve the iPhone editor/list restrictions and iPad mismatches before cutover.
3. Stop exposing legacy Task creation/completion on both platforms together; replace the active iPad Tasks column and migrate its refresh/count/identity logic to the Chores reader. Remove iPhone Task editor/service/notification/history dependencies in its own authorized task.
4. Remove unused iPad Task DTOs/service/labels/listeners only after no callers remain. Decouple the hub load from legacy Tasks so retired RPCs cannot blank Chores.
5. Preserve Chore templates/rules/occurrences/assignees, submissions, approvals, ledger, rewards and redemptions. Decide explicitly how abandoned beta Task point balances/history should be treated. Deleting Task completion rows alone does not remove their ledger effects; the ledger FK is `ON DELETE SET NULL`. Do not erase legitimate Chore/reward transactions to silence a decoder error.
6. Only after both-client retirement and a separately approved backend/data plan, deprecate Task RPCs/tables/data and adapt shared reset/history contracts. The developer's eventual abandonment approval is not authorization for Phase 0 deletion.

## 10. Live security and backend compatibility

All **16 inspected base Chores/Task tables** have RLS enabled, without FORCE RLS. The room-cleaning summary view uses `security_invoker=true`; its own `relrowsecurity=false` is not evidence of a bypass. Existing underlying RLS still matters.

Chores tables have broad SQL grants to anon/authenticated, but inspected policies target authenticated users and restrict rows. Therefore grants alone do not authorize anonymous reads/writes. Policies permit Home members to read Chore definitions, rules, occurrences and assignee rows; Owner/Admin management uses `chore_is_home_admin`. Submissions/approvals are visible to the relevant submitter or Home admin; point transactions are own-user or Home admin; rewards/redemptions have their respective member/admin policies. Claims, submissions, approvals and ledger have no general client-write policy in the inspected set: use their business RPCs, not direct table writes.

Legacy Task tables have **no direct anon/authenticated table CRUD grants and no listed policies**; their authenticated RPCs enforce membership and self/Owner/Admin permissions. Task definition save/retire requires admin; get returns all assigned people to admins but only the current member's rows to members. Task completion can name another member only for an admin; undo is restricted to the same logical Home-local day. This differs from a Chores lifecycle and must not silently dictate weekly behavior.

Relevant RPCs are predominantly `SECURITY DEFINER` with empty `search_path`; many older Chores functions grant EXECUTE to anon as well as authenticated. That is not proof an operation succeeds anonymously: reviewed save/generate/admin/review functions require authenticated membership/admin checks directly or through helpers. Newer replace/retire/Task/review wrappers are authenticated-only. `review_chore_submission_as` is service-role-only, preventing a client from choosing an arbitrary reviewer; its authenticated wrapper supplies `auth.uid()` and the admin-session wrapper validates a scoped session.

**Specific authorization discrepancies requiring Phase 1/security decisions:**

- `submit_chore_from_home_board` verifies that actor and intended assignee are Home members and that the target is assigned/claimable, but does **not** require actor=self or Owner/Admin. The current iPad hub is stricter (self/Owner/Admin). Do not mistake its UI restriction for a server-enforced self-only boundary when reusing this RPC.
- `submit_chore` and `start_chore` authenticate and require the actor's assignment/claim, but their inspected definitions do not recheck current Home membership. Assignee FKs target `auth.users`, not `home_members`, and inspected `home_members` triggers do not clean Chore assignments on removal. Membership-removal application routines were not exhaustively audited. Treat stale-assignment access after removal as an unresolved server-authorization risk; verify cleanup or add an explicit membership guard in a separately approved backend hardening task. No exploit or write was attempted.
- RLS lets Home members read household Chores/assignees, whereas Daily Task RPCs limit ordinary members to their own Task rows. Decide the desired Weekly Tasks visibility; a client-only filter is not a tighter backend read boundary.

This is a targeted catalog/contract audit, not a complete authentication, Storage-photo, admin-session cryptography, trigger or external-job security certification.

Additional legacy management drift: `archiveCategory` and `archiveRoom` send `ArchivePayload.archived_at`, while the hosted `chore_categories` and `chore_rooms` tables use `is_archived` and have no `archived_at`. This does not block the plain Weekly Tasks reader, but those management actions are not compatible as written. Correct the client mapping in a separate authorized task rather than adding another timestamp column to accommodate it.

## 11. Exact relevant hosted RPC contracts

`save_chore_template` has the following named parameters (types verified live; iPad `SaveChoreTemplateRPCParameters.CodingKeys` agrees):

```text
requested_home_id uuid, requested_template_id uuid,
requested_title text, requested_description text, requested_instructions text,
requested_category_id uuid, requested_room_id uuid,
requested_assignment_mode chore_assignment_mode,
requested_completion_mode chore_completion_mode,
requested_points_value integer, requested_requires_approval boolean,
requested_requires_photo boolean, requested_frequency chore_frequency,
requested_interval_value integer, requested_start_date date,
requested_due_time time without time zone, requested_duration_minutes integer,
requested_is_all_day boolean, requested_weekdays smallint[],
requested_day_of_month smallint, requested_month_of_year smallint,
requested_end_type chore_recurrence_end_type, requested_ends_on date,
requested_occurrence_count integer, requested_timezone text,
requested_assignee_ids uuid[]
RETURNS uuid
```

Other verified signatures relevant to reuse:

| RPC | Exact named arguments → result |
| --- | --- |
| `generate_chore_occurrences` | `(requested_template_id uuid, generate_through date)` → `SETOF uuid`. |
| `generate_home_chore_occurrences` | `(requested_home_id uuid, generate_through date)` → `TABLE(template_id uuid, occurrence_id uuid)`; iPad decoder mismatch above. |
| `replace_future_chore_occurrences` | `(requested_template_id uuid, effective_from timestamptz, generate_through date)` → `TABLE(occurrence_id uuid)`. |
| `refresh_future_chore_occurrence_assignees` | `(requested_template_id uuid, effective_from timestamptz)` → `TABLE(future_occurrences_updated integer, new_assignee_count integer)`. |
| `retire_chore_template` | `(requested_template_id uuid, effective_from timestamptz)` → `TABLE(occurrence_id uuid)`. |
| `claim_open_chore`, `start_chore` | `(requested_occurrence_id uuid)` → `chore_occurrences`. |
| `submit_chore` | `(requested_occurrence_id uuid, requested_completion_note text, requested_photo_path text)` → `uuid`. |
| `submit_chore_from_home_board` | `(requested_occurrence_id uuid, requested_assignee_user_id uuid, requested_completion_note text, requested_photo_path text)` → `uuid`. |
| `submit_chore_as_admin` | `(requested_occurrence_id uuid, requested_user_id uuid, requested_completion_note text, requested_photo_path text)` → `uuid`; note/photo default null. |
| `review_chore_submission` | `(requested_submission_id uuid, requested_decision chore_approval_decision, requested_admin_note text, requested_points_awarded integer)` → `uuid`. |
| `review_chore_submission_with_admin_session` | `(requested_home_id uuid, requested_session_token text, requested_submission_id uuid, requested_decision chore_approval_decision, requested_admin_note text, requested_points_awarded integer)` → `uuid`. |
| `get_chore_history` | `(requested_home_id uuid, requested_user_id uuid, requested_limit integer=10, requested_offset integer=0)` → activity rows with IDs/type/Home/user/title/subtitle/time/points and occurrence/submission/approval/reward/redemption/related IDs. |
| `get_my_chore_point_balance` | `(requested_home_id uuid)` → `bigint`; member-scoped aggregate. |
| `get_daily_tasks` | `(requested_home_id uuid, requested_date date)` → task/person/completion rows including `completion_id`. |
| `save_daily_task` | `(requested_home_id uuid, requested_task_id uuid, requested_name text, requested_points integer, requested_assignee_ids uuid[])` → `uuid`. |
| `complete_daily_task` | `(requested_home_id uuid, requested_task_id uuid, requested_user_id uuid, requested_date date)` → `uuid`. |
| `undo_daily_task_completion` | `(requested_home_id uuid, requested_completion_id uuid)` → `uuid`. |
| `retire_daily_task` | `(requested_home_id uuid, requested_task_id uuid)` → `uuid`. |
| `get_daily_task_history` | `(requested_home_id uuid, requested_user_id uuid, requested_limit integer=50, requested_offset integer=0)` → legacy activity rows. |
| `get_home_daily_task_history` | `(requested_home_id uuid, requested_limit integer=100, requested_offset integer=0)` → household legacy activity rows. |

`replace_future_chore_occurrences` preserves touched/protected work through the existing untouched-occurrence predicate. Assignment refresh also preserves touched work and refreshes untouched assignments/snapshots. Their outputs contain no Calendar event ID; iPad's optional response field simply decodes nil. Neither operation establishes a Calendar ownership bridge.

Rewards remain on `redeem_chore_reward(requested_home_id uuid, requested_reward_id uuid) → uuid`, `mark_chore_reward_redeemed(requested_redemption_id uuid) → uuid`, `cancel_chore_reward_redemption(requested_redemption_id uuid, requested_cancellation_reason text) → uuid`, and `adjust_chore_points(requested_home_id uuid, requested_user_id uuid, requested_points integer, requested_description text, requested_transaction_at timestamptz) → uuid`. Do not delete these shared contracts with legacy Tasks.

## 12. Required scenario assessment

| Scenario | Classification | Evidence and limit |
| --- | --- | --- |
| 1. One task Monday–Friday | **Partially supported** | Shared weekly rule `[1,2,3,4,5]` and generator support it; current active iPad hub has no create route, and older save/Calendar path can fail after persistence. No end-to-end operation performed. |
| 2. One task every day | **Partially supported** | Existing daily frequency/interval 1 generates every date; same current UI/Calendar compatibility gates apply. |
| 3. One task Saturday/Sunday | **Partially supported** | Existing weekly `[0,6]` is valid and read consistently; same gates apply. |
| 4. One task assigned to two children | **Partially supported** | Backend/default and occurrence-assignee tables plus iPad editor support multiple IDs/Everyone; iPhone creation/editing is single-assignee and the active iPad hub lacks editor wiring. |
| 5. Each child independently completes a weekday occurrence | **Supported** at contract/source level | Composite per-person state, self/targeted submissions, member-scoped updates and per-person points are present. Runtime and membership-removal/board authorization decisions remain outstanding. |
| 6. Approval disabled for simple routine | **Supported** at contract/source level | Submission directly completes the target member and awards snapshot points; zero points are valid. No generic completion undo was verified. |
| 7. Approval enabled for advanced chore | **Supported** at contract/source level | Pending submission per person, admin/session review, Needs Redo and snapshot points are implemented. Photo-required workflows and actual signed-device approval were not exercised; editor currently clears photo requirement. |
| 8. Edit weekdays on iPhone, display on iPad | **Partially supported** | Same `0…6` rule and shared dated rows. Supported iPhone single-assignee edits regenerate via existing infrastructure; iPad raw day reader can display them. Multi-assignee edit restriction, timezone round-trip and runtime propagation remain unresolved. |
| 9. Edit weekdays on iPad, display on iPhone | **Partially supported** | Same persistent model; older iPad editor can save before a later Calendar failure. iPhone's current list collapses occurrences per template and cannot edit Everyone/multi-assignee definitions. No cross-device test performed. |
| 10. Existing Calendar integration remains unaffected | **Not verified** as a working integration | Phase 0 changes no Calendar behavior. Current active Calendar reads remain unchanged, but the older Chores sync path is statically blocked by missing fields/decoder drift and cannot be certified healthy or reused. |

## 13. Phase 1 recommendation and acceptance gates

**Conditional go for a Chores-based Weekly Tasks design; no-go for claiming current end-to-end compatibility or retiring Daily Tasks yet.** A subsequent authorized client phase should first separate safe readers from side-effecting Calendar refresh, correct generation decoding and preserve all loaded recurrence/assignment requirements. Use the existing occurrence/member state machine and ledger.

Before implementing/cutting over, agree:

1. Monday–Sunday versus configurable Home week start; logical-date/timezone representation; generation horizon/paging.
2. Multi-assignee management and editing parity on iPhone/iPad, preserving Everyone/Any Assignee/Open semantics.
3. Member visibility and completion authority, current membership checks, pending/complete/undo rules and photo/note requirements.
4. Separate Calendar ownership correction; Weekly Tasks must not implicitly create Calendar events.
5. Legacy Task retirement timing, History/notification/reset dependencies and beta point balance treatment while preserving Chores/rewards.

After those decisions and separately authorized corrections, validate synthetic test-home scenarios for weekday/weekend/daily/custom/interval/monthly/yearly schedules, start/end limits, DST/device-vs-Home timezone, both children independently complete/submit/review, positive/zero points without duplicate awards, both-device edits and untouched-history preservation, removed members and member/admin permission boundaries, lost replies, stale Home/account switches and seven-day complete/awaiting states. Any hosted mutation or test-home records require a separate authorization; none were created for this audit.

**This report is the only repository addition for Phase 0. Daily Tasks and all production code remain intact.**

Final integrity check: all snapshotted Swift files, tests, project build/signing settings and dependency files match their audit-start hashes. The already-dirty Xcode `UserInterfaceState.xcuserstate` changed during the audit; no tool wrote that file, and it was left as found rather than reverted. Git otherwise shows only this new report. `git diff --check` passes. These checks establish unchanged source/configuration, not runtime behavior.
