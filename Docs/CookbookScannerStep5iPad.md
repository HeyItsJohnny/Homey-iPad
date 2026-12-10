# Cookbook Scanner — Step 5B iPad client preparation

December 3, 2026. **Hosted V2 calls remain disabled. No backend cutover occurred.**

Homey-iPad now has typed V2 source, quantity, request, response and service contracts. Production callers continue using their deployed V1 endpoints. No SQL, Edge Function, backend configuration, package pin, signing setting, unrelated module or iPhone file was changed. No data was deleted and no scanning/OCR UI was added.

## 1. Evidence and files modified

Read-only references in `/Users/johnnylaroco/Desktop/Homey-iPhone` were available:

- `Docs/CookbookScannerArchitectureAudit.md`
- `Docs/CookbookScannerDatabasePlan.md`
- `Docs/CookbookScannerDependencyManifest.md`
- `Docs/CookbookScannerStep4Implementation.md`
- `Docs/CookbookScannerStep5iPhone.md`
- `Docs/CookbookScannerV1ToV2Inventory.md`
- Actual `supabase/review/cookbook-scanner-step4/01_implementation.review.sql`, including source/amount validators, legacy translation, V2 saves, copy, visibility, management and lookup.
- iPhone `SharedImport/ExtensionSupport/HomeyRecipeV2Contracts.swift`, `HomeyRecipeV2Supabase.swift`, source/read models and synthetic checks.

The planned SQL, rather than an undeployed hosted endpoint or inferred documentation signature, defines these adapters. No hosted metadata or personal records were queried. Reference reports' live catalog observations were not independently reverified.

All application paths below are relative to `Homey/Features/Meals/`:

| File | Change |
| --- | --- |
| `Models/RecipeSourceMetadata.swift` (new) | Recipe-only four-value sources, attribution and quantity-kind types. |
| `Models/RecipeV2Contracts.swift` (new) | V2 payloads, immutable requests, typed results, errors, lookup bounds and isolated service. |
| `Services/RecipeV2Supabase.swift` (new) | Existing-client transport, independent hosted gate, session checks and SQLSTATE mapping. |
| `Models/Meal.swift` | Optional source attribution, revision and original servings/time fields; legacy decoding preserved. |
| `Models/GlobalMealModels.swift` | Optional attribution, revision, visibility and time fields; separate Community numeric/value and text quantity fields. |
| `Models/RecipeIngredient.swift` | Original text, kind, upper bound and source line, with original-text display preference. |
| `Models/RecipeStep.swift` | Optional step section. |
| `Models/MealEditorModels.swift` | Passive typed source/revision/lineage and quantity evidence in editor drafts. |
| `Services/MealEditorViewModel.swift` | Retain source/revision/raw fields through load, save snapshot, reset and ingredient duplication. Preserve Website V1 representation alongside original evidence. |
| `Services/MealService.swift` | Existing V1 Home boundary rejects a typed cookbook draft before network access. |
| `Services/GlobalMealsService.swift` | Same cookbook protection for V1 Community; optional visibility eligibility in existing discovery/detail reads without querying new columns. |
| `Views/GlobalMealsExploreView.swift` | Community ingredient display prefers original text and separate unit, avoiding duplicate unit rendering. |
| `Views/ImportedRecipePreviewView.swift` | Legacy Website draft adapter retains original amount/name evidence without changing its V1 representation. |
| `Tests/RecipeV2ContractChecks.swift`, `Tests/run-recipe-v2-checks.py` (new) | Offline production contracts, service gates, scope/cancellation, V1 builders and Website compatibility checks. |
| `Tests/run-quick-meal-checks.sh` | Includes the new source-model dependency when compiling the existing Meal model. |
| `Docs/CookbookScannerStep5iPad.md` | This report and cutover inventory. |

`MealPayloads.swift`, `RecipeImportModels.swift`, `RecipeImportSavePayloads.swift` and existing V1 request DTOs were inspected and retain their deployed shapes. The pre-existing Xcode `UserInterfaceState.xcuserstate` edit was left untouched. Synchronized Homey target membership includes the new Swift files without project edits.

## 2. iPad V2 sources

`RecipeSourceType` contains exactly `instagram`, `website`, `user`, `cookbook`. Legacy recipe values adapt at read/draft boundaries; Trip and Grocery source enums are unchanged.

