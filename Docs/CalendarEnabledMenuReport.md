# Selected calendars in the Calendar actions popover

Implemented in Homey-iPad only. Homey-iPhone was inspected read-only; it must receive this prompt separately.

## Root cause

The Apple menu iterated `appleCalendars.sources`, which contains every authorized EventKit source regardless of selection. It rendered source titles rather than individual calendar titles. Unselected sources therefore appeared, and enabled calendars were not represented by their own names. This was a menu projection problem; calendar names and source counts cannot establish whether a calendar is selected.

Google similarly rendered connected account rows and invoked account-wide sync. Its underlying source selection/synchronization state already existed, but the menu did not expose individual selected calendar actions.

## Authoritative selection and actions

| Provider | Enabled rows | Exact action | Activity |
| --- | --- | --- | --- |
| Apple | Current authorized discovery snapshot intersected with the authenticated user's existing device-local `selected` identifier set | `refresh(calendarID:)` calls the existing EventKit reader with exactly one ID and the existing bounded range; replaces only that calendar's occurrences | `calendarActivities[calendarID]` and completion timestamps in the app-owned library |
| Google | Existing connected-account/source store, selected by the latest backend source status; available/authorized sources only | `sync(source:connection:)` calls the existing `synchronize` path with the exact pair; preserves server preflight, lease, cooldown, retry and publication handling | Existing per-source backend/operation activity and confirmed-publication timestamps |

Latest Google selection status is reconciled into the same `sources[].selected` state used by Settings. A successful selection write continues to update that store through the existing backend flow. No new selection preference or enrollment flag was added.

Apple's existing `refresh(sourceID:)` and whole-library refresh remain available to Settings. They now reuse the same per-calendar pipeline. Source-level Settings activity aggregates actual calendar activity; the new menu rows read only their own calendar's activity.

## Presentation and lifecycle

- The existing iPad anchored popover remains one step from the three-dot button.
- Both headings remain `Google Calendar` and `Apple Calendar`.
- Each row displays the enabled calendar's name with its own right-aligned existing refresh icon.
- Disabled/discovered-only calendars, empty sources, disconnected accounts and unauthorized calendars produce no rows.
- Both empty sections use `No calendars enabled.`; metadata loading uses `Loading calendars…`.
- Source/account subtitles appear only for duplicate names. Same-source/account duplicate names also get a short ID suffix so the rows remain distinguishable, including through their accessibility labels.
- Pending/rotation/failure/cooldown visuals reuse `CalendarSyncIcon`, including Reduce Motion support. Completion checks use stored completion timestamps and expire after two seconds, so reopening the menu does not replay old success animations.
- Opening the menu rechecks Google connection/status data and Apple discovery metadata. It does not restart all selected Apple event reads.
- Observable shared state updates menu rows as Settings selections change. Apple deselection clears its request token and snapshot immediately; late results cannot reinsert it. Google selection remains backend-confirmed and uses the existing stale-selection guards.
- Home/user/logout resets and EventKit authorization/background invalidation clear the relevant rows/activity through the existing owners. Native event persistence/editing and Google/Apple read-only routes are unchanged.

## iPhone/iPad comparison

The inspected iPhone `CalendarActionsMenu.swift` uses the same provider headings, compact native popover pattern and trailing activity icons, but still lists Google accounts and Apple sources. This change gives the iPad the requested selected-calendar behavior while preserving its presentation and Sky and Sand tokens. It does not claim that the unchanged sibling repository already has the new filtering/actions. Settings layout and EventKit authorization are unchanged.

## Files changed for this follow-up

- `Homey/Core/Calendar/AppleCalendarData.swift`: selected-only projection, per-calendar request/activity/completion ownership, metadata-only discovery option, source aggregation compatibility.
- `Homey/Features/Calendar/Models/GoogleCalendarModels.swift`: stable connection/source menu projection type.
- `Homey/Features/Calendar/Services/GoogleCalendarStore.swift`: selected-only projection, backend selection reconciliation, exact-source entry point, duplicate-operation reservation, activity/completion accessors.
- `Homey/Features/Calendar/Views/GoogleCalendarViews.swift`: individual selected rows and metadata/status-only popover initialization.
- `Homey/Features/Calendar/Views/CalendarMenuRows.swift`: per-calendar actions, subtitles, accessibility and independent icon/completion presentation.
- `Tests/AppleCalendarChecks.swift`, `Tests/GoogleCalendarOAuthChecks.swift`: synthetic enabled/discovered/disabled combinations, exact-action and lifecycle cases.
- `Tests/check-apple-calendar-contracts.py`, `Tests/check-google-calendar-oauth-contracts.py`: selected-only/direct action and UI wiring contracts.
- `Docs/AppleCalendarParityReport.md`: updated menu parity notes.
- This report.

## Verification

Passed:

- `Tests/run-apple-calendar-checks.sh`: selected-only menus, multiple selected calendars under one source, partial selection across sources, newly discovered/removed calendars, permission revocation, exact-calendar reads, sibling snapshot preservation, duplicate taps, independent activity, retry, metadata-only reopening, deselection races, user/logout/Home and notification lifecycle regressions.
- `Tests/run-google-calendar-oauth-checks.sh`: one/multiple selected calendars, multiple accounts, duplicate-name scoping, authoritative status reconciliation, exact connection/source sync, duplicate taps, independent activity, cooldown/lease guards, disconnected/disabled sources, reopening and scope resets, plus the existing OAuth/selection/queued publication/pagination/redaction/DST regressions.
- `Tests/run-quick-meal-checks.sh`: existing Meals/Calendar-related model, routing, loading and Auto Plan checks.
- `Tests/run-trips-hub-checks.sh`: existing Trips/native Calendar submission, Home/account, date/timezone and DST checks.
- Homey Debug, iPad Pro 13-inch (M5), iOS 26.5 Simulator, signing disabled, existing pinned dependencies: build passed.
- `git diff --check`: passed.

No Supabase/OAuth configuration, EventKit authorization, EventKit adapter or native Calendar persistence was changed. Apple event data stays local.

## Manual verification remaining

On a signed-in iPad, change selections in both Settings pages while the app runs, reopen the actions popover and verify only those names appear. Refresh/sync one calendar and verify siblings remain idle and their events remain visible. Exercise slow/failing real-provider work, close/reopen during work, duplicate names, pointer/touch, VoiceOver and Reduce Motion. Verify real permission revocation, Home/user/logout/login and foreground/background transitions. Physical-device and real-provider testing were not performed for this follow-up.
