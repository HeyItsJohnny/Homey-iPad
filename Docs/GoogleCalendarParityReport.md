# Google Calendar iPhone/iPad parity report

Date: 2026-11-29. Scope: Homey-iPad only. The iPhone checkout was inspected read-only; no iPhone files or backend configuration, SQL, Edge Functions, credentials, callbacks, or scheduler were changed.

The requested locally implementable behavior is present. **Do not mark the integration live-verified yet:** real Google consent, provider synchronization, disconnection/reconnection, multi-account device interaction, and visual/accessibility acceptance still require manual validation. No backend blocker was found in the inspected deployed contracts; credential/configuration readiness was not exercised.

## Evidence and status labels

- **T — Implemented and tested:** the stated behavior has a passing synthetic executable test or named offline contract check. This does not imply live provider or device verification.
- **M — Implemented but requires manual validation:** production code builds; the particular interaction or live behavior has not been exercised. Some rows also have supporting synthetic or source checks.
- **B — Blocked by backend or unavailable reference:** none identified for the local implementation. Live environment readiness remains unverified, rather than presumed working.
- **N — Not applicable:** intentionally excluded capability, with explanation.

The initial feature matrix is in `GoogleCalendarParityAudit.md`. Reference files inspected include iPhone GoogleCalendarConnection/Data/OAuthReturn/AccountSyncState, SupabaseGoogleCalendar, GoogleCalendarWebSession, CalendarRootView/GoogleCalendarEventDisplay, Settings source/progress views, and both architecture references. iPad uses app-owned ObservableObject services, its rail/hubs and existing CalendarService; it does not import iPhone AppSession or phone layouts.

Read-only deployed evidence: OAuth function version 3, integration function version 8; catalog definitions for gcal_get_events/connections/sources/sync_status/set_source_selected/request_disconnect. Relevant RPCs grant authenticated execution and deny anonymous execution. No household/auth/profile records or application RPCs were read/invoked during inspection. Context7 returned tagged Supabase Swift 2.53.0 and GoogleSignIn 10.1.0 examples; dependencies were not upgraded. The Supabase changelog had no applicable Swift/client breaking change for this work.

## Requirement matrix

IDs refer to the phases and numbered requirements in the supplied request. iPhone behavior below means inspected source behavior, not independent live validation of that app.

