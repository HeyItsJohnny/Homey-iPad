# Unified Recipe Editor design — iPad

## Result and production routes

Cookbook Scanner Review, Website Import New Recipe and Create Manually New Recipe now use **one creation form** in `MealEditorView`, based on the approved Cookbook Review design. There are no three independent form implementations. Existing saved recipes continue using the existing complete edit form, retaining advanced fields and actions.

Active routes remain:

- Cookbook scanner → supplied review draft and scanner-owned save callback → **Review Recipe**.
- Meals → Add Recipe → Import From URL → existing `import-recipe-url` service/preview → `.imported(response:)` → **New Recipe**.
- Meals → Add Recipe → Create Manually → `AddMealView` → `.create` → **New Recipe**.

`usesUnifiedCreationEditor` selects the shared presentation for scanner review or a mode without an existing meal ID. It uses the original mode rather than transient save outcomes, so a partial combined save does not switch to another form. Source classification and persistence remain owned by the existing draft/view model/coordinator.

## Design reference and shared components

The existing iPad Cookbook Review is the source of truth: Sky and Sand tokens; `MealEditorCard` title typography, 20-point padding, rounded surface/border/shadow; 22-point section spacing; rounded body-style inputs; existing ingredient cards with 14-point padding; numbered direction rows; Add/Remove controls; multi-select bubbles; full-width destination menu; Description/Difficulty; and the existing capsule Save Recipe button.

Shared presentation now includes:

- `unifiedCreationEditor`: one ordered section stack for all three creation paths.
- `creationTitleField`, `creationSourceField`, `creationSourceValue`: shared title/input/read-only source presentation with source-specific metadata.
- `creationMealTypes`: the approved multi-select bubble component.
- The existing `RecipeDestinationSelector`, unchanged byte-for-byte from task start.
- `creationIngredients` using the existing `RecipeIngredientEditorFields(isCompactReview: true)`, with the same field labels, row surface, Add Ingredient and Remove Ingredient controls.
- `creationDirections`, `creationRemoveButton`, `creationOtherDetails` and `creationSaveControls`: renamed/reused Cookbook sections, not independently recreated screens.
- Existing `MealEditorCard`, `difficultyPicker`, validation messages, save button rendering and compact safe-area controls.

The new creation header uses the reference typography and guidance. Website/Manual use **New Recipe**; scanner review retains **Review Recipe**. Save actions consistently read **Save Recipe** across selected destinations; destination routing and publication confirmation remain separate behavior.

The sibling iPhone shared presentation, ingredient row and Recipe Editor were inspected read-only for reuse patterns. iPad keeps its own approved tokens, sizing, state ownership and review design; no iPhone code or configuration was changed. No new palette, font library or form framework was introduced.

## Final form structure and source differences

All creation paths use Recipe Title/source metadata → Meal Type → full-width destination menu → Ingredients → Directions → Other Details → Save Recipe.

Cookbook retains full-width Cookbook Name, full-width Author beneath it, and Page # / read-only Cookbook source side by side. The shared title and source-value helpers retain the original controls/style. Other Details remains Description and Difficulty only. Scanner-only notices, save acknowledgment, save callback, pending-save guard, native dismissal and sequential review ownership are unchanged.

Website shows the shared title field, read-only **Website** source, publisher/source name and original URL using the same field treatment. URL validation remains attached to the URL field. No book title/author/page controls appear. Prefilled meal types, original URL including query/fragment, publisher/domain fallback, image URL, import tracking and optional Community lineage retain existing mappings.

Manual creation starts blank with explicit `user` source and displays **User**. It has no blank external URL/publisher controls or processing screen, and invents no external attribution. Add/Remove Ingredient, Add/Remove Step, meal types, destinations, Description, Difficulty, validation and explicit saving remain available.

Existing photo choice/change/removal and Home Save Draft functionality are preserved in a small **Recipe options** toolbar menu for Website/Manual creation. Photo opens the existing photo component in a sheet; Save Draft calls the existing action with the same eligibility guard. These controls stay outside the basic section hierarchy and are not added to Cookbook review. Imported images remain eligible for the existing save/photo path even without opening the photo sheet. Existing saved-recipe editing retains its complete photo/notes/metadata controls.

## Meal types and destination compatibility

All three creation paths display exactly **Breakfast, Lunch, Dinner, Dessert, Beverage, Snack**, in that fixed order. The existing toggle behavior supports independent multiple selections and deselection, without sorting selected options to the front. Valid import/review selections are retained. All creation paths use the reference selected/unselected colors, adaptive grid, typography, Capsule styling, 44-point minimum review target, wrapping text, accessibility selected trait and Reduce Motion behavior.

