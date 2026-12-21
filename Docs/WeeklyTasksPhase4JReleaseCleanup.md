# Phase 4J — iPad application cleanup and Release readiness

December 13, 2026. **Development-only app flows removed; real implementations and TestFlight PIN V2 preparation preserved.** This is local cleanup, not a feature rollout. No hosted SQL/RPC, PIN attempt, enrollment, Auth-hook/Edge deployment, simulator runtime, Debug app launch, Xcode Run, archive, export, upload or distribution occurred. Homey-iPhone was read-only from this task. Earlier working-tree changes were retained.

## Inventory and decisions

Read the Phase 2, 3H, 3I, 4D, 4E, 4H and 4H-TF reports and inspected current callers, services, tests, schemes/configurations and gates. Current source, including the Phase 4H-TF Release configuration, was authoritative. Full repository searches included Developer/Debug Preview, sample/fixture/mock/demo/test mode, developer tools, `DEBUG`, assertions, print/debugPrint, TODO/FIXME and hidden menu/sheet routes. Initial app search produced 555 keyword matches; these included diagnostics, ordinary editor previews and false-positive substrings, not 555 developer features.

| Found | Decision / final state |
| --- | --- |
| Chores ellipsis **Developer Preview** menu, state, sheets and scope-dismissal wiring | Removed. No replacement developer or placeholder route. Normal date controls, member ordering, Daily Tasks and Chores remain. |
| Fixture-backed Weekly Tasks preview and disabled sample Complete/Approve/Redo UI | Removed `WeeklyTasksPreviewView`; real weekly presentation in `HouseholdHubRootView`, models, navigation, readers and completion/authorization gates remain. |
| `WeeklyTasksFixtures.swift` linked through app source | Moved unchanged to **Tests/Fixtures**; still compiles in deterministic core checks, outside the app's synchronized Homey target group. |
| Debug Household Device Setup unavailable screen with sample approvals launch | Removed the orphan placeholder type and its menu entry. Retained the actual secure restricted root/enrollment foundation. |
| Synthetic parent approval service, successful fake PIN transport and sample view | Removed `RestrictedApprovalPreview.swift`. Removed app `isPreview` protocol/model/UI bypasses and preview service/PIN injection from the SwiftUI view initializer. The real view constructs the scoped server PIN and approval services; read/review gates apply unconditionally. Core protocol injection remains for automated tests. |
| Login → Debug local QR scanner/format-validation success path | Removed local-preview argument/state/result/copy and Debug-only route. All builds use the **same real gated route**. A valid QR with activation OFF is cleared and produces unavailable; it cannot report fake sign-in or authorize anything. Real camera capture preview (`AVCaptureVideoPreviewLayer`), one-use decoder/redemption/network guards remain. |
| Weekly protocol `isFixture` markers and `previewRouteEnabled` | Removed from production source; no app fixture selection/property remains. |
| Debug PIN compile-check script and `Debug-PINV2Beta` configuration/scheme | Proven redundant: TestFlight exercises the same V2 decoder/controller/transport in optimized Release. Removed old script, scheme and both Debug-beta configuration objects/list entries. Retired flags now **fail compilation**, so old invocations cannot silently produce a legacy binary. |
| SwiftUI `#Preview` macros for existing screens/components | Retained legitimate Xcode canvas infrastructure; no app menu/root routes invoke them. Existing template/persistence ownership and unrelated product placeholders were not redesigned. |
| Auto Plan preview, reschedule preview and other real product review steps | Retained. These represent actual user workflows, not invented household fixtures; existing safety gates remain. |
| Tests/Support mocks, synthetic QR/SDK/PIN/approval inputs, injected clocks/transports | Retained under Tests. Useful existing executable coverage remains; no live credentials or hosted mutation substituted for mocks. |
| Remaining storage/photo-cleanup TODOs | Retained real deferred backend cleanup concerns; they do not activate development UI. No unrelated SQL/storage work added. |
| Diagnostics with IDs, names, scheduling data, object paths or raw errors/bodies | Sanitized 83 reviewed Debug diagnostic blocks. Kept static event/progress/error messages and count-only operational diagnostics. No PIN/token/QR/raw body/private household detail is printed. |

Removed diagnostic-only pending-submission and queue-count requests/async work. Removed a post-category-update re-fetch whose result served only logging; the authorized update RPC, validation and error handling remain. The obsolete binding warning disappears. Twenty-six changed Swift files were verified to differ only inside Debug diagnostic blocks; other source changes are the explicit route/preview cleanup above and the diagnostic-only category/queue work. No logging architecture or state-management migration was introduced.

## Production/security behavior retained

