# Cookbook Review Recipe UI simplification — iPad

December 7, 2026 · Homey-iPad · Homey scheme / target

Cookbook Scanner now opens a focused **Review Recipe** editor:

**Recipe Title → Ingredients → Directions → Other Details (Description and Difficulty) → Save Recipe.**

Cookbook attribution remains editable in a **Cookbook Source** disclosure in the title card. Save destinations remain explicit. The changes apply only when the editor receives the scanner's asynchronous `draftReviewSave` callback; having a cookbook source alone does not enable compact review. Ordinary saved-recipe editing, manual creation, Website import and the older draft-only completion route keep their existing full editor.

## UI changes

Ingredients are editable inline with **Ingredient Name, Quantity, Unit, and Remove ingredient**. Add Ingredient remains available. The scanner no longer shows the ingredient Details disclosure, preparation/section/private-note/optional controls, section grouping headings, Add Section, action menus, duplicate/move controls or the ingredient edit sheet. Normal ingredient editing retains its advanced controls. Wrapping names, editable plain-text quantities, unit spelling, persistent labels, normal keyboards and accessibility-aware quantity/unit stacking remain.

Directions are an editable numbered list. Numbers come from the current array order, beginning at 1; the editor never prepends them to instruction text. Add Step and Remove step remain. Section names/fields, timers, step photos, action menus, drag handles and the direction edit sheet are absent from scanner review. Existing cookbook ingestion removes printed ordinals and duplicate source section labels before review; this task does not run that normalization again while rendering, typing or saving. Direction edits bind directly to the existing instruction text.

Other Details contains **only Description and Difficulty**. Cuisine, tags, meal types, prep/cook times, servings, family notes and photos are omitted from scanner review. Their existing values are retained internally. The ordinary editor still offers these controls, including its advanced step and ingredient sheets.

The title says Review Recipe rather than Create Meal. The scanner no longer shows unrelated section-jump buttons such as Photos, Notes or Nutrition. Source attribution is separate from Other Details: cookbook title, author and optional printed page remain available without exposing raw OCR. Non-cookbook candidate source fields retain their existing metadata route.

Save Recipe appears below the review/destination controls on regular-width layouts and in the existing sticky bottom controls on compact layouts. Home-only, Community-only and combined destinations remain available. The explicit Community publication acknowledgment and unresolved-save dismissal guards are unchanged.

## Layout, keyboard and accessibility

The review reuses Homey cards, semantic colors, native text fields, buttons and difficulty picker. Ingredients and Directions appear side by side only when both 360 pt cards and their spacing fit. The layout stacks them for compact windows, smaller offered widths and accessibility text sizes. Other Details and the save section span the available width. No new screen or global state/navigation layer was introduced.

Fields have persistent accessible labels. Instruction labels identify their current step number; decorative numeric labels do not duplicate VoiceOver speech. Remove controls have 44 pt targets. Recipe title and description wrap. The full Save Recipe label can wrap at larger text sizes rather than shrinking. Destination labels can wrap in compact review. Source attribution and all inline fields support native external-keyboard navigation. Keyboard Done clears review focus; ordinary editor Previous/Next navigation remains intact and does not target hidden scanner fields.

Homey Development, SwiftUI Expert, Apple Design and Supabase guidance were applied. Relevant Apple Design references include `layout.md` › Adaptability, `accessibility.md` › Vision, `typography.md` › Ensuring legibility, `buttons.md` › Best practices, and iPad layout guidance. Device rendering, keyboard traversal and VoiceOver behavior still require physical acceptance.

## Files modified

Production:

- `Homey/Features/Meals/Views/MealEditorView.swift`: explicit scanner-review boundary, focused title/ingredient/direction/details/save layout, source disclosure, adaptive columns, review focus and wrapping save/destination controls. The existing ordinary editor branches and save callbacks remain in place.
- `Homey/Features/Meals/Cookbook/CookbookIngredientNormalizer.swift`: its existing ingestion-only step cleanup now also removes Step 1-style and repeated printed ordinals before review. Ingredient normalization is unchanged.
- `Homey/Features/Meals/Views/RecipeIngredientEditorFields.swift`: opt-in `isCompactReview` hides advanced controls; optional review focus supports inline editing. Both defaults retain ordinary ingredient behavior. Existing edit semantics remain unchanged.

