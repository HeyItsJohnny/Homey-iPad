# Apple Calendar: iPhone → iPad parity

Implemented December 1, 2026, only in Homey-iPad. Homey-iPhone was inspected read-only. Earlier security/Profile changes in this working tree were preserved.

Selected-only menu follow-up: see [CalendarEnabledMenuReport.md](CalendarEnabledMenuReport.md) for the current individual-calendar filtering, refresh and status behavior.

## Reference and ownership

Behavioral references inspected in `Homey-iPhone/Homey-iPhone`:

- `Core/AppleCalendarData.swift`
- `Services/AppleCalendarEventKit.swift`
- `Features/Settings/AppleCalendarSettings.swift`
- `Core/AppSession.swift`
- `Features/Calendar/CalendarRootView.swift`
- `Features/Calendar/CalendarActionsMenu.swift`
- `Features/Calendar/GoogleCalendarEventDisplay.swift`
- `../Tests/AppleCalendarChecks.swift` and its runner

The iPad has no AppSession. `HomeyApp` owns/injects `AppleCalendarLibrary` alongside its existing Google store. The library owns immutable device-calendar snapshots; the EventKit actor owns the mutable `EKEventStore`. Provider-neutral display uses the existing iPad CalendarEvent and rendering paths. Existing rail, hubs, native event editing, Google OAuth/backend contracts, Meals/Chores enrichment, and Trips remain in place.

## Feature-by-feature checklist

“Automated” means synthetic coordinator/model tests or source contracts plus compilation. It does not establish physical EventKit permission, account setup, or real-event behavior.

| iPhone capability | iPad implementation | Evidence / remaining verification |
| --- | --- | --- |
| Connect-only permission request | `requestFullAccessToEvents`; full-access usage description; no Reminders request | Automated permission-state/request-count checks; real OS prompt awaiting device verification |
| Denied/restricted/unavailable states | Connection badges, Open Settings for denial, restricted/unavailable messaging | Automated state and UI contracts; native Settings round trip awaiting device verification |
| Isolated EventKit store | Actor-owned, lazy store; authorization checked before reads; only immutable snapshots returned | Compiled actual adapter; synthetic reader exercised; real store awaiting device verification |
| Actual calendar sources | Grouping by EventKit source ID/title; no inferred account email | Multiple-source fixtures and synthetic Settings render pass |
| Default-off calendar selection | Only explicitly selected identifiers persisted per Homey user in local app defaults | Selection, account-switch, reset/persistence and removed-identifier fixtures pass |
| Automatic selection refresh | ON fetches that source; OFF removes its events immediately | Synthetic immediate-load/removal and stale-request checks pass |
| Source discovery changes | Rediscovery prunes removed identifiers and republishes renamed sources; new IDs stay off | Removed-calendar and notification fixtures pass; real source/identifier changes awaiting device verification |
| Bounded range reads | At most 400 days; containing ranges reused for simultaneous dashboard/day/month consumers | Bound rejection, wider/narrower range reuse and request-coalescing fixtures pass |
| Three ordered refresh actions | Refresh Connection Status → Sync Calendars → Refresh Calendars | UI source contract and simulator compilation pass; real EventKit operations awaiting device verification |
| Main actions popover | Individual selected Google/Apple calendars appear under their provider headings, with exact-calendar sync/refresh buttons | Selected-only/per-calendar fixtures and source contracts/build pass; authenticated popover interaction awaiting device verification |
| Progress and refresh icons | Shared thin green indeterminate track; loading rotation, brief completion check, failure icon; disabled without selection | Pending/completion/failure fixtures; Reduce Motion source contracts; synthetic Settings render pass |
| Calendar hub day/week/month/right agenda | Existing CalendarEvent rendering, Apple provider/source labels, dedicated read-only route | Projection tests, integration contracts and app build pass; real signed-in navigation awaiting verification |
| Alternate CalendarView | Same projection and read-only route; Apple events bypass native editor/meal/chore routing | Source contracts and build pass; real signed-in navigation awaiting verification |
| Home All timeline | Apple events merged without native meal/chore duplicate filtering; read-only detail | Projection/enrichment contracts and build pass; real signed-in navigation awaiting verification |
| Dashboard summaries/upcoming | Distinct occurrence IDs counted once; full native/Google upcoming candidate set retained for correct top-three recalculation; external detail routing | Projection/identity and source contracts plus build pass; real signed-in counts awaiting verification |
| Recurrence and exceptions | EventKit expands occurrences; identity includes calendar item ID + occurrence date; canceled events excluded | Synthetic distinct recurrence/exception identities and adapter compilation pass; actual recurring/moved exceptions awaiting device verification |
| All-day/exclusive ends/timezones | Date components reconstructed in Home timezone; timed instants preserved; exclusive end display | Spring 23-hour DST, fall 25-hour DST, Tokyo Home timezone and exclusive-end fixtures pass; actual calendar imports awaiting verification |
| Conservative duplicate handling | No cross-provider title/time matching; Apple occurrence identities deduplicated only within their own calendar | Same-title/time Google+Apple retention and provider-local duplicate fixtures pass |
| Background/foreground/store changes | Background eviction; coalesced EventKit/foreground rediscovery; five-minute cache expiry checked each minute | Synthetic notifications and lifecycle checks pass; device lifecycle awaiting verification |
| Home/user/logout privacy | Home change invalidates; account/logout/lock reconfiguration clears snapshots; generation/source tokens reject old replies | Stale Home/user, captured projection, logout and background fixtures pass; real app switching/locking awaiting verification |
| Local-only data | Only selected identifier arrays persisted; notes/events never written to disk or sent to Supabase | Persistence and adapter contracts pass; no backend changes required |

