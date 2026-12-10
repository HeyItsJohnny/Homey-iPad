# Single-shot cookbook camera — iPad implementation and handoff

December 7, 2026 · Homey-iPad · Homey scheme and target

The scanner now uses **AVFoundation** for a true single-shot camera. The shutter is the completion action:

**Cookbook Title + Author → Scan Recipe → full-screen camera → one shutter tap → automatic camera dismissal → Scanning text → Checking database → Creating Recipe when needed → existing Recipe Editor → explicit Save → Recipe Saved → Scan Recipe or Finish.**

There is no Done, Use Photo, capture review, Continue or Extract action, and no recipe-count cap. This report supersedes the native document-camera capture notes in `CookbookContinuousScanneriPad.md`; the continuous processing/editor/V2 save behavior remains in place.

## Framework decision and camera UI

Apple's public [VisionKit document-camera delegate](https://developer.apple.com/documentation/visionkit/vndocumentcameraviewcontrollerdelegate) reports a completed scan, cancellation or failure. The documented controller interface provides no first-page capture callback or programmatic finish operation. Its user-driven completion cannot provide this task's shutter-only behavior, so the old adapter was removed rather than manipulating VisionKit controls. No private API, simulated button tap, accessibility automation or view-hierarchy inspection is used.

The replacement uses `AVCaptureSession`, `AVCapturePhotoOutput`, `AVCaptureVideoPreviewLayer` and a small SwiftUI `UIViewRepresentable` preview. Apple's [AVCam guidance](https://developer.apple.com/documentation/avfoundation/avcam-building-a-camera-app) and [rotation-coordinator guidance](https://developer.apple.com/documentation/avfoundation/supporting-device-rotation-in-your-camera-app) informed the implementation; signatures were also compiled against the installed Xcode SDK.

The preview fills the camera presentation edge to edge, including safe areas. There is no NavigationStack, Homey header, white navigation bar, Done control, X button or decorative viewfinder panel in the camera. The status bar is hidden during capture. Controls use white content with small translucent black backplates; there is no opaque top overlay. A 78 pt shutter sits at the bottom center. Cancel is at the top leading edge before capture, and a 48 pt flash control appears only for a supported flash. Shutter and cancellation are disabled during photo capture/preparation.

The preview alone ignores safe areas; controls retain safe-area layout with 24 pt padding in portrait and landscape. Cancel uses Dynamic Type, buttons have VoiceOver labels, the shutter explains automatic processing and supports Space on an attached keyboard. There is no custom motion or animated flash, so capture adds no Reduce Motion dependency. Existing staged processing still respects Reduce Motion. Camera controls follow native camera conventions while the surrounding scanner/editor retain Homey's existing theme.