Tests:

- `Tests/RecipeSaveEditorChecks.swift`: added actual editor/V2 checks for omitted-field preservation, authoritative edits, metadata/identity/revisions, Home/Community saving and consent, public/private separation, and add/remove behavior.
- `Tests/CookbookIngredientChecks.swift`: added five checks for ordinal cleanup, literal numeric instruction content, step sections/identity/order and clean V2 instruction text.
- `Tests/run-recipe-v2-checks.py`: includes the existing production delete/renumber methods in the offline editor harness so add/remove behavior is exercised rather than duplicated in test code.
- `Tests/check-cookbook-review-ui.py`: new scanner-only integration checks for compact controls, hierarchy, ordinary editor preservation, source/save wiring, keyboard/adaptive layout and hidden evidence.

## Underlying data and save behavior

No model property, Recipe V2 DTO, backend contract, ingredient normalization rule, schema or deployed function was changed. The existing ingestion-only direction cleanup was extended to handle Step 1-style and repeated printed ordinals. Hidden ingredient preparation, section, private notes, optional state and original `source_line` stay on the existing ingredient object. Original quantity spelling remains authoritative until the user edits Quantity; editing Name/Quantity/Unit uses the existing explicit edit method and never reparses OCR.

Steps retain section_name, order, timer/photo metadata and identity. The sequential number is presentation-only. Direct text edits preserve meaningful numbers such as 350°F and 1.5 minutes. Removing a step renumbers the remaining list through the existing view model while retaining other step fields. Add/remove retains the existing empty-row behavior of the ordinary editor.

Cuisine, tags, meal types, numeric and descriptive serving/time values, Home notes and photo paths survive apply/build/save even though compact review omits their controls. Title, description and difficulty edits remain authoritative. Cookbook source type/title/author/page, origin lineage, expected/returned revisions and stable request/recipe identity keep their existing semantics. Correcting attribution still uses the existing source handling; this task does not bypass lineage validation.

The scanner's retained V2 owner, partial-success recovery, uncertain-write reconciliation, idempotent retry, conflict detection, scope validation and close guards are untouched. Opening review performs no write. Explicit Save is still required, and Community requires acknowledgment of the reviewed draft. Community payloads continue to exclude private OCR, Home notes, photo paths and private origin overrides. Existing imported/cookbook description publication restrictions remain unchanged.

The complete flow remains:

**Book setup → single-shot camera → Scanning text → Checking database → Creating Recipe when needed → automatic Review Recipe → explicit Save Recipe → Recipe Saved → Scan Recipe or Finish.**

Camera, OCR, Community lookup, extractor, scanner state machine, success choices, unlimited sequential scanning, fresh scan identities, scoped Home/Community Finish refresh and Home/account invalidation are unchanged from the task-start snapshot. No batch UI, manual scanner entry, manual extraction or camera Done confirmation was introduced.

## iPhone / iPad parity

The available iPhone simplification was inspected read-only in `RecipeEditorView.swift`, `RecipeIngredientEditorRow.swift` and `CookbookReviewPresentation.swift`. iPad matches its scanner-specific mode detection, inline three-field ingredients without Details, simple numbered editable directions, Description/Difficulty-only details and retained source/Community controls.

iPad retains its existing ObservableObject/Combine view model and asynchronous scanner save callback, uses adaptive cards/columns for larger windows, and keeps source fields in a compact attribution disclosure. The iPhone currently applies an extra ordinal presentation formatter in its direction binding. iPad uses its same ordinal-recognition rule at the existing ingestion boundary and retains direct instruction bindings, honoring this request's instruction to avoid normalization while typing/rendering/saving and to keep manual edits authoritative. Neither platform needs UI-generated numbering in the stored instruction text. No iPhone file was modified. At the final read-only recheck, the iPhone editor was undergoing further refactoring and the inspected ingredient-row/presentation helper files were temporarily absent. This comparison describes the available implementation inspected earlier; reconcile against the final iPhone source after that work settles.

