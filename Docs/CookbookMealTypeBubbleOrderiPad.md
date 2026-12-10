# Cookbook Scanner meal type bubbles — iPad

## Implemented behavior

Cookbook Scanner → Review Recipe now displays exactly these six multi-select bubbles in a fixed order:

1. Breakfast
2. Lunch
3. Dinner
4. Dessert
5. Beverage
6. Snack

The list is independent of selection state. Tapping toggles only that option, multiple selections remain possible, and deselection does not introduce automatic defaults. The shared ordinary Recipe Editor retains its existing option order and Drink label; only the Cookbook review selector uses the new order and Beverage label.

**Backend naming limitation:** Beverage currently persists as **`drink`**, not the requested `beverage`. Read-only inspection confirmed that the deployed V2 validator and database enum reject `beverage`. All six choices remain saveable with the existing contract. The incompatible canonical spelling and separately required backend work are documented in [CookbookMealTypeBackendCompatibilityiPad.md](CookbookMealTypeBackendCompatibilityiPad.md). No hosted change was made.

## UI and extraction

The selector reuses the existing Sky and Sand bubble component, adaptive grid, button actions, semantic typography, Capsule styling, minimum 44-point review height, wrapping labels, accessibility-size grid widths, selected VoiceOver traits and Reduce Motion behavior. The displayed and spoken name for the scanner's `.drink` option is Beverage. No single-choice picker or selection-based sorting was added.

The existing review layout remains Title → full-width Cookbook Name → full-width Author → Page # / Source → Meal Type → unchanged destination dropdown → Ingredients → numbered Directions → Other Details (Description and Difficulty) → Save Recipe. Ingredient details, directions, source fields, destination component and surrounding review sections were not changed. No Community explanatory text was added.

The extraction response previously ignored meal types entirely. It now optionally reads `recipe.meal_types` and transfers recognized values into the initial draft. Missing or null types retain the existing empty default; invalid unknown types fail typed decoding rather than inventing a selection. An extraction containing `["breakfast", "snack"]` opens with both selected. A `beverage` input reads as the existing `.drink` value and selects Beverage. Existing `drink` input is also accepted. No extraction request, schema version, hosted extraction deployment or paid call was changed.

Community candidate mapping retains all recognized meal types, including the Beverage alias. Home recipe decoding accepts the alias as well. Initial review application seeds selections once; editing recipe fields and toggling bubbles do not reapply the extraction response. No automatic selection observer was introduced.

## Files modified

Production paths relative to `Homey/Features/Meals/`:

- `Models/MealType.swift`: scanner-only ordered option list/labels, additive Beverage read alias and typed decoder. Existing cases, raw values, ordinary labels/icons and `allCases` ordering remain unchanged.
- `Models/GlobalMealModels.swift`: Community meal-type mapping uses the same alias-aware decoder.
- `Cookbook/CookbookContracts.swift`: optional extracted meal types mapped to draft; all existing evidence/source/ingredient validation retained.
- `Views/MealEditorView.swift`: six-option list in the scanner selector; conditional scanner label passed to its existing visual/accessibility presentation.

Tests: added `Tests/CookbookMealTypeChecks.swift`; extended `Tests/run-recipe-v2-checks.py` to run that suite against actual production editor/extraction/mapping/save code; updated and strengthened `Tests/check-cookbook-review-ui.py` for the exact order, scanner-only label, adaptive sizing and existing review layout.

Task-start snapshot `/tmp/homey-ipad-meal-bubbles-before` confirms that only those four production files changed. All other **276** snapshotted files, including scanner orchestration, native camera, destination selector, save services/coordinators, auth/scope protections, project/signing settings, Info.plist, entitlements and package pins, are unchanged. Existing working-tree changes were preserved. No iPhone files were modified. No unrelated import functionality was implemented or investigated.

## V2 compatibility and tests

Actual production editor/coordinator tests inspect encoded `requested_recipe.meal_types` for Home-only, Community-only and combined saving. Each includes every selected type; the current six wire values are `breakfast`, `lunch`, `dinner`, `dessert`, `drink`, `snack`. Existing V2 canonical serialization sorts these strings for stable requests. That wire ordering does not change the fixed UI ordering. Publication acknowledgment, partial-success recovery, exact request replay, meal identity, revisions and Home/account scope remain on the existing save path.

The focused suite checks exact count/order, ordinary editor compatibility, extraction preselection, independent toggle/deselect, stable edits/order, empty defaults, all requested read values, invalid types, all destinations, partial retries, and Home/Community/candidate reload with either Beverage/Drink spelling.

All **nine affected executable suites passed**: eight recipe suites totaling **1,174 assertions**, plus the existing Quick Meals/Auto Plan/meal-loading shell suite.

| Recipe suite | Assertions |
| --- | ---: |
| Six-bubble order/extraction/editor/save/reload | 44 |
| Recipe V2 contracts | 81 |
| Save coordinator | 55 |
| Recipe Editor | 85 |
| Continuous Cookbook scanner | 132 |
| Native VisionKit/queue/storage | 488 |
| Ingredient normalization/save/reload | 237 |
| Community visibility | 52 |

Commands: `python3 Tests/run-recipe-v2-checks.py <suite.swift>` for the first six suites; `python3 Tests/run-cookbook-ingredient-checks.py`; `python3 Tests/run-community-visibility-checks.py`; `zsh Tests/run-quick-meal-checks.sh`. The broader loading test caught an initial case-insensitive decoder regression. The final typed decoder retains strict existing casing validation while accepting the exact new `beverage` alias; the original loading tests pass unchanged. All recipe suites were rerun after this correction.

Source integration checks passed: `check-final-recipe-readiness.py` (43 assertions), `check-visionkit-cookbook-camera.py`, `check-continuous-cookbook-flow.py`, and `check-cookbook-review-ui.py`. These cover the approved review layout, native scanner flow, private OCR evidence, existing destination dropdown, exact six options and adaptive/accessibility wiring. `git diff --check` passed.

Logs: `/tmp/homey-ipad-meal-bubbles-focused.log`, `/tmp/homey-ipad-meal-bubbles-regression-*.log`; machine-readable regression/source results: `/tmp/homey-ipad-meal-bubbles-{recipe,static}-results.json`; preservation comparison: `/tmp/homey-ipad-meal-bubbles-preservation.json`.

## Build validation

**Final Debug and normal Release generic physical iOS-device builds both passed**, with no blocking compiler errors or warnings in the four changed production files. Unrelated existing warnings remain in the logs. Both builds were rerun after the strict-decoding correction. Signed provisioning and runtime UI were not verified.

Commands use `Homey.xcodeproj`, scheme `Homey`, Debug/Release, `-destination 'generic/platform=iOS'`, external DerivedData `/tmp/homey-ipad-final-build`, existing pinned packages, `-disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile`, and `CODE_SIGNING_ALLOWED=NO build`. Logs: `/tmp/homey-ipad-meal-bubbles-debug.log` and `/tmp/homey-ipad-meal-bubbles-release.log`. Version **1.0.0 (14)** and bundle ID `JohnnyLaroco.HomeyiPad` are unchanged.

## Physical-device acceptance still needed

Verify all six options in portrait, landscape and narrow multitasking windows; large/accessibility Dynamic Type; VoiceOver labels and selected state; tap/deselect and fixed order; extracted preselection and stable user edits; all three destinations and saved reload; the unchanged native scanner and approved review layout. Automated source checks and generic builds do not establish runtime layout/accessibility or live hosted save behavior.

No simulator runtime, paid AI, recipe-data migration, SQL mutation, Edge deployment, archive, IPA export or App Store Connect upload was performed.
