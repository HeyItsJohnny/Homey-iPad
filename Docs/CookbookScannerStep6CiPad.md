# Cookbook Scanner — Step 6C iPad Community Hide/Show

December 4, 2026. **Client preparation only. Production remains V1; hosted V2 remains unavailable.**

The existing iPad Community experience now has a prepared creator-only Hide action, bounded creator management/Show disclosure, gated discovery predicates and fail-closed public detail state. The legacy Delete action and implementation remain available only on the current legacy route. Modern routing refuses direct Community DELETE before constructing its query, regardless of hosted capability.

No SQL was executed, backend deployed, data reset, V1 implementation removed, Edge Function changed, dependency upgraded, scanner UI added or iPhone file modified.

## References and changed files

Inspected read-only iPhone references: `Docs/CookbookScannerStep6BiPhone.md`, actual `CommunityRecipeVisibility.swift`, `CommunityRecipeVisibilitySupport.swift`, relevant Explore/detail/query/action implementations and `Tests/CommunityVisibilityChecks.swift`. Reviewed current iPad Step 5F report, contracts, transport, coordinator/context and Community caller graph. Inspected actual Step 5C SQL bodies of `set_global_recipe_visibility` and `get_my_community_recipe_management` in the iPhone Step 4 review package.

The SQL requires exactly:

- `set_global_recipe_visibility(requested_global_recipe_id uuid, requested_display_on_community boolean)` → JSON `global_recipe_id`, `status`, `display_on_community`.
- `get_my_community_recipe_management()` → own metadata array: `global_recipe_id`, `title`, `status`, `display_on_community`, `revision`; ordered by ID, limited to 100.

The visibility function authenticates the actor, locks the row, restricts ordinary callers to the creator and prohibits restoring nonactive records. The management function scopes `created_by` to the authenticated actor. No Home ID, expected revision, visibility request UUID, hidden-content reader or pagination cursor was invented. Hosted grants/RLS/RPC exposure were not reverified because this is preparation against the undeployed package.

Files changed in this step, under `Homey/Features/Meals/` unless otherwise stated:

| File | Change |
| --- | --- |
| `Services/CommunityRecipeVisibility.swift` (new) | Shared release gate, scope-bound confirmation/management/mutation state, confirmed/uncertain invalidation events and validated public detail state. |
| `Services/CommunityRecipeVisibilitySupport.swift` (new) | Existing iPad auth/Home context and normal SDK configuration behind both release decisions. |
| `Views/CommunityRecipeManagementView.swift` (new) | Embedded creator disclosure plus shared discovery lifecycle modifier for Explore/View All. |
| `Services/GlobalMealsService.swift` | Modern DELETE refusal; centralized gated public query builder; explicit modern visibility eligibility and direct-ID validation. |
| `Services/GlobalMealsExploreViewModel.swift` | Scoped discovery configuration, request/detail generations, stale-page rejection, conservative error clearing and independent DELETE guard. |
| `Views/GlobalMealsExploreView.swift` | Integrated management in the two existing Community surfaces; modern creator Hide confirmation and public-detail revalidation; retained legacy Delete branch. |
| `Tests/CommunityVisibilityChecks.swift`, `Tests/Support/CommunityVisibilitySDK.swift`, `Tests/run-community-visibility-checks.py` (new) | Production state/query/Delete method execution with synthetic RPC, SDK and lifecycle boundaries; UI wiring checks. |
| `Docs/CookbookScannerStep6CiPad.md`, `Docs/CookbookScannerStep6CTestResults.json` | Report and durable validation summary. |

Earlier Step 5 changes and the pre-existing Xcode user-state edit remain in the working tree. No auth/Home generation system, project configuration or package pin was modified in Step 6C.

## 1. Community DELETE inventory