Read headers use `source_title`, `source_author`, `source_page_number`, `source_url`. V2 requests use the SQL's nested `source` object with `type`, `title`, `author`, `page_number`, `url`. Recipe `title` remains separate from cookbook `source.title`. Cookbook title and author are required, page is optional and positive, and no fabricated cookbook URL is required. Non-cookbook authors are supported, as the SQL permits them; non-cookbook page numbers are rejected.

Home drafts retain origin Community ID separately from underlying source attribution. Current V1 Website `url` metadata patches remain operational; formal canonical attribution is prepared for the future atomic V2 save. Typed cookbook drafts cannot silently lose attribution through a V1 write.

## 3. Ingredients and quantities

Home read DTO: numeric `quantity`, authoritative `quantity_text`, `quantity_kind`, numeric `quantity_max`, separate `unit`, `source_line`.

Community read DTO: legacy text `quantity` (which can contain amount plus unit), authoritative `quantity_text`, numeric `quantity_value`, `quantity_kind`, `quantity_max`, separate `unit`, `source_line`. Community text quantity is never reused as Home numeric quantity.

V2 ingredient inputs always encode `quantity_text`, explicitly null for a missing amount. They omit numeric/kind hints, leaving deterministic parsing to Step 4 SQL. `1/2`, `1 1/2`, `½`, `1½`, `1–2`, `½–¾`, `to taste` survive as original expressions. No midpoint, zero, inferred unit conversion or rounded fraction hint is manufactured.

Loaded Home editor amounts prefer original text over numeric lower bounds. Community detail uses text+unit when formal text exists and otherwise preserves legacy combined text. Existing Website adapters keep their deployed V1 name/amount representation while retaining independent original amount/name evidence for V2; user edits override stale evidence. Incoming Website preview contracts do not supply a separate source line, so none is invented. Home source lines and step sections are retained when returned.

**Legacy limitation retained deliberately:** `MealService.decimalFromQuantityText` uses Foundation Decimal parsing before its fraction handling. It is not a complete expression parser and may accept numeric prefixes. No new V2 serialization uses that parser. Existing V1 saves cannot be advertised as lossless for all new expressions. Remove numeric conversion/repair dependencies at cutover after validating server copy and edit behavior.

## 4. Prepared services and exact SQL parameters

| RPC | Request keys | Result |
| --- | --- | --- |
| `save_meal_recipe_v2` | `requested_home_id`, `requested_meal_id`, `requested_expected_revision`, `requested_request_id`, `requested_recipe` | `meal_id`, `revision`, `outcome` |
| `save_global_recipe_v2` | `requested_request_id`, `requested_recipe`, `requested_contribution_acknowledged`, `requested_display_on_community` | `global_recipe_id`, `revision`, `status`, `display_on_community`, `outcome` |
| `set_global_recipe_visibility` | `requested_global_recipe_id`, `requested_display_on_community` | `global_recipe_id`, `status`, `display_on_community` |
| `lookup_community_recipes` | `requested_pages` | `contract_version`, pages, typed candidate IDs/revisions/source/evidence/review flags |
| `get_my_community_recipe_management` | Empty object; no named SQL arguments | At most 100 creator metadata rows, including hidden rows |

Home requests require caller-supplied stable meal/request UUIDs and nonnegative expected revision. Expected 0 means create; edits must use the actual returned/loaded revision. Immutable request values retain the same identity and payload on uncertain retries. The service verifies Home result identity and positive revision; visibility result identity is checked too. New attempts are not generated inside network methods.

SQLSTATE `40001` maps to a revision/request conflict. Unknown errors propagate; errors never become lookup misses or V1 writes. The service neither retries nor changes endpoint after an error.

Lookup input: at most 15 unique page IDs, required bounded titles, bounded attribution/page numbers, at most 200 ingredients/steps per descriptor, encoded input at most 256,000 bytes. Output must have the exact contract marker `homey-cookbook-lookup-v1`, the requested page ID set/count, valid miss/candidate status, at most five unique candidates per page and at most 256,000 encoded bytes. Management output is bounded to 100 unique IDs. These are post-decode output checks; SDK response buffering itself is not a streaming size limit.

Public payloads exclude Home notes, photo paths, draft status, origin overrides, ingredient notes and raw source lines. Non-user descriptions are not automatically contributed. Contribution acknowledgment is required. Explicit future UI acknowledgment/review integration is still a cutover requirement.

## 5. Hosted-disable and session protection