## Automated tests and builds

All executable checks are offline, using production models/services/contracts with explicit backend or camera doubles. Synthetic ImageIO/Vision checks run on the host. No app/camera or simulator runtime, hosted business RPC, personal recipe write or paid AI call is claimed.

| Check | Result |
| --- | --- |
| Recipe editor suite | 55 assertions, including 22 added metadata/edit/save/add/remove checks |
| Ingredient normalization suite | 234 assertions plus clean-field/privacy checks |
| Continuous scanner suite | 127 assertions, including 20 sequential recipes, automatic processing, destinations, partial/retry/conflict and scope behavior |
| Single-shot camera suite | 75 assertions |
| Recipe V2 contract / coordinator suites | 81 / 55 assertions |
| Community visibility suite | 52 assertions plus visibility/read/no-delete wiring |
| Existing feature shell suites | All 13: auth/passkeys/profile/unlock/invitations, Apple/Google Calendar, Quick Meals/Auto Plan/loading and Trips |
| New review UI source integration check | Scanner-only controls/hierarchy, ordinary fields, source/save, private evidence, keyboard and layout wiring |
| Existing continuous-flow / single-shot source checks | Preserve automatic capture/processing/editor/Finish integration |
| Final recipe readiness source check | 43 assertions |
| `git diff --check` | Passed |

**All 20 executable offline suites passed**, including **679 recipe/camera assertions** across seven Swift suites. All source integration checks passed. Final results and source hashes are recorded in `CookbookReviewRecipeUISimplificationiPadResults.json`. Source checks do not substitute for rendered UI/accessibility testing. The Website import, Community Add to Home/copy, photo retry, publication acknowledgment and scope protections remain covered by the existing suites.

Debug and normal Release builds target **Homey / generic/platform=iOS**, use Xcode 27.2 (27B52), existing resolved packages and external DerivedData, with command-line `CODE_SIGNING_ALLOWED=NO`. They are normal build actions, not Archive. Logs: `/tmp/homey-ipad-review-debug.log`, `/tmp/homey-ipad-review-release.log`. **Both final builds passed**, with zero blocking errors and zero warnings in the three changed production files. Outcomes and diagnostics are recorded in the evidence JSON.

Bundle ID `JohnnyLaroco.HomeyiPad`, version **1.0.0 (13)**, signing/team, entitlements, camera purpose strings and package pins are preserved from this task's snapshot. Effective artifact values are included in the evidence JSON. Supabase Swift remains 2.53.0 and Google Sign-In 10.1.0. No new dependency or setting was added.

## Remaining acceptance and manual Archive

Physical iPad/TestFlight checks remain: portrait/landscape/narrow-window layout, very large Dynamic Type, wrapped names/units/long directions, add/remove focus and renumbering, external keyboard traversal/Done, VoiceOver labels and reading order, attribution disclosure editing, destination switches/consent, actual saves and retry/partial/conflict recovery, Home/account changes and camera-to-review-to-success timing. Real Website imports and Community Add to Home also merit acceptance on-device.

Existing unrelated Chores/Trips actor and Calendar/full-screen/AppIntents warnings may remain in whole-app builds. Signed provisioning, App Store validation and build-number availability were not checked. There are no claimed runtime/backend issues resolved by a compile alone; final compiler outcomes are in the evidence JSON.

For manual Archive, open `Homey.xcodeproj`, select Homey and Any iOS Device (arm64), verify existing signing and build-number availability, and personally choose **Product → Archive**. No Archive, IPA export, upload, App Store Connect/TestFlight operation, SQL/Edge deployment, V1 deletion, data reset or unrelated feature change was performed. Existing working-tree changes were preserved.
