# iPad Website recipe source attribution

## Scope and result

The prerequisite is satisfied: Homey-iPad has an active **Meals → Add Recipe → Import From URL** flow. Its trusted Website entry point now assigns canonical Recipe V2 source type `website`. The imported New Recipe editor displays **Website** in its existing Source card header, with publisher and original URL remaining editable attribution fields. No new source selector or layout redesign was introduced.

This task changes iPad only. Existing working-tree changes were preserved against `/tmp/homey-ipad-website-source-before`. No iPhone files, hosted schema/RPC signatures, Edge Functions, extraction contracts or historical records were changed. No direct Instagram importer was added.

## Production flow and corrections

1. `MealsView` routes `.importRecipeURL` into `ImportRecipeURLView`.
2. `RecipeImportService.importRecipe(homeId:url:)` sends the existing `RecipeImportRequest` to `import-recipe-url`. URL validation, authorization and error decoding are unchanged.
3. `.importedRecipePreview(response)` presents `ImportedRecipePreviewView`, which opens `MealEditorView(mode: .imported(response: response))`.
4. The view model's `applyImportedResponse` uses `MealEditorDraft(importedResponse:)`. This mapper now sets `.website` directly. Previously it inferred Website or Instagram from the URL, allowing an Instagram-looking host to override the trusted Website entry point. Neither generated recipe words nor publisher text classify a recipe.
5. The generic draft fallback now sets `.user` when explicit source metadata is absent. Previously an attribution URL could implicitly classify a manual recipe as Website/Instagram.
6. The stored source adapter honors canonical stored classifications, including trimmed legacy casing, and no longer guesses from URL presence or host. Explicit `website`, `cookbook`, `user` and `instagram` survive loading/editing/copying, including missing or different-host URLs. Missing/unknown stored types resolve to `user` in memory; this is not a migration or an automatic write. Invalid Website URLs remain Website and fail existing validation rather than silently becoming manual recipes.
7. `sourceForDraft`, `buildDraft`, `resolvedSource` and `RecipeV2Payload` preserve the explicit classification during editing. Changing ingredients, directions, publisher or other content does not change type. A deliberate URL edit updates attribution without reclassifying the recipe.

## Attribution and save behavior

The source URL remains exactly `recipe.source.originalUrl`, including path case, query and fragment. Neither the normalized URL nor the Supabase function endpoint replaces it. Publisher/domain fallback, import ID, optional Global recipe ID, original/normalized URLs, source domain/name, image URL, extracted recipe fields and original quantity evidence retain their existing mappings. The Website label does not replace the publisher's stored title.

The existing save owner still calls `save_meal_recipe_v2` and/or `save_global_recipe_v2`. Actual encoded `requested_recipe.source.type` is `website`, and `requested_recipe.source.url` is the original webpage URL. These existing nested source fields carry canonical source metadata; no new RPC argument or alternate writer was introduced.

Home-only writes Home; Community-only writes Community; combined saving retains independent confirmed outcomes and retries the unresolved destination. Synthetic transport tests inspect the actual encoded RPC parameters. They verify identical request bytes for lost Home replies and partial combined-save Community retries, stable meal identity, returned revisions, explicit reviewed-draft publication consent, and consent invalidation after edits. Existing regression tests also cover permission failures, account/Home generation invalidation, stale replies, revision conflicts, unknown requests, photo retries and no V1 fallback.

Saved `Meal` and `GlobalRecipe` decode canonical source metadata and the original URL unchanged. Existing Community Add to Home retains `add_global_meal_to_home`, loads the copied row with its source/revision, and uses the existing copy/photo coordinator. Tests cover all four canonical source types through reload and copy attachment, including explicit Instagram attribution on a foreign host. Existing-copy content updates omit origin fields so the server's lineage remains authoritative; new imported lineage still uses the existing eligible Global recipe/revision lookup. Import tracking remains unchanged.

## Files changed in this task

Production paths are relative to `Homey/Features/Meals/`:

- `Models/RecipeSaveDraftMapping.swift`: explicit Website classification at the import boundary.
- `Models/MealEditorModels.swift`: explicit manual fallback.
- `Models/RecipeSourceMetadata.swift`: stored canonical type adapter without URL inference.
- `Views/MealEditorView.swift`: Website label in the existing imported Source card, using Homey styling and an accessibility label.

Tests:

- Added `Tests/WebsiteRecipeSourceChecks.swift` and `Tests/check-website-recipe-source.py`.
- Extended `Tests/run-recipe-v2-checks.py` to exercise the actual production editor and error decoder with offline doubles.
- Updated `Tests/CookbookIngredientChecks.swift` so a Website-entry response on an Instagram-looking URL remains Website; added a separate explicit stored Instagram reload check. Quantity/evidence protections are retained.
- Strengthened `Tests/RecipeSaveCoordinatorChecks.swift` to assert that a manual attribution URL retains `user` as well as the URL.

The Website service/DTOs, URL entry/preview routes, save services/coordinators, Community copy/visibility and all Cookbook scanner implementation files are byte-identical to the task-start snapshot. Project, version, signing settings, entitlements, Info.plist and package pins are also unchanged.

## Automated verification

All **21 executable offline suites passed**: eight recipe suites and all 13 existing feature shell suites. The eight recipe suites contain **1,238 assertions**:

| Suite | Assertions |
| --- | ---: |
| Website attribution, actual editor/save/error/reload/copy | 108 |
| Recipe V2 contracts | 81 |
| Save coordinator | 55 |
| Actual Recipe Editor | 85 |
| Continuous Cookbook scanner | 132 |
| VisionKit capture/queue/storage | 488 |
| Ingredient normalization/save/reload | 237 |
| Community visibility | 52 |

Commands: `python3 Tests/run-recipe-v2-checks.py <suite.swift>` for Website, contracts, coordinator, editor, continuous scanner and VisionKit; `python3 Tests/run-cookbook-ingredient-checks.py`; `python3 Tests/run-community-visibility-checks.py`; and every `Tests/run-*-checks.sh` with zsh. Feature suites cover account/passkeys, Apple/Google Sign In, unlock, display name, verification/recovery, invitations/profile photo, Apple/Google Calendar, Quick Meals/Auto Plan/loading and Trips. Chores has no dedicated runner here; its sources are unchanged and included in whole-app builds.

Source integration checks passed: `check-website-recipe-source.py`, `check-final-recipe-readiness.py` (43 assertions), `check-visionkit-cookbook-camera.py`, `check-continuous-cookbook-flow.py`, and `check-cookbook-review-ui.py`. These verify route wiring, existing source presentation, native scanner/queue handoff, approved review layout, hidden OCR evidence and configuration. `git diff --check` passed.

Website errors exercise every existing API error code in nested and flat envelopes, including blocked/unsupported/access-denied/robots errors, plus 401/403 fallbacks and unchanged blocked-source guidance. Tests use production code with synthetic backend/UI boundaries and real synthetic host OCR where applicable; they do not exercise a live website or hosted database.

Logs and machine-readable results: `/tmp/homey-ipad-website-source-focused.log`, `/tmp/homey-ipad-website-source-regression-*.log`, `/tmp/homey-ipad-website-source-run-*.log`, and `/tmp/homey-ipad-website-source-{recipe,feature,static}-results.json`.

## Builds

**Debug and normal Release generic physical iOS-device builds both passed**, with zero blocking errors and no warnings in the four changed production files. Unrelated existing warnings are listed in the build logs. Version **1.0.0 (14)**, bundle ID `JohnnyLaroco.HomeyiPad`, signing/team, entitlements and package pins were preserved from the task-start snapshot.

Both commands use `Homey.xcodeproj`, scheme `Homey`, `-destination 'generic/platform=iOS'`, external DerivedData `/tmp/homey-ipad-final-build`, existing pinned package checkouts, `-disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile`, and `CODE_SIGNING_ALLOWED=NO build`. Logs: `/tmp/homey-ipad-website-source-debug.log` and `/tmp/homey-ipad-website-source-release.log`. These are ordinary builds, not archives.

## Remaining physical iPad / TestFlight acceptance

Verify a supported live Website import shows Website and the original URL/publisher/image; edit fields, explicitly save to each destination, and reopen Home and Community recipes. Verify publication consent, interrupted/partial save recovery, sign-out/Home changes, existing Instagram Community Add to Home attribution, and blocked/unsupported Website messages. Check the small Source header label with VoiceOver, Dynamic Type, keyboard and iPad size classes, and smoke-test the unchanged Cookbook scanner/review flow. Offline source tests and generic builds do not establish runtime accessibility, real network/backend behavior or signed provisioning.

No simulator runtime, live personal-data query, paid AI test, migration, deployment, archive, IPA export or App Store Connect upload was performed.
