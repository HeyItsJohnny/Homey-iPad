# Account Family Hub

The iPad uses one existing Homey account session and the selected Home. Apple, Google, email/password, recovery, verification, profile setup, passkeys and local device unlock retain their existing implementations. Multiple Homes without a valid remembered selection open the existing Home picker; a remembered Home restores directly.

The normal Sky & Sand dashboard remains the default, with existing Calendar, Chores, Meals, Trips and Settings routes. No feature data, Family Member identity, points, history, recurrence or icon catalog is migrated or reset.

Removed the QR scanner/setup/redemption, OTP transport customization, device capability keychain store, enrollment controller/transport, restricted dashboard, restricted approvals and activation flags. Shared session identity and timestamp parsing now live with ordinary authentication. Old device-role sessions cannot bootstrap an account profile and require account sign-in.

Admin Access retains the existing backend Parent PIN V2 mechanism, invalid PIN and lockout handling. Its controller locks on departure, disappearance, backgrounding, Home/account/session changes. PIN success controls entry to the existing admin interface; backend authorization still uses its established Home/session checks. Everyday dashboard routes have no new PIN prompts.

Existing APIs retained include get_family_chore_members, get_daily_tasks_with_icons, complete_daily_task, undo_daily_task_completion, submit_chore_as_admin, submit_chore_from_home_board, review_chore_submission, unlock_home_admin_v2 and lock_home_admin_session, plus unchanged Calendar, Meals and Trips services. Completion keeps the beneficiary Family Member ID separate from the authenticated actor.

Read-only catalog inspection of project czddjigvnliclcjyxqoc confirmed unlock_home_admin_v2 grants authenticated access and calls require_actor, which permits ordinary Home members without a device principal. complete_daily_task checks Home membership/admin permissions and writes points to requested_user_id; submit_chore_as_admin authorizes the actor and credits the target assignee. No backend changes are identified for these paths. No Supabase changes were deployed and no household records or business RPCs were queried. This metadata review is not a full live integration test of every feature.

Validation: generic iOS Release compilation, signing disabled, succeeded using the existing pinned package cache. No simulator, app launch, Archive, signing/version/entitlement/TestFlight changes. Offline 81-icon catalog/payload/persistence, account bootstrap, PIN transport/service/controller, Family Member identity/avatar/carousel, Weekly Tasks, email verification, password recovery, device unlock, Apple/Google sign-in, Meals and Trips checks passed. Device-unlock persistence required running its temporary UserDefaults cross-process test outside the filesystem sandbox. Source diff whitespace checks passed.

Fresh install and live sign-in/restoration, multiple live Homes, actual backend writes/points, PIN entry and navigation on a real iPad remain manual acceptance checks. Compile and mock checks do not establish those runtime outcomes.
