# Cookbook scanner camera presentation — iPad

## Header ownership and investigation

The current live-camera path is `CookbookScannerView.fullScreenCover` → bare `CookbookDocumentCamera` representable → `VNDocumentCameraViewController`. The representable directly returns that controller. There is no Homey `NavigationStack`, `UINavigationController`, toolbar, custom Cancel/X button, white header or safe-area inset inside the camera presentation. The outer Cookbook Scanner setup/processing screen has its own navigation title and Cancel action; that screen is underneath the full-screen camera, not wrapped around its controls.

The reported bar/X inside the camera therefore belongs to **VisionKit/system presentation chrome**, rather than a redundant Homey camera header in this implementation. This is a source-level ownership finding, not a screenshot/subview inspection: the exact native capture/review state and pixels on the affected iPad were not observed. No private view hierarchy was inspected or manipulated.

An actual app-level appearance influence was found: `HomeyApp` applies `.preferredColorScheme(.light)` to the root. The previous camera presentation had no local override. Inherited light appearance can influence system chrome, but its role in the reported white bar cannot be confirmed without device observation. Global appearance and unrelated screens were left unchanged.

## Public API limitation and requested Done control

The installed **iPhoneOS 27.2 SDK** public `VisionKit.framework/Headers/VNDocumentCameraViewController.h` exposes scanning support and a delegate, with completion, cancellation and failure callbacks. It provides no documented custom Done control, programmatic finish-and-return-all-pages operation, or navigation-bar styling interface. Apple's [document camera documentation](https://developer.apple.com/documentation/visionkit/vndocumentcameraviewcontroller) likewise lists the delegate and support check. Context7 had no first-party VisionKit match; official Apple documentation and the matching installed public SDK header were used instead.

An inherited controller dismissal would dismiss the scanner; it is not a supported substitute for completing native review and receiving the captured pages. Public `navigationItem` access does not document control of VisionKit's internal completion UI. No private selectors, synthetic taps, hierarchy searches, appearance proxies or internal navigation-controller tricks were used.

**A replacement small translucent Done button was not added.** Native completion remains the supported way to obtain every page. Native button labels, size, position and capture/review chrome remain controlled by Apple. The white bar has **not been verified as removed**, and this change does not promise that a fixed system-owned bar becomes transparent or disappears.

## Safe presentation improvements implemented

- `CookbookCapture.swift`: the returned controller explicitly uses public `.fullScreen` modal presentation and `.dark` `overrideUserInterfaceStyle`. UIKit's public header documents that this style override affects that controller and its children, not parent controllers or the app.
- `CookbookScannerView.swift`: the camera-only full-screen cover has a black safe-area-filling background behind the native controller and a presentation-scoped `.preferredColorScheme(.dark)`. This avoids a light Homey host/background during camera transitions and when the camera identifier is being cleared. It does not paint over or intercept native controls.
- `Tests/check-visionkit-cookbook-camera.py`: strengthened existing checks for explicit full-screen/dark controller traits, black background and scoped dark presentation, with no camera navigation wrapper, toolbar, button overlay or safe-area inset.

The full-screen cover and bare representable remain in place. There is still one native scanner, no added navigation container, no custom Done/X overlay, no camera stretching, and no change to native control layout. Device appearance must determine how VisionKit responds to the public dark-style request.

The smallest supported alternative for developer review is the implemented bare full-screen native scanner with camera-scoped dark appearance and **native Save/Done**, accepting system-owned completion styling. Exact custom completion placement/appearance would require a separately designed scanner implementation that owns capture and multipage review, outside this task and requiring separate approval. VisionKit was not replaced.

## Multipage and automatic processing preservation

The existing delegate/result handling is unchanged. Native completion reads `scan.pageCount` and retains all ordered `imageOfPage(at:)` results through deferred preparation. The exactly-once gate handles completion/cancel/error, and dismantling invalidates the coordinator/delegate. Native edge detection, crop, page review, retake/delete and shutter/session completion remain entirely within VisionKit. No first-shutter completion or single-shot behavior was introduced.

The existing handoff is unchanged: native callback stores `pendingCapture` → camera binding dismisses the cover → `captureDismissed` validates the same recipe/scope → `model.captured` starts deferred page preparation → existing **Scanning text** / **Checking database** / **Creating recipe** stages → populated Review Recipe. OCR/extraction does not start while native capture is active. Sequential disk-backed page processing, ordered review/save, cancellation, explicit extraction retry, Home/account generation checks, partial-save recovery and pending-save guards are retained.