| Request | iPhone reference | iPad result | Status / evidence |
|---|---|---|---|
| P1.1–2: skills and both architecture references | Shared architecture guidance | Read available Homey development, Apple design, SwiftUI and Supabase skills/references | T; four named extra Homey skills are absent, not silently replaced |
| P1.3–8: inspect existing Calendar, Settings, auth, session, routing, coordinator and services | Separate AppSession integration | Traced active hub and alternate surfaces, existing inactive OAuth scaffold and native services | T; audit document |
| P1.9–10: read-only iPhone comparison and classified matrix | Source available | Source compared; initial missing/incomplete/N/A/backend categories recorded before coding | T; audit document |
| P2 begin/complete endpoints and bodies | Authenticated backend, private proof | Production Supabase adapter, `return_target: ipad`, authenticated completion proof | T contract checks; M live network |
| P2.1: connect from Settings | Native consent browser | Settings Connect Google Calendar action | M; OAuth lifecycle fixture passes |
| P2.2: account selection/consent | Backend-generated select_account/consent URL | Validated backend URL, independent ephemeral ASWebAuthenticationSession | M live provider UI |
| P2.3: exact return URL | Phone-specific native return | Exact `homeyipad://calendar/google/callback` retained | T strict URL fixtures/wiring |
| P2.4–6: attempt validation, memory proof, expiry, ownership, duplicates | Pending proof tied to Homey user | Private task state, bounded deadline, consumption before completion, generation guards | T unsolicited/duplicate/wrong-user/cancel/expiry fixtures |
| P2.7: verify Homey user before completion | Session/user check, backend validation | Fresh shared-client session, intended user JWT frozen; user-generation checks before/after calls | T lifecycle/wiring; M live expired/revoked-token behavior |
| P2.8: no premature Connected | Completion plus active account confirmation | Same two-stage confirmation | T synthetic confirmation |
| P2.9: existing returning accounts | Account refresh independent of consent | App startup/foreground and Settings restore backend accounts | T multiple/existing account fixture; M real restoration |
| P2.10: cancellation/errors | Separate cancelled/failed state | Cancellation, expired/invalid URLs, safe errors and status reconciliation | T fixtures; M browser cancel/network UI |
| P2.11: preserve Apple/Google/password/verification/recovery | Separate identity sign-in | Existing authentication services and routes retained | T existing auth/recovery regression suites; M live ceremonies/password login |
| P2.12: no additional scopes | Exact approved read-only scope set | Exact set checked; native Google sign-in untouched | T URL/wiring checks |
| P3.1–4: authenticated, multiple accounts, actual email/fallback | Backend accounts/email | Multiple cards and direct menu rows; trimmed actual email or Google Calendar | T fixture/email fallback |
| P3.5–6: discovery and per-calendar switches | Connection-scoped source list | Backend discovery and persisted toggle state per source | T discovery/selection fixtures; M provider discovery |
| P3.7–8: persist/private defaults | Selection API; no implicit sharing | Saved response is authoritative; no sharing calls or Home auto-share | T persistence/empty-share fixture and backend inspection |
| P3.9: refresh connection status | Authenticated account/status handlers | Dedicated status refresh without calendar rediscovery | M interaction; adapter and status fixtures/source checks |
| P3.10: refresh calendar list | Deployed discovery handler | Refresh Calendars uses same handler; backend's one-minute discovery cache retained | T discovery fixture; M actual changed provider list |
| P3.11: manual sync | Per-source API | All selected eligible sources, optionally narrowed to one account | T account scoping/duplicate fixture |
| P3.12: disconnect/reconnect | Deployed disconnect and fresh consent contracts | Confirmed disconnect, external visibility invalidation; Reconnect/Connect Another | M live revocation and reauthorization |
| P3.13: actual status | Backend account and publication metadata | No invented connected or downloaded state; unavailable status stops animation | T state fixtures; M all live errors |
| P4 ON.1–3: save first, automatically sync, no Sync Now requirement | Persist then synchronize | Toggle commit starts app-owned per-source sync | T automatic sync fixture |
| P4 ON.4–5: cooldowns, leases, limits, duplicates | Status preflight and server leases | Fresh preflight, per-source/account guards, publication pending guard, server error handling | T lease/cooldown/retry/duplicate fixtures; M real rate-limit handling |
| P4 ON.6: saving/waiting/syncing/completed/error | Backend-driven presentation | Explicit activity states; rotating icon only with observed lease, no fabricated percentage | T state fixture; M motion/visual QA |
| P4 ON.7: refresh after publication | Projection notification | New success timestamp triggers display revision/refresh notifications | T queued/publication fixture and wiring; M live visible publication |
| P4 partial failure: selected + Retry Sync | No selection rollback after sync failure | Selection stays on, error and Retry Sync remain | T sync failure/retry fixture |
| P4 OFF.1: save deselection | Selection endpoint | No local deselect before backend saved response | T save-failure/selection fixtures |
| P4 OFF.2–4: remove events, invalidate, reject stale work | Projection/cache invalidation | Display-only external entries cleared/reloaded; blocked source IDs and page/view generations | T off-in-flight page/Home-switch fixtures; M visual disappearance |
| P4 OFF.5: preserve original Google events | Read-only provider import | Only Homey selection endpoint; no Google event edit/delete API | T adapter/source inspection |
| P5.1–2: gcal_get_events and snapshot pagination | Snapshot-aware RPC | Typed cursor/snapshot DTO, 40001 restart, repeated-cursor/page bounds, atomic assembly | T pagination/restart/loop fixtures; M live volume |
| P5.3–4: merge and stable identities | Distinct external occurrences | CalendarService display merge; `google:<source>:<occurrence>` identity | T native/external identity and dedupe fixtures |
| P5.5–6: native categories, Meals/Chores | Native and external remain distinct | Native RPC/DTO/category behavior retained; external excluded from enrichment | T native decoding, Meals suites and source checks; M chore/meal UI interaction |
| P5.7: recurring/moved exceptions | Server occurrence key carries identity | Keeps occurrence key and server-expanded dates; no local recurrence rewrites | T namespaced recurring/moved fixture; M real recurring series |
| P5.8: all-day dates/timezones | Exclusive date-only end in Home calendar | Same date semantics; Home timezone applied to grids/details/range formatting | T 49-hour DST fixture; M cross-timezone visual QA |
| P5.9: Busy redaction | Server plus display protection | Busy title and no notes/location/link when redacted | T redaction fixture |
| P5.10: source indicator | Google Calendar source presentation | Google category/icon, source label and read-only detail label | M visual/VoiceOver; source wiring checked |
| P5.11–12: dedicated read-only detail, no native modification controls | Dedicated external detail | Hub/CalendarView/All timeline route to dedicated detail; EventEditor defensively redirects external events | T source route checks; M actual sheets/accessibility |
| P5.13: range changes | External range load | All CalendarService ranges include external occurrences; alternate month uses actual visible grid | T service/view wiring; M month/week/day navigation |
| P5.14: return to Calendar/app foreground | AppSession/view refresh | App-owned refresh/status observation plus screen appearance/foreground reload | T ownership/wiring; M actual scene transitions |
| P5.15: sign-out/user/Home cache clearing | Scoped stores | No durable external cache; operations/metadata reset and stale responses rejected | T stale Home response/user reset fixtures |
| P5.16: no native copies | Separate Google projection | Display-only model payload, explicit native write APIs preserved | T DTO/service/source inspection |
| P5 all active surfaces | Calendar root display | Active hub day/week/month/right agenda, alternate CalendarView month/week/day, All timeline, dashboard counts/upcoming | T common service/wiring; M visual coverage |
| P6 integrations: Google + Apple, green/red/intermediate badges | Approved compact badges | Backend-derived Google badges; Apple Not Set Up; matching rounded badge style | M visual QA; email/status logic fixtures |
| P6 integrations: no provider subtitles, preserve navigation | Approved minimal rows | Removed provider description rows; existing Settings sheet/navigation retained | T source inspection; M navigation QA |
| P6 Google header: Back/title/Refresh on one row, safe area, outside cards, no duplicates | Approved header | Centered title overlay with left Back and right native Menu; default bar hidden only on this page | M Dynamic Type/split-view/safe-area validation |
| P6 refresh menu exact order | Status, Sync Calendars, Refresh Calendars | Exact labels/order and handlers; standalone refresh/sync buttons removed | T ordered menu source check; M actual menu taps |
| P6 Retry Sync preserved | Failed source action | Per-source Retry Sync retained | T retry fixture; M UI interaction |
| P6 account cards: email/fallback, no instructions, toggles/status/add account | Approved minimal cards | Actual emails, no instructional paragraphs, source switches, status/reconnect/disconnect/add account | T email/fallback/selection fixtures and source checks; M card layout |
| P6 progress: subtle thin rounded green bar | Backend-driven progress view | Four-point capsule, indeterminate only while pending, terminal state static | M visual QA; state derivation fixture |
| P6 progress: waiting/sync/completed/failure/cooldown | Account/source metadata | Explicit backend-derived states; no event download estimates | T states/queued-publication fixture; M rate-limit UI |
| P6 progress: hide with zero selected, stop when idle, accessibility/Reduce Motion | Conditional progress and reduced motion | Selected-source condition, paused TimelineView, text/VoiceOver value and Reduce Motion | T source checks; M accessibility/device QA |
| P7 direct account rows, no intermediate sheet/submenu | One-step account actions | Active iPad hub had no local ellipsis; added anchored popover beside Add Event with account rows directly | T entry-point source check; M popover interaction |
| P7 rows.1–3: email, right icon, sync only selected account calendars | Connection-scoped action | Direct email button and trailing icon, explicit connection/source UUIDs | T two-account scoping fixture |
| P7 rows.4–6: eligibility, no cross-account sync, repeated taps | Backend eligibility/leases | Fresh status preflight, account and source guards, pending-publication guards | T cooldown/lease/duplicate/account tests |
| P7 animation idle/waiting/syncing/completed/failed/cooldown | Account phase presentation | Stationary green icon; subtle waiting pulse; lease-only rotation; brief publication check; static error/clock | M animation QA; backend state derivation tested |
| P7 lifetime and unrelated menu actions | App-owned state | Popover dismissal never cancels store work; global Settings gear/actions unchanged | T ownership/source inspection; M dismiss/reopen behavior |
| P8.1–3: backend truth, independent progress, event publication refresh | AppSession ownership | App-owned store; Settings owns no server job tasks; success timestamp triggers reload | T lifecycle/status/publication fixtures; M background provider run |
| P8.4: foreground refresh stale data | Session/scene refresh | Account/source/status refresh and event revision invalidation on active scene | T wiring; M real background/foreground |
| P8.5–6: account changes and multiple Homes | Scoped generations | User/Home revisions reset operations and prevent old responses publishing | T ownership/Home reset fixtures |
| P8.7: limits/failures | Source status and retry | Real lease/cooldown/error fields, retry without deselection; unavailable status shown without animation | T synthetic state/failure tests; M provider throttling |
| P8.8–9: queued is not completed; no manual sync after enabling | Automatic selection flow | Pending until newer backend publication; toggle auto-submits | T queued/automatic-sync fixtures |
| P8 Cron restriction | Separate backend rollout | No Cron assumption, secret, deployment or modification | N; excluded and untouched |

