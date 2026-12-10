# Cookbook ingredient normalization and iPad editor parity

December 6, 2026 · Homey-iPad · Homey scheme / Homey target

The iPad now matches the completed iPhone ingredient/step normalization rules at cookbook draft creation. Original OCR evidence stays internal: the Recipe Editor, recipe details, Community views, and scanner batch do not render `source_line`, recognized OCR text, equivalent-weight evidence, or technical review reasons. Uncertain rows say **“Check this ingredient.”** This follows the latest UI instruction and intentionally differs from the iPhone reference’s original-source disclosure.

Recipe V2 remains active with recipe `schema_version=1`. The extraction endpoint and request/response schema are unchanged. Read-only Supabase metadata now confirms **homey-cookbook-extractor ACTIVE, version 3, verify_jwt=true**, superseding the earlier archive report’s undeployed status. No SQL, Edge Function, secrets, hosted recipe data, or iPhone files were modified. No paid extraction, simulator runtime, Archive, IPA export, or upload was performed.

## Root causes and traced path

Traced Vision → local evidence → Community lookup/candidate reload → hosted response validation → batch draft → MealEditorIngredient → editor → V2 payload/owner → saved-record decode and editor/detail display.

The previous local parser recognized only a small unit list and left secondary weights in names. Validated extractor fields were copied directly, allowing an ingredient to appear in Unit or a whole measurement to remain in Quantity. Unicode fractions reached editable fields directly. The editor had no separate display/original-amount metadata, so changing display spelling without preserving evidence would have changed unchanged saves. Its ingredient sheet relied on placeholders, while the scanner exposed an editable recognized-text panel. Directions did not consistently separate headings from instructions.

## Implementation and matching rules

`CookbookIngredientNormalizer` and `CookbookStepNormalizer` port the actual final iPhone code into iPad’s existing draft types. They run only at:

1. Local cookbook OCR draft creation.
2. Extractor output mapping **after raw evidence validation**.
3. Eligible Community candidate mapping for cookbook review.

They do not run during typing, ordinary rendering, V2 serialization, or confirmed Home recipe reload. Existing user edits are never reparsed from an older source line. Normalization preserves ingredient IDs; Home reload now also retains the saved ingredient ID.

All **31 primary iPhone input/name/quantity/unit/preparation cases** were compared directly and match exactly. The complete original **206 behavioral assertions** were ported, with additional iPad coverage bringing the focused suite to **229 assertions**.

| Input | Editable name | Quantity | Unit |
| --- | --- | --- | --- |
| 4 tbsp (56g) unsalted butter | unsalted butter | 4 | tablespoons |
| ¼ cup (12g) chives | chives | 1/4 | cup |
| 1 tbsp (15g) crème fraîche | crème fraîche | 1 | tablespoons |
| 2 tbsp (30ml) extra-virgin olive oil | extra-virgin olive oil | 2 | tablespoons |
| 6 large eggs | large eggs | 6 | empty |
| 8 slices cooked bacon | cooked bacon | 8 | slices |
| 3 large egg yolks | large egg yolks | 3 | empty |
| ½ bunch chives | chives | 1/2 | bunch |
| Ultra-garlicky mayo | Ultra-garlicky mayo | empty | empty |
| Splash of white distilled vinegar | white distilled vinegar | splash | empty |
| Kosher salt to taste | Kosher salt | to taste | empty |

These are synthetic documentation examples, not hosted recipe records. Parenthetical equivalent measurements remain only in internal original evidence when parsed; no volume/mass conversion is computed. Exact evidence can repair overlapping fields and duplicated names. Different structured ingredients are not collapsed merely because they share a source line. Unknown structured units remain editable and receive a review flag.

### Quantity and unit spelling

`RecipeAmountText` matches iPhone’s plain-text formatting: `¼→1/4`, `½→1/2`, `¾→3/4`, `1½→1 1/2`, `½–¾→1/2-3/4`, `1–2→1-2`, including supported superscript/subscript fractions. It does not calculate a decimal, round, choose a midpoint, or fill a missing amount with zero. Existing decimal inputs remain decimals.

Recognized unit aliases match the reference, including tbsp/tbs/tbps → tablespoons and tsp → teaspoons. Cup/slice/bunch/clove/ounce/pound/metric forms use the same reliable quantity-aware singular/plural rules. Count descriptions such as “large eggs” remain part of the name. Missing and descriptive amounts remain text without invented units.

### Narrow OCR corrections

The same contextual rules repair large eges/eg8>, targe with egg terminology, tbps, chives with “thinly suced,” and supported creme/crème traiche/fraiche variants. There is no general fuzzy spelling replacement. A truncated “3 targe” stays incomplete and flagged; it does not become eggs. Numeric culinary names such as 00 flour, 1000 Island dressing, 5-spice powder, 2% milk, and 7Up are protected by the reference rules.