The existing per-capture resource bounds remain 40 pages / 96 MiB prepared storage, with further captures supported. No old 15-recipe session cap or batch-management UI was added. Scan Recipe still reopens capture through the existing support/permission checks; Finish still follows the existing session completion/discard safeguards.

The approved Recipe Review editor, six meal-type bubbles, full-width destination menu, ingredients, directions, source attribution and Recipe V2 integration were not changed. Task-start snapshot `/tmp/homey-ipad-scanner-header-before` confirms only the two camera presentation files and one source check changed; all other **280** snapshotted files are byte-identical, including scanner model/storage, editor, destination component, contracts/services, auth/Home scope, project, Info.plist, entitlements and package pins. Existing working-tree edits were preserved. No iPhone files were modified.

## Tests and builds

All **nine affected executable suites passed**: eight recipe suites totaling **1,174 assertions**, plus the existing Quick Meals/Auto Plan/meal-loading shell suite.

| Recipe suite | Assertions |
| --- | ---: |
| Cookbook meal type/editor/save/reload | 44 |
| Recipe V2 contracts | 81 |
| Save coordinator | 55 |
| Recipe Editor | 85 |
| Continuous scanner/processing/synthetic OCR | 132 |
| Native callback gate/ordered storage/multipage queue | 488 |
| Ingredient normalization/save/reload | 237 |
| Community visibility | 52 |

Commands: `python3 Tests/run-recipe-v2-checks.py <suite.swift>` for the first six suites; `python3 Tests/run-cookbook-ingredient-checks.py`; `python3 Tests/run-community-visibility-checks.py`; `zsh Tests/run-quick-meal-checks.sh`. The native suite includes ordered capture handoff, 60 synthetic page saves across three captures, exact-once completion/cancel/error gates, dismissal-bound processing, retry/skip/scope/cancellation and protected-file cleanup. These tests do not operate the native camera or inspect its controls.

Four source-integration checks pass: `check-visionkit-cookbook-camera.py`, `check-continuous-cookbook-flow.py`, `check-cookbook-review-ui.py`, and `check-final-recipe-readiness.py` (43 assertions). `git diff --check` passes. **Debug and normal Release generic physical iOS-device builds both passed**, with no blocking errors or warnings in the two changed production files. Unrelated existing warnings remain in the build logs. Signed provisioning was not verified.

Builds use `Homey.xcodeproj`, scheme Homey, Debug/Release, `generic/platform=iOS`, external DerivedData `/tmp/homey-ipad-final-build`, existing pinned dependencies, `-disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile`, and `CODE_SIGNING_ALLOWED=NO build`. Version **1.0.0 (14)**, bundle ID `JohnnyLaroco.HomeyiPad`, signing/team and entitlements are unchanged. These are normal builds, not archives.

Logs: `/tmp/homey-ipad-scanner-header-debug.log`, `/tmp/homey-ipad-scanner-header-release.log`, `/tmp/homey-ipad-scanner-header-regression-*.log`. Machine-readable outcomes: `/tmp/homey-ipad-scanner-header-{build,recipe}-results.json`; source/preservation evidence: `/tmp/homey-ipad-scanner-header-preservation.json`.

## Physical iPad acceptance and platform limits

Verify the actual affected iPad/OS shows an immersive camera without Homey chrome; inspect whether the native bar changes under the scoped dark appearance. Confirm native completion/cancel/review/retake/delete are visible, readable, correctly placed and interactive, with no overlap. **White-bar removal and a custom upper-right Done appearance are not claimed.**

Capture 1, 2 and many pages; verify native page order and completion, dismissal before OCR, lookup/extraction stages, automatic Review Recipe, sequential saves, retry/cancel and reopening Scan Recipe. Check all destinations/publication consent, Home/account changes, background/foreground, lock/privacy transitions, final Finish and Meals refresh. Verify portrait, landscape, safe areas, keyboard, VoiceOver/contrast and supported Split View/Stage Manager/window configurations. Confirm camera dismissal returns to the unchanged light Homey setup/processing/review UI.

VisionKit availability depends on supported hardware and OS. The system controls native scanner appearance, supported capture orientations and presentation behavior in multitasking; no app promise is made to force an unsupported window configuration or customize native controls. Existing permission/support failure and page-photo fallback behavior is retained. The unchanged app full-screen configuration may also limit multitasking and should be assessed separately, rather than changed as part of this camera task.

Offline tests verify production state, storage, synthetic OCR and save behavior with doubles, not real native-camera operation or appearance. No simulator runtime, live personal-data query, paid extraction, SQL mutation, Edge deployment, migration, archive, IPA export or upload was performed.