The previously verified hosted contract still accepts **`drink`**, not literal `beverage`. Beverage continues using `.drink` internally and on the wire. The requested literal spelling remains incompatible with the deployed validator/enum; no unsupported support is claimed. See [the separate backend compatibility finding](CookbookMealTypeBackendCompatibilityiPad.md). This task did not change meal-type models, hosted SQL, extractors or wire contracts.

The destination component remains the approved full-row native menu containing the same three-option Picker: **Home Recipes**, **Community Recipes**, **Home & Community**. It sits immediately below Meal Type and fills the existing content column, retaining its icon, label, trailing chevron, background, border, corners, binding and full-row hit region. No explanatory sharing text was added to the form. The existing publication confirmation remains mandatory when saving to Community.

## Quantities, units, directions and hidden data

Conservative presentation helpers format familiar scalar amounts as ASCII fractions, including `0.75` → `3/4`, `0.33333333333` → `1/3`, and `1.5` → `1 1/2`. Conversion uses a short familiar-fraction list and a tight tolerance; unusual decimals, ranges, descriptive amounts and unit-bearing quantity strings are retained rather than guessed. Existing Unicode-to-ASCII spelling remains supported. Known structured `tbsp`/`tsp` unit abbreviations expand to tablespoons/teaspoons.

This preparation occurs once when a new/imported/review draft initializes, before initial-state capture. There is no parser in SwiftUI rendering, field typing, or V2 saving. Original quantity text and displayed text remain separately tracked through the existing internal fields; unedited quantities preserve their original payload evidence. Explicit quantity edits clear that evidence and take precedence. Typed units are not repeatedly reformatted. Loaded ingredients use the same conservative amount display while keeping original amount text available internally.

Website ingestion removes only leading list ordinals from imported instruction text, after the existing section-prefix cleanup. It does not infer/drop headings or reinterpret meaningful numbers such as `1.5`. The shared UI draws sequential numbers separately; it does not prepend them to saved instructions or rewrite typed directions. Cookbook parsing/step normalization was not changed.

The simplified form hides advanced controls rather than rebuilding incomplete ingredient/step models. Existing IDs, preparation, ingredient sections, optional flags, notes, private source evidence, step sections/timers/photo paths, cuisine, timing, servings, tags, images and lineage remain in their draft fields. Home payloads preserve applicable private fields; Community payloads retain the existing privacy exclusions. No raw OCR/source-line disclosure was added.

## V2 and authorization preservation

The existing `save_meal_recipe_v2` / `save_global_recipe_v2` coordinators, contracts, request IDs, revisions, consent checks, scope generations, partial outcomes, replay logic, image upload/attachment, import tracking and Community copy path are unchanged. No V1 writer or fallback was introduced. No automatic write occurs on opening the shared form.

Executable checks inspect actual encoded Home-only, Community-only and combined requests for all three source types. They confirm original source classification, all six selected meal types, original amount evidence, hidden/private metadata handling, mandatory publication acknowledgment and exact-byte partial retry. Existing suites additionally verify save/reload, account/Home changes, stale results, revisions, photo retries and Community Add to Home. Existing explicit Instagram-attributed records retain their classification in supported read/edit/copy paths; no direct recipe or trip importer was added.

## Files modified and preserved scope

Production paths relative to `Homey/Features/Meals/`:

- `Views/MealEditorView.swift`: shared creation routing/sections, source-specific fields, consistent header/bubbles/save labels, retained photo/draft options and photo-sheet responsive width.
- `Services/MealEditorViewModel.swift`: one-time ingredient presentation preparation before initial-state capture for creation modes.
- `Models/MealEditorModels.swift`: source-safe ingredient display preparation retaining original quantity evidence.
- `Models/RecipeAmountText.swift`: conservative scalar fraction and known unit display helpers; existing `plain` behavior unchanged.
- `Models/RecipeIngredient.swift`: loaded amount display uses the new helper, retaining original stored text.
- `Models/RecipeStep.swift`: pure leading-list-ordinal helper for Website ingestion.
- `Models/RecipeSaveDraftMapping.swift`: Website step ordinal cleanup; source, ingredient, URL, image and lineage mappings unchanged.

Tests added: `Tests/UnifiedRecipeEditorChecks.swift` and `Tests/check-unified-recipe-editor.py`. Updated `Tests/run-recipe-v2-checks.py` to expose the new suite through the actual production initializer/method harness, and `Tests/check-cookbook-review-ui.py` to verify renamed shared sections and their retained Cookbook structure/behavior. Existing meaningful checks were preserved and extended.

