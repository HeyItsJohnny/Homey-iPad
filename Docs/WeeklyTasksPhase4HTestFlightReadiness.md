# Phase 4H-TF — PIN V2 TestFlight Release readiness

December 13, 2026. **Prepared a genuine Release configuration for TestFlight; no archive, signing, upload, distribution or live PIN test was performed.** S1/S2 and Phase 4G privilege compatibility are confirmed deployed; **S3 is not deployed**. Tester availability must remain held until S3 commits and passes verification. This report supersedes Phase 4H's Xcode Run deployment plan for this rollout.

## Exact Release selection

| Item | Intended successor |
| --- | --- |
| Shared scheme | **Homey PIN V2 TestFlight** |
| Build / Archive configuration | **Release-PINV2TestFlight** |
| Optimization | **`-O`, whole-module compilation**, no `DEBUG` |
| Compilation condition | **`HOMEY_PARENT_PIN_V2_TESTFLIGHT`** |
| PIN route | **`unlock_home_admin_v2` only**, no probing or fallback |
| Bundle ID / team | **`JohnnyLaroco.HomeyiPad` / `JA38J3EZWJ`**, unchanged |
| Version / build | **1.0.0 (16)** |
| Display name | **Homey PIN V2 TF** |
| Generated artifact markers | `HomeyPINContract = v2`, `HomeyReleaseTrack = PINV2-TestFlight` |

This configuration copies the normal Release settings, with explicit V2 selection, identity metadata and build-number evidence. Existing automatic signing, entitlements, Auth/Google callbacks, Supabase project/configuration and dependency pins are preserved. The original `Homey` scheme and default Debug/Release remain **legacy**, build 15. Previously installed/distributed binaries are unchanged. The old Debug beta is not the TestFlight configuration and must not be archived for this rollout.

`HomeAdminPINContract.installed` selects V2 explicitly under the TestFlight flag and rejects Debug/beta/check flag mixing. The existing shared transport only permits the selected contract, uses the existing SDK requester account/SID checks, and never retries via legacy after failure. Existing outcome decoder, expiry, scoped lockout hints, in-memory parent session and normal approval/redo service are reused.

A first target build phase runs `Scripts/validate-pin-v2-testflight-build.sh` **before Sources, every build/archive**. In the TestFlight configuration it fails if V2 is missing, Debug-only flags leak in, Release optimization or V2 metadata is absent, or the build is not greater than the recorded highest upload. It rejects the TestFlight flag in another configuration. Therefore removing the V2 compilation condition cannot silently create a legacy successor. Normal configurations take a no-op path. This is artifact configuration validation, not a backend probe or runtime feature gate.

All 14 Weekly Tasks/hub/QR/restricted approval activation flags remain OFF; photo completion and future recurrence editing remain OFF. Ordinary personal-account PIN V2 does not require enabling any of them. Chores, Daily Tasks, Calendar, Rewards, Meals and Trips production behavior/payloads were not changed.

## Build-number evidence and identity

The operator confirmed **15** as the highest uploaded iPad build in this chat, after being asked to include processing/failed uploads. Thus the next intended build is **16**; it was **not assumed from the old Debug beta**. App Store Connect access reached the Homey – Family Hub record (app ID **6827007409**) but required sign-in before its history could be read. This is operator-confirmed evidence, not an independently verified live ASC inventory. Version 1.0.0 is retained from the current project; the operator did not separately provide an ASC version train.

`HOMEY_PIN_V2_LAST_UPLOADED_BUILD = 15` and `CURRENT_PROJECT_VERSION = 16` are explicit in this configuration. **Recheck the app's upload history immediately before archive/upload.** If another build has consumed 16 or a higher number, update the recorded maximum and choose the next unique number, rerun validation/build and archive anew. This local plan does not reserve 16 in ASC. Do not change bundle ID or create a new ASC app.