`RecipeV2Capability.hosted` is an immutable `.unavailable`. The service also defaults to unavailable. There is no setting, remote flag, endpoint probing or V1 fallback. Synthetic tests enable only an injected transport. The Supabase transport independently rejects calls even if a synthetic service capability is supplied.

No production screen/service instantiates the new V2 service. All five default-disabled service entry points and the independent SDK boundary are tested without networking.

The service requires a caller-supplied `isContextCurrent` closure and checks it, plus task cancellation, before and after transport suspension and on errors. At integration, capture the selected Home, authenticated account and a lifetime/session generation so logout, same-account relogin and switching away-and-back invalidate old work. A boolean comparing just the current Home ID is insufficient for those cases. Scope invalidation cannot undo a server commit; reconcile an uncertain result using the retained request identity.

The prepared SDK transport uses the existing Supabase client, obtains its session, verifies the user through Auth, rejects expired/mismatched identity, and checks cancellation and current session user after the response. It is unreachable while the hosted gate is disabled. No credentials or recipe-bearing errors were logged by new code.

## 6. Preserved production behavior and reachability

The editor still uses V1 `save_meal_recipe` and Community `save_global_recipe`. Home-only, Community-only and combined destinations, draft/publish rules, contribution receipts, photos and partial-save behavior retain their existing orchestration. Website import still invokes `import-recipe-url`. Add to Home still calls `add_global_meal_to_home`, then copies an image through existing upload and Home photo metadata update handling.

Favorites, collections, meal planning, leftovers, Calendar, Chores, Trips, authentication, Home selection and storage APIs were not rerouted. Explore, View All and direct detail retain their existing active queries; optional `display_on_community=false` is rejected locally if supplied, while absent V1 fields remain eligible. No query names an unavailable visibility column. Existing Community Delete remains; no unavailable Hide/Show action is shown.

**Reachability distinction:** `HomeDashboardView` launches `MealsHomeHubView`, with Quick Meal and existing-Home-recipe picking. The broader `MealsView` contains recipe library/editor/import/Explore/View All routes, but no production root instantiation of `MealsView` was found. Its preview is not proof of runtime reachability. This work preserves that source graph and does not redesign navigation.

**Groceries limitation:** this checkout's `GroceriesView` is a Coming Soon placeholder, not the iPhone grocery repository/provenance flow. No active iPad recipe-to-grocery ingredient mapper or separate numeric post-copy ingredient repair was found. Neither was fabricated or claimed tested. Any future grocery quantity display/scaling must use original text and preserve unrelated Grocery source enums.

## 7. V1-to-V2 call-site inventory

Paths use the Meals-relative prefix from section 1. Call sites were searched across all Homey Swift sources; protocol declarations alone are not runtime callers.