## Intentional iPad differences

- App-owned services replace the iPhone AppSession boundary.
- Native iPad display models are reused across its additional Calendar/Home/dashboard surfaces.
- The existing Google visual components were extracted into `ExternalCalendarComponents.swift`; compatibility aliases preserve Google call sites. Both providers use the same badge, track and icon implementations.
- The iPad coordinator reuses a containing date-range envelope to avoid concurrent dashboard/day/month requests repeatedly evicting one another. Its envelope remains bounded to 400 days; navigating beyond that bound evicts the older window rather than retaining an unbounded history.
- The custom Settings header has balanced sides and a centered, wrapping title. At accessibility text sizes the Back control uses its chevron with an accessible Back label.
- EventKit refresh reads the local store. It does not start Google synchronization or promise background server jobs while Homey is terminated.

## Files added

- `Homey/Core/Calendar/AppleCalendarData.swift`
- `Homey/Features/Calendar/Services/AppleCalendarEventKit.swift`
- `Homey/Features/Calendar/Services/AppleCalendarProjection.swift`
- `Homey/Features/Calendar/Models/CalendarEventDisplay.swift` (existing sort/overlap helpers moved out of CalendarViewModel for reuse/testing)
- `Homey/Features/Calendar/Views/AppleCalendarSettingsView.swift`
- `Homey/Features/Calendar/Views/ExternalCalendarComponents.swift` (existing Google visual implementations extracted)
- `Homey/Features/Calendar/Views/ExternalCalendarEventDetailView.swift`
- `Tests/AppleCalendarChecks.swift`
- `Tests/check-apple-calendar-contracts.py`
- `Tests/run-apple-calendar-checks.sh`
- This report

## Files modified