| Location | Existing behavior and real caller | Preparation |
| --- | --- | --- |
| `GlobalMealDetailView` in `GlobalMealsExploreView.swift` | Creator toolbar Delete Recipe button, Delete Community Recipe confirmation, private `deleteCommunityRecipe()` helper. Detail is presented from Explore and View All. | On modern routing with hosted capability, label becomes Hide from Community, eye-slash symbol and reversible-action confirmation. Modern branch never calls legacy helper. |
| `GlobalMealsExploreViewModel.deleteCommunityRecipe` | Called by that detail helper; delegates to service, removes local cards, clears selected detail and refreshes. | First guard refuses modern routing before delegation. |
| `GlobalMealsService.deleteCommunityRecipe(globalMealId:)` | Sole direct `global_recipes.delete()` implementation, checks returned deleted ID. | First guard refuses modern routing before Auth or query construction. Original implementation retained for V1. |

No additional iPad Community Delete buttons or direct Community DELETE implementations were found. Cards open the existing detail rather than having the iPhone's separate card-delete menu. Home recipe deletion, recipe-child lifecycle deletion, favorite/collection removal, planning, photo/lifecycle operations and unrelated modules are separate and unchanged.

## 2. Hide/Show behavior

The modern creator action is **Hide from Community**. It is shown only for the actual `createdBy` user from a successfully validated public detail, under the current auth/Home context. Missing users, missing creators and noncreators have no removal control. It does not inherit Home owner/admin privileges.

Hide prepares a scope-bound confirmation without writing. Cancellation clears that intent and sends nothing. Confirmation carries the captured identity/scope into the asynchronous action, sends false and waits for matching ID, desired boolean and valid postflight context. Pending operations show progress and block conflicting taps. No optimistic success or removal is claimed before server confirmation.

On confirmed Hide, discovery and detail snapshots are invalidated, current feeds reload and creator metadata refreshes. Home recipes, copies, original creator, source lineage, ingredients, photos and plans are not changed by this client action. SQL still supplies the real creator authorization.

**Show on Community** is available only for an active hidden item present in the current creator-management snapshot. Restore captures the current scope before scheduling its task, preventing a queued old-Home tap from operating after a scope change even when the same global metadata appears in the new Home. Nonactive, already visible, missing and stale-list items cannot be restored through the UI. Server status/authorization checks still handle races after the client read.

Failed, malformed, unauthorized or unknown changes never report confirmed success and never invoke DELETE, recipe-saving RPCs or an inverse visibility write. Management reloads for reconciliation. An additional uncertainty event clears/revalidates public snapshots without claiming that a requested hide/show succeeded. A stale post-response scope clears model state and emits no success into another session.

## 3. Creator management UI and design

A **My Community recipes** disclosure sits within the existing Explore and View All surfaces. It adds no navigation destination and does not make the broader Meals screen reachable from a different root. The current dashboard continues using `MealsHomeHubView`; broader Community/editor routes remain in the existing `MealsView` graph.

The disclosure loads only the authorized management endpoint. Rows show title, status, shown/hidden text and an eligible restore button. They do not open hidden public details or request hidden ingredients, directions, photos, source aliases or Home data. The DTO stores only the five management fields specified by SQL.

The UI explicitly says: **Up to 100 of your contributions are shown. This list may not include all of your recipes.** It does not infer completeness, totals, sorting by recency or pagination. Duplicate or oversized responses fail closed. Refresh failure clears restoration evidence and is distinct from a successful empty result.

Sky and Sand tokens, existing card radius/backgrounds, semantic text styles and native DisclosureGroup/confirmation controls are reused. Rows stack vertically, text can wrap, and management buttons have a 44-point minimum height. Status and visibility use text as well as symbols/colors; progress and errors are explicit. Hide is presented as reversible rather than styled as permanent deletion; the current V1 Delete retains its destructive role.

