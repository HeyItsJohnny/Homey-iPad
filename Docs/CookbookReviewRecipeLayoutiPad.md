# Cookbook Review Recipe — final iPad layout

December 7, 2026 · Homey-iPad · Homey scheme / target

The Cookbook Scanner review now uses this order at every window width:

1. **Recipe Title**.
2. **Cookbook Name** — its own full-width editable, vertically expanding row.
3. **Author** — a separate full-width editable, vertically expanding row immediately below Cookbook Name.
4. **Page #** and read-only **Source: Cookbook** — side by side below Author.
5. **Meal Type** — Breakfast, Lunch and Dinner multi-select bubbles.
6. **Save to** — Home Recipes, Community Recipes, or Home & Community in a native dropdown.
7. **Ingredients** — Name, Quantity, Unit and Add/Remove.
8. **Directions** — sequential editable instructions and Add/Remove.
9. **Other Details** — Description and Difficulty only.
10. **Save Recipe**.

The separate full-width name/author rows implement the user's final correction and supersede the earlier proposed two-column metadata row. Ingredients and Directions now remain in vertical order even on wide iPads. The existing compact sticky Save/Cancel actions remain available; regular-width layouts place them after Other Details.

## Metadata layout and validation

Metadata is directly visible in the title card; there is no cookbook-source disclosure. Cookbook Name and Author use multiline native text fields without a line cap, horizontal shrinking or side-by-side layout. They fill the card width and can grow vertically with long names, Dynamic Type and narrower windows. Existing Homey colors, typography, rounded fields and focus handling are retained.

Page # uses the number keyboard but retains explicit validation rather than converting invalid input into a different number. Blank means no printed page. Zero, negatives, fractions, letters and values beyond the V2 Int32 page bound are rejected. Missing cookbook name/author also show inline validation and disable Save. The existing V2 source validation still independently rejects invalid payloads.

Source is static, accessible **Cookbook** text, with no source-type picker or editable source field. The scanner seeds the review's canonical cookbook source/title/author from the owning scan session. For an eligible candidate from the same book, its optional page/reference URL and valid origin linkage remain available. A candidate with unrelated attribution does not claim an unrelated origin after being attributed to the scanned cookbook. Recipe attribution edits affect that review draft; the session title/author remain unchanged for subsequent scans unless the owning session itself is explicitly updated.

Page # and Source remain in one horizontal row as requested. Source text can wrap at larger accessibility sizes. Name/Author are always separate full-width rows, including landscape. These are source/layout checks rather than a claim of physical-device rendering verification.

## Meal-type bubbles

The review reuses the existing iPad editor's capsule bubble implementation through a shared `mealTypeBubbles` helper. Scanner review supplies exactly **Breakfast, Lunch, Dinner**; the ordinary editor still supplies its full supported set. Selection uses the existing `MealType` array and `toggleMealType` method, supporting any combination and deselection.

Selected bubbles retain Homey's primary fill, white text and border treatment and expose the VoiceOver selected trait. Adaptive grid wrapping and larger accessibility-size minimum widths let bubbles wrap rather than shrink their text. Existing reduced-motion behavior remains. Supplied meal types are preselected, including types from Community cookbook candidates; the candidate mapper now carries those types into the draft. Other already supplied supported types remain in the model, even though the scanner displays only the three requested bubbles. The V2-valid empty default is preserved; no Dinner default or single-choice conversion was introduced.

Tests cover preselection, adding/deselecting/reselecting bubbles, multiple types in V2, save/reload and invalidation of publication acknowledgment after a type change.

## Destination dropdown and confirmation

At task start, this iPad checkout still had destination toggles. The actual existing three-option dropdown was found in iPhone's `SharedImport/Presentation/RecipeDestinationSelector.swift`. The iPad port keeps its native Picker/menu composition, person icon, spacing, rounded surface, subtle outline and three options, mapping its orange accent to the existing iPad Sky & Sand peach token. It introduces no radio-button or switch replacement for scanner review. Ordinary iPad editor destination controls retain their existing implementation.

The dropdown appears exactly once, after Meal Type and before Ingredients. It binds to a computed view-model property that maps all three choices to the existing Home/Community flags. The current Home default, selected destination during review/retry, routing, explicit acknowledgment and retained V2 save owner are preserved. Existing unresolved-write guards still prevent dropping required destinations during a partial/uncertain save.