- `Homey/HomeyApp.swift`, `Homey/Info.plist`: ownership, injection, lifecycle and usage description.
- `Homey/Features/Calendar/Models/CalendarModels.swift`, `GoogleCalendarModels.swift`: display-only Apple payload/provider identity and provider-neutral activity type with Google compatibility alias.
- `Homey/Features/Calendar/Services/CalendarService.swift`: local Apple read/display composition; native and Google contracts retained.
- `CalendarViewModel.swift`, `DashboardCalendarViewModel.swift`, `HomeCalendarAllViewModel.swift`: synchronous local projection updates and stale-publication protection.
- `CalendarLinkedEventEnrichmentService.swift`: exclude all external events from native enrichment.
- `Homey/Features/Calendar/Views/CalendarHomeHubView.swift`, `CalendarView.swift`, `HomeCalendarAllView.swift`, `EventEditorView.swift`: external read-only routing and projection updates.
- `CalendarSettingsView.swift`, `GoogleCalendarViews.swift`, `CalendarEventColorResolver.swift`: functional destination/status, source popover, shared provider styling.
- `Homey/Features/MainApp/Views/HomeDashboardView.swift`: provider labels and read-only upcoming-event routing.
- `Tests/check-google-calendar-oauth-contracts.py`, `run-google-calendar-oauth-checks.sh`, `run-quick-meal-checks.sh`: expanded external routing checks and new model dependency in standalone compiles.

## Validation

- Homey Debug, iPad Pro 13-inch (M5), iOS 26.5 Simulator: build passed with signing disabled and pinned dependencies; final incremental result recorded after the final review.
- `Tests/run-apple-calendar-checks.sh`: production coordinator, adapter compilation, display projection and source/privacy/UI contracts passed with synthetic data only.
- `Tests/run-google-calendar-oauth-checks.sh`: existing OAuth/store/pagination/redaction/selection/sync regression checks passed.
- `Tests/run-quick-meal-checks.sh`: Meals, Auto Plan, routing and loading checks passed.
- `Tests/run-trips-hub-checks.sh`: Trips and Calendar submission/timezone/DST checks passed.
- `Tests/run-apple-sign-in-checks.sh`, `run-google-sign-in-checks.sh`, `run-email-verification-checks.sh`, `run-password-recovery-checks.sh`: passed.
- `Tests/run-account-passkey-checks.sh`: 31 checks and contracts passed.
- `Tests/run-device-unlock-checks.sh`: 84 checks and contracts passed, including temporary-preference persistence across processes.
- A separate temporary preview app rendered the production Apple Settings view with synthetic sources at standard and accessibility text sizes. This did not use EventKit, access personal calendars, or sign into Homey.
- Existing build warnings include Google presentation-anchor deprecation, Trips actor-isolation diagnostics, UIRequiresFullScreen deprecation and absent AppIntents metadata. Project settings were preserved.
- No automated suite remains failing. There is no backend blocker for the implemented Apple integration.

## Manual acceptance still required

1. On a physical iPad, connect from not-determined status, grant/deny access, return from Settings, and verify restricted/unavailable behavior where reproducible.
2. Exercise iCloud, local, work and device-exposed Google sources. Verify fresh calendars are off; selection automatically loads/removes events; selections remain independent of iPhone and other Homey users.
3. Exercise all three Settings refresh actions, source refresh within Settings, and individual selected-calendar refresh/sync in the popover, including real slow/failing reads and Reduce Motion.
4. Verify read-only Apple events in hub day/week/month, right agenda, alternate Calendar, Home All and dashboard; native/Google/Meals/Chores/Trips actions must remain intact.
5. Verify real recurring series, moved/canceled exceptions, multi-day all-day events, Home timezones and both DST transitions.
6. Switch Home/user, sign out, lock/unlock, background/foreground and edit calendars in Apple's Calendar app. Check immediate private-snapshot removal and subsequent refresh.
7. Check orientation, narrow window/Split View, touch/pointer operation, VoiceOver navigation and large text in the signed-in app. The existing UIRequiresFullScreen configuration is retained; no claim of full-app Split View runtime validation is made.
8. Verify Google OAuth, Google per-account sync and external redaction against real accounts separately. No real provider authentication was exercised during this change.