- Real Weekly Tasks projection/readers, materialized occurrence/person identity, household dates, scoped loading/error/empty handling and restricted board remain. No Release fallback to sample tasks exists.
- Real QR camera lifecycle, strict validation, one-use credential clearing, no personal-session reuse, requester/project/SID checks, explicit authorization after sign-in and narrow adapters remain. Camera “preview” is actual camera rendering, not simulated data.
- Parent PIN V2 outcome decoding, server expiry, scoped durable retry hints, current-session checks, revocation/relock, late-response denial and Approve/Request Redo identity remain. No local Boolean or fake response can authorize the production UI.
- **All 14** hub/QR/Weekly Tasks/restricted approval activation constants stay **false**. Photo completion and future recurrence editing remain disabled. Personal-account PIN V2 selection is independent of these gates.
- Personal email/Apple/Google/passkey/recovery, Home creation/membership/switching, normal Admin, Chores/Daily Tasks/Rewards, Calendar, Meals and Trips keep their existing production data/actions. Runtime acceptance is still required through TestFlight; a build is not proof of successful sign-in or real server authorization.

## Release configuration audit / Phase 4H-TF preservation

| Scheme / configuration | PIN selection | Identity |
| --- | --- | --- |
| `Homey` / normal Release | Legacy `unlock_home_admin` | `Homey`, **1.0.0 (15)** |
| `Homey PIN V2 TestFlight` / **Release-PINV2TestFlight** | **`unlock_home_admin_v2` only**, no fallback | `Homey PIN V2 TF`, **1.0.0 (16)** |

Only normal `Homey` and the explicit TestFlight scheme remain. No Debug-beta configuration or compile-check script remains. Normal Debug still selects legacy for source compatibility; **no Debug application was built or launched in this task**. Standalone offline test executables still check Debug/Release conditional behavior as legitimate test infrastructure.

Compared project objects against the task-start snapshot: apart from the two removed Debug-beta objects/list entries, **all other project objects/settings are identical**. Normal Debug/Release, TestFlight optimization/conditions/build identity, Archive selection, first-phase artifact validator, signing/team/bundle ID, entitlements, version, callbacks, Supabase configuration and resolved packages are preserved. `Homey PIN V2 TestFlight.xcscheme`, `validate-pin-v2-testflight-build.sh`, Info.plist, entitlements and package pins are byte-identical to task start. The TestFlight flag remains `HOMEY_PARENT_PIN_V2_TESTFLIGHT`, Release `-O`/whole-module, no DEBUG. The guard still rejects missing V2, Debug mixing, stale build evidence and incorrect metadata. The new retired-flag compile error is a safety check, not an active Debug build path.

Normal Release did not switch contracts. The currently distributed build was not changed. Build 16 remains based on the operator's earlier confirmed highest uploaded build 15, **not a fresh ASC query or reservation**. Recheck before the next archive/upload. Phase 4H-TF's local distribution hold and S3 requirement remain unchanged; this task performed no hosted readiness inspection.

## Automated regression results

All final checks below **PASS**. Tests use synthetic/offline boundaries; no Debug app, real QR camera/PIN/Auth session or household record was exercised.

| Check | Result |
| --- | --- |
| `python3 Tests/check-release-cleanup-contracts.py` | **2,828 static app-boundary/privacy checks**: no removed developer types/paths, no synthetic QR/approval bypass, real gates, test fixtures outside app target, no obsolete config/script, all runtime prints Debug-only and static/count-only. |
| `python3 Tests/run-parent-pin-successor-checks.py` | **24 Debug + 24 Release + 27 optimized TestFlight** actual PIN transport/service/controller assertions; retained 10 artifact-guard cases, wrong configuration/metadata/stale-build denial, retired flag rejection, scheme/identity checks. |
| `python3 Tests/run-weekly-tasks-checks.py` | **65 Debug + 65 Release**, 54 source boundaries; fixture bytes preserved under Tests, production navigation/lifecycle/read/completion/photo safeguards checked. |
| `python3 Tests/run-restricted-household-hub-checks.py` | **112 per mode**, 52 source boundaries. |
| `python3 Tests/run-restricted-parent-approval-checks.py` | **67 per Debug/Release/TestFlight**, 62 source boundaries; selected review identity, stale/revoked/expired state, disabled role paths and unconditional production UI gates. |
| `python3 Tests/run-family-hub-qr-checks.py` | **113 per Debug/Release**, 104 boundaries; local-preview expectation replaced by real disabled-setup denial/no Auth, strict sample rejection and existing one-use/security checks retained. |
| `python3 Tests/run-phase4d-compatibility-checks.py` | **91 per mode**, 49 boundaries; actual Chores editor/model/date/ledger/Calendar compatibility and disabled recurrence/photo behavior. |
| Recipe V2 / Community / cookbook ingredients | `run-recipe-v2-checks.py` **81**, `run-community-visibility-checks.py` **52**, `run-cookbook-ingredient-checks.py` **237** checks. |
| Existing authentication/Home/security shell suites | Apple sign-in, Google sign-in, email verification, password recovery, account passkeys, household invitations and Device Unlock all pass. Device Unlock: **84** actual service checks plus contracts; synthetic cross-process preferences permission only. |
| Existing Calendar / Trips shell suites | Apple Calendar, Google Calendar OAuth and Trips hub pass. Apple Calendar rerun after the diagnostic-only category-read removal also passes. |
| `git diff --check`, plist/scheme/configuration parsing and successor snapshot comparison | PASS. |

