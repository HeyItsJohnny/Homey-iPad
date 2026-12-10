# Cookbook Scanner — Step 5F iPad V2 save integration

December 4, 2026. **Local client implementation and offline verification only. Production remains V1; hosted V2 is disabled.**

The iPad editor, Community contribution destinations, Website review and Community copy/photo flows now have conditional V2 routes through scoped save coordinators. Retained direct-content APIs have full-content owner adapters and fail closed if future modern routing reaches an ownerless legacy writer. No V1 implementation was deleted.

References were available and inspected read-only in Homey-iPhone: Step 5E report and actual shared coordinator, V1-to-V2 inventory, Step 5C SQL refactor report, shared V2 contracts/SDK adapter, editor/context implementation and coordinator tests. The current iPad Step 5B report/contracts and actual updated `supabase/review/cookbook-scanner-step4/01_implementation.review.sql` were inspected. In the current prepared package, Home V2 calls the independent private `cookbook_save_home`, not V1. No SQL was executed here.

## 1. Files modified

Paths below are relative to `Homey/Features/Meals/` unless otherwise stated. Earlier Step 5B changes and the pre-existing Xcode UI-state edit remain in the working tree.

| File | Step 5F change |
| --- | --- |
| `Services/RecipeSaveCoordinator.swift` (new) | Central release route, one scoped owner per recipe, immutable pending requests, revisions, destination and photo stages. |
| `Services/RecipeSaveContext.swift` (new) | Captured user/Home/session-generation validation. |
| `Services/RecipeCommunityCopyCoordinator.swift` (new) | Retained copy operation plus independently retryable V2 photo attachment. |
| `Services/RecipeSaveAdapters.swift` (new) | Owner-aware full-content replacements for legacy save/header/child/import/source/lineage APIs; scoped media/tracking defaults for injected services. |
| `Models/RecipeSaveDraftMapping.swift` (new) | Lossless full Home snapshot for copy-photo saves; truthful typed Community result messages. |
| `Models/RecipeV2Contracts.swift` | Bounded recipe lists/title, required ingredient-name validation and explicit timer validation; existing schema version and quantity/privacy contracts retained. |
| `Services/RecipeV2Supabase.swift` | Doubly gated hosted-owner factory; definite SQL rejection classification; existing independent transport gate retained. |
| `Models/MealEditorModels.swift` | Combined destination and explicit draft intent. |
| `Models/Meal.swift` | Optional deployed `is_draft` read field. |
| `Services/MealEditorViewModel.swift` | Integrated modern branch, owner lifetime, acknowledgment snapshot, scoped imports/photos, source/revision/draft/raw-text retention, partial results and retries. |
| `Views/MealEditorView.swift` | Captures/invalidate modern scope, future acknowledgment dialog, modern text-quantity keyboard and stale photo-picker result protection. |
| `Services/MealService.swift` | Legacy content-writer routing guards; scoped Storage/photo-row upload and import-tracking overloads. Existing V1 APIs retained. |
| `Services/GlobalMealsService.swift` | Guarded legacy writes, scoped retained copy/V2 photo branch and per-copy retry owner cache. |
| `Services/GlobalMealsExploreViewModel.swift` | Scoped copy dispatch, stale-result protection and modern partial-photo retry availability. |
| `Views/GlobalMealsExploreView.swift` | Explore, View All and detail copy buttons capture modern context only when modern routing is selected. |
| `Homey/Features/Authentication/Services/AuthenticationService.swift` | Recipe-only generation changes on session clearing/non-ready authentication; same-account token refresh does not rotate it. Authentication decisions are unchanged. |
| `Homey/Features/HomeOnboarding/Services/HomeService.swift` | Recipe generation rotates on selected Home changes, detecting switching away and back. |
| `Tests/RecipeSaveCoordinatorChecks.swift` (new) | Stateful synthetic backend receipts/revisions, owner/context/copy/concurrency/cancellation checks. |
| `Tests/RecipeSaveEditorChecks.swift`, `Tests/Support/RecipeSaveEditorHarness.swift` (new) | Actual extracted editor routing/validation/save methods with offline service/image/legacy-orchestration boundaries. |
| `Tests/run-recipe-v2-checks.py` | Builds contracts, coordinator and editor suites; verifies retained legacy routing/guards and generation wiring. |
| `Docs/CookbookScannerStep5FiPad.md`, `Docs/CookbookScannerStep5FTestResults.json` | Report and durable validation summary. |

