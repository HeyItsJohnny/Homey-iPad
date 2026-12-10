# Cookbook camera — VisionKit restoration and sequential multipage handoff

Homey-iPad · Homey scheme / target

The Cookbook Scanner again presents Apple's **VNDocumentCameraViewController**. Users can capture, crop, review and retake multiple pages, then finish normally using Apple's control. Homey dismisses that camera once, prepares the pages, and automatically processes/reviews them one at a time. This supersedes the single-shot camera portions of `CookbookSingleShotCameraiPad.md`; the later recipe-review layout and V2 improvements remain.

## Native camera and top-bar findings

The adapter directly presents VisionKit inside the existing full-screen cover. It adds **no Homey navigation-controller wrapper, title bar, circular X, shutter, completion overlay or custom finish button** above the live native camera. Apple owns document edge detection, cropping, orientation correction, native review/retake and normal scan completion.

The public [VisionKit controller reference](https://developer.apple.com/documentation/visionkit/vndocumentcameraviewcontroller), [delegate reference](https://developer.apple.com/documentation/visionkit/vndocumentcameraviewcontrollerdelegate), and installed Xcode SDK headers were inspected. The VisionKit-specific controller interface exposes its delegate and device-support property. No supported documented hook was found to hide/replace its internal top bar, change its finish control to a subtle upper-right checkmark, or remove/restyle its native cancellation control. General UIKit view-controller properties do not provide a reliable contract for those internal controls.

**The requested native top-bar/checkmark appearance cannot be guaranteed through this public interface.** Native controls remain usable and unobstructed, with appearance determined by iPadOS. No private APIs, internal view traversal, KVC, simulated taps, navigation-bar hiding, global appearance override or fragile per-controller appearance hack was added. The app's existing theme/configuration was preserved. Physical testing is still needed to observe the native bar on each supported OS/device/window configuration; removing the app wrapper does not promise removal of Apple's own bar.

The full-screen content is the native controller alone. The existing Homey processing/editor UI appears after it closes, rather than covering native controls. Camera availability and authorization are checked before presentation. Denial provides Settings/photo recovery; restriction and unsupported devices get specific recovery messages. Native cancellation returns to the current book without OCR, lookup or AI. A dismissal with no returned scan also returns safely to the book session. Backgrounding closes an unfinished native camera and ignores its late callbacks.

## Capture result, ordering and automatic handoff

The actual native delegate uses a shared, tested exact-once state gate. Duplicate completion/cancel/error callbacks and dismantled delegates cannot deliver a second result. Successful completion returns a deferred `CookbookCapturedScan` with its page count; it does not decode an array of full-size images or start OCR in the camera callback.

The parent captures the scan/session identity, dismisses the native cover, and invokes the model from the cover's **onDismiss**. Only then does the centered **Preparing pages…** transition consume the native scan. Pages are fetched using `imageOfPage(at:)` in their original zero-based order, one at a time. Native image JPEG encoding stays on MainActor with VisionKit/UIKit objects; ImageIO preparation and file writes run in a cancellation-aware detached worker. A cooperative yield between pages keeps cancellation/UI work eligible. No native object is sent across actors.

Preparation is atomic: all declared pages must validate and prepare before the first is installed as an active recipe. An invalid count, failed page, resource violation, mismatched prepared count, cancellation or storage failure imports none of that capture and removes partial temporary files. The user sees an explicit no-pages-imported recovery message, never an unexplained truncated subset. Source-native images are released after preparation returns, before OCR/lookup/extraction; native camera resources remain owned by VisionKit and its presentation lifecycle.

Each prepared page gets a new UUID and private temporary JPEG. Pending pages retain ordered UUID/file records rather than original images or thumbnails. The first page starts automatically after successful preparation. The one-photo-library recovery alternative remains and uses the same current processing/editor/save pipeline.

## Sequential processing, review and saving

Actual operations retain their exact labels and order:

1. **Scanning text** — accurate local Apple Vision OCR and existing quantity/evidence handling.
2. **Checking database** — scoped Community lookup with the existing page/contract/candidate/active-visible/revision checks.
3. **Creating Recipe** — automatic extraction only after verified miss or explicit candidate rejection.

Database/API errors do not become paid extraction fallbacks. Failed or uncertain paid requests are never automatically replayed; Retry Extraction remains explicit and warns that another request may be incurred. A cancelled operation keeps serialization until it actually returns, blocking overlapping OCR/paid work. Processing retains its centered icon/label, indeterminate indicator, completed-stage markers, accessible labels and Reduce Motion-aware transitions. An optional **Page 2 of 5** caption is an actual page count, not an invented percentage.

Each page opens the existing populated Review Recipe automatically and performs no write until explicit Save. The approved layout is retained: Recipe Title; full-width Cookbook Name; full-width Author; Page # / readonly Cookbook Source; meal-type bubbles; existing destination dropdown; ingredients; numbered directions; Description/Difficulty; Save Recipe. Ingredient normalization, fractions, units, source evidence privacy and authoritative edits are unchanged.

Every page owns an independent draft, OCR/extraction-attempt state and V2 save coordinator/request identity. A successful selected-destination save clears review and enters **advancing**, not an early Recipe Saved screen. The next page starts automatically only after the old editor's real **onDismiss** and only while the app is foreground/current. No camera reopening, Next/Extract button, thumbnail grid, ordering UI, batch manager or second recipe confirmation is required.

The V2 owner remains attached through partial/unknown results. Required destinations cannot be dropped, and Skip, Finish, replacement capture or dismissal cannot bypass an unresolved write. Reconciliation reuses the same request bytes/identity. A definitive conflict remains a reload condition; explicit handling may leave a known confirmed copy, which is described honestly and retained in scoped refresh flags. The next page receives a different owner/request/recipe identity.

Cancelling an unsaved editor **pauses that page** rather than silently dropping it. After its sheet closes, Review Recipe reopens the existing processed draft without another lookup/AI request. Skip Page is explicit and confirmed; failures with pending pages offer retry/Skip instead of replacing the queue. Scan Again is available when it cannot silently replace other pending pages. Exiting with unsaved captured pages requires **Discard Pages and Finish** confirmation. Controlled root dismissal keeps those decisions and refresh callbacks intact.

After all pages are handled and at least one complete recipe save is confirmed, the screen shows **Recipe Saved** with exactly **Scan Recipe** and **Finish** as its primary actions. A small saved/skipped count keeps skipped pages honest. An all-skipped capture returns to the book session without claiming Recipe Saved; a known partial copy is described separately rather than claiming no copy exists.

Scan Recipe keeps the session's title/author, starts a fresh native capture and creates new page/save identities. Finish dismisses the whole scanner and uses the existing scoped Home/Community refresh/navigation path. Community-only saves do not falsely claim Home creation. There is no lifetime recipe-count cap.

## Continuation pages and privacy

Every page is treated as a separate potential recipe; OCR/extractor requests contain only that active page's evidence. No multi-page merging occurs. All pages require explicit review and Save. Obvious “continued”/“continuation” cues add a simple notice in the existing review asking the user to check or skip the page. This is a conservative cue, not a claim of semantic continuation detection in every language or layout. Unconfirmed extraction still fails normally rather than fabricating a complete recipe.

The notice exposes no original OCR text. Raw source_line, alternate measurements and parsing details stay hidden. Native page index is not guessed to be the printed cookbook page. Cookbook attribution, ingredient/step sections, preparation, evidence associations, selected types/destinations and revisions retain their existing draft/V2 semantics. No V2 DTO, extraction request/response contract, database schema, endpoint or Community privacy boundary was changed. No raw scan image is uploaded to Community or the extractor.

## Resource bounds and lifecycle

Bounds apply to **one native capture**, not the cookbook session: **40 pages, 96 MiB of prepared JPEG storage, 2.4 MB per prepared page**, with the existing **20 MiB input**, **2400 px ImageIO longest edge**, and **20,000-character / 64,000-byte OCR** protections. Setup tells users they can start another capture after reviewing a set. Over-budget captures fail explicitly as a whole. The 40-page resource bound follows the inspected iPhone restoration and does not restore the old 15-page batch cap; executable tests scan/save 60 pages across three native captures in the same book session.

The spool is temporary, excluded from backups, directory mode 0700/file mode 0600, and written with complete file protection on iOS. Host tests verify real files/permissions/order/cleanup; iOS data protection itself requires device acceptance. There is no permanent OCR/cache database. A consumed active file is deleted once usable OCR exists; its bounded image data leaves the OCR helper before lookup/extraction. Pending pages stay on disk, and only one page/draft/save owner is active. Skip, final resolution, explicit discard and scope invalidation remove remaining files.

VisionKit owns its originals until all pages have been individually prepared; its public scan object has no per-page release operation. Consequently the app cannot promise a fixed native-camera peak-memory ceiling while the user is still capturing, nor enforce the app's capture budget before native Done. The known app working-set/storage bounds apply at handoff. Real native capture memory, thermal behavior and preparation latency remain physical-device checks.

Home/account generation changes cancel/invalidate work and release queued files; old results cannot open review or refresh another scope. Backgrounding cancels processing without automatic uncertain replay. An already requested save can finish honestly; its next queued page waits for foreground and editor dismissal. Page preparation and each OCR/lookup/extraction stage use the existing 75-second watchdog and cancellation semantics; native capture and system permission prompts remain user-controlled. No automatic continuation/replay after app termination is claimed. Temporary images are not session restoration records; process-termination/orphan-temp cleanup also needs device acceptance.

## Files changed and removed

Production changed/added:

- `Cookbook/CookbookCapture.swift`: existing protected provider-file transfer retained; direct native VisionKit adapter and deferred ordered capture preparation added.
- `Cookbook/CookbookCaptureStorage.swift`: new protected ephemeral spool, page UUID records, capture resource limits, exact-once native callback gate and MainActor deferred source.
- `Cookbook/CookbookScannerModel.swift`: one active scan plus ordered pending files, preparation/advancing/paused states, dismissal/foreground gates, skip/discard safeguards, per-page cleanup and truthful complete/partial counts.
- `Cookbook/CookbookScannerView.swift`: native full-screen presentation, permission/support/error handling, dismissal-bound handoff, minimal page count/recovery, explicit skip/discard and sequential editor dismissal callback.
- `Views/MealEditorView.swift`: optional continuation review notice only; the latest approved review fields, layout and save implementation are retained.

The above paths are relative to `Homey/Features/Meals/`.

Removed after reference inspection: `CookbookCameraModel.swift`, `CookbookCameraSession.swift`, `CookbookCameraView.swift`, and the old single-shot `CookbookCaptureState.swift`. The replacement native gate lives in the new storage file. No AVFoundation session/photo-output wrapper, single-page rejection, custom shutter or automatic-shutter completion dependency remains. AVFoundation remains for supported authorization APIs; unrelated modules were not removed or rewritten.

Tests: obsolete `CookbookCameraChecks.swift` and `check-single-shot-cookbook-camera.py` removed; added `CookbookVisionKitChecks.swift` and `check-visionkit-cookbook-camera.py`. Updated continuous scanner tests for explicit pause/dismiss/discard semantics, the V2 test harness for the new storage/model boundary, and continuous-flow source checks. The existing save double gained a default-off Community-conflict case to test truthful partial-copy recovery. Contract, ingredient, editor, Community, import/copy and feature checks were retained.

## Tests and build handoff

All executable checks are offline with production models/contracts/coordinators and explicit native/backend doubles. Real ImageIO/Vision uses synthetic host images; no camera/app/simulator runtime, personal records, hosted business calls or paid AI were used.

| Check | Evidence |
| --- | --- |
| New VisionKit/queue suite | 488 assertions: native callback gate, real spool files/permissions/order/budgets, 60 sequential page saves, IDs/requests, no early Finish, continuation review, partial/replay/conflict, Skip/pause, background/scope/cancellation and cleanup |
| Continuous scanner suite | 132 assertions, including original real synthetic OCR/raw evidence and automatic lookup/extraction/review behavior |
| Ingredient normalization suite | 236 assertions plus clean-field/privacy checks |
| V2 editor / contract / coordinator | 85 / 81 / 55 assertions |
| Community visibility | 52 assertions plus visibility/read/no-delete wiring |
| Existing feature regressions | All 13 shell suites: auth/passkeys/profile/unlock/invitations, Apple/Google Calendar, Quick Meals/Auto Plan/loading and Trips |
| Native/continuous/review source integration | Native-only public presentation, protected queue and handoff gates; no old camera/batch UI; approved review layout/hidden evidence |
| Final recipe readiness | 43 source assertions |
| `git diff --check` | Passed |

**All 20 executable offline suites passed**, including **1,129 recipe/native assertions** across seven Swift suites. Source/readiness checks passed. Actual results and final source/artifact hashes are recorded in `CookbookVisionKitCameraRestorationiPadResults.json`. Source tests are not proof of native control appearance, crop quality, VoiceOver runtime or peak device memory. Chores has no dedicated offline shell runner here; its source remains unchanged and is included in the whole-app builds. Website import and Community Add to Home/copy/photo retry remain covered by the retained editor/coordinator suites.

Debug and normal Release use Homey / `generic/platform=iOS`, Xcode 27.2 (27B52), pinned packages, external DerivedData and command-line `CODE_SIGNING_ALLOWED=NO`. Logs: `/tmp/homey-ipad-visionkit-debug.log`, `/tmp/homey-ipad-visionkit-release.log`. **Both final builds passed**, with zero blocking errors and zero warnings in the changed/new production files. These are normal build actions only; final outcomes/diagnostics are in the evidence JSON. Signing/team, entitlements, camera purpose strings, bundle ID `JohnnyLaroco.HomeyiPad`, version **1.0.0 (13)** and package pins are preserved from the task-start snapshot. New storage target membership comes from the existing synchronized source group.

## iPhone comparison

The actual restored iPhone native adapter, storage and model were inspected read-only. iPad follows its bare VisionKit presentation, exact-once native delegate, deferred post-dismiss preparation, ordered disk-backed pages and 40-page/96 MiB per-capture safety policy. iPad retains its own ObservableObject/Combine and authentication/Home generation architecture and the latest full-width metadata/bubble/dropdown review.

Intentional differences: iPad stores no thumbnails, uses complete iOS file protection and backup exclusion, automatically advances after confirmed Save plus editor dismissal, and retains paused-page/discard safeguards. The inspected iPhone model had a separate page-decision step; it was not copied because this request explicitly requires automatic next-page processing without another confirmation screen. No iPhone file was modified.

## Physical iPad/TestFlight checks still required

Verify native multi-page edge detection, crop/retake/order, native Done/cancel/error controls and their actual top-bar appearance; no duplicate Homey header; permission denial/restriction/Settings and one-photo fallback; native dismissal/preparation/progress timing; 1/2/20+ page captures and explicit over-budget recovery; low-memory/locked-device/storage-pressure behavior; OCR quality/orientation and evidence handling; continuation-page notices; automatic old-editor dismissal/new-page review; all destinations/authorization/partial-conflict retries; Skip/explicit exit; VoiceOver/Dynamic Type/keyboard/Reduce Motion; Home/account switches, interruptions/backgrounding and final scoped refresh.

Existing unrelated Chores/Trips actor and Calendar/full-screen/AppIntents warnings may remain. Signed provisioning, App Store validation and build-number availability were not checked. For manual Archive, open `Homey.xcodeproj`, select Homey and Any iOS Device (arm64), verify signing/build availability, and personally choose **Product → Archive**.

No Archive, IPA export, upload, App Store Connect/TestFlight operation, SQL/Edge deployment, V1 retirement, data deletion/reset, paid AI test, simulator runtime or unrelated feature change was performed. Existing working-tree edits were preserved.
