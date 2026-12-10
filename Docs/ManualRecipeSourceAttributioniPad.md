# Manual recipe source attribution — iPad

## Result and entry points

New recipes from **Create Manually** now start with explicit canonical source metadata `type: user`. The existing Recipe Editor Source header displays **User**. Source labels for Website, Cookbook and Instagram use the same canonical mapping. No source picker, additional section or layout redesign was added.

The active route is `MealsHomeHubView` → Recipes sheet (`MealsView`) → Add Recipe → **Create Manually** → `.addMeal` → `AddMealView` → `MealEditorView(mode: .create)` → `MealEditorViewModel`. The library Add Recipe action uses that same dialog and route. Direct/default `.create` editor construction receives the same manual seed. No separate production manual recipe writer was found. Quick Meals and planner meal selection are distinct existing workflows and were not changed.

Cookbook review also uses the shared editor with a supplied review draft. Its supplied metadata overrides the initial manual seed before initial-state capture. Website import uses `.imported`; saved Home recipes use `.edit`. Neither path receives the manual seed. Community Add to Home retains its existing copy RPC and copied-row loading path.

## Audit findings and implementation

Before this task, a new manual editor captured a draft whose explicit `source` was nil. The V2 payload already resolved that nil source to `user`, due to the earlier Website attribution correction, but origin was implicit until serialization. The source header showed Website only for imported responses; manual and existing recipes had no canonical type label there.

`MealEditorDraft.manualRecipe` now provides a fresh draft with `isDraft: true` and `source: .init(type: .user)`. Only the trusted `.create` editor initialization selects that seed. The existing blank ingredient/direction rows, initial clean state, destination flags and explicit Save behavior are preserved. No source title, publisher, URL, image or import ID is invented.

`RecipeSourceType.displayName` maps `user` → **User**, `website` → **Website**, `cookbook` → **Cookbook**, and `instagram` → **Instagram**. The view model exposes the current draft's canonical label. The existing Source card header uses that value, existing Homey text styling and a corresponding accessibility label. Publisher/source-name and URL fields retain their existing bindings and remain separate from the canonical type. The Cookbook-specific review layout and read-only Cookbook source field are unchanged.

Saved Home recipe selection opens the existing `.edit` editor; there is no separate Home Recipe Detail screen in this route to redesign. Community Recipe Detail already presents `GlobalRecipe.sourceName`, which formats these canonical values correctly. Tests verify its actual decoded labels for all four types; no Community view change was necessary.

## Source preservation and V2 persistence

The existing `sourceForDraft`, `buildDraft`, `resolvedSource` and `RecipeV2Payload` retain explicit metadata. Editing ingredients, directions, description, publisher or URL does not change origin. A legitimate manually entered attribution URL stays attached to a `user` recipe. Existing imported recipes keep their stored canonical source when edited, regardless of the URL's host.

No coordinator, RPC serializer, service, backend DTO, SQL or Edge Function was changed. The current Recipe V2 wire format encodes source metadata as `requested_recipe.source.type` and optional `.url`/`.title`; these are the existing fields for canonical source attribution. Offline recording transport tests exercise the actual production editor and coordinator and verify:

- Home-only calls `save_meal_recipe_v2` with `source.type == "user"`.
- Community-only calls `save_global_recipe_v2` with `source.type == "user"`, without creating a Home row.
- Combined saving uses `user` in both applicable RPCs.
- New manual payloads have no fabricated source URL/title. Ordinary title, description, ingredient and direction data retain their existing mapping.
- Lost Home replies replay the same request bytes and meal identity. Combined partial success retains the confirmed Home revision and replays only the unresolved Community request with identical bytes.
- Community publication requires explicit reviewed-draft acknowledgment; edits invalidate that acknowledgment.
- Loading and editing a stored `user` recipe preserves classification and legitimate attribution. Edits use the loaded revision and retain the server-returned revision.
- Invalidated Home/account scope and denied create permissions prevent manual writes. Existing suites additionally cover stale replies, permission checks, revision conflicts, idempotency, cancellation and photo retries.

Website import remains explicitly `website`; Cookbook extraction/OCR/review remains `cookbook`. Stored Instagram records remain `instagram` when displayed, edited, saved or copied. The retained `add_global_meal_to_home` path and its photo attachment coordinator preserve source metadata for all four canonical types. Existing-copy updates leave origin fields omitted so server lineage remains authoritative. No record is automatically saved on opening, and no historical data migration or reclassification was performed.