Homey Development, SwiftUI Expert, Apple Design and Supabase skills were applied. The design reference was [UI by Made Good Designs](https://madegooddesigns.com/inspiration/ui/product-scan-camera-mobile-minimal-fee0aded5d50); its manual-entry/history/mode controls were omitted to keep this camera focused on one recipe page. Apple Design references used include `going-full-screen.md` › Best practices, `layout.md` › Adaptability, `buttons.md` › Best practices, and `accessibility.md` › Vision. Visual/device accessibility acceptance remains separate from source checks.

## Single-shot completion and processing transition

`CookbookCameraModel` owns observable UI state, permission handling and the shutter gate on MainActor. Only ready state accepts the shutter; the first tap changes state immediately before asking the driver for one photo. The driver independently gates the photo request on its serial queue and uses the native photo request ID to reject duplicate or unrelated delegate callbacks.

The shared-style `CookbookCaptureState` gate is taken from the inspected iPhone implementation. Both bounded image preparation and a successful final capture callback are required before delivering an image, in either callback order. Failure, cancellation, duplicate callbacks and late callbacks cannot deliver a second result. A missing, invalid or oversized image is a failure and never starts OCR.

The camera session is stopped and its inputs/outputs/observers released before successful image delivery. The parent stores only the bounded prepared image and its current scan ID, dismisses the full-screen cover, and calls `model.captured` from the cover's **onDismiss**. OCR and lookup are therefore not started behind the live camera. The existing model automatically progresses through its three actual processing stages and presents its populated editor without an intermediate review card.

The cover is keyed by scan ID. Both the camera completion and the dismissal handoff verify that ID against the current scanner state. Home/account changes clear pending images, invalidate the scanner generation and close the camera. Old callbacks cannot process a page in a different Home or reopen a camera/editor. Opening the editor does not persist anything; explicit user Save remains the only write boundary.

## Permissions, hardware and image quality

Permission is requested only after Scan Recipe presents the camera. Authorized, not-yet-determined, denied and restricted states are handled separately. Denial returns to recovery with **Open Settings** and the existing **Choose Page Photo** alternative. Restricted/unavailable hardware returns a concise recovery message and photo import. A later permission grant after cancellation/backgrounding cannot restart the old capture.

Discovery prefers an available rear wide-angle camera, then another discovered built-in or external camera. It does not assume every iPad has a rear camera or flash. Configuration verifies the input/output, photo preset, supported dimensions and JPEG codec. Continuous autofocus, exposure and white balance are enabled only when supported. Flash is opt-in and requested only when the output supports it; unsupported flash controls are hidden.

Still capture prioritizes quality. The driver chooses the largest supported dimension at or below 12.5 MP, or the smallest available supported dimension if none meets that bound. This avoids unnecessary 48 MP intermediates before OCR downsampling. The original photo file is never decoded into UIImage or displayed in a second confirmation screen.

`AVCaptureDevice.RotationCoordinator` supplies distinct preview/capture angles, including landscape. KVO updates are applied on MainActor to the preview; the capture angle is sent as an immutable value to the serial photo queue and applied only when supported. Automatic mirroring is disabled for the captured document. AVFoundation's photo orientation metadata goes through the unchanged ImageIO transform, which bakes orientation into upright JPEG pixels for Vision. The preview uses aspect fill; the original still is not cropped to that preview.

The existing image pipeline is unchanged: maximum input 20 MiB, ImageIO downsampling to a 2400 px longest edge, bounded prepared JPEG at 2.4 MB, OCR limits of 20,000 characters/64,000 bytes, accurate Vision OCR with rotation recovery, original amounts and private evidence validation. Provider-file import still enforces file-size limits and protected temporary-file cleanup. The capture path creates no persistent photo file and uploads no raw camera image to Community or the extractor. Raw photo bytes are released after preparation; only one bounded image remains until usable OCR releases it. OCR evidence remains hidden in all recipe UI.

## Camera resource lifecycle and interruption

One dedicated serial capture queue handles configuration, photo requests, callback state, image preparation and teardown. `startRunning` and `stopRunning` never run on MainActor. The queue is shared across this feature's camera instances, so old teardown is serialized before a new session starts. Each presentation configures once. UI state and preview/KVO ownership stay on MainActor. The explicitly Sendable driver confines its mutable AVFoundation state to that queue; delegate objects are not moved into dispatch closures, only immutable IDs/data/error flags.

Session interruptions, runtime errors and device disconnection produce a closed, retryable recovery state. Backgrounding closes capture and preserves cookbook metadata. Foregrounding never resumes an old camera or repeats a photo automatically; the user can choose Scan Again. A 25-second deadline bounds startup and capture/preparation waits, returning recovery without fabricated success. System permission prompts remain under the user's control.

Cancel before capture returns to the current cookbook without OCR, lookup or AI. The model invalidates its generation and stops the driver on dismissal. Teardown cancels observers, stops the session, removes inputs/outputs and releases prepared image/callback state. Preview dismantling removes rotation observations and detaches its session. Repeated teardown calls are harmless. In-flight synchronous AVFoundation/ImageIO work completes on its queue; late results are ignored after UI invalidation.

## Existing processing, saving and continuous scanning

The processing labels remain exactly **Scanning text**, **Checking database**, and **Creating Recipe**. Lookup errors never become paid extraction fallbacks, and uncertain extraction is never replayed automatically. Strong eligible Community reuse, ambiguous choice, extraction validation and normalization are unchanged.

The existing V2 coordinator still owns stable recipe/request identity, revisions, idempotent retry, Home/account validation, contribution acknowledgment, conflicts and partial success. Home-only, Community-only and both destinations remain available. Recipe Saved is shown only after required destinations are confirmed. The success screen still offers exactly **Scan Recipe** and **Finish**. Scan Recipe retains title/author and creates a fresh scan and camera identity. Finish returns to existing Recipes and refreshes the scoped Home/Community surfaces without claiming a Home save for Community-only success.

No backend caller, extraction DTO, Recipe V2 contract, normalization rule, editor save path, visibility behavior or unrelated Homey feature was changed by this task.

## Files changed and obsolete code removed

Production files under `Homey/Features/Meals/Cookbook/`:

- `CookbookCapture.swift`: retains protected one-photo provider transfer; removes the VisionKit document-camera representable, delegate and multi-page rejection/completion dependency.
- `CookbookCameraModel.swift`: new MainActor permission/presentation state, shutter gate, deadline, cancellation and completion owner; injectable hardware boundary for offline tests.
- `CookbookCaptureState.swift`: new queue-owned photo callback gate, aligned with the read-only iPhone reference.
- `CookbookCameraSession.swift`: new serialized native photo driver, hardware configuration, bounded preparation, interruptions/cleanup and rotation-aware preview view.
- `CookbookCameraView.swift`: new full-screen camera, minimal controls and supported preview bridge.
- `CookbookScannerView.swift`: replaces the old presentation, keys it by scan identity, adds denied-permission Settings recovery and preserves the dismissal-before-OCR handoff.

Tests: added `Tests/CookbookCameraChecks.swift` and `Tests/check-single-shot-cookbook-camera.py`; extended `Tests/run-recipe-v2-checks.py` to execute production camera/state models with offline doubles; updated `Tests/check-continuous-cookbook-flow.py` to check the new camera boundary. No obsolete VisionKit camera remains reachable in this scanner; Apple Vision OCR remains active.

## Automated validation and build results

The tests use production state/model/contract/coordinator code with offline camera/backend doubles and synthetic images. They do not open the app/camera, run a simulator, call hosted business RPCs or invoke paid AI. Source checks cover presentation wiring and capability/lifecycle API usage; they do not prove rendered layout, real camera support or accessibility runtime.

| Check | Result |
| --- | --- |
| New camera suite | 75 assertions: permission states, callback orders, duplicate shutter/delegates, valid/invalid image completion, flash gating, capture-angle forwarding, cancellation, interruption, startup/photo timeout, stale scope, automatic processing and explicit V2 saving |
| Continuous scanner suite | 127 assertions, including ordered OCR/lookup/extraction, Community match/ambiguity, no premature writes, retries/partial success, 20 sequential recipes and fresh identities |
| Ingredient normalization suite | 229 assertions plus clean-field/evidence privacy checks |
| Recipe V2 contract / coordinator / editor suites | 81 / 55 / 33 assertions |
| Community visibility suite | 52 assertions plus read/visibility/no-delete wiring |
| All 13 existing shell feature regression suites | Passed; auth/passkeys/profile/unlock/invitations, Apple/Google Calendar, Quick Meals/Auto Plan/loading and Trips |
| Single-shot and continuous-flow source integration checks | Passed |
| Final recipe readiness check | 43 source assertions passed |
| `git diff --check` | Passed |

Total: **20 executable offline suites**, including **652 recipe/camera assertions** across seven Swift suites, plus the source integration checks. Existing Website import and Community Add to Home/copy/photo-retry checks remain in the editor/coordinator suites. Chores has no separate offline shell runner in this checkout; its source is unchanged and remains included in both whole-app builds.

**Final Debug and normal Release builds both passed**, with zero blocking compiler errors and zero cookbook camera-code warnings. Results and final source hashes are recorded in `CookbookSingleShotCameraiPadResults.json`. Builds use `generic/platform=iOS`, Homey scheme/target, Xcode 27.2 (27B52), existing package pins, external DerivedData and command-line `CODE_SIGNING_ALLOWED=NO`. Build logs are `/tmp/homey-ipad-single-shot-debug.log` and `/tmp/homey-ipad-single-shot-release.log`. These are normal build actions only.

The project uses synchronized source membership; the new Swift files are included without a project-setting change. Camera purpose strings remain present and unchanged in the source/generated app configuration. Bundle ID `JohnnyLaroco.HomeyiPad`, version **1.0.0 (13)**, iPad family 2, iOS 27.0 target minimum, automatic signing/team JA38J3EZWJ, entitlements and resolved package versions are preserved from the task-start snapshot. Supabase Swift remains 2.53.0 and Google Sign-In 10.1.0.

## iPhone parity

The iPhone single-shot implementation became available during this task and was inspected read-only after the initial VisionKit inspection. iPad uses the same AVFoundation single-shot/preview approach, queue-owned capture completion policy, one-shot presentation guard, shutter-only completion, dark immersive camera, native quality settings and automatic scanner handoff. `CookbookCaptureState.swift` matches the inspected iPhone reference exactly at handoff.

Deliberate iPad differences: RotationCoordinator-based portrait/landscape support instead of a fixed portrait angle; rear-preferred discovery with other built-in/external camera fallback; a shared serial camera queue; separate testable permission/UI ownership; explicit denial Settings recovery; a 25-second MainActor startup/capture deadline; supported forced-flash on/off instead of auto-flash; and bounded supported still dimensions before unchanged ImageIO downsampling. Cancel is a text control rather than a chevron Back control. The live preview remains behind a small preparing indicator instead of a full black busy panel. These support this request's iPad hardware, orientation, memory and minimal-overlay requirements. No iPhone files were written.

## Physical acceptance and manual Archive

Physical iPad/TestFlight acceptance remains pending:

- Real camera discovery, permission prompts/denied/restricted Settings recovery, and one-photo library fallback.
- Exactly one shutter capture and immediate automatic closing, with no blank/flickering or overlapping presentation; automatic populated-editor handoff after real OCR/lookup/extraction.
- Portrait/landscape/flat-on-table preview and still orientation, rear/front/external camera behavior, focus/exposure and flash availability under actual hardware/lighting.
- Actual cookbook OCR quality, perspective/glare, capture latency and peak memory on supported iPads. AVFoundation still capture has no automatic VisionKit perspective-cropping UI.
- VoiceOver focus/announcements, Dynamic Type, Reduce Motion, keyboard shutter, safe-area placement and bright/dark background control visibility.
- Backgrounding, system interruptions, disconnection, resource release/green camera indicator, repeated scanning, Home/account changes during capture, and suppression of late photo callbacks.
- Real Community match/AI miss, review corrections, all save destinations, explicit consent, partial/conflict recovery and Finish refresh/navigation.

There are no blocking compiler errors or cookbook camera-code warnings in either final build; final results are captured in the evidence JSON. Existing unrelated Chores/Trips actor-isolation and Calendar/full-screen/AppIntents warnings remain outside this task. Signed provisioning, App Store validation and availability of build 13 have not been checked.

For manual Archive, open `Homey.xcodeproj`, select Homey and Any iOS Device (arm64), verify the existing signing and build-number availability, then choose **Product → Archive** yourself. No .xcarchive, IPA, signing change, upload, App Store Connect/TestFlight operation, SQL/Edge deployment, V1 deletion, data reset or paid AI test was performed.
