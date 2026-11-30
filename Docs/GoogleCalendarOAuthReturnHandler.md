# iPad Google Calendar authorization

The native callback remains `homeyipad://calendar/google/callback?attempt_id=<UUID>`.
The Google HTTPS callback remains `https://czddjigvnliclcjyxqoc.supabase.co/functions/v1/homey-google-calendar-oauth/callback`.

`HomeyApp` keeps native Google Sign-In dispatch first, consumes the Calendar namespace independently, and preserves verification/recovery routing. Apple, Google identity sign-in, password authentication, local unlock, and passkeys retain their existing services and scopes.

The production coordinator calls authenticated `/begin` with `return_target: ipad`, validates Google's HTTPS authorization URL against the deployed endpoint, exact approved scope set, PKCE/state/nonce/proof format and absence of leaked credentials, then opens an ephemeral `ASWebAuthenticationSession` in the initiating scene's window. Calendar consent is independent of the GoogleSignIn SDK. No extra scopes are requested.

The completion proof lives only in the app-owned task's private memory. A callback must have the exact raw native URL shape, one canonical UUID query item, no fragment/credentials/port/additional parameters, and must match the pending attempt before the five-minute local deadline. Unsolicited, duplicate, expired, and wrong-user callbacks cannot complete an attempt. The coordinator consumes the attempt before awaiting `/complete`, which sends the proof under the same Homey user's access token. The backend remains authoritative for ownership, single use, provider credentials, and expiry. User changes cancel local tasks and erase pending state.

Connected is displayed only after `/complete` returns `connected` and the authenticated account list confirms the connection is active. Existing accounts are restored separately through the app-owned integration store. Errors/cancellation do not replace the Homey authentication session. Completion ambiguity is resolved by Refresh Connection Status.

`GoogleCalendarStore` owns source discovery, persisted selection, per-source synchronization, account-scoped actions, foreground observation, and publication invalidation independently of Settings/menu lifetime. It performs status-only observation during work, never re-submits while a source is pending, and observes backend leases rather than inferring downloads from HTTP activity. A newer successful projection confirms completion. Thirty consecutive no-lease/no-publication observations end local waiting with Retry Sync; they never manufacture a successful publication. Server jobs continue independently when the app backgrounds or local tasks are cancelled.

`CalendarService` merges display-only Google occurrences with native events. External events are never inserted into `calendar_events`. Snapshot pages are assembled atomically, restarted on `40001`, bounded, deduplicated, and rejected across selection/user/Home revisions. No external event cache is persisted. All-day dates retain their exclusive end in the Home timezone; Busy redaction is enforced again in presentation. External events route to dedicated read-only details and bypass Meals/Chores enrichment and the native editor.

Run `zsh Tests/run-google-calendar-oauth-checks.sh` for synthetic state-machine/pagination/selection tests and offline wiring checks. Full build and manual validation status are recorded in `GoogleCalendarParityReport.md`. No live Google consent or synchronization is claimed by these checks.