## Test-request coverage (Phase 9)

| Requested test | Result |
|---|---|
| 1 new connection | T synthetic consent/complete/confirmation; M real Google setup |
| 2 existing account; 3 multiple accounts | T account restoration/list and scoped action fixtures; M live accounts |
| 4 discovery/selection; 5 automatic ON sync; 6 OFF invalidation | T fixtures including failed save and in-flight OFF page rejection |
| 7 manual sync; 8 status refresh; 9 list refresh | T scoped backend/state/discovery fixtures and wiring; M UI taps/live APIs |
| 10 badges; 11 email headers; 12 no subtitles | T email/fallback/wiring; M visual badge states |
| 13 progress; 14 animated icons; 15 one-step menu | T state and route/source checks; M actual motion/menu/accessibility |
| 16 native+Google rendering | T native decode/namespaced merged-model/source coverage; M actual simultaneous visual rendering |
| 17 all-day/recurrence; 18 Busy | T DST/all-day/recurring-key/redaction fixtures; M provider-expanded real recurrence |
| 19 read-only details | T route/editor fallback checks; M sheet interaction |
| 20 errors/retry/cooldown | T selection/sync failures, preserved selection, retry, cooldown/lease fixtures |
| 21 snapshots/invalidation | T cursor propagation/dedupe/restart/loop and in-flight invalidation |
| 22 Home/logout; 23 foreground/background | T stale Home response/account reset and lifecycle wiring; M actual scene transitions |
| 24 Apple; 25 native Google | T existing suites; M live provider ceremonies |
| 26 password/verification/recovery | T existing verification/recovery/routing suites; M live password sign-in/verification email |
| 27 Calendar/Meals/Chores/Trips | T full app build, Meals/Trips suites, preserved native routes/enrichment; M native and linked-feature UI regression, especially Chores (no standalone suite available) |