No project settings, dependency pins, entitlements, Edge Functions, SQL package, backend configuration or iPhone files were changed. No recipe data or Storage objects were deleted.

## 2. Coordinator architecture

`HomeyRecipeSaveCoordinator` is a MainActor object owned by the existing ObservableObject editor. It follows the iPhone Step 5E behavior without introducing AppSession, another global state system or an iPad extension.

The editor selects either its retained legacy save method or `saveModern`. The modern method uses one owner for Home, photo attachment and Community stages. Explicitly injected owners enable offline tests; normal construction uses `RecipeSaveOwnerFactory.hosted` and requires both release gates.

`RecipeSaveContext` captures user ID, Home ID and independent auth/Home generations. Checks occur before/after awaited operations, on scope invalidation, and between remote download, Storage upload, photo-row creation and import tracking. Context also checks authenticated, unexpired session identity and current Home membership state; the SDK transport verifies Auth and the prepared SQL independently enforces locked Home membership. Local scope checks are not an authorization substitute.

Auth generation rotates when a session is cleared or non-ready authentication starts; ordinary same-account token refresh keeps it. Home generation changes on actual selection changes, including away-and-back. View disappearance invalidates the editor owner. Once invalidated, the old recipe session cannot silently become a save into a new Home.

## 3. Integrated flows and active callers

| Workflow | Current production route | Prepared V2 route |
| --- | --- | --- |
| Manual Home create / publish | `MealEditorView` → view model → V1 Home save | Same entry point → scoped owner, stable meal UUID, expected revision 0. |
| Existing Home edit / draft | View model's retained update path → V1 | Loaded revision and full source/ingredient/step/draft snapshot → owner. |
| Website URL import / imported review | `import-recipe-url` → imported editor → V1 | Existing extractor unchanged; reviewed editor → same modern owner. |
| Home-only | Existing destination flags | Home stage only; no Community write or acknowledgment inferred from Home success. |
| Community-only | Existing `saveCommunityRecipe` → V1 | Explicit acknowledgment → public payload → Community stage only. No Home row or Home image upload. |
| Home + Community | Retained V1 contribution/save orchestration | Home first, optional photo, explicit Community contribution; independently retained results and retries. |
| Home photo attachment / replacement / removal | Existing upload and V1 content save | Same Storage/reference handling, then distinct revision-aware full-content request; removal sends null. |
| Community Add to Home | Existing two-UUID `add_global_meal_to_home` → UUID; existing image path update | Same retained copy contract → lossless loaded Home snapshot → scoped V2 photo attachment. |
| Copy → edit | Existing editor / V1 | Full source/raw quantities retained; server-held origin remains intact without inventing a Community revision. |

Supported recipe editor screens live in the broader `MealsView` graph through AddMealView, import wrapper, recipe library, Explore and View All. The current dashboard still launches `MealsHomeHubView`, with Quick Meals and existing-Home-recipe picking. No production root instantiation of broader `MealsView` was found; its preview is not runtime reachability evidence. Navigation was not changed to expose previously unreachable screens.

Current iPad Website extraction remains supported; no new Instagram extractor, Share Extension, scanner camera/OCR or iPhone Grocery workflow was invented. Instagram attribution in existing/copied recipes is retained by canonical source models.

## 4. Stable IDs, revisions and uncertainty

- New owner: one meal UUID before any write; expected revision 0.
- Existing owner: requires actual loaded revision. Missing edit revision fails with reload-required.
- Each distinct intent gets a request UUID. Requests are frozen before sending, including target, expected revision, source, quantities and contribution choices.
- Unknown response: retain the exact request. Retry replays it before applying a changed valid intent. A confirmed unchanged intent produces no duplicate write.
- Success: adopt the returned revision verbatim. Tests use increments of seven; neither initial revision 1 nor +1 is assumed.
- SQLSTATE 40001: conflict/reload; subsequent writes stop. No overwrite, silent retry with a newer token, or V1 fallback.
- Definite SQL validation/authorization/constraint rejection: allow a corrected new intent. Unknown/malformed response and network uncertainty retain pending identity.
- Concurrent taps fail busy. Cancellation rejects stale confirmation and preserves uncertain requests for an explicit retry in the same valid owner lifetime.

The owner is in memory, like the iPhone reference. This is not a durable cross-process save journal. Closing the owner or OS termination does not automatically replay drafts; deployment/device reconciliation behavior still needs validation.

## 5. Sources, quantities and Community behavior