There is **no Community explanatory paragraph immediately below the selector**. The requested “Community sharing requires confirmation that you're authorized to publish” text was not present in the initial iPad checkout, and it is absent from the new selector. No equivalent always-visible publication explanation was added. Required field/destination error messages remain validation, rather than redundant publication help.

The actual **Share this recipe with Community?** authorization dialog remains unchanged and still appears when required at Save. Removing persistent helper copy does not authorize or automatically publish a recipe.

## Scope and files changed

Production:

- `Homey/Features/Meals/Views/MealEditorView.swift`: approved vertical review hierarchy, full-width wrapping name/author fields, side-by-side Page/Source, read-only source, shared meal bubbles, relocated dropdown, inline source validation and existing save actions.
- `Homey/Features/Meals/Views/RecipeDestinationSelector.swift`: new iPad port of the existing shared iPhone native dropdown presentation.
- `Homey/Features/Meals/Services/MealEditorViewModel.swift`: computed dropdown-to-existing-flags mapping and scanner source-validation message; ordinary source/save behavior is unchanged.
- `Homey/Features/Meals/Cookbook/CookbookScannerModel.swift`: seeds canonical review attribution from the session, preserves matching candidate attribution/lineage, and keeps review edits separate from session metadata. Processing, retries, save owner and Finish behavior remain in place.
- `Homey/Features/Meals/Cookbook/CookbookDraftMapping.swift`: retains supplied Community candidate meal types for preselection.

Tests:

- `Tests/check-cookbook-review-ui.py`: updated meaningful layout assertions for full-width name/author, Page/Source row, exact ordering, dropdown placement/absence of helper copy, readonly source, bubble accessibility and preserved ordinary controls.
- `Tests/RecipeSaveEditorChecks.swift`: new default/three-destination mapping, meal multi-select/save/reload, source-required/page validation and consent-invalidation assertions. Existing partial-save/Community tests now use the actual dropdown mapping.
- `Tests/CookbookScannerChecks.swift`: session-prefilled canonical attribution, safe lineage for re-attributed candidates and retained session metadata after Save/Scan Again.
- `Tests/CookbookIngredientChecks.swift`: actual candidate meal-type mapping and V2 multiple-type retention.
- `Tests/run-recipe-v2-checks.py`: includes the production meal-type toggle method in the offline editor harness.

The changes use the existing async scanner-review mode. Ordinary manual/saved-recipe editing and Website import retain their full controls and destination behavior. No iPad Instagram importer or unrelated Meals navigation was added. Homey Development, SwiftUI Expert and Apple Design guidance informed the work.

## Data preservation and continuous scanning

Ingredient preparation, sections, original quantity/source evidence, private notes and optional state remain on the draft. Review still edits only Name, Quantity and Unit with the existing authoritative edit semantics. It does not reparse ingredients while typing, rendering or saving. No Details, source_line/OCR panel, alternate measurements or extraction diagnostics are shown.

Directions remain an ordered editable list without section/timer/photo controls. Hidden step sections, timer/photo metadata and identity remain in the draft/payload. Display numbers are not inserted into instruction text; the existing ingestion-only ordinal cleanup remains unchanged by this task. Other Details still contains only Description and Difficulty, while hidden cuisine/timing/servings/tags/notes values are preserved.

Recipe V2 contracts, revisions, stable request/recipe IDs, contribution confirmation, Home/account generation guards, cancellation, uncertain-write reconciliation and partial-success recovery are unchanged. Opening review performs no write. Source attribution edits retain the existing explicit reviewed-source semantics and never silently update the book session.

The scanner flow remains **setup → single-shot camera → Scanning text → Checking database → Creating Recipe when needed → Review → explicit Save → Recipe Saved → Scan Recipe or Finish**. No batch grid, count cap, manual scanner recipe entry, manual extraction, camera Done step, extra review screen or new import route was introduced. Finish still refreshes the appropriate scoped Home/Community recipe surfaces.

## iPhone parity