## Build and regression results

Target/scheme: `Homey` (only app target; no share extension). Destination: iPad Pro 13-inch (M5), iOS 26.5, simulator `922FD4C2-7552-41DA-B8FB-4F03AA619884`. Build artifacts and pinned package checkouts are under `/tmp/homey-calendar-parity-build` and `/tmp/homey-calendar-parity-packages`. Signing disabled; no deployment or dependency upgrade.

Command: `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project Homey.xcodeproj -scheme Homey -destination 'platform=iOS Simulator,id=922FD4C2-7552-41DA-B8FB-4F03AA619884' -derivedDataPath /tmp/homey-calendar-parity-build -clonedSourcePackagesDirPath /tmp/homey-calendar-parity-packages -disableAutomaticPackageResolution CODE_SIGNING_ALLOWED=NO build`.

Passing suites: `run-google-calendar-oauth-checks.sh`, `run-apple-sign-in-checks.sh`, `run-google-sign-in-checks.sh`, `run-email-verification-checks.sh`, `run-password-recovery-checks.sh`, `run-quick-meal-checks.sh`, `run-trips-hub-checks.sh`, `run-device-unlock-checks.sh`, `run-account-passkey-checks.sh`, `run-household-invitation-checks.sh`, `run-display-name-checks.sh`. Device-unlock's first sandboxed attempt failed because its separate process could not read its synthetic preferences; the suite passed with the required preferences access. No auth code was changed to accommodate the test.

