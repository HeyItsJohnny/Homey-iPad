# Four-week Chore compatibility

Chore-only labels now describe the existing `monthly` enum as Every 4 Weeks. Interval two is eight weeks; interval six is 24 weeks. Updated the editor, Quick Setup, room-frequency labels, House Chores summary, Chore Detail and rescheduling help text. Calendar, Meals and Trips terminology is unchanged.

The editor uses the existing seven-day selector for monthly and interval-six monthly rules, including dark-blue selection with white text, neutral unselected backgrounds, borders and accessibility selection traits. One or more PostgreSQL DOW weekdays are required (Wednesday = 3). Existing saved sets load unchanged; legacy rules without weekdays remain editable and prompt for explicit weekday selection before saving.

The ordinary and icon-aware/classified save signatures are unchanged. Monthly payloads retain `requested_frequency = monthly` and their original `requested_interval_value`, carry sorted selected weekdays and send null day/month-of-year fields. Quick Setup also supplies a weekday from its established room/default weekday mapping. Only weekday edits within an existing monthly rule are newly permitted through the save contract; existing restrictions on unrelated future scheduling operations remain intact.

Occurrence dates continue to come from Chores APIs. No client month-addition generator was introduced. Existing month additions in the editor only set an optional recurrence end-date default, not occurrence dates. No rewards, points, completion/history, assignment or identity migrations are performed.

Read-only catalog inspection of project czddjigvnliclcjyxqoc confirmed the existing ordinary, classified and icon-aware save arguments and room scheduling contract. `apply_room_chore_schedule` assigns the exact canonical weekday set, preserves weekly/monthly frequency and interval, and keeps its protected-work safeguards. The iPad's existing room behavior and RPCs were not replaced, and no backend changes were deployed. No household records or business RPCs were invoked during inspection.

Files changed for this task:
- ChoreEditorView.swift
- ChoreTemplateDraft.swift
- ChoresRepository.swift
- HouseChoreCompatibility.swift
- ChoreEnums.swift
- ChoreQuickSetupView.swift
- HouseChoresView.swift
- ChoreOccurrenceDetailView.swift
- MyChoresView.swift
- Tests/Phase4DCompatibilityChecks.swift

Offline production model/editor/payload/calendar/ledger tests: 144 assertions in each host configuration, plus 35 existing source-boundary checks. Tests cover intervals 1/2/6, saved weekday loading, unrelated edits, single/multiple weekdays, exact payloads, legacy conversion after an explicit selection, unchanged frequency and existing ledger/Calendar isolation. Existing icon and Weekly Tasks tests also pass. Generic iOS Release compilation succeeded with signing disabled, without a simulator or app launch. Live backend writes, room replacement and generated dates across calendar months were not exercised against household data; those remain real-device acceptance checks.