These are client-side production-code and encoded-payload checks using offline doubles. No live hosted RPC/schema metadata was re-audited, and no business RPC or personal-data query was invoked.

## Files changed

Production paths relative to `Homey/Features/Meals/`:

- `Models/MealEditorModels.swift`: explicit manual draft factory.
- `Models/RecipeSourceMetadata.swift`: canonical display labels; stored-type adaptation unchanged.
- `Services/MealEditorViewModel.swift`: `.create` seed and read-only type label.
- `Views/MealEditorView.swift`: canonical label in the existing Source header.

Tests added: `Tests/ManualRecipeSourceChecks.swift`, `Tests/check-manual-recipe-source.py`.

Tests updated: `Tests/run-recipe-v2-checks.py` now extracts the actual production initializer as well as editor methods, substituting only offline service dependencies and the existing harness owner argument; `Tests/check-website-recipe-source.py` checks the shared canonical header rather than the former hard-coded Website label. Existing Website and editor executable suites pass with the production initializer.

Task-start snapshot: `/tmp/homey-ipad-manual-source-before`. All other **274** snapshotted files are byte-identical, including Website mapping, Cookbook implementation, V2 coordinators/services, authentication/Home authorization, project configuration, Info.plist, entitlements and package pins. Existing working-tree changes were retained. No iPhone files were modified.

## Verification results

All **nine affected executable offline suites passed**, totaling **1,317 assertions**:

| Suite | Assertions |
| --- | ---: |
| Manual source, production initialization/editor/save/reload/copy | 79 |
| Website source attribution | 108 |
| V2 contracts | 81 |
| Save coordinator | 55 |
| Recipe Editor | 85 |
| Continuous Cookbook scanner | 132 |
| Native VisionKit/queue/storage | 488 |
| Cookbook ingredient normalization/save/reload | 237 |
| Community visibility | 52 |

Commands: `python3 Tests/run-recipe-v2-checks.py <suite.swift>` for the first seven suites; `python3 Tests/run-cookbook-ingredient-checks.py`; `python3 Tests/run-community-visibility-checks.py`.

All six source-integration scripts passed: `check-manual-recipe-source.py`, `check-website-recipe-source.py`, `check-final-recipe-readiness.py` (43 source assertions), `check-visionkit-cookbook-camera.py`, `check-continuous-cookbook-flow.py`, and `check-cookbook-review-ui.py`. These cover active routes, canonical header wiring, retained attribution fields, supplied-draft precedence, scanner flow, approved review layout and hidden OCR evidence. `git diff --check` passed.

Logs: `/tmp/homey-ipad-manual-source-regression-0.log` through `-8.log`. Machine-readable outcomes: `/tmp/homey-ipad-manual-source-recipe-results.json`, `/tmp/homey-ipad-manual-source-static-results.json`, and snapshot comparison `/tmp/homey-ipad-manual-source-preservation.json`.

## Builds

**Debug and normal Release generic physical iOS-device builds both passed**, with zero blocking errors and no warnings in the four changed production files. Unrelated existing warnings are retained in the build logs. These are normal build actions with signing disabled; signed provisioning was not verified.

Commands use `Homey.xcodeproj`, scheme `Homey`, Debug/Release, `-destination 'generic/platform=iOS'`, external DerivedData `/tmp/homey-ipad-final-build`, existing pinned package checkouts, `-disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile`, and `CODE_SIGNING_ALLOWED=NO build`. Logs: `/tmp/homey-ipad-manual-source-debug.log` and `/tmp/homey-ipad-manual-source-release.log`. Project version **1.0.0 (14)** and bundle ID `JohnnyLaroco.HomeyiPad` are unchanged.

## Remaining physical iPad checks

Create a manual recipe, confirm **User** in the existing Source header, edit fields, explicitly save to each destination, reopen it and edit again. Check contribution acknowledgment, interrupted/partial retry recovery, permissions and Home/account changes. Confirm existing Website/Cookbook/Instagram source labels and attribution, Community Add to Home, and the unchanged scanner review flow. Verify the Source header with VoiceOver, Dynamic Type and iPad size classes. Live backend writes, real network recovery, runtime accessibility and signed provisioning remain device/TestFlight acceptance checks.

No simulator runtime, paid AI, SQL/schema change, Edge deployment, historical migration, archive, IPA export or App Store Connect upload was performed.