Recipe title remains separate from cookbook title. Canonical types remain exactly instagram/website/user/cookbook. Book title, author and page survive load, snapshot, duplication/editing and V2 encoding. Ordinary publisher-title edits update non-cookbook attribution without overwriting a book title. Original servings/time strings remain until corresponding controls change. Loaded draft state and private step-photo/section references are retained.

The SQL requires **`schema_version: 1`**, despite V2 API names. Missing ingredient amounts encode explicit null `quantity_text`. V2 does not use the legacy numeric parser or send guessed quantity/kind hints. Slash/mixed/Unicode fractions, ranges and text expressions remain authoritative. Home numeric `quantity` and Community text `quantity`/numeric `quantity_value` remain separate read shapes.

Modern Website editing shows original amount expressions in the quantity field and retains instruction sections separately. Current V1 import representation stays unchanged. The modern quantity editor supports text entry; the V1 keyboard is unchanged.

The future modern editor asks explicit acknowledgment for the reviewed draft before public submission. Edited content requires acknowledgment again. Community responses preserve created/existing/replayed, revision, status and visibility. An existing/replayed or hidden response is not described as a newly published contribution. New eligible contribution requests default `display_on_community` to true.

Public payloads exclude Home notes, ingredient notes, primary/step image paths, draft/origin fields and raw source lines. Imported descriptions are not automatically published. No cookbook page photographs are submitted. Attribution/acknowledgment does not establish rights to content.

Home and Community stages have independent confirmation state. A failed Community stage after Home success reports that Home is saved and replays only the pending Community request. Turning sharing off does not claim an already-sent unknown Community request was withdrawn. Dropping a destination with an earlier unknown request also does not falsely report the whole operation complete.

Visibility management remains disabled and no Hide/Show control was exposed. Existing Explore, View All and Delete behavior remains on the production route.

## 6. Photos, metadata and origin links

Home content is saved before a new photo upload. A confirmed upload path is cached, then attached using another stable V2 request and the current returned revision. Attachment timeout replays the exact attachment rather than creating another recipe or re-uploading a confirmed image. Upload failure retains Home success. Existing signed Home photos retain their stored paths on ordinary edits; they are not downloaded/re-uploaded as imports. Explicit removal clears the cached selection and path.

Scoped upload retains the existing bucket, path builder, no-upsert policy, image reference triggers, photo-row creation and nonfatal photo-row insertion behavior. The legacy overload keeps its existing error contract; the modern overload propagates scope cancellation before later stages. No Storage cleanup/physical deletion behavior was added.

Modern imported source/title/author/page and origin fields are part of atomic V2 content, without a later direct header patch. `recipe_imports` status tracking remains a distinct authorized side effect, validated against the same owner; failure can be retried without another recipe creation.

For a new import with an explicit known global ID, the editor reads its eligible Community row and freezes its actual revision before saving. No Home revision is substituted. An ordinary edit of an already-copied Home recipe omits a new origin selection: the current SQL retains the stored lineage. An explicit new-link adapter requires both Community ID and revision. Contributions do not silently replace an existing Home origin or underlying source with the contributor's identity.

Retained Add to Home uses exactly `requested_global_meal_id`, `requested_home_id` and its UUID result. The copy coordinator remembers a confirmed copy, checks existing copies/photos and retains a photo owner for retries. It does not perform numeric-only child repair. Unknown copy results can be reconciled by the retained duplicate lookup/server contract on retry.

## 7. Production protection

Both values remain unchanged:

```swift
RecipeSaveRouting.production == .legacy
RecipeV2Capability.hosted == .unavailable
```

The route is a separate code-level release decision. There is no UserDefaults activation flag, remote flag, endpoint probing or error-driven fallback. Changing only capability cannot switch production saving. A modern ownerless legacy content writer fails before its network call; it does not bypass revision validation.

The hosted-owner factory checks both gates. The SDK transport has another independent hosted-disable check. Synthetic owners use injected transports; they cannot enable SDK RPCs. Current production Home/Community saves still use their retained V1 calls.

Archive, favorite, collection, planner, leftovers, Quick Meals, Calendar, Chores, Trips, auth, passkey, biometric, Home-selection and deletion/lifecycle APIs were not routed through recipe content saving. The auth/Home edits expose recipe scope generations without changing their authentication/selection decisions.

## 8. Direct-write inventory and modernization