The first Weekly Tasks source run still expected Dynamic Type/state wiring in the deleted sample view. Updated that check to cover the retained production board's adaptive day controls and account/session lifecycle clearing. The final executable **65-assertion** suite passes unchanged in coverage; no failing service/security test was skipped. Preview-specific assertions were replaced with removal/isolation/gate assertions. Fixture/model tests remain executable rather than being reduced to text checks.

Logs under `/private/tmp/homey-ipad-phase4j-`: `pin-tests.log`, `regressions.log`, `weekly-final.log`, `approvals-final.log`, `device-unlock.log`, `calendar-final.log`. The aggregate log records the initial obsolete-preview assertion failure; the named final Weekly Tasks run records its resolution.

## Release build validation

| Configuration | Final result |
| --- | --- |
| Normal **Release** | **BUILD SUCCEEDED**, exit 0; legacy, Homey 1.0.0 (15) |
| **Release-PINV2TestFlight** | **BUILD SUCCEEDED**, exit 0; V2 only, Homey PIN V2 TF 1.0.0 (16) |

Compiler logs confirm Release `-O`, no DEBUG, and the TestFlight V2 condition only on the intended successor. Generated plist identities/markers match. Neither source list includes the removed previews or Tests fixtures; neither app binary contains their type/credential/developer-menu markers. Both apps are unsigned.

Both commands use `-destination 'generic/platform=iOS'`, pinned package resolution, `CODE_SIGNING_ALLOWED=NO`, scheme/application target **Homey**, Xcode 27.2 / iOS 27.2 SDK. No archive/signing/device installation is claimed.

```sh
xcodebuild -project Homey.xcodeproj -scheme Homey -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath /private/tmp/homey-ipad-final-build \
  -clonedSourcePackagesDirPath /private/tmp/homey-ipad-final-build/SourcePackages \
  -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile \
  CODE_SIGNING_ALLOWED=NO build
```

TestFlight uses scheme `Homey PIN V2 TestFlight`, configuration `Release-PINV2TestFlight`, separate DerivedData `/private/tmp/homey-ipad-pin-v2-testflight`, and the same pinned package cache/options. Final iPad-specific logs: `/private/tmp/homey-ipad-phase4j-release.log`, `/private/tmp/homey-ipad-phase4j-testflight.log`. A generic temporary Release log was overwritten by an unrelated iPhone invocation; final evidence uses the iPad-specific logs and actual generated products, not that unrelated failure. An intermediate build exposed the obsolete logging-only category binding; removed that re-fetch and rebuilt both final configurations.

No developer source/fixture provider is in either app's compilation source list. Final product checks confirm expected name/bundle/version/build, ordinary legacy versus explicit V2 compilation, and no sample approval/PIN/QR markers. Existing actor-isolation/deprecation warnings are not a new Swift migration project; no blocking cleanup compiler error/warning remains. Real application startup/sign-in, accessibility, networking and acceptance are **pending on physical iPads through TestFlight**.

## Remaining blockers before next TestFlight upload

1. Confirm S3 committed and verified under its separately authorized deployment; the last supplied status was S3 absent. This task activates/deploys nothing.
2. Recheck actual ASC latest/processing build numbers; 16 is the prepared successor, not a reservation. Review signing/archive identity and the existing TestFlight artifact guard under separate archive/upload authorization.
3. Verify tester-group automatic distribution and recipient scope. Keep the archive local while S3 is absent unless a pre-S3 availability hold is separately proven; a disabled notification is not a distribution hold. Processing/review/update delays extend the accepted Parent Approvals outage.
4. Upload/install the approved build through TestFlight only after the hold conditions pass, then genuine PIN success/incorrect/lockout/expiry, Home/account changes, Approve/Redo identity/points and ordinary-feature physical acceptance before resuming affected parent operations. Keep all incomplete feature gates OFF. On failure retain the pause/contain safely; do not restore unsafe legacy unlock or simulate authority.

The focused archive/upload and physical acceptance procedure remains in **Docs/WeeklyTasksPhase4HTestFlightReadiness.md**. No new broad architecture or activation stage is introduced here.

## Files changed