| Owner/current path | Actual call sites and current writes | Mandatory cutover |
| --- | --- | --- |
| `MealEditorViewModel.saveMeal` / `saveDraft` → private save/create/update helpers | `MealEditorView` invokes the view model; `MealsView`/`AddMealView`/import wrapper own editor routes in the broader graph. `createMeal`, photo-attach save, and `updatePersistedMeal` call `MealService.saveMealRecipe`. | V2 request ownership for each intended create/edit; stable IDs, revisions, auth/Home lifetime, reconciliation and partial-success retention. |
| `MealService.saveMealRecipe` | One low-level V1 Home RPC caller; also called by retained `saveImportedRecipe`. | Atomic formal source/quantity/lineage V2 payload. Keep V1 implementation until all consumers cut over. |
| `MealService.createMeal` | Direct `meals.insert`; protocol and implementation found, no production invocations found. | Confirm reachability again; migrate or retire only after full cutover. |
| `MealService.updateMeal` | Direct `meals.update`; actual caller is `GlobalMealsService.addGlobalMealToHome` photo attachment. | Photo content mutation must adopt current revision and a distinct stable V2 intent or approved modern photo contract. |
| `MealService.saveRecipe` | Deletes/recreates recipe children/container through direct table operations; protocol and implementation found, no production invocations found. | Replace with atomic V2 persistence if retained; do not remove based only on current search. |
| `MealService.saveImportedRecipe` | Uses V1 Home save, direct source/lineage patch and `recipe_imports` tracking. No external production invocation found. | Unify with V2 Home save; keep import tracking/duplicates and photo behavior. |
| `MealEditorViewModel.saveCommunityRecipe` | Community-only destination via `saveMeal`; invokes `GlobalMealsService.saveCommunityRecipe`. | Acknowledged public V2 request, immutable identity and result handling. |
| `MealEditorViewModel.commitGlobalRecipeIfNeeded` | Combined destination contributes first, then Home save; retains committed global ID for retries. Calls same Community service. No separate iPad saved-Home-contribution service was found. | Preserve destination ordering/partial results; explicit acknowledgment; canonical attribution and modern lineage. |
| `GlobalMealsService.saveCommunityRecipe` | One low-level V1 Community RPC caller; manual/url adapter and scalar UUID response decoder. | `save_global_recipe_v2` typed response, eligibility and visibility semantics; no fallback. |
| `MealEditorViewModel.createMeal`, `updatePersistedMeal`, `uploadPhotoIfNeeded` | Existing upload followed by V1 save to set primary path; imported image failures can retain saved recipe without image. | Each changed photo/content intent gets a new request identity and latest revision; timeout replay reuses original attempt. |
| `MealService.applyImportedRecipeMetadata` | Called after editor save; direct `meals` source type/url/origin/global/import timestamp patch, plus import tracking. | Move formal source/lineage into atomic V2 save; preserve tracking side effects and duplicate reconciliation. |
| `MealService.linkMealToGlobalRecipe` | Called after editor save for nonimported contribution; patches origin ID with Home scope. | Integrate validated origin ID/revision into the V2 save when applicable. |
| `MealService.markRecipeImportSaved` | Called by retained import save and metadata methods; `recipe_imports.update`. | Tracking is a separate import concern, not an alternate recipe-content save. Preserve authorized status changes. |
| Community Add to Home | Explore view model invokes `GlobalMealsService.addGlobalMealToHome`; retained two-UUID RPC, duplicate lookup, then optional image download/upload/`updateMeal`. | Use modernized server copy; preserve UUID contract, lineage, duplicate and photo-copy failure results. Remove no working copy API. |
| Copy → edit and quantities | Editor now loads original text/source; existing V1 numeric serialization remains. No iPad numeric post-copy repair writer found. | Preserve server lossless copy; revalidate origin revision before V2 edit; do not overwrite ranges/text with lower bounds. |
| Explore/View All/by-ID/detail | `fetchTrending`, `fetchMeals`, `fetchGlobalMeal`, `fetchDetail`; broader Explore/GlobalRecipesLibraryView use the same service. | Enable explicit server visibility filtering only after deployment; preserve local filtering/pagination and hidden/unavailable states. Add creator Hide/Show through management RPC. |
| Existing lifecycle metadata | Archive, favorite, collection, photo row/delete, recipe delete and planner writes remain in their existing services. | Audit revision invalidation and image references; do not indiscriminately replace unrelated lifecycle APIs with recipe saving. |

`homey_instagram_direct_lookup` has no iPad direct Swift caller found in this checkout. It remains a retained backend/import contract, not a new V2 endpoint. Do not change Instagram Trip behavior. There is no iPad Share Extension target to migrate here.

## 8. Tests executed and results

`python3 Tests/run-recipe-v2-checks.py`: **91 assertions passed**, plus production-routing assertions. Compiles production model/service code and the actual V1 parameter builders/Website draft adapter extracted into offline owners; an SDK double fails if network construction is reached. Covers all four sources, cookbook attribution/page validation, seven original quantity expressions/null, Home/Community shapes, exact argument names, stable identities/revisions/conflicts, acknowledgments, privacy, visibility/defaults, management, candidates/misses/bounds, disabled calls, no fallback, V1 Home create/edit/draft and Community builders, Website evidence and lineage, photo paths, task cancellation and context invalidation before/after responses.

Add to Home/import/photo network routing is checked from production source; this is not a live image upload, copy or hosted end-to-end test.

| Existing regression command under `Tests/` | Result |
| --- | --- |
| `run-apple-calendar-checks.sh` | Passed |
| `run-google-calendar-oauth-checks.sh` | Passed |
| `run-quick-meal-checks.sh` | Passed: Quick Meals, Auto Plan, menu routing, load/error contracts |
| `run-trips-hub-checks.sh` | Passed, including Calendar submission/reconciliation and Home/account scope |
| `run-apple-sign-in-checks.sh` | Passed |
| `run-google-sign-in-checks.sh` | Passed |
| `run-account-passkey-checks.sh` | Passed |
| `run-email-verification-checks.sh` | Passed |
| `run-password-recovery-checks.sh` | Passed |
| `run-household-invitation-checks.sh` | Passed |
| `run-device-unlock-checks.sh` | Passed 84 service checks and static contracts when run with preference access. Initial sandbox run failed child-process preference persistence; unchanged suite passed after rerun with access. |
| `run-display-name-checks.sh` | Passed |
| `run-profile-photo-checks.sh` | Passed |