Identify the installed successor in TestFlight as the approved **1.0.0 (16)** build and the app as **Homey PIN V2 TF**. Record its actual final build number if it changes. The old Debug beta also used an unuploaded local build 16, so the number alone is insufficient provenance: retain the TestFlight scheme/configuration, compiler log and generated artifact markers.

## Distribution hold — resolve before any upload

**Selected safe path: hold the archive locally and do not upload until S3 is verified.** No ASC setting was changed. Automatic internal tester distribution and current group membership were **not verified**; the operator answered the build-number question only. An uploaded build cannot be assumed held merely because nobody pressed a notification button.

Apple supports automatic delivery to internal groups; disabling notification alone does not establish a distribution hold. The developer must inspect **every internal group** for automatic distribution and confirm the approved recipient set before uploading. If a pre-S3 processing upload is desired, a separately authorized owner must first establish/verify manual-only availability for every group and all connected release automation; do not attach the successor to tester groups or enable external testing/public-link availability before S3. If a reliable hold cannot be proved, **do not upload before S3**. [Apple: internal tester distribution](https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers/).

External testers may require Beta App Review. Approval/processing delays can extend the maintenance outage; neither notification preferences nor review timing is a dependable safety barrier. After S3 and explicit release approval, add only the accepted build to the intended controlled groups and notify/enable testing as appropriate. [Apple: external testing](https://developer.apple.com/help/app-store-connect/test-a-beta-version/invite-external-testers/).

## Developer archive/upload procedure — instructions only

These actions were **not executed** and remain subject to separate archive/upload approval. Use TestFlight; do not use Xcode Run as the distribution method.

1. Recheck highest uploaded build and recipient/automatic-distribution settings as above. Select **Homey PIN V2 TestFlight** in Xcode. Edit Scheme → Archive must say **Release-PINV2TestFlight**. Select **Any iOS Device (arm64)** / generic physical destination. Keep the existing signing team/entitlements; resolve legitimate distribution signing/account issues without changing application identity.
2. Product → Archive. Retain the archive and full build log. Confirm the guard logged build 16, V2 only, Release `-O`; the Homey compiler invocation includes `-DHOMEY_PARENT_PIN_V2_TESTFLIGHT`, `-O`, and no `-DDEBUG`/Debug-beta flag. Do not accept a normal `Homey`/Release archive for this cutover.
3. In Organizer, inspect the archived app (`Products/Applications/Homey.app/Info.plist` within the archive): bundle ID, version/build and both V2/track markers must match the table. Record source revision/working-tree snapshot and archive identity. Any mismatch: stop and rebuild the intended configuration.
4. **Hold locally while S3 is absent.** After the approved S3 commit and verification (or a separately proven pre-S3 ASC hold), Organizer → Distribute App → Custom → App Store Connect → Upload. Preserve the verified build number by turning off **Manage version and build number**; if Xcode changes the number, stop/reconcile provenance rather than silently accepting a different artifact. Verify distribution signing and upload summary before the separately authorized final upload. Use a standard App Store Connect upload if external testers are required; “TestFlight Internal Only” excludes external testing. This is not an App Store customer-release submission. [Apple: archive distribution options](https://developer.apple.com/documentation/xcode/distributing-your-app-for-beta-testing-and-releases).
5. Wait for processing/compliance and any required Beta App Review. Inspect the exact version/build in the **iPad** ASC record and its group availability. Keep affected operations paused until controlled devices have installed and passed acceptance. Do not select an iPhone record or an older build by name alone.

Do not put the validation command's `CODE_SIGNING_ALLOWED=NO` into persistent Xcode settings. The future archive/upload must be properly distribution-signed; this task's generic build proves compilation only, not signing, ASC acceptance or TestFlight installation.

## Practical S3 / TestFlight sequence and old testers

1. Complete the V2 Release build and offline regressions; prepare the reviewed archive under separate authorization. Hold it locally by default.
2. Agree the accepted Parent Approvals maintenance pause with the controlled beta operators. Leave Admin/relock and stop Parent PIN review actions. Record the currently installed build on each participating iPad; do not invent an exact older-device inventory.
3. Separately approve/install S3 and run its verification. Obtain explicit confirmation that it committed, V2/privileges are correct and legacy unlock is intentionally closed. This task performs none of those actions.
4. Upload/process the held approved successor, or release a previously uploaded build only if its pre-S3 hold was proven. Confirm the recipient set/automatic-distribution behavior before enabling availability. Restrict rollout to the approved controlled groups.
5. Install the exact successor from **TestFlight** on controlled beta iPads (target iPadOS 27.0+). Verify version/build and retained ordinary account/Home. Updates are not instantaneous, even with TestFlight automatic updates.
6. Test genuine PIN success, an incorrect attempt, authorized durable lockout/retry-after (prepared S3: five failures / fifteen minutes), server expiry (prepared S3: five minutes), Home/account/SID changes and relock after leaving Admin/background. Do not record PINs/tokens or loop uncertain attempts.
7. On designated submissions, verify **Approve** and **Request Redo** preserve submission/person identity, reload authoritative status and do not duplicate points/reviews. For timeouts refresh/reconcile before any retry. Smoke-check Chores/Daily Tasks/Calendar/Rewards/Meals/Trips on that build. Restricted/QR/Weekly Tasks/photo/recurrence paths stay disabled.
8. Resume normal beta testing only after S3 verification and the required controlled-iPad acceptance pass. Genuine live/physical acceptance is still pending.

Legacy testers keep their installed app until they update. **After S3, legacy Parent PIN unlock is intentionally unavailable**, so their parent approval/review workflow cannot be restored by reverting to normal Release. The accepted outage includes processing, review, availability and installation delays; do not promise zero downtime. Existing non-PIN features are not intentionally disabled by this change. If S3 verification or a physical test fails, keep parent operations paused, relock, record sanitized failure/build identity and use the approved containment path. Do not restore the unsafe legacy verifier, fall back, loosen privileges or enable unrelated gates. Removing a TestFlight build does not remotely remove already installed copies; coordinate a stop with controlled testers and approved containment.

## Regression tests

**PASS**, all offline/synthetic:

| Suite | Result |
| --- | --- |
| `python3 Tests/run-parent-pin-successor-checks.py` | 24 default Debug + 24 default Release + 27 compile-check + 27 Debug beta + **27 optimized TestFlight** assertions. Actual PIN transport/service/controller; success/incorrect/locked/deadline, missing function, no fallback, network/invalid/expired responses, Home/account/SID changes and duplicate/late-result handling. |
| TestFlight configuration/artifact guard (same runner) | Scheme/Archive/configuration equality and legacy defaults checked; 10 positive/negative guard cases; missing V2 flag denied, stale build denied, Debug mixing denied. Explicit plist placeholders checked. Debug flags remain prohibited in the Release successor. |
| `python3 Tests/run-restricted-parent-approval-checks.py` | **67 per mode** in Debug, Release, compile-check, Debug beta and optimized TestFlight; 68 boundaries. Review/redo identity/scoping and role gates; disabled restricted paths stop before SDK use even under V2 Release selection. |
| `python3 Tests/run-restricted-household-hub-checks.py` | 112 per Debug/Release + 52 boundaries. |
| `python3 Tests/run-family-hub-qr-checks.py` | 112 per Debug/Release + 104 boundaries. |
| `python3 Tests/run-weekly-tasks-checks.py` | 65 per Debug/Release + 72 boundaries. |
| `python3 Tests/run-phase4d-compatibility-checks.py` | 91 per Debug/Release + 49 boundaries; Chores/Rewards ledger, editor/date/assignee compatibility and Calendar isolation. |
| `python3 Tests/run-recipe-v2-checks.py` | 81 V2 contract/capability checks. |
| `python3 Tests/run-community-visibility-checks.py` | 52 visibility/identity/confirmation/stale-state checks. |
| `python3 Tests/run-cookbook-ingredient-checks.py` | 237 ingredient/editor/V2 save/reload checks. |

Existing shell suites **apple-sign-in, google-sign-in, email-verification, password-recovery, account-passkey, device-unlock, household-invitation, apple-calendar, google-calendar-oauth and trips-hub** all passed via their `Tests/run-…-checks.sh` scripts. Device Unlock: 84 actual service checks plus source contracts, with permission for its synthetic cross-process preferences; no real biometrics/Auth. No paid tests were run.

`git diff --check`, project/scheme parsing and original-settings preservation checks pass. Source comparison preserves Chores/Daily Tasks/Rewards/Calendar/Meals/Trips, normal approvals/review payloads, Auth, activation constants, entitlements and dependency pins from the **410-file task-start snapshot**. Xcode user-interface state was already dirty and left intact. These tests do not prove live hosted authorization or physical TestFlight acceptance. Logs: `/private/tmp/homey-phase4htf-pin-tests.log`, `/private/tmp/homey-phase4htf-regressions.log`, `/private/tmp/homey-phase4htf-device-unlock.log`.

## Release build validation

**PASS — BUILD SUCCEEDED, exit 0**, unsigned generic physical iOS device. Generated app is **1.0.0 (16)**, `Homey PIN V2 TF`, with `HomeyPINContract=v2` and `HomeyReleaseTrack=PINV2-TestFlight`.

```sh
xcodebuild -project Homey.xcodeproj -scheme 'Homey PIN V2 TestFlight' \
  -configuration Release-PINV2TestFlight -destination 'generic/platform=iOS' \
  -derivedDataPath /private/tmp/homey-ipad-pin-v2-testflight \
  -clonedSourcePackagesDirPath /private/tmp/homey-ipad-final-build/SourcePackages \
  -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile \
  CODE_SIGNING_ALLOWED=NO build
```

This is the real optimized Release configuration, not a Debug/simulator build. Existing automatic signing/team settings remain available for the future approved archive, but this validation explicitly disabled signing. Log: `/private/tmp/homey-phase4htf-release.log`; Xcode 27.2 / iOS 27.2 SDK. Existing unrelated isolation/deprecation warnings remain.

Artifact validation checks the Homey compiler's TestFlight flag / `-O` / absence of Debug, the successful build guard message, generated bundle/version/build and both V2 metadata markers. Initial artifact inspection found that Xcode ignored arbitrary `INFOPLIST_KEY_*` settings without explicit plist entries; added the two placeholders and rebuilt. The markers are populated only for this configuration and are empty for normal configurations; no runtime behavior depends on them. Auth callbacks and existing plist values are unchanged. No signing/archive/upload occurred.

## Files changed and preservation

- `Homey.xcodeproj/project.pbxproj`: separate Release-derived configuration, target list entries and first-phase artifact validator; original configurations retained.
- New shared `Homey PIN V2 TestFlight.xcscheme`: all actions, including Archive, select the intended configuration.
- `HomeAdminPINContracts.swift`: explicit Release V2 selector; existing client implementation/error handling reused.
- New `Scripts/validate-pin-v2-testflight-build.sh`: local build-time guard.
- `Homey/Info.plist`: two explicit artifact-marker placeholders; existing values/callbacks preserved.
- `Tests/ParentPINSuccessorChecks.swift`, `Tests/run-parent-pin-successor-checks.py`, `Tests/run-restricted-parent-approval-checks.py`: optimized TestFlight selection, artifact guard and disabled-role regressions.
- This report. Existing earlier working-tree changes are preserved; iPhone and hosted Supabase remain untouched.

## Remaining blockers / decision

**GO for Release successor preparation. Hold distribution.** Required before genuine TestFlight testing: separate S3 deployment/verification; separately authorized archive/signing/upload with fresh build-number and tester-distribution checks; ASC processing/compliance/review as applicable; installation and real PIN/Approve/Redo acceptance on controlled iPads. Current tester automatic distribution remains unverified, so a pre-S3 upload is **NO-GO** without proving a hold. No additional architecture work or unrelated activation is required.
