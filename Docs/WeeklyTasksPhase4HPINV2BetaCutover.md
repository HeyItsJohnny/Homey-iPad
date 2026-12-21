# Phase 4H — physical iPad PIN V2 beta cutover

December 13, 2026. **Client ready for the post-S3 Xcode beta installation step. Do not install or test live PIN V2 before S3 commits and passes verification.** S1/S2 and Phase 4G privilege compatibility are deployed/verified and the original S3 PUBLIC blocker is resolved, as confirmed by the operator. S3 remains absent. This task made no hosted calls/mutations and signed or installed nothing.

## Exact build selection and identity

| Selection | PIN endpoint | Installed identity |
| --- | --- | --- |
| Existing `Homey` scheme, Debug / Release | `unlock_home_admin` | Homey, 1.0.0 (15), unchanged |
| **`Homey PIN V2 Beta` scheme → Run → `Debug-PINV2Beta`** | **`unlock_home_admin_v2` only** | **Homey PIN V2 Beta, 1.0.0 (16)** |

The beta configuration duplicates current Debug settings with only three target overrides: `SWIFT_ACTIVE_COMPILATION_CONDITIONS = $(inherited) HOMEY_PARENT_PIN_V2_BETA`, display name, and build number. Project-level Debug settings are retained, including `DEBUG`. Normal configurations, the normal shared scheme and default Release are unchanged. The beta scheme has no Archive/Profile action and is excluded from archiving. Both V2 flags are rejected without `DEBUG`; there is no release cutover or endpoint fallback.

The existing bundle ID **`JohnnyLaroco.HomeyiPad`**, team **`JA38J3EZWJ`**, automatic Apple Development signing, entitlements, callbacks, dependency pins and backend configuration are retained. **This updates/replaces the existing Homey app on the selected iPad; it is not a second side-by-side app.** Do not uninstall the current app as part of cutover. App icon artwork is unchanged; the display name may be shortened on the Home Screen. Confirm the full app name/build via Xcode's device app details, and use the Run configuration evidence below. Build 16 is this local beta identifier, not an App Store reservation or uploaded build.

This deliberately advances Phase 4E's compile-only preparation: no source edits or gate flips are needed to select/sign this beta through Xcode after the S3 condition passes. Phase 4E's old unsigned compile-check script remains available but is **not** the physical installation procedure.

## Pre-S3 checklist — no Run yet

- Record the controlled family iPad's name, installed Homey build, OS and operator. Deployment target is **iPadOS 27.0 or later**; verify compatibility before the window.
- Have the approved S3 package and its verification procedure ready. The resolved PUBLIC blocker is not reopened by this client task. S3 deployment/verification remains a separate authorized backend operation.
- Confirm access to the existing Apple development team and the USB-connected iPad; plan for Developer Mode, pairing/trust and provisioning if needed. **Signing/provisioning/device readiness has not been exercised here.**
- Agree that Parent Approvals/Request Redo (and other Parent PIN admin/review actions) are paused from the S3 transition until beta acceptance passes. On this controlled device, leave Admin and keep affected actions unused. This is an operator maintenance pause, not a new server maintenance switch.
- In Xcode, inspect the shared beta scheme and Run configuration, but **do not press Run or install the app**. Preserve ordinary personal-account sign-in and existing Home data. Do not enable restricted account/QR/device mode or change roles.

## After S3 commits and verification passes — install through Xcode

1. Obtain explicit confirmation from the S3 operator that the approved package committed, verification passed, V2 is available to the intended ordinary account, and the old unlock is intentionally closed. Keep Parent Approvals paused. If confirmation is missing, stop.
2. Open `Homey.xcodeproj` in Xcode. Select **Homey PIN V2 Beta**, then **Product → Scheme → Edit Scheme → Run → Info → Build Configuration: Debug-PINV2Beta**. Do not select the normal Homey scheme or add flags to normal Release.
3. Connect/unlock the family iPad and select that **specific physical device** as the run destination, not a simulator or generic destination. Complete pairing/trust and Developer Mode when required. In target Signing & Capabilities, inspect the **Debug-PINV2Beta** configuration: existing automatic signing/team `JA38J3EZWJ` and bundle ID `JohnnyLaroco.HomeyiPad`. Use the authorized developer account; stop on unresolved signing/provisioning issues. Do not change identifiers or entitlements as a workaround.
4. Use **Product → Run (⌘R)**. Xcode will build, development-sign, install/update and launch on that iPad. The `CODE_SIGNING_ALLOWED=NO` override used in this report's command-line validation must **not** be added to Xcode settings. No archive, IPA, TestFlight or App Store Connect step is needed.
5. Confirm the app is **Homey PIN V2 Beta**, version **1.0.0**, build **16** in Xcode's device/installed-app details. For an exact running-process check while paused in Xcode's debugger, evaluate `po Bundle.main.infoDictionary?["CFBundleDisplayName"]` and `po Bundle.main.infoDictionary?["CFBundleVersion"]`; expect the beta name and `16`. Record the scheme/configuration and physical device. Do not inspect/log PINs or session tokens.
6. Resume execution. Use the existing ordinary account/Home and the existing **Admin** PIN UI. Complete the acceptance checklist below before resuming affected parent operations.

