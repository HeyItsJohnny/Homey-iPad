# Homey-iPad — official Parent PIN V2 Release

December 14, 2026. **Consolidated to the standard Homey scheme and Release configuration, Homey 1.0.0 (16).** S3 is deployed and independently verified in `czddjigvnliclcjyxqoc`, as confirmed in this request. This task made no hosted change, live PIN attempt, enrollment, Auth-hook change, archive, signing, IPA/export, upload, distribution or application runtime test.

This is the current build procedure. It supersedes the separate successor/Debug-beta instructions in the Phase 4E, 4H-TF and 4J reports, which remain historical records.

## Previous versus current configuration

| Item | Previous | Current |
| --- | --- | --- |
| Shared schemes | Homey; Homey PIN V2 TestFlight | **Homey only** |
| Configurations | Debug; Release; Release-PINV2TestFlight | **Debug and Release only** |
| Official Archive/Profile | Separate TestFlight scheme required for V2 | **Homey → Release** |
| Normal Release PIN | Legacy | **V2 only** |
| PIN selector | TestFlight-specific conditional flag | **Unconditional verified V2 implementation**, no selector flags |
| Identity | Normal 1.0.0 (15), separate prepared 1.0.0 (16) | **1.0.0 (16) in both target configurations** |
| App display name | Homey / Homey PIN V2 TF | **Homey** |
| Extra artifact metadata | HomeyPINContract / HomeyReleaseTrack | Removed |

The legitimate Debug configuration and normal Homey scheme's tooling actions remain. Debug tooling shares the same V2-only client implementation; no Debug app was built or launched. Distribution uses the existing standard Release Archive action. No unfinished feature was activated.

## PIN V2 selection and security preservation

`HomeAdminPINContract.installed` is now unconditionally `.v2`. The native transport invokes **`unlock_home_admin_v2`** directly with the existing `requested_home_id` and `requested_pin` parameters. There is no legacy endpoint string, runtime probing or fallback. Both service and native transport reject a stale `.legacy` contract identifier **before transport/SDK access**. That identifier remains solely for fail-closed rejection coverage; it has no network route. The obsolete legacy response DTO and success decoder were removed.

The V2 outcome decoder and entire PIN access controller were compared byte-for-byte with the task-start versions and are unchanged. Server-issued token/parent role, `ok`, `incorrect_pin`, `locked`/retry-after, expiration, scoped non-secret deadline storage, account/Home/Auth SID checks, revocation handling, stale-result rejection and duplicate suppression are retained. Parent authority remains server-owned. Missing backend/invalid response/network uncertainty cannot unlock or trigger legacy retry.

Normal `AdminApprovalsView` and `AdminTripReviews` are byte-identical to task start, retaining submission/person identity, Home/token scope, Approve/Request Redo parameters, points handling and authoritative reconciliation. The restricted hub activation Boolean is not consulted by ordinary PIN selection.

All **14** Weekly Tasks, restricted hub, QR and restricted approval activation flags remain OFF; photo completion is included. Future recurrence editing remains OFF as a fifteenth explicit guard check. S4–S7, Auth-hook/device provisioning and restricted activation remain pending and separate. Daily Tasks, House Chores, Rewards, Calendar, Meals, Trips and personal Auth implementations were preserved.

## Version, build and application identity

- Bundle: **JohnnyLaroco.HomeyiPad**; team: **JA38J3EZWJ**.
- Marketing version/build: **1.0.0 (16)**, consistent across Debug and Release.
- Display name: **Homey**. No TestFlight-only name or Info.plist marker remains.
- Existing automatic signing, entitlement file, Apple sign-in/webcredentials entitlements, `homeyipad` and Google callbacks, camera/privacy descriptions, Supabase settings and package pins remain intact.

On **December 14**, the operator explicitly confirmed **“Build 16 is still unused”** for the iPad app. The existing ASC tab displayed build 15; a fresh reload required authentication, so processing history could not be independently refreshed. Build 16 is selected based on that current explicit confirmation, not an assumption from an older local beta. `HOMEY_LAST_UPLOADED_BUILD=15` records the confirmed prior upload boundary. **This does not reserve 16**: recheck immediately before any future archive/upload; if consumed, select the next unused higher number consistently in both configurations and update the recorded boundary. Do not create another ASC application.

## Migrated standard Release guard

