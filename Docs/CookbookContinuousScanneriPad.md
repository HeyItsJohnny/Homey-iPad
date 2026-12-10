# Continuous cookbook scanner — iPad implementation and handoff

December 7, 2026 · Homey scheme / Homey target · Homey-iPad only

The batch scanner has been replaced with one active recipe at a time:

**Cookbook Title + Author → Scan Recipe → Scanning text → Checking database → Creating Recipe when needed → populated Recipe Editor → explicit Save → Recipe Saved → Scan Recipe or Finish.**

There is no recipe-count cap, page grid, manual-entry route, queued review cards, manual initial extraction button, or app-level second image confirmation. Native document-camera capture/finish controls remain. Camera capture and optional recovery photo import each accept one recipe page. The existing normal manual Add Recipe flow elsewhere in Meals is unchanged.

Original OCR, `source_line`, alternate-measurement evidence and technical parsing reasons remain internal. The current ingredient normalization, plain fractions, persistent editor labels, optional preparation/sections, simple “Check this ingredient” cues, attribution editing and private/public separation remain intact.

## Architecture and state progression

`CookbookScannerModel` retains one scan, one review presentation, one save coordinator, bounded candidates and scoped refresh flags. It uses the existing ObservableObject/Combine and RecipeSaveContext patterns. Completed recipes do not accumulate in memory. The cookbook metadata survives scanning again; each new scan gets a fresh page identity and a new save owner/recipe identity when saved.

| State | Behavior |
| --- | --- |
| Setup / ready | Required title and author; Scan Recipe immediately requests native capture |
| Camera | Availability/permission checks; cancel returns to the same cookbook without OCR or paid work |
| Scanning text | Accurate local Vision OCR, original evidence and normalized local lookup descriptors; empty/low-confidence failures remain failures |
| Checking database | Scoped lookup with page/status validation; shared service still validates contract marker/candidate bounds; candidate reload validates active/visible status and actual revision |
| Candidate choice | One eligible strong candidate can open review automatically; ambiguous results offer a small choice list; explicit rejection resumes automatic creation |
| Creating Recipe | A verified miss or explicit candidate rejection automatically invokes the existing extractor once |
| Review / saving | Existing draft editor opens automatically. Only explicit Save invokes V2. Selected destinations and publication consent remain user choices |
| Saved | Shown only after all selected destinations are confirmed; exactly Scan Recipe and Finish choices |
| Failure / cancellation | Honest retry/scan/cancel recovery. Extraction retries require a separate explicit action |

The processing screen is vertically centered and has a central stage icon and label, indeterminate progress, completed-stage indicators, accessibility labels and Reduce Motion-aware native transitions. The exact processing labels are **Scanning text**, **Checking database**, and **Creating Recipe**. There are no invented percentages. A strong Community match skips the unnecessary AI stage rather than pretending to run it.

OCR confidence is retained for retried database checks. Database errors, malformed/wrong-page responses and stale candidate errors are not misses and never silently fall through to paid extraction. Local and returned-candidate review flags prevent automatic strong reuse where evidence is uncertain.

## Extraction, memory and cancellation

The shared endpoint remains `homey-cookbook-extractor` and V2 recipe JSON remains schema_version 1. Request/response DTO declarations, source-evidence checks, raw quantity validation, normalization and deployed SQL are unchanged. No backend implementation was added, deployed or redeployed.

Initial extraction is automatic after a verified miss; the setup explains that AI may be used. A failed or cancelled potentially paid attempt is never automatically replayed. Recovery exposes **Retry Extraction**, **Scan Again**, and **Cancel** as applicable. A new extraction attempt warns that it may incur another request. An uncertain response cannot fabricate a ready recipe.

Each processing stage has a 75-second deadline that returns to an honest recovery state without automatically retrying. Only one processing operation runs per model. Cancellation invalidates its generation and cancels its task, while the serialization guard remains held until the old operation actually returns. Repeated scan taps, concurrent extraction requests, stale editor presentations and late responses are rejected. Backgrounding cancels processing without auto-resuming paid work. A save already in flight retains its owner and uncertainty state; backgrounding does not manufacture a failure or success.

Per-file input limits, downsampling, the processed 2.4 MB image bound, OCR text bounds, bounded lookup/extraction contracts and protected temporary-file cleanup remain. The original full image is released after usable OCR; OCR is cleared after confirmed save, and all active scan state is cleared before the next scan or Finish. Session storage does not grow with recipe count. No raw scan is uploaded to Community. Real native-camera transient memory and latency still need physical-device acceptance.

## Existing editor and V2 saving