| Method/path | Actual callers found | Modern preparation |
| --- | --- | --- |
| `MealService.saveMealRecipe` | Editor create/update/photo helpers; retained import-save wrapper | Main editor routes directly through owner; full-content owner overload provided. Ownerless legacy API guarded on modern routing. |
| `MealService.createMeal(payload:)` | Declaration/implementation only; no production invocations found | Full-draft `createMeal(...owner:)`; legacy insert retained and guarded. |
| `MealService.updateMeal(payload:)` | Existing Add to Home photo update on legacy branch | Modern copy uses coordinator photo attachment. Full-draft owner overload; guarded legacy header update. |
| `MealService.saveRecipe` | Declaration/implementation only; no production invocations found | Full-draft owner adapter replaces separate container/child saving. Original implementation retained and guarded. |
| `MealService.saveImportedRecipe` | Retained declaration/implementation; no external production invocation found | Owner overload carries original evidence; known origin requires its eligible snapshot/revision; tracking remains separate. |
| `MealEditorViewModel.saveCommunityRecipe` | Community-only legacy destination | Modern destination is handled by same scoped owner, acknowledgment and typed result. |
| `commitGlobalRecipeIfNeeded` / Community service | Combined V1 editor path | Modern Home/Community stages retain their own requests/results. Typed Community owner adapter provided. |
| `applyImportedRecipeMetadata` | Post-save legacy editor; separate retained import helper has analogous patch | Modern source metadata goes into full V2 content. Owner-aware adapter provided; old header patch guarded. |
| `linkMealToGlobalRecipe` | Post-save legacy editor | Explicit owner-aware full-content new-link adapter with Community revision; old direct patch guarded. |
| Photo header attachment | Legacy editor's second V1 save and Add to Home `updateMeal` | Owner creates separate content/photo request with actual revision. |
| Storage and `meal_photos` rows | Existing upload service | Scoped overload validates between operations; reference guards and nonfatal row behavior retained. These do not replace the revision-aware header attachment. |
| `recipe_imports` tracking | Legacy import methods; modern completion | Separate scoped tracking, not an alternate recipe-content writer. |
| Community copying | Explore, View All and detail → Explore VM → global service | Retained RPC; copy coordinator plus V2 photo owner. No new numeric repair. |

No implementation was retired merely because it appeared unused. Modern adapters accept a full recipe draft rather than attempting to reconstruct lossless data from a legacy numeric-only child payload. Owner adapters compile in the app; runtime offline coverage focuses on the coordinator, actual editor branch and copy orchestration. Unused legacy APIs are not claimed as new user-facing features.

## 9. Tests executed

| Command | Result |
| --- | --- |
| `python3 Tests/run-recipe-v2-checks.py` | **91 assertions passed**, plus routing/guard checks. Four sources, attribution, quantities, DTO shapes, named parameters/results, visibility/lookup and independent hosted-disable protection; retained actual V1 parameter builders/Website adapter. |
| `python3 Tests/run-recipe-v2-checks.py RecipeSaveCoordinatorChecks.swift` | **55 assertions passed**. Stateful create/edit, stable replay, +7 revisions, conflict/rejection, photos, destinations, privacy, changed intents after unknown results, copy/photo retries, real context validation against fake lifecycle services, concurrent taps, cancellation before/during requests and exact reconciliation. |
| `python3 Tests/run-recipe-v2-checks.py RecipeSaveEditorChecks.swift` | **21 assertions passed**. Actual extracted editor methods: Home/draft/edit, acknowledgment, Community-only/combined, partial failure/retry, photo failure/retry, Website amounts, known origin revision/tracking, permissions, stale suppression, hosted factory disabled, existing signed-photo preservation and V1 route selection. |

**167 separately counted assertions passed.** Editor harness replaces platform image/network boundaries and the old legacy orchestration body; it does not run UIKit, real Storage or a live V1 RPC. V1 parameter builders/UUID decoder are executed separately, and retained production call sites/guards are checked from source. This distinction matters when assessing runtime coverage.

All 13 existing suites passed:

| Script under `Tests/` | Result |
| --- | --- |
| `run-apple-calendar-checks.sh` | Passed |
| `run-google-calendar-oauth-checks.sh` | Passed |
| `run-quick-meal-checks.sh` | Passed: Quick Meals, Auto Plan, menu routes and independent loading |
| `run-trips-hub-checks.sh` | Passed, including Calendar submission and Home/account scope |
| `run-apple-sign-in-checks.sh` | Passed |
| `run-google-sign-in-checks.sh` | Passed |
| `run-account-passkey-checks.sh` | Passed |
| `run-device-unlock-checks.sh` | Passed, including child-process preference restoration with required preference access |
| `run-email-verification-checks.sh` | Passed |
| `run-password-recovery-checks.sh` | Passed |
| `run-household-invitation-checks.sh` | Passed |
| `run-display-name-checks.sh` | Passed |
| `run-profile-photo-checks.sh` | Passed |