Read-only references inspected include the current `RecipeEditorView.swift`, `RecipeSourceMetadataFields.swift`, shared `RecipeDestinationSelector.swift`, and shared editor presentation helpers. At inspection, iPhone had the shared three-option native selector but its Cookbook layout still placed it before source metadata and did not yet contain the final requested metadata/bubble hierarchy. The explicit approved order and final name/author correction therefore govern this iPad implementation.

iPad uses its existing meal bubble style rather than adopting iPhone's currently menu-based ordinary meal-type selector, and ports only the standalone dropdown presentation, not iPhone Instagram import behavior. The final name/author rows, readonly Cookbook source and three bubbles match the user's requirements while preserving the iPad state architecture. No iPhone file was written. Reconcile against the completed iPhone layout after that parallel implementation settles if it differs from the inspected source.

## Tests and builds

Offline tests use production model/contract/coordinator code with synthetic backend/camera boundaries. ImageIO/Vision runs only on synthetic host images. No app/camera/simulator runtime, personal recipe write, hosted business RPC or paid AI call is claimed.

| Check | Final evidence |
| --- | --- |
| Editor suite | 85 assertions, including defaults, three destination modes, multi-type save/reload, page/source validation, privacy and consent/partial retry |
| Scanner suite | 132 assertions, including source/session metadata, continuous transitions, automatic processing, 20 sequential recipes and V2 retry/scope behavior |
| Ingredient suite | 236 assertions plus compact-field/privacy checks, including Community type preselection |
| Camera suite | 75 assertions |
| Recipe V2 contract / coordinator | 81 / 55 assertions |
| Community visibility | 52 assertions plus read/visibility/no-delete wiring |
| Existing feature regressions | All 13 shell suites: auth/passkeys/profile/unlock/invitations, Apple/Google Calendar, Quick Meals/Auto Plan/loading and Trips |
| Review/continuous/single-shot source checks | Required layout and workflow integration assertions |
| Final recipe readiness | 43 source assertions |
| `git diff --check` | Passed |

**All 20 offline executable suites passed**, including **716 recipe/camera assertions** across seven Swift suites. Source integration and readiness checks passed. Final results, source hashes, build diagnostics and artifact configuration are recorded in `CookbookReviewRecipeLayoutiPadResults.json`. Source checks do not replace physical layout/accessibility acceptance. Existing Website import, Community Add to Home/copy/photo retry and Home/account cancellation checks remain covered.

Build validation uses **Homey / generic/platform=iOS**, Debug and normal Release, Xcode 27.2 (27B52), existing pinned packages, external DerivedData and command-line `CODE_SIGNING_ALLOWED=NO`. Logs: `/tmp/homey-ipad-layout-debug.log` and `/tmp/homey-ipad-layout-release.log`. These are normal build actions only. **Debug and Release both passed**, with zero blocking compiler errors and zero warnings in the five changed/new production files. Final outcomes are recorded in the evidence JSON.

Signing/team, entitlements, bundle ID `JohnnyLaroco.HomeyiPad`, version **1.0.0 (13)**, camera privacy purpose, package pins and V2 availability are preserved from the task-start snapshot. New selector target membership is provided by the project's existing synchronized source group. Supabase Swift remains 2.53.0 and Google Sign-In 10.1.0. No dependency, backend contract or project-setting change was made.

## Remaining physical/TestFlight validation

Check on actual iPads: long cookbook names/authors wrapping and expansion at all Dynamic Type sizes; Page/Source remaining side by side; portrait/landscape/narrow-window reading order; bubble wrapping/multi-selection/VoiceOver selected state; native dropdown appearance and keyboard control; required metadata/optional page errors; preserved authorization popup; actual Home/Community/both saves and partial/conflict retries; camera-to-review-to-success timing; Home/account changes and Finish refresh.

Existing unrelated Chores/Trips actor and Calendar/full-screen/AppIntents warnings may remain. Signed provisioning, App Store validation and build-number availability have not been checked. Open `Homey.xcodeproj`, select Homey and Any iOS Device (arm64), verify signing/build availability, then manually choose **Product → Archive** when ready.

No Archive, IPA export, upload, App Store Connect operation, SQL/Edge change, hosted V1 retirement, data reset, paid AI test or simulator runtime was performed. Existing working-tree changes were preserved.