## Editor UI and hidden evidence

The existing iPad ingredient-list → ingredient-sheet interaction is retained. The sheet now uses reusable native `RecipeIngredientEditorFields` with persistent **Ingredient Name**, **Quantity**, and **Unit** labels. Names wrap. Values use ordinary regular body text; quantities use a freeform keyboard. Quantity and Unit stack in compact widths and accessibility text sizes. Native text fields retain normal external-keyboard traversal and VoiceOver labels without focus reassignment or on-change parsing.

A collapsed **Details** group holds labeled Preparation and Section controls. Existing private notes, optional-ingredient, section-choice, Add Ingredient, duplicate, remove, Save, and Cancel functionality remain available. Ingredient summaries wrap and use regular body text. Only flagged ingredients show the simple review cue; the internal reasons are not displayed.

No “Original Source” disclosure was added. The scanner’s old “Check recognized text” editor was removed as well. Low-confidence messaging now directs people to retake or review/edit the clean recipe. Normal cookbook source attribution—book title, author and printed page—remains editable and is separate from raw OCR evidence.

Source checks verify that no recipe-view source reads `sourceLine`/`source_line` or displays `page.ocr`. The original line remains available only inside draft/record models, validation and private Home serialization, as needed for evidence and data preservation. Public Community serialization still excludes it, private notes, private photo paths, and review/display metadata.

## Manual edits, ordinary imports, and save/reload

The editable ingredient retains optional original-quantity/display metadata. Website imports, supported Instagram-origin model paths, and loaded Home recipes get plain fraction/range **display** spelling at their existing mapping boundaries. An unchanged save retains the authoritative original quantity text. An explicit quantity edit clears that metadata—even if the person explicitly enters the same displayed ASCII value—so their intended value wins. Name/Unit/Preparation edits retain the corrected fields and clear stale review cues. Section, attribution and private source evidence are preserved.

Cookbook normalization deliberately clears older imported-amount metadata so its separated, normalized primary quantity is saved. The original OCR line, including the Unicode spelling and secondary measurement, remains private. Save/reload does not reinterpret it over a confirmed edit. Duplicate ingredients receive new identities while retaining unchanged original-amount metadata.

The existing V2 ingredient encoder already uses `authoritativeQuantityText`; its wire shape was not altered. Missing amounts still encode explicit `quantity_text: null`. Home numeric hints and Community text/quantity_value fields stay distinct. Snapshot comparison confirms the extraction book/request/response declarations match the final iPhone contract exactly. Raw `quantity_text` must still occur in the original source line **before** client normalization; a test rejects an ASCII substitution that would otherwise bypass a Unicode raw-evidence check.

Tests execute the actual response decoder, normalizers, candidate mapper, editor methods, draft mappings, V2 encoder and saved-record models with synthetic JSON. They verify normalized persistence/reopen, explicit subsequent Name/Quantity/Unit/Preparation edits, IDs, attribution, private evidence, sections and revision retention. This verifies local contracts, not live PostgREST persistence.

## Directions, sections, and Community reuse

Clearly identified headings such as Hollandaise become `section_name`. Standalone duplicate headings and exact section prefixes are removed; leading numbering is not duplicated. iPad’s explicit step numbers are assigned from the retained instruction order. Instruction IDs and meaning, internal sentence numbers, timers and photo references survive. Website mapping now removes an exact supplied section prefix while retaining real section metadata. Unrelated directions are not passed through cookbook heuristics.

The editor and Community details show actual preparation/section metadata rather than injecting headings into instructions. Community lookup remains ahead of AI. Lookup/Auth/server errors never become automatic paid extraction misses. Local review flags prevent automatic strong reuse. The returned normalized candidate must also have no review flags before automatic replacement. Candidates remain available for explicit review.

A later lookup cannot overwrite an already edited draft or its ingredient identities. The scanner’s retained per-page owners, scoped validation, partial success, frozen retries and explicit Community consent remain intact.

## Files changed in this task

New production files, relative to `Homey/Features/Meals/`:

- `Cookbook/CookbookIngredientNormalizer.swift`: ingredient and step import normalizers.
- `Cookbook/CookbookDraftMapping.swift`: exact production Community-candidate draft mapper, directly testable offline.
- `Models/RecipeAmountText.swift`: iPhone-equivalent display spelling.
- `Views/RecipeIngredientEditorFields.swift`: native labeled fields with no evidence UI or parsing.

Updated production files:

- Cookbook `CookbookOCR.swift`, `CookbookContracts.swift`, `CookbookBackend.swift`, `CookbookScannerModel.swift`, `CookbookScannerView.swift`.
- Models `MealEditorModels.swift`, `RecipeIngredient.swift`, `GlobalMealModels.swift`, `RecipeSaveDraftMapping.swift`.
- `Services/MealEditorViewModel.swift` and views `MealEditorView.swift`, `GlobalMealsExploreView.swift`.

Tests: new `CookbookIngredientChecks.swift` and `run-cookbook-ingredient-checks.py`; updated V2/scanner/editor cases and runner model dependencies. Existing assertions for raw persistence/privacy/retry remain; display expectations changed only to the requested ASCII spelling. No assertions were removed to hide a failure.

Existing uncommitted/untracked work was preserved. Exact pre-task snapshots confirm project configuration, bundle/signing/version settings, entitlements and package pins are byte-for-byte unchanged by this task. No unrelated feature implementation was edited.

## Validation and builds

| Check | Result |
| --- | --- |
| `python3 Tests/run-cookbook-ingredient-checks.py` | 229 behavioral assertions plus labeled/adaptive UI, internal-evidence and boundary wiring checks |
| V2 runner, default contract suite | 81 assertions |
| V2 runner, `RecipeSaveCoordinatorChecks.swift` | 55 owner/revision/request/photo/copy/scope assertions |
| V2 runner, `RecipeSaveEditorChecks.swift` | 30 actual editor/import/reload/edit assertions |
| V2 runner, `CookbookScannerChecks.swift` | 69 queue/review/lookup/privacy/retry/scope/OCR assertions |
| `python3 Tests/run-community-visibility-checks.py` | 52 visibility/creator/query/stale-state assertions and wiring checks |
| `python3 Tests/check-final-recipe-readiness.py` | 43 V2/privacy/configuration assertions |
| All 13 existing shell regression runners | Passed: Auth/passkeys/unlock/profile/invitation, Apple/Google Calendar, Quick Meals/Auto Plan and Trips |
| Direct iPhone/iPad expected-output comparison | All 31 primary tuples identical; full original 206-case assertions retained |
| `git diff --check` | Passed |

Scanner tests use real local ImageIO/Vision on synthetic rotated pages, requiring normal local Vision/CoreVideo access. No app, camera, simulator or paid/hosted recipe request is invoked. No dedicated Chores runtime runner is present; unchanged Chores source is covered by whole-app compilation rather than a device-behavior claim.

Normal Debug and optimized Release builds use **Homey / generic/platform=iOS**, Xcode **27.2 (27B52)**, existing pinned packages and command-line `CODE_SIGNING_ALLOWED=NO`. These are physical-device compilation destinations and **build** actions, not Archive actions. Logs: `/tmp/homey-ipad-normalization-debug.log` and `/tmp/homey-ipad-normalization-release.log`. Durable build/test evidence is recorded in `CookbookIngredientNormalizationiPadResults.json`.

Existing project configuration remains **JohnnyLaroco.HomeyiPad**, **1.0.0 (12)**, iPad family 2, target minimum iOS 27.0, Automatic signing/team JA38J3EZWJ, existing Apple/Google sign-in configuration and entitlements, Supabase Swift 2.53.0 and GoogleSignIn 10.1.0. No diagnostic UI or dependency upgrade was introduced. Existing unrelated compiler warnings remain; signed distribution/provisioning and App Store build-number availability were not verified.

## Parity differences and physical acceptance

There are no mismatches in the ported normalizer examples. iPad represents absent preparation as an empty editable string rather than iPhone’s optional string, and stores explicit step numbers; these are model differences, not different ingredient outputs. The iPad keeps its native ingredient sheet rather than copying an iPhone row wholesale. Its original-evidence disclosure is intentionally omitted per the latest instruction.

The inspected iPhone automatic strong-match branch does not explicitly guard its assignment with `!editedDraft` or the returned candidate’s review flags. iPad adds both safeguards because this task explicitly requires them; dedicated tests cover them. An equivalent iPhone follow-up would be a separate task—its repository was read-only here. Existing older abbreviated Community units may still require manual candidate review because backend matching compares unit labels literally; no SQL change or paid fallback was introduced.

The developer still needs physical iPad/TestFlight acceptance for real book OCR, visual spacing, external-keyboard traversal, VoiceOver, Dynamic Type, narrow windows, manual edits, actual hosted save/reload, cross-device Community reuse/visibility and extractor v3 behavior. The extractor’s active deployment was confirmed from metadata only; no paid request was sent.

For manual archive: open `Homey.xcodeproj`, select the **Homey** scheme and **Any iOS Device (arm64)**, confirm the existing signing/team and that build 12 is unused, then personally choose **Product → Archive** and perform Organizer distribution. This task did not create an archive or upload anything.