Apple references: [Run on a physical device](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices), [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device/), [scheme configuration](https://developer.apple.com/documentation/xcode/customizing-the-build-schemes-for-a-project). Development signing and device setup happen at the future Run step, not during this task.

## Physical PIN and Approve/Redo acceptance

Use designated beta records/people and an operator-controlled parent PIN; never record the PIN/token. These are **pending physical/live tests**, not tests performed in this task.

| Test | Pass criterion |
| --- | --- |
| Correct PIN | Existing keypad clears digits, shows verification, then opens normal Admin using the server-issued session. No new UI or source picker. |
| Incorrect PIN | Shows Incorrect PIN, stays locked, makes one attempt per submission; no automatic legacy retry. |
| Durable lockout | Under the separately authorized test, reach S3's threshold (prepared contract: five failures). Shows retry-after and disables keys. Dismiss/reopen/relaunch retains the scoped deadline. Do not loop attempts or reset hosted counters. After the real deadline, a valid PIN works. |
| Expiry | Leave the session idle beyond its server deadline (prepared contract: five minutes). Access relocks/requires PIN. Do not rely on locally extended expiry. |
| Scope/lifecycle | Background/leave Admin, switch Home or sign out/re-authenticate: old parent access is unusable. Repeat a pending unlock with a scope change; no stale success appears. Verify VoiceOver/Dynamic Type keypad and status text on this iPad. |
| Approve | Unlock, select a known pending Chore submission, approve once; confirm the correct submission/person, authoritative status and once-only existing points result. Rapid taps must not duplicate the action. |
| Request Redo | Use a separate known pending submission; Request Redo targets that exact submission/person, reloads from server and does not award approval points. |
| Reopen/refresh | Confirm results after refresh/reopen. If a request times out, refresh/check server state before deciding whether to retry; never blindly repeat a mutation. |
| Unavailable/denied/revoked | Current mocks prove no unlock/fallback on missing V2, network uncertainty or invalid response; physical acceptance must confirm graceful error/relock for real service failures when safely observable. Do not remove S3 or deliberately break the hosted backend to manufacture this case. Revocation/removal/demotion testing needs separately authorized designated records. |
| Ordinary app | Smoke-check existing Chores, Daily Tasks, Calendar and Rewards on the same account/Home; no new Task/QR/restricted/photo/recurrence workflow should become available. |

Keep all **14 hub/QR/Weekly Tasks/restricted approval flags OFF**, including photo completion. Keep future recurrence editing OFF. Ordinary personal-account Parent PIN routing is independent of those gates. Genuine server authority, not a local Boolean, decides whether PIN/review is accepted.

## Maintenance outage and safe stop

Before S3, the installed legacy client continues to use the current endpoint. Once S3 commits, legacy PIN unlock intentionally shows update-required; affected parent operations stay unavailable until the selected beta is installed and accepted. Existing Chores/Daily Tasks/Calendar/Rewards are not intentionally disabled by this change, but their physical smoke checks still apply. Xcode pairing, signing or USB delays extend the accepted outage; no automatic update or zero-downtime transition is assumed.

- **S3 fails before commit:** do not install the beta. Confirm actual backend state with its operator; retain the legacy device only if the backend is confirmed legacy-compatible.
- **S3 commits but verification fails:** keep parent operations paused; stop installation/testing and use the separately approved backend containment procedure. Do not restore the unsafe legacy verifier or weaken grants.
- **iPad signing, installation, PIN or Approve/Redo fails:** stop repeated attempts, leave Admin/relock, record sanitized error/build/device and keep affected parent operations paused. A missing V2 function displays “Parent PIN is temporarily unavailable”; network/invalid responses remain locked. There is no legacy fallback. Reinstalling normal legacy after S3 is not a way to restore approvals.
- Resume affected parent operations only after S3 verification and the controlled device's required PIN/Approve/Redo acceptance pass. No restricted feature activation is part of this resume.

## Regression checks

**PASS** — all synthetic/offline checks below completed successfully:

- `python3 Tests/run-parent-pin-successor-checks.py`: 24 Debug + 24 Release + 27 compile-check + **27 beta** assertions. Actual PIN transport/service/controller verifies selected RPC, success, incorrect PIN, lockout/retry-after, expired/empty response, missing backend, timeout, account/SID/logout changes, duplicate suppression and late Home-switch revocation. Both V2 flags fail compilation without Debug; project/scheme checks prove legacy defaults, isolated beta identity and retained signing/entitlements.
- `python3 Tests/run-restricted-household-hub-checks.py`: 112 checks per Debug/Release + 52 source boundaries.
- `python3 Tests/run-restricted-parent-approval-checks.py`: 67 checks each in Debug, Release, compile-check **and beta** + 68 source boundaries; disabled restricted PIN/approval paths stop before SDK access.
- `python3 Tests/run-family-hub-qr-checks.py`: 112 per Debug/Release + 104 source boundaries; `python3 Tests/run-weekly-tasks-checks.py`: 65 per configuration + 72 boundaries.
- `python3 Tests/run-phase4d-compatibility-checks.py`: 91 actual Chores/editor/ledger/date/Calendar checks per configuration + 49 boundaries.
- Existing `Tests/run-*.sh` suites: **apple-sign-in, google-sign-in, email-verification, password-recovery, account-passkey, device-unlock, household-invitation, apple-calendar, google-calendar-oauth, trips-hub** — all PASS. Device Unlock used permission for its random synthetic preferences/child-process test; no real Auth or biometrics.
- Project plist/configuration/scheme parsing, generated beta identity, archive exclusion and `git diff --check`: PASS.

PIN UI behavior is verified through its production controller/service and existing source contracts; physical keypad/accessibility/live PIN acceptance remains pending. Chores/Daily Tasks/Calendar/Rewards, PIN UI, review engine/payloads, all activation gate sources, default Debug/Release settings and normal scheme are unchanged against the task-start snapshot. Existing working-tree changes were preserved, including observed Xcode UI-state changes. No iPhone or hosted source was written.

Changed files: `Homey.xcodeproj/project.pbxproj` (two added configuration objects/list entries only); new `Homey PIN V2 Beta.xcscheme`; `HomeAdminPINContracts.swift` (additional explicit beta selector only); three PIN/approval test files; this report. Existing compile-check selection remains supported. Logs: `/private/tmp/homey-phase4h-pin-tests.log`, `/private/tmp/homey-phase4h-regressions.log`, `/private/tmp/homey-phase4h-device-unlock.log`.

## Build validation

Generic physical-device builds use `CODE_SIGNING_ALLOWED=NO`; no device is selected for Run. No signing, installation, archive, export, upload or live PIN V2 invocation occurred.

| Scheme / configuration | Outcome |
| --- | --- |
| Homey / Debug | PASS — legacy, unsigned generic device build |
| Homey / Release | PASS — legacy, unsigned generic device build |
| Homey PIN V2 Beta / Debug-PINV2Beta | PASS — V2, unsigned generic device build |

Commands use `xcodebuild -project Homey.xcodeproj -scheme <scheme> -configuration <configuration> -destination 'generic/platform=iOS' -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile CODE_SIGNING_ALLOWED=NO build`, with `/private/tmp/homey-ipad-final-build/SourcePackages` for pinned packages. Default builds use `/private/tmp/homey-ipad-final-build` DerivedData; beta uses separate `/private/tmp/homey-ipad-pin-v2-beta`. Xcode 27.2 / iOS 27.2 SDK. Existing unrelated isolation/deprecation warnings remain.

Logs: `/private/tmp/homey-phase4h-debug.log`, `/private/tmp/homey-phase4h-release.log`, `/private/tmp/homey-phase4h-beta.log`. Generated beta `Info.plist` confirms the name, bundle, version and build in the table above; no `_CodeSignature` directory was produced. This is compile readiness, not signed-device acceptance.

## Exact remaining blockers

1. Separate approval, commit and successful verification of **S3**; S1/S2/4G and the resolved PUBLIC blocker are accepted as confirmed, not new client review work.
2. Authorized developer signing/provisioning and a paired compatible physical iPad at the post-S3 Run step; not verified here.
3. The physical/live PIN/lockout/expiry and Approve/Redo acceptance above, then the operator's resume decision during the accepted outage.

No further architecture project, new importer, backend mutation or feature activation is required by this client preparation.