Apple Design references consulted: `accessibility.md › Vision`, `layout.md › Visual hierarchy / Adaptability`, `typography.md › Ensuring legibility`, `buttons.md › Content / Role`, `alerts.md › Content / Buttons`, `disclosure-controls.md › Best practices` and loading/iPad guidance. SwiftUI state/task and item-driven confirmation guidance was consulted. A compact restore-action reference was reviewed: [UI by Made Good Designs](https://madegooddesigns.com/inspiration/ui/version-history-mobile-minimal-5ff07d207356). No HTML, assets, palette or type system was imported. This is source/design review and compile evidence, not rendered Dynamic Type, contrast or VoiceOver certification.

## 4. Discovery and detail protection

`GlobalMealsService.publicRecipesQuery()` is the single public query boundary used by:

- Trending (`fetchTrending`).
- Explore/View All/filter/search pages (`fetchMeals`, retaining existing scan/filter/sort behavior).
- Direct global recipe read (`fetchGlobalMeal`), including import-origin lookup.
- Full direct detail (`fetchDetail`).

All continue using `status=active`. Only modern routing with hosted capability constructs `display_on_community=true`. Modern routing without capability throws before Auth or query construction. Capability alone on a legacy route leaves the V1 query unchanged. The V1 branch never names the undeployed visibility column in a projection or predicate. Modern decoded records require explicit true visibility and direct reads verify the requested ID; absence of the new field is tolerated only on V1.

The prepared `lookup_community_recipes` remains the existing doubly gated V2 service. Its SQL already restricts eligible candidates; no alternative hidden/public lookup was introduced. No iPad source-alias reader was found or added. Server RLS remains authoritative for every eventual hosted read and retained copy operation.

Feed reset and visibility events advance request/detail generations and cancel superseded paging/import refresh tasks. Late pages cannot reinsert hidden cards. Modern refresh failures clear public lists/details rather than retaining stale results. Scope-invalid content is also excluded from rendering before an asynchronous configuration task can run. Persistent Home copies and lineage are never deleted when invalidating discovery state. Modern copy/open actions use the current scoped view-model state, and copy intents capture their context before queuing asynchronous work.

Modern detail renders only `CommunityRecipeAccess.detail` after a successful current-context, matching-ID, active-and-visible read. The presentation card is not rendered as a modern fallback. Before revalidation, public detail content is cleared. Hidden, missing, wrong-ID, failed, canceled and stale reads remain unavailable; Retry is explicit. V1 detail keeps its existing presentation path.

## 5. Lifecycle and local invalidation

Explore/View All revalidate on foreground and relevant local recipe/visibility notifications. Creator metadata refreshes while its disclosure is expanded and active. Management loads coalesce, and a pre-mutation management response cannot overwrite newer mutation state. Scope/expansion tasks cancel with view lifecycle; queued restore actions carry their original scope.

Each open modern detail owns exactly one task with a **15-second** polling interval. Reads occur only while active, outside confirmation and pending mutation; foreground, Retry and relevant local events also revalidate. Concurrent detail refreshes coalesce. No timer publisher, app-wide polling service or periodic background request was added. View disappearance retires public/detail/management state and prevents queued refreshes from restarting reads.

The poll detects changes on another device eventually; it is not instantaneous remote revocation. Already downloaded data cannot be recalled, and a client rejecting a stale response cannot undo a server operation that committed before its scope changed. RLS and the retained copy RPC must still recheck eligibility at the gateway/server boundary.

Confirmed visibility events identify recipe ID, actor, Home and the confirmed boolean. Uncertain events carry identity only. Current-user Community views invalidate and requery on either event; uncertainty is not interpreted as a confirmed Hide. Existing recipe-save/Add to Home notifications continue to refresh supported Community state.

## 6. Home/account scope and authorization

This step reuses Step 5F's `RecipeSaveContext` and existing auth/Home generations. No second account store or lifecycle generation system was introduced.

Models capture user ID, Home ID and generation, validate before/after awaits and suppress superseded results. UI management rendering checks that its model still matches the current context. Wrong-user results cannot briefly display while a task restarts. Home switching, away-and-back, logout/relogin, invalidation and canceled work retire old metadata, detail and request evidence. A captured old confirmation or restore scope cannot be reused in a new session.

Creator and status checks improve UI safety; they do not replace SQL authorization, row locking, grants or RLS. Real account/membership/token races remain part of gateway/device validation before activation. The minimal management DTO has no creator override, full hidden recipe payload or Home authorization claim.

## 7. Legacy production protection

The release constants are unchanged:

```swift
RecipeSaveRouting.production == .legacy
RecipeV2Capability.hosted == .unavailable
```

`CommunityVisibilityRouting.isEnabled` requires both decisions. With current production routing, Delete still works, Hide/Show and management UI are absent, no visibility/management RPC is called and no query references an undeployed visibility column. There is no UserDefaults switch, endpoint probe or error-driven fallback.

When modern routing is eventually selected, direct Delete is independently blocked in view, view model and service. Routing without hosted capability exposes no Hide/Show controls and fails closed at discovery and service boundaries. Synthetic test flags exist only in a temporary compiled fixture; production constants and the SDK's independent hosted gate remain unchanged.

Current Add to Home, Home/Community saves, photos, favorites, collections, planner/leftovers, Quick Meals/Calendar, Apple/Google Calendar, Chores, Trips, authentication, biometrics/passkeys and Home selection were not rerouted. Existing iPad Groceries is a placeholder, not an assumed iPhone grocery implementation.

## 8. Tests and build

**All 17 selected suites pass.** Persistent summary: `CookbookScannerStep6CTestResults.json`.

| Suite | Result |
| --- | --- |
| `python3 Tests/run-community-visibility-checks.py` | **57 executed assertions**, plus UI/lifecycle/routing wiring checks. |
| `python3 Tests/run-recipe-v2-checks.py` | **91 assertions passed**. |
| `python3 Tests/run-recipe-v2-checks.py RecipeSaveCoordinatorChecks.swift` | **55 assertions passed**, including retained copy/photo/replay/context behavior. |
| `python3 Tests/run-recipe-v2-checks.py RecipeSaveEditorChecks.swift` | **21 assertions passed**, including retained Home/Community/Website/photo routing. |
| `run-apple-calendar-checks.sh` | Passed |
| `run-google-calendar-oauth-checks.sh` | Passed |
| `run-quick-meal-checks.sh` | Passed |
| `run-trips-hub-checks.sh` | Passed |
| `run-apple-sign-in-checks.sh` | Passed |
| `run-google-sign-in-checks.sh` | Passed |
| `run-account-passkey-checks.sh` | Passed |
| `run-device-unlock-checks.sh` | Passed, including child-process preference restoration with preference access |
| `run-email-verification-checks.sh` | Passed |
| `run-password-recovery-checks.sh` | Passed |
| `run-household-invitation-checks.sh` | Passed |
| `run-display-name-checks.sh` | Passed |
| `run-profile-photo-checks.sh` | Passed |

Shell script names above are under `Tests/`. The **224 separately counted assertions** comprise 57 new visibility assertions and the 167 existing recipe assertions; other regression suites have their own checks.

New tests execute the production visibility/access/feed state machines and extracted actual query/Delete method bodies against synthetic RPC and recording SDK boundaries. Coverage includes creator/noncreator/nil/wrong-user exclusion, preparation/cancellation/confirmation, matching/mismatched/failed/unknown results, restoration eligibility/status race, exact 100-record bound/overflow, duplicate taps/loads, old confirmations/restore scopes, stale management/detail/pages, immediate hidden-state invalidation, V1 query/Delete behavior, modern query predicates/DELETE refusal, missing capability and independent hosted disable. The fake transport rejects any unexpected recipe-save/DELETE fallback.

The actual compiled release constants are asserted unchanged before creating mutable copies in the temporary harness. The fixture replaces service ownership/network/Auth/Home boundaries; it never reaches a hosted database or uses personal records. UI confirmation labels, creator branches, disclosure placement, active polling and unavailable detail gating are checked from source and compiled. No interactive SwiftUI confirmation, live RLS, real provider/session, physical image, device or accessibility test is claimed. Initial test-fixture class/async-expression compilation issues were corrected; final checks have no failures.

**BUILD SUCCEEDED:** Xcode **27.2 (27B52)**, Homey scheme/target, Debug, generic iOS Simulator, signing disabled. Existing package pins were retained, including Supabase Swift **2.53.0** and GoogleSignIn **10.1.0**. `Package.resolved` is unchanged. Build uses `-disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile`, cached SourcePackages and `/tmp/homey-ipad-step6c-build` DerivedData. No new target or navigation root was introduced.

Final build log: `/tmp/homey-ipad-step6c-build.log`; suite logs: `/tmp/homey-ipad-step6c-*.log`. `git diff --check` passes. Existing unrelated concurrency/SDK/deprecation warnings remain. A simulator-target compile does not establish an installed runtime or hosted gateway result.

## 9. Remaining backend/gateway blockers

1. Separately authorize, deploy and gateway-test the current reviewed SQL package. This client task authorizes no deployment, test-data reset or write-pause operation.
2. Verify exact RPC exposure/signatures, grants, creator ownership, authentication/anonymous/expired/wrong-user behavior, nonactive restore denial and real concurrent changes with approved isolated gateway tokens.
3. Verify active-plus-visible RLS for every discovery/detail/source-alias/lookup/copy path. Local predicates are not an authorization boundary. Confirm direct Community DELETE is unavailable to modern ordinary clients as expected by Step 6A.
4. Exercise actual iPad confirmation/cancellation, Dynamic Type/VoiceOver, foreground/background, multiple windows, Home/account switching, token refresh, permission changes, external Hide detection, unknown replies and termination/reopening.
5. Verify deployed Home-copy/source/photo/planner preservation and unchanged Website/Add to Home/Home/Community saving with coordinated iPhone/iPad releases. No hidden public reader or permanent-delete fallback should be enabled for recovery.
6. Review coordinated release routing/capability activation separately. Keep both current constants unchanged until those gates pass. Retire obsolete V1 code/RPCs only in the later approved migration phase.

## 10. iPhone/iPad visibility parity

| Behavior | iPad preparation |
| --- | --- |
| Current V1 Delete retained; modern direct DELETE denied | Implemented in all three local layers; actual service method tested |
| Creator-only Hide, confirmation and validated success | Implemented in the existing iPad detail action; confirmation state tested |
| Minimal creator management and eligible Show | Implemented as a disclosure in existing Explore/View All; cap/completeness warning included |
| No hidden public detail access | Implemented; management metadata has no reader/navigation into hidden content |
| Active-plus-visible modern reads; no V1 new-column reference | Centralized and executed against a recording query boundary |
| Feed/page/detail invalidation | Implemented with request generations and scoped local events; late page/detail tests pass |
| Failed/unknown changes | No success/fallback; authoritative metadata reconciliation and conservative public invalidation |
| Home/account generation and duplicate/stale protection | Uses existing iPad Step 5F context; queued confirmations/restores remain scope-bound |
| Foreground/local events and open-detail polling | Implemented; one active detail task, paused while background/confirming/mutating |
| Home copies/source lineage/photo/plan preservation | No client mutation of those objects; real deployed preservation still requires gateway/device tests |
| Platform differences | iPad has one existing detail Delete action and separate Explore/View All surfaces; no iPhone card menu, AppSession, Share Extension or Grocery feature was invented |
| Hosted activation / live verification | Still disabled and unverified on this preparation step |

The local iPad permission mismatch identified by the Step 6A audit is addressed in the prepared modern route. This is not deployment approval or a live activation result.