`git diff --check` passed. No final test failures remain. Logs are `/tmp/homey-ipad-step5f-*.log`; persistent summary is `CookbookScannerStep5FTestResults.json`.

## 10. Build outcome

**BUILD SUCCEEDED:** Xcode **27.2 (27B52)**, Homey scheme/target, Debug, generic iOS Simulator, signing disabled. Existing pinned packages were used, including Supabase Swift **2.53.0** and GoogleSignIn **10.1.0**. `Package.resolved` is unchanged.

Build flags included `-disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile`. DerivedData is `/tmp/homey-ipad-step5f-build`; log is `/tmp/homey-ipad-step5f-build.log`. The final build includes all modern routes and scoped-media refinements. Existing unrelated actor-isolated decoding/SDK and UIRequiresFullScreen warnings remain; no project-wide concurrency migration was undertaken.

Current SDK documentation was checked using Context7's v2.53.0 references and the existing pinned source patterns. The [Supabase changelog](https://supabase.com/changelog.md) lists a v3 alpha; no dependency upgrade was adopted.

This is a compile, not an installed iPad/simulator interaction run, real sign-in, camera, accessibility or provider-calendar test.

## 11. Remaining cutover blockers

1. V2 SQL is not deployed. Separately review/approve/deploy and gateway-test the current independent Step 5C core, grants/RLS, source/quantity rules, replay/conflict, origin eligibility, copy and Storage triggers. No SQL/reset/deployment authorization is inferred from this task.
2. Keep both release gates disabled until coordinated backend/iPhone/iPad readiness is reviewed. Changing only capability is not migration.
3. Validate real iPad session restoration/refresh/logout, same-user relogin, Home changes, permission removal and cancellation at network boundaries. An already-committed server operation cannot be undone by rejecting a stale client response.
4. Validate actual image uploads, ambiguous upload outcomes, reference retention and cleanup. A confirmed upload is cached; a lost Storage upload response is not a durable upload receipt and may leave an unreferenced object under existing cleanup policy. No physical cleanup was tested or changed here.
5. Exercise end-to-end manual/draft/edit/Website/Community destinations, copied-recipe edits, partial/unknown saves, acknowledgment and correct created/existing/replayed visibility messaging on the deployed system. Add Hide/Show management only after backend availability and UI integration review.
6. Confirm OS termination/reopening reconciliation requirements. This owner intentionally matches iPhone's in-memory lifetime; no automatic cross-process replay or new persistent recipe cache is provided.
7. Re-audit all client/server/Edge callers after coordinated rollout. Only then retire obsolete V1 Swift and exact SQL signatures. Current V1 code, current Community Delete and lifecycle APIs remain intact.

No live V2 save, real backend/device behavior, hosted visibility action, production data deletion or paid extraction was tested.

## 12. iPhone/iPad behavioral parity checklist

| Contract | iPad status |
| --- | --- |
| Stable meal/request IDs and expected revision 0/create | Implemented; synthetic tests pass |
| Loaded/returned edit revision, no +1 assumption | Implemented; +7 test backend |
| Unknown-result exact replay before changed intent | Implemented; tested |
| Conflict reload and no V2-to-V1 fallback | Implemented; tested |
| Scoped user/Home/generation and stale cancellation | Implemented using separate iPad Auth/Home services; tested with synthetic boundaries |
| Home-only, Community-only, combined / partial retries | Implemented through existing editor; tested |
| Explicit contribution acknowledgment and private/public separation | Implemented on modern route; tested; production controls unchanged |
| Cookbook attribution, original quantities, draft/step-photo metadata | Preserved through modern model/editor/coordinator |
| Home-first photo upload and revision-aware attachment | Implemented; failed upload/unknown attachment retry tested |
| Retained Add to Home UUID/deduplication and modern photo | Implemented; copy/photo orchestration tested |
| Existing-copy lineage policy | Same omit-new-selection policy; explicit new origin requires actual Community revision |
| Central route legacy + hosted capability unavailable | Both retained; tested |
| V1 retention and no deployment | Preserved |
| iPhone AppSession / Share Extension / Instagram extraction | Platform-specific; not copied into iPad |
| Groceries | Current iPad placeholder, not iPhone parity; no active grocery pipeline was invented or claimed tested |
| Live gateway, actual device and OS-termination behavior | Still required before cutover on both platforms |