`MealEditorView` extends its existing draft-review integration with an asynchronous explicit-save callback. Opening it populates the reviewed draft without constructing a persistence request. It retains the responsive iPad fields, keyboard behavior, ingredient sheet, attribution and optional printed page editing. Scanner review offers actual **Save Recipe**, not an intermediate “Use reviewed recipe” card. Scanner review does not offer photo attachment or Home draft-save controls, so scan evidence is not silently treated as a recipe photo; ordinary editor photo/draft workflows elsewhere are preserved.

The scanner owns `HomeyRecipeSaveCoordinator` across retries. Home-only, Community-only and Home + Community are supported. A Community destination requires acknowledgment of the exact reviewed draft; edits invalidate the earlier acknowledgment. No automatic publication occurs.

Stable meal/request identities, expected and returned revisions, frozen uncertain writes, SQLSTATE 40001 handling, scope validation, cancellation and independently confirmed destinations remain in the existing coordinator. Partial or unknown saves keep the editor open. Required outstanding destinations cannot be dropped by switching destinations or closing the review. Retrying uses the retained owner and reconciles its existing request rather than creating another recipe.

The coordinator now exposes its existing conflict flag as a read-only `requiresReload` property. A definitive conflict never shows Recipe Saved and can be cancelled for reload; it is distinguished from an uncertain write that must remain protected. Existing save semantics and RPC payloads are unchanged.

After all selected destinations are confirmed, the editor closes and the success screen appears. Community-only success does not claim a Home recipe was created. Scan Recipe clears completed scan/owner state, retains the book and immediately reopens capture. An executable test scans/saves 20 sequential recipes, beyond the former cap, with 20 unique identities and no retained queue.

## Finish, navigation and scoped refresh

Finish returns `CookbookSessionChanges` containing the captured scope and only Home/Community change flags. The normal Recipes screen validates the current context against that scope before reloading its Home and/or Community view models. Community-only saves select Community; Home saves select Recipes. Existing navigation paths and selected Home are preserved.

If launched from the Meals planner menu, Finish first dismisses the scanner and opens the existing Recipes experience after dismissal; Community-only sessions open its Community tab. A regular Recipe Library menu action still opens the Home Recipes tab. There is no new dashboard navigation root. Fresh view-model loading and explicit scoped refresh make saved recipes available without leaving/reentering Meals.

Home/account generation changes invalidate the scan and owner and dismiss the scanner. Late lookup/extraction/save results cannot open an editor, report success or trigger refresh in the new context. No automatic replay or session restoration after process termination is claimed; after an uncertain terminated save, inspect the appropriate recipe surface before deliberately starting a new scan.

## Files changed and dead code removed

Production paths relative to `Homey/Features/Meals/`:

- `Cookbook/CookbookScannerModel.swift`: replaced batch/page dictionaries and queue with a one-active-recipe state machine.
- `Cookbook/CookbookScannerView.swift`: replaced cards/grid/setup-actions with setup, central processing, candidate choice, automatic editor and success/recovery screens.
- `Cookbook/CookbookCapture.swift`: single-page native-camera result; protected bounded photo transfer remains shared.
- `Cookbook/CookbookOCR.swift`: shared OCR/rotation behavior retained; unused batch-thumbnail generation removed.
- `Cookbook/CookbookContracts.swift`: recovery messages no longer suggest removed manual-review actions; wire declarations and validation are unchanged.
- `Views/MealEditorView.swift`: asynchronous draft-review Save, explicit contribution acknowledgment, duplicate-save and unresolved-close guards.
- `Services/MealEditorViewModel.swift`: reviewed-snapshot acknowledgment helper reused by scanner review.
- `Services/RecipeSaveCoordinator.swift`: read-only existing conflict/reload state.
- `Views/MealsView.swift`, `Views/MealsHomeHubView.swift`: scoped Finish refresh and existing Recipes/Community return destinations.

Removed batch count restrictions, ordering/removal/skip/replacement queues, thumbnails/grid presentation, multi-page review progress, batch-wide actions, manual initial extraction and local/manual recipe fallback. Shared Vision/ImageIO, normalization, candidate mapping, protected file transfer, extractor contracts, V2 saves, Community visibility and unrelated Meals/manual workflows remain.

`Tests/CookbookScannerChecks.swift` now tests the continuous flow; obsolete batch-only assertions were replaced rather than retained behind compatibility shims. Its real image/OCR and raw response/evidence/privacy contract checks remain. Added `Tests/check-continuous-cookbook-flow.py`; updated existing static readiness/normalization checks and editor consent coverage for the new boundaries.

## Tests and build evidence

All tests are offline, using actual production state/model/DTO/editor/coordinator code with explicit backend doubles. Real ImageIO/Vision runs only on synthetic images on the host; no app/camera/simulator runtime, hosted recipe writes or paid provider calls occur.

