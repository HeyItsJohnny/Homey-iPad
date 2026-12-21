# Homey-iPad Swift compiler timeout fix

December 17, 2026. Localized SwiftUI compiler refactor only; no release-process changes.

## Exact Archive failure

Latest failed Xcode Archive log inspected:
`~/Library/Developer/Xcode/DerivedData/Homey-apzdvihsafurvvasgfrgiofobiyn/Logs/Build/17B548FB-84F7-4418-981B-D28B0D025349.xcactivitylog`.

First error diagnostic: `Homey/Features/Meals/Views/MealPlannerView.swift:1221:25`, “the compiler is unable to type-check this expression in reasonable time; try breaking up the expression into distinct sub-expressions.” The reported expression is `Text(primaryMeal.meal.name)` inside the title/time VStack, nested in the HStack button label of **UpcomingMealsPreviewFilledRow.body**. The subsequent repeated error text is the same diagnostic's source annotation, not an earlier independent type error. Prior compiler messages are warnings; no preceding error explains this as an icon/Family Members failure.

The Archive's application compiler command is XcodeDefault toolchain `swift-frontend -frontend -c`, module **Homey**, `-target arm64-apple-ios27.0`, iPhoneOS27.3 SDK, Swift language mode5, optimized `-O`. It uses the ArchiveIntermediates/Homey paths. The app uses whole-module Release compilation. The earlier normal unsigned Release attempt in `HomeyiPadSimplifiedBetaRelease.md` independently reproduced this same file/line/column. Archive-specific signing or Version/Build restrictions are not involved in this Swift expression.

## Minimal fix

Extracted the existing title/time VStack into:

```swift
private func mealSummary(for plannedMeal: PlannedMeal) -> some View
```

The original button label now calls `mealSummary(for: primaryMeal)`. The helper receives a concrete PlannedMeal and creates an independent opaque-view type-checking boundary. Text, DateFormatter usage, modifier order, frame/alignment, fonts, colors, line limit and truncation remain identical. The parent HStack, meal-type label, thumbnail, additional-meals badge, chevron, padding, background, border and hover styling remain unchanged.

Confirmation dialog, Open Recipe, Open/Reschedule, Delete, Cancel, accessibility label/actions, state and callbacks are unchanged. No AnyView, model mapping, asynchronous behavior or navigation change was introduced.

Confirmed cause: type-checking complexity in the nested SwiftUI result-builder expression. Extracting only this identical stack makes the full optimized application compile successfully, with no model/type or behavior changes required. The concrete parameter and independent opaque return boundary reduce the compiler constraint-solving scope. The compiler does not expose its internal search trace; no stronger claim about a particular Swift solver defect is made.

## Files changed

- `Homey/Features/Meals/Views/MealPlannerView.swift`: one helper extraction in UpcomingMealsPreviewFilledRow, starting at the original line1220; helper now at line1259.
- This report and `Docs/HomeyiPadSwiftCompilerTimeoutEvidence.json`.

Task-start copies/hashes: `/private/tmp/homey-ipad-swift-timeout-before`. Hash comparison confirms every other app source, SharedTaskIcons resource, project, shared scheme and package file remains unchanged. Existing work was preserved. Saved operator Version/Build, bundle ID, signing/team, entitlements and runtime flags are untouched. No custom Release validator, version policy, Python Archive check or Run Script phase was added/restored.

## Validation

- **PASS**: `Tests/run-quick-meal-checks.sh`: Quick Meal models/auto-planning, all meal-slot add routes, independent loading, scoped Home/date/cancel/repeated-tap and source contracts.
- **PASS**: `Tests/check-quick-meal-contracts.py`: existing recipe/Quick Add planner integration, clear-meals, stale-event and fail-closed behavior.
- **PASS**: `Tests/run-apple-calendar-checks.sh`: Calendar permissions, actor/read boundaries, scoped routing, lifecycle and presentation contracts.
- **PASS**: source diff and hash audit; unchanged navigation/behavior callbacks, all unrelated source/configuration/resources intact.
- **BUILD SUCCEEDED**: normal Homey/Release, generic physical iOS, unsigned arm64. This compiles the affected actual source as part of the full app; the original timeout is resolved. Product remains **JohnnyLaroco.HomeyiPad / 3.0.0 (1)**, with no signature directory and no custom Release policy invocation.
- **PASS**: no compiler errors and no new Swift source compiler warnings compared with the immediately preceding pre-fix Release log. Existing unrelated concurrency/deprecation warnings remain. A newly reached post-compilation tool stage reports “Metadata extraction skipped, no AppIntents.framework dependency found”; the earlier failed compile never reached that stage. This is not a Swift source warning introduced by the helper extraction.
- **PASS**: reversing only the helper extraction reproduces the task-start source byte-for-byte, confirming unchanged surrounding UI/actions.
- **PASS**: `git diff --check`.

Build log: `/private/tmp/homey-ipad-swift-timeout-release.log`; offline checks: `/private/tmp/homey-ipad-swift-timeout-meals.log` and `...-calendar.log`. Retained sanitized results: [HomeyiPadSwiftCompilerTimeoutEvidence.json](HomeyiPadSwiftCompilerTimeoutEvidence.json).

```sh
xcodebuild -project Homey.xcodeproj -scheme Homey -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath /private/tmp/homey-ipad-simplified-beta-release \
  -clonedSourcePackagesDirPath /private/tmp/homey-ipad-final-build/SourcePackages \
  -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile \
  CODE_SIGNING_ALLOWED=NO build
```

## Manual Archive follow-up

The original compiler error is resolved in optimized generic-device Release compilation. No remaining compiler blocker was found. Run your normal manual Archive using your chosen Version/Build and signing; signing/packaging and actual hardware UI remain untested here. Existing compiler warnings were not broadened into unrelated changes. No release script or source version restriction needs adjustment.

No Debug app testing, simulator, Xcode Run, archive, signing, export, upload, hosted change or iPhone edit occurred. Physical appearance/navigation has not been exercised; preservation is established by the localized identical view extraction, existing offline contracts and compilation, not a claim of hardware UI testing.