The former TestFlight guard is migrated, not discarded. The existing first target build phase is now **Validate Official Release**, invoking `Scripts/validate-release-build.sh` and its standard-library Python validator. It runs on every Release build/archive; Debug tooling takes a no-op path. Xcode script sandboxing stays **enabled**.

The Release guard verifies:

- Standard Debug/Release configuration set, one Homey shared scheme and its Release Archive/Profile actions.
- Explicit Release `-O`/whole-module optimization, no Debug/offline/test/obsolete compilation conditions or injected Swift flags, physical iOS destination.
- Unconditional V2 selector, direct V2 RPC, no legacy endpoint/decoder/retry route, no coupling to restricted activation.
- All fifteen unfinished-feature/recurrence gates OFF, no known synthetic PIN/QR/approval providers or developer preview paths in app source.
- Expected Supabase project, bundle/team, automatic signing, entitlement path **and contents**, callbacks, privacy descriptions and source-backed consistent version/build. Build overrides that disagree with reviewed project identity fail.
- No old TestFlight markers and exact guard-input coverage of app Swift sources, Info.plist and entitlements.

`Scripts/ReleaseValidationInputs.xcfilelist` declares the source reads required by Xcode's sandbox. The first build correctly denied undeclared source access; explicit inputs fixed that without disabling sandboxing. When app Swift files are added/removed, regenerate this sorted input list; a mismatch fails closed. The guard is static build validation, not proof of hosted authorization or protection against someone deliberately changing the source/validator.

Negative tests change an isolated copy of the source/settings and prove rejection of legacy selection/endpoint, enabled tasks/enrollment/QR/restricted reviews/photo/recurrence, altered entitlements/callbacks, wrong identity/project, stale build, offline flags, undeclared source, synthetic PIN responses and extra schemes. Legitimate synthetic test data stays under Tests, outside the app target.

## Automated validation

All final checks **PASS**, offline/synthetic only. Standalone test executables exercise conditional-compilation compatibility; no Debug or simulator application runtime was used.

| Check | Result |
| --- | --- |
| `python3 Tests/run-parent-pin-successor-checks.py` | **27 per Debug/Release** actual transport/service/controller assertions. Both use V2; missing function, incorrect/locked, expiry, account/SID/logout changes, duplicate/late responses and no fallback. |
| `python3 Tests/check-official-release-contracts.py` | **31** real guard/environment/isolated-source mutation cases plus execution of the actual shell entry point. |
| `python3 Tests/check-release-cleanup-contracts.py` | **2,824** app/privacy/source boundaries; developer/scaffolding cleanup preserved. |
| `python3 Tests/run-restricted-household-hub-checks.py` | **115 per mode**, 52 boundaries. Old legacy-success assertions now require pre-transport denial and rejection of legacy-shaped responses without retry; stale/expired/revoked scope coverage retained. |
| `python3 Tests/run-restricted-parent-approval-checks.py` | **67 per mode**, 62 boundaries; Approve/Redo identity, authorization and restricted gates. |
| `python3 Tests/run-family-hub-qr-checks.py` | **113 per mode**, 104 boundaries. |
| `python3 Tests/run-weekly-tasks-checks.py` | **65 per mode**, 54 boundaries. |
| `python3 Tests/run-phase4d-compatibility-checks.py` | **91 per mode**, 49 boundaries; actual Chores/editor/Rewards ledger/date/Calendar compatibility and photo/recurrence gates. |
| Recipe V2 / Community / cookbook suites | **81 / 52 / 237** assertions respectively. |
| Auth / Home shell suites | Apple sign-in, Google sign-in, email verification, password recovery, account passkeys, household invitations all pass. Device Unlock separately passes **84** actual mocked service checks plus contracts. |
| Calendar / Trips shell suites | Apple Calendar, Google Calendar OAuth and Trips hub pass. |
| Project/plist/scheme parsing, guard-input coverage, preservation comparison, `git diff --check` | PASS. |

The aggregate regression run passed all **19** listed suite commands; PIN successor and Device Unlock also passed their named runs. Legacy-success expectations were replaced with denial tests, not skipped. During test cleanup an unwrapped lockout variable conflicted with a duplicate-submission variable; renamed it and reran the full PIN core successfully. No live Auth, PIN, household records, paid AI or hosted mutation was used.