| Check | Result |
| --- | --- |
| V2 runner: `CookbookScannerChecks.swift` | 127 continuous state/operation/order/lookup/extraction/review/save/loop/cancel/scope/privacy/image/OCR assertions |
| V2 runner: `RecipeSaveEditorChecks.swift` | 33 editor/import/reload/consent/partial-save assertions |
| `Tests/run-cookbook-ingredient-checks.py` | 229 normalization/evidence/edit/save/reload assertions plus clean-field UI checks |
| V2 contract / coordinator suites | 81 / 55 assertions |
| Community visibility suite | 52 assertions plus creator/visibility/read wiring checks |
| `Tests/check-continuous-cookbook-flow.py` | Automatic capture/editor/save/success/Finish refresh, no batch/manual controls, hidden evidence and lifecycle wiring |
| `Tests/check-final-recipe-readiness.py` | 43 V2/privacy/configuration assertions |
| All 13 existing shell feature regression runners | Passed: authentication/passkeys/profile/unlock/invitation, Apple/Google Calendar, Quick Meals/Auto Plan/loading and Trips |
| `git diff --check` | Passed |

Coverage includes missing book fields, immediate capture request and cancellation, duplicate taps, automatic stage order, a true miss, strong and ambiguous candidates, candidate review, lookup failures and wrong IDs, extraction failure and explicit retry, stage deadlines, replacing an ambiguous scan, a cancelled backend that returns late, review-without-write, normalized fields/attribution, explicit consent, Community-only refresh flags, partial destination replay, request-byte equality, more than 15 sequential scans, fresh IDs, Finish, definitive conflicts, and scope invalidation during lookup and save. Existing Website import and Community Add to Home/photo retry behavior remains covered by the editor/coordinator suites.

Normal **Debug** and optimized **Release** builds use scheme/target Homey and `generic/platform=iOS`, Xcode 27.2 (27B52), current package pins, external DerivedData and command-line `CODE_SIGNING_ALLOWED=NO`. These are **build** actions only, not Archive. Logs: `/tmp/homey-ipad-continuous-debug.log` and `/tmp/homey-ipad-continuous-release.log`. Final results, hashes and artifact configuration are recorded in `CookbookContinuousScanneriPadResults.json`.

Project signing, entitlements, package pins and existing version/build are preserved: `JohnnyLaroco.HomeyiPad`, **1.0.0 (12)**, iPad family 2, iOS 27.0 target minimum, Automatic signing/team JA38J3EZWJ. No new dependency or secret was added. Existing unrelated compiler warnings remain; signed provisioning, App Store validation and build-number availability were not checked.

## iPhone comparison and physical acceptance

The iPhone continuous scanner became available during implementation and its actual model, view and capture code were inspected read-only. iPad follows its exact three processing labels, capture-dismissal handoff, automatic lookup/extraction/editor progression, single-candidate automatic reuse rule, minimal ambiguous choice and two-action success screen. Shared extraction/V2 contracts remain compatible. No iPhone file was modified.

Platform differences are intentional: iPad retains the required single-photo recovery, existing responsive editor, and scoped refresh through its existing Recipes/planner navigation. Its 75-second per-stage deadline cancels processing but retains serialization until the cancelled operation returns, preventing overlap with a potentially paid request. iPad keeps an unresolved save in the existing editor with the same coordinator; uncertain or partial writes prevent dismissal and destination dropping, while definitive reload conflicts can be cancelled. The coordinator reconciles frozen uncertain requests before applying edits. iPhone currently models a separate partial-save screen and frozen editor submission. No alternate backend or contract was introduced.

Homey Development, SwiftUI Expert, Apple Design and Supabase guidance informed the work. Native Homey UI tokens and accessibility/progress patterns were retained. A [Made Good Designs scanner reference](https://madegooddesigns.com/inspiration/ui/product-scan-camera-web-minimal-409d9f3196a0) was consulted; its manual-entry/recent-history controls were not adopted because this task removes those scanner concepts.

Still pending on a physical iPad/TestFlight: camera permission/support and native single-page finishing, photo recovery, actual cookbook OCR quality/latency/memory, staged VoiceOver announcements and Reduce Motion, automatic sheet presentation/dismissal timing, external-keyboard/Dynamic Type/narrow-window editing, actual extraction, cross-device matching, Home/Community saves and partial/conflict recovery, background interruption, Home/account switching and Finish refresh/navigation.

For manual Archive, open `Homey.xcodeproj`, select Homey and Any iOS Device (arm64), confirm the existing signing configuration and that build 12 is unused, then personally choose Product → Archive and perform Organizer distribution. No .xcarchive, IPA, upload, TestFlight change, SQL/Edge deployment, V1 SQL retirement or data reset was performed here.
