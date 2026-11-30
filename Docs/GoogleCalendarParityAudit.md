# Google Calendar parity audit — 2026-11-29

Reference: read-only inspection of Homey-iPhone/Core/GoogleCalendar{Connection,Data,OAuthReturn,AccountSyncState}.swift, Services/SupabaseGoogleCalendar.swift and GoogleCalendarWebSession.swift, Settings GoogleCalendar source/progress views, and CalendarRootView. Active iPad route is HomeDashboardView → CalendarHomeHubView. CalendarView and HomeCalendarAllView remain alternate surfaces; DashboardCalendarViewModel also consumes CalendarService.

## Before implementation

| Requirement | iPhone reference | iPad evidence/status |
|---|---|---|
| OAuth begin/complete, memory proof, authenticated ownership | Implemented with independent consent browser | Incomplete: return coordinator only, production completion disabled |
| Existing/multiple accounts, actual email | Implemented | Missing; Settings placeholders only |
| Discovery, selection/private defaults | Implemented | Missing |
| Automatic sync after persisted selection | Implemented | Missing |
| Deselect/invalidate/stale response protection | Implemented | Missing |
| Status, lease, cooldown, retry, publication observation | Implemented | Missing |
| Snapshot events, namespaced identity, Busy/all-day | Implemented | Missing; CalendarService returns native RPC only |
| Read-only external details | Implemented | Missing; native details offer edit/delete |
| Settings badges, email cards, header refresh menu | Implemented | Missing; Coming Soon placeholders |
| Direct per-account menu, backend-driven icon | Implemented | Missing; active hub has no local ellipsis (global gear is separate) |
| Background/foreground, account/Home reset | AppSession ownership | Requires adaptation to app-owned services; do not import AppSession |
| Native recurrence, category, Meals/Chores, Trips | Existing | Preserve native CalendarService and enrichment contracts |
| Apple Calendar | Not implemented | Not applicable to Google scope; retain Not Set Up |
| HMAC Cron | Separate rollout | Requires separate backend work; excluded |

No existing Google functionality was runtime verified. Existing working-tree OAuth/Settings/app edits are inputs to this change and must be preserved in scope.

## Verified contracts

Read-only Supabase catalog inspection on project czddjigvnliclcjyxqoc confirms gcal_get_events arguments, snapshot error 40001, exclusive all-day dates, redaction, Home membership and user scoping; gcal_get_connections/sources/sync_status, selection and disconnect signatures. Read-only Edge Function source inspection confirms deployed OAuth version 3 (form_post, exact homeyipad return target), integration version 8, authenticated routes, private completion defaults, lowercase source UUID matching, and bounded worker responses. No application RPC or personal rows were queried. No backend changes are needed for local implementation. Environment/Google credential availability and live consent remain manual validation items.

SDK pins: Supabase Swift 2.53.0, GoogleSignIn-iOS 10.1.0; Context7 served tagged examples for both. Native Google authentication remains separate from Calendar consent.