Logs: `/private/tmp/homey-ipad-official-pin-v2-tests.log`, `…-regressions.log`, `…-device-unlock.log`; machine-readable results `/private/tmp/homey-ipad-official-pin-v2-regression-results.json`.

## Normal Homey Release build

**BUILD SUCCEEDED, exit 0.** Normal **Homey / Release**, unsigned generic physical iOS device; **Homey 1.0.0 (16)** with the existing bundle/team settings. Guard validation passed with sandboxing enabled. Generated app has no old TestFlight identity markers, legacy endpoint literal, sample credential or developer-preview markers.

```sh
xcodebuild -project Homey.xcodeproj -scheme Homey -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath /private/tmp/homey-ipad-official-pin-v2-release \
  -clonedSourcePackagesDirPath /private/tmp/homey-ipad-final-build/SourcePackages \
  -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile \
  CODE_SIGNING_ALLOWED=NO build
```

Final build/guard log: `/private/tmp/homey-ipad-official-pin-v2-release.log`; retained compiler evidence: `/private/tmp/homey-ipad-official-pin-v2-compile.log`. Xcode 27.2 / iOS 27.2 SDK, generic physical destination. Signing is deliberately disabled **only for this compile invocation**; existing project signing remains unchanged. No archive/export/upload or install occurred.

The compiler uses Release optimization/whole-module compilation with **no PIN-specific TestFlight flag and no DEBUG**. Generated product identity and absence of legacy endpoint/developer markers are checked after build. Existing unrelated isolation/deprecation warnings remain; no blocking compilation error introduced by consolidation remains. Actual startup, signed/TestFlight installation, accessibility and live server acceptance remain physical-device checks.

## Files modified

- `Homey.xcodeproj/project.pbxproj`: normal Release optimization/build identity, consistent Debug identity, migrated guard phase/inputs; remove both separate successor configuration objects/list entries.
- Removed `Homey PIN V2 TestFlight.xcscheme`. Normal `Homey.xcscheme` remains byte-identical.
- `HomeAdminPINContracts.swift`: unconditional V2, direct endpoint, stale-contract denial and removal of legacy success parsing. V2 decoder and session controller behavior retained.
- `AdminAccessView.swift`: remove unused legacy response DTO only; actual access controller, errors, parameters and UI unchanged.
- `Homey/Info.plist`: remove obsolete two artifact marker entries only; existing callbacks/privacy settings unchanged.
- Migrated old `validate-pin-v2-testflight-build.sh` into `Scripts/validate-release-build.sh` / `.py`; add `ReleaseValidationInputs.xcfilelist` for sandboxed reads.
- Added `Tests/check-official-release-contracts.py`; updated PIN successor/household-hub checks and the cleanup/Phase 4D/restricted-approval runners to reflect the one official route. Useful fixtures remain in Tests.
- This report. The pre-existing Xcode UI-state change is preserved and not treated as implementation work. All unrelated task-start source/settings remain preserved; Homey-iPhone and hosted Supabase were not written.

## Remaining TestFlight steps

1. Recheck build 16 availability, recipient groups and automatic distribution; use a new higher consistent build if needed. S3 verification is now confirmed and is not presented as an undeployed blocker. S4–S7/Auth hook remain separately gated and are not needed to enable ordinary personal-account PIN V2.
2. Under separate authorization, select **Homey → Archive → Release**, preserve the verified build number, perform distribution signing and inspect the resulting archive's bundle/version/build and guard/compiler evidence. No extra scheme, selector flag or metadata switch is needed.
3. Upload the approved standard Release via the normal ASC/TestFlight workflow. Do not silently let Organizer change the approved build identity; reconcile and verify any necessary renumbering first. Complete processing/compliance/Beta App Review as applicable, then enable only the intended beta audience. Nothing was uploaded here.
4. Install through TestFlight on controlled compatible iPads; verify genuine PIN success/incorrect/lockout/retry-after, expiry/revocation, Home/account/SID transitions and normal Approve/Request Redo identity/once-only points. Smoke-check preserved ordinary features before resuming affected beta parent operations.

Already installed legacy clients do not gain V2 from this source change and cannot unlock through S3's closed legacy endpoint. Coordinate updates and the accepted parent-operations outage. If physical acceptance fails, relock/contain and keep affected operations paused; do not restore unsafe legacy unlock, add fallback, weaken authorization or enable unfinished features.