### Removed (the fixture file is moved, not lost)

- `Homey.xcodeproj/xcshareddata/xcschemes/Homey PIN V2 Beta.xcscheme`
- `Homey/Features/Chores/HouseholdHub/Approvals/RestrictedApprovalPreview.swift`
- `Homey/Features/Chores/WeeklyTasks/WeeklyTasksFixtures.swift`
- `Homey/Features/Chores/WeeklyTasks/WeeklyTasksPreviewView.swift`
- `Scripts/build-parent-pin-v2-compile-check.sh`

### App wiring, build and non-diagnostic-only source edits

- `Homey/Features/Chores/HouseholdHub/Approvals/RestrictedApprovalModel.swift`
- `Homey/Features/Chores/HouseholdHub/Approvals/RestrictedApprovalService.swift`
- `Homey/Features/Chores/HouseholdHub/Approvals/RestrictedApprovalView.swift`
- `Homey/Features/Chores/HouseholdHub/HouseholdHubController.swift`
- `Homey/Features/Chores/HouseholdHub/HouseholdHubRootView.swift`
- `Homey/Features/Chores/HouseholdHub/QR/FamilyHubQRSetupModel.swift`
- `Homey/Features/Chores/HouseholdHub/QR/FamilyHubQRSetupView.swift`
- `Homey/Features/Chores/WeeklyTasks/WeeklyTasksModel.swift`
- `Homey/Features/Chores/WeeklyTasks/WeeklyTasksModels.swift`
- `Homey/Features/Chores/WeeklyTasks/WeeklyTasksReader.swift`
- `Homey/Features/MainApp/Views/HomeAdminPINContracts.swift`
- `Homey.xcodeproj/project.pbxproj`
- `Homey/Features/Authentication/Views/AuthenticationView.swift`
- `Homey/Features/Calendar/Services/CalendarService.swift`
- `Homey/Features/Chores/HouseChoresView.swift`

### Diagnostic-only Swift edits (Release code unchanged after removing Debug blocks)

- `Homey/Features/Authentication/Services/AuthenticationService.swift`
- `Homey/Features/Authentication/Views/LoginView.swift`
- `Homey/Features/Calendar/Services/CalendarCategoriesViewModel.swift`
- `Homey/Features/Calendar/Services/CalendarLinkedEventEnrichmentService.swift`
- `Homey/Features/Calendar/Services/CalendarViewModel.swift`
- `Homey/Features/Calendar/Services/DashboardCalendarViewModel.swift`
- `Homey/Features/Calendar/Views/CalendarEventColorResolver.swift`
- `Homey/Features/Calendar/Views/CalendarView.swift`
- `Homey/Features/Chores/ChoreEditorView.swift`
- `Homey/Features/Chores/ChoreQuickSetupView.swift`
- `Homey/Features/Chores/ChoresHomeHubView.swift`
- `Homey/Features/Chores/DailyTaskService.swift`
- `Homey/Features/Chores/Data/ChoresRepository.swift`
- `Homey/Features/Chores/MyChoresView.swift`
- `Homey/Features/Chores/Services/ChoresAttentionStore.swift`
- `Homey/Features/HomeOnboarding/Services/HomeService.swift`
- `Homey/Features/MainApp/Views/AdminApprovalsView.swift`
- `Homey/Features/MainApp/Views/AdminTripReviews.swift`
- `Homey/Features/MainApp/Views/HomeTripsResetService.swift`
- `Homey/Features/Meals/Services/AutoPlanEngine.swift`
- `Homey/Features/Meals/Services/MealPlannerService.swift`
- `Homey/Features/Meals/Services/MealPlannerViewModel.swift`
- `Homey/Features/Meals/Services/MealsViewModel.swift`
- `Homey/Features/Meals/Services/RecipeImportService.swift`
- `Homey/Features/Meals/Views/MealPlannerView.swift`
- `Homey/Features/Meals/Views/MealsView.swift`

### Updated tests

- `Tests/FamilyHubQRChecks.swift`
- `Tests/RestrictedParentApprovalChecks.swift`
- `Tests/WeeklyTasksChecks.swift`
- `Tests/run-family-hub-qr-checks.py`
- `Tests/run-parent-pin-successor-checks.py`
- `Tests/run-phase4d-compatibility-checks.py`
- `Tests/run-restricted-household-hub-checks.py`
- `Tests/run-restricted-parent-approval-checks.py`
- `Tests/run-weekly-tasks-checks.py`

### New / moved tests

- `Tests/Fixtures/WeeklyTasksFixtures.swift`
- `Tests/check-release-cleanup-contracts.py`

New report: `Docs/WeeklyTasksPhase4JReleaseCleanup.md`. The pre-existing Xcode user-interface-state change is preserved and excluded from implementation edits.