Build warnings outside this feature: existing Trips main-actor initializer warnings, deprecated UIRequiresFullScreen, and AppIntents metadata extraction skipped. No Google Calendar compile warnings. No UI screenshots or live Google test evidence is claimed.

## Files

New integration implementation:

- `Homey/Features/Calendar/Models/GoogleCalendarModels.swift`
- `Homey/Features/Calendar/Services/SupabaseGoogleCalendarBackend.swift`
- `Homey/Features/Calendar/Services/GoogleCalendarStore.swift`
- `Homey/Features/Calendar/Services/GoogleCalendarWebSession.swift`
- `Homey/Features/Calendar/Views/GoogleCalendarViews.swift`

Existing untracked scaffolds completed in place: `Models/GoogleCalendarOAuth.swift`, `Views/CalendarSettingsView.swift`, `Tests/GoogleCalendarOAuthChecks.swift`, `Tests/check-google-calendar-oauth-contracts.py`, `Tests/run-google-calendar-oauth-checks.sh`, and `Docs/GoogleCalendarOAuthReturnHandler.md`. Existing GoogleCalendarIcon asset retained.

Modified: `Homey/HomeyApp.swift`; Calendar `Models/CalendarModels.swift`; Calendar services `CalendarService.swift`, `CalendarViewModel.swift`, `CalendarLinkedEventEnrichmentService.swift`, `DashboardCalendarViewModel.swift`, `HomeCalendarAllViewModel.swift`; Calendar views `CalendarHomeHubView.swift`, `CalendarView.swift`, `CalendarEventColorResolver.swift`, `EventEditorView.swift`, `HomeCalendarAllView.swift`; `Tests/run-quick-meal-checks.sh` (adds model dependencies for its standalone compiler invocation).

Added verification/docs: `Tests/Support/GoogleCalendarNotifications.swift`, this report, and `Docs/GoogleCalendarParityAudit.md`.

Pre-existing unrelated working-tree state retained: Xcode UserInterfaceState and HomeSettingsView's Calendar navigation changes. No project signing/target/dependency settings changed.

## Remaining acceptance work

1. On an authenticated test Homey account, complete new and returning Google consent and cancel/error/expiry paths; confirm both callbacks and approved scopes in the live environment.
2. Connect two test Google accounts, discover calendars, toggle sources, and confirm private defaults and actual event publication, OFF removal, account-specific sync, cooldown/retry and reconnect/disconnect.
3. Visually inspect all hub and alternate month/week/day/agenda/dashboard surfaces with synthetic Google and native events, Busy, all-day/DST, recurrence and moved exceptions; test large text, Split View, VoiceOver, Reduce Motion, menu dismissal/reopen.
4. Exercise background/foreground, Home switching, logout/login and native Calendar/Meals/Chores/Trips plus all sign-in/recovery ceremonies on the simulator/device.

Apple EventKit integration and HMAC Cron activation remain separate work and are intentionally not implemented. No exact live iPhone/iPad parity claim is made until those acceptance checks pass.