Existing regressions are synthetic/mock/static checks, not real authentication, calendar-provider or household sessions. New Home/account cancellation checks exercise the prepared V2 service; existing production owner integration remains pending. No working iPad Grocery runtime suite exists. `git diff --check` passed.

## 9. Build outcome

**Passed:** Xcode **27.2 (27B52)**, scheme/target **Homey**, Debug, generic iOS Simulator, signing disabled. Pinned packages retained, including Supabase Swift **2.53.0** and GoogleSignIn **10.1.0**. DerivedData: `/tmp/homey-ipad-step5-build`; log: `/tmp/homey-ipad-step5-build.log`.

Command used `-disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile` and the existing cached SourcePackages checkout. The SDK's actual `rpc(_:params:)`, async Auth session/user and decoding APIs were inspected. Context7 returned v2.53.0 references; no SDK upgrade was made. The current Supabase changelog identifies a v3 alpha; it was not adopted.

The final build includes the new files. Pure V2 response/source DTOs explicitly opt out of the project's default MainActor isolation so Sendable response decoding is valid. Existing unrelated project concurrency warnings remain. A generic simulator build does not establish an installed simulator run, physical iPad behavior, provider authentication or hosted backend correctness.

## 10. Actual contract differences and remaining cutover gates

- API names are V2, but the SQL requires **`schema_version: 1`**. Sending 2 would fail.
- Community legacy `quantity` is text; numeric value is `quantity_value`. Home `quantity` is numeric. The write/read DTOs intentionally differ.
- Missing V2 amounts require explicit null `quantity_text`; omitting the field is rejected. Numeric/kind hints must agree exactly with server parsing, so this client omits them.
- SQL permits `source.author` for non-cookbook sources. The iPhone reference validator is stricter and rejects that case; the iPad adapter follows the actual SQL and only restricts non-cookbook page numbers. No iPhone edits were made.
- SQL requires an origin revision when an origin ID is submitted, but does **not** persist `origin_global_recipe_revision` on Home rows. The client does not pretend that column exists. A copied recipe must acquire a current eligible Community revision or use a carefully reviewed edit policy before V2 save. Do not substitute the Home revision.
- Home V2 internally calls the legacy `save_meal_recipe` helper in Step 4. Removing that SQL function before refactoring the dependency would break V2. Revisions can advance multiple times; use returned values.

Before enabling any hosted V2 capability:

1. Separately review, approve, deploy and validate the actual Step 4 package in an isolated environment; test Auth/RLS, grants, SQLSTATEs, request replay/conflict, visibility, source and lossless copy with real gateway roles. This step authorizes none of that deployment/reset work.
2. Integrate every retained recipe save in section 7 with stable request lifetime, loaded/returned revisions, Home/account generation guards and uncertain-result reconciliation. Preserve combined destinations and photo/import partial successes.
3. Coordinate iPhone and iPad rollout, modernized Add to Home and all Edge/server callers, including unavailable deployed-only code. Retain Instagram direct lookup and Trip envelopes.
4. Finish acknowledged contribution and creator management UI, canonical source filters and formal edit controls. Enable new-column filters only with backend readiness. Cookbook scanner/OCR/batch review remains a later step.
5. Verify copied-recipe revision handling, raw servings/time edits, original source/quantity lineage, photo attachment and all direct table writers. Eliminate numeric-only conversion/repair from future lossless paths; decide the fate of currently uncalled methods using another call-site audit.
6. Exercise manual/Website/Instagram saves, Explore/View All, Community Add to Home, favorites, collections, planner/leftovers, images, Calendar/Chores/Trips and authentication/Home switching on the coordinated deployed system. Groceries must be assessed against actual iPad functionality, not assumed iPhone parity.
7. Only after the full cutover succeeds, retire obsolete V1 Swift/SQL by verified dependency and exact signature. Do not delete V1 code now or enable only a capability constant and call that a migration.

No live V2 saves, hosted visibility changes, real cookbook imports, image uploads or backend cutover were verified in this preparation step.