Snapshot `/tmp/homey-ipad-unified-editor-before` confirms **274** other snapshotted files are byte-identical. Every Cookbook implementation file—including VisionKit presentation/white-header work, capture storage, OCR, extraction contracts, normalizers, scanner model and queue—is unchanged. The destination component, V2 contracts/services/coordinators, Website service/DTOs, auth/Home scope code, Calendar, Chores, Trips, project, entitlements, Info.plist and dependency pins are unchanged. Prior working-tree changes were retained.

## Automated verification

All **24 executable offline suites passed**: eleven recipe suites with **1,450 assertions**, plus all thirteen existing feature shell suites.

| Recipe suite | Assertions |
| --- | ---: |
| Unified creation/formatting/hidden data/source/destinations | 89 |
| Manual source attribution | 79 |
| Website source attribution | 108 |
| Cookbook six meal types | 44 |
| Recipe V2 contracts | 81 |
| Save coordinator | 55 |
| Recipe Editor | 85 |
| Continuous scanner/processing | 132 |
| Native gate/storage/multipage queue | 488 |
| Ingredient normalization/save/reload | 237 |
| Community visibility | 52 |

Commands: `python3 Tests/run-recipe-v2-checks.py <suite.swift>` for the first nine suites, `python3 Tests/run-cookbook-ingredient-checks.py`, `python3 Tests/run-community-visibility-checks.py`, and every `Tests/run-*-checks.sh` with zsh. Feature regressions cover auth/passkeys, Apple/Google Sign In, verification/recovery, profile/invitations/unlock, Apple/Google Calendar, Quick Meals/Auto Plan/loading and Trips. Chores has no dedicated shell runner here; its sources are unchanged and included in whole-app builds.

Seven source-integration scripts passed: unified editor, manual source, Website source, Cookbook review UI, native VisionKit presentation, continuous scanner flow and final recipe readiness (43 assertions). They verify one creation stack, source-specific metadata, exact order, full-width dropdown, shared field/row/save styling, retained actions, no raw evidence UI and unchanged scope/configuration safeguards. `git diff --check` passed. Source checks are not rendered screenshot or runtime accessibility tests.

Logs: `/tmp/homey-ipad-unified-editor-regression-*.log`, `/tmp/homey-ipad-unified-editor-run-*.log`; machine-readable outcomes: `/tmp/homey-ipad-unified-editor-{recipe,feature,static}-results.json`; preservation comparison: `/tmp/homey-ipad-unified-editor-preservation.json`.

## Builds and physical TestFlight handoff

**Debug and normal Release generic physical iOS-device builds both passed**, with zero blocking compiler errors and no warnings in the seven changed production files. Unrelated existing warnings remain in the logs. These are ordinary builds with signing disabled; signed provisioning was not verified.

Both commands use installed Xcode, `Homey.xcodeproj`, scheme Homey, `generic/platform=iOS`, external DerivedData `/tmp/homey-ipad-final-build`, existing pinned package checkouts, `-disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile`, and `CODE_SIGNING_ALLOWED=NO build`. Version **1.0.0 (14)**, bundle ID `JohnnyLaroco.HomeyiPad`, signing/team, entitlements and dependencies are preserved. Logs: `/tmp/homey-ipad-unified-editor-debug.log` and `/tmp/homey-ipad-unified-editor-release.log`. No archive/export/upload was performed.

Physical acceptance still needs comparison of the Cookbook reference and all three creation flows: typography, source field variants, card/row spacing, long titles/URLs/ingredient names, six bubbles, destination menu, Description/Difficulty and Save Recipe. Test portrait/landscape, supported multitasking/Stage Manager windows, accessibility Dynamic Type, VoiceOver, keyboard Tab/Done navigation, keyboard avoidance and scrolling. The existing centered maximum-width container and safe-area behavior remain; the dropdown fills that column. Photo actions use a container-sized photo preview in the sheet rather than a fixed new-form width.

Verify actual Website success/blocked/error paths and image attribution, manual photo/draft creation, all destinations and consent, interrupted saves, partial retries, saved reload, source lineage, Home/account switches, Community Add to Home, and the unchanged multipage scanner/Scan Recipe/Finish flow. Recheck saved-recipe advanced editing. Runtime UI, live network/backend behavior and signed provisioning are not established by these offline tests/builds.

No iPhone write, hosted SQL/RPC/Edge change, extractor contract change, paid AI test, personal-data query, migration, simulator runtime, unrelated module redesign, archive, IPA export or App Store Connect upload was performed.
