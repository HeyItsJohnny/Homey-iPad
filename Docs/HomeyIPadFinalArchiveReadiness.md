# Homey-iPad final implementation and manual archive readiness

December 6, 2026 · Homey scheme / Homey target · Xcode 27.2 (27B52)

**Local implementation, offline verification, and normal Debug/Release generic-device builds are complete.** Recipe content uses V2 exclusively. Cookbook capture, local OCR, Community reuse, draft review, per-page saving, and Community Hide/Show are implemented. The iPhone-owned `homey-cookbook-extractor` is **not deployed**; AI extraction reports unavailable until a separately authorized deployment. This is the remaining backend dependency.

The developer must perform the signed Archive/upload and physical iPad/TestFlight acceptance. Compilation and synthetic checks do not establish hosted workflow or device UI correctness. No Archive, IPA export, upload, simulator runtime, paid extraction, SQL deployment, Edge deployment, or hosted data mutation was performed.

Machine-readable evidence: [HomeyIPadFinalReadinessResults.json](HomeyIPadFinalReadinessResults.json). Earlier Step 5/5F/6C reports remain historical preparation records; their disabled-routing/V1-retention statements are superseded by this report.

## 1. Project preservation and implementation scope

The existing modified and untracked implementation was inspected and extended. Existing Xcode UI state and the developer's already-selected build number **12** were preserved. No Git reset, clean, broad restore, dependency upgrade, iPhone write, or unrelated navigation-root replacement occurred.

The implementation retains `ObservableObject`/Combine ownership, `AuthenticationService`, `HomeService`, Home permissions, the shared Supabase client, Sky and Sand tokens, and the existing editor. A Recipes menu in the active Meals planner opens the existing recipe experience or the scanner. The existing recipe screen also offers Scan Cookbook. The dashboard rail continues to open the same Meals hub.

Homey Development, SwiftUI Expert, Apple Design, Supabase, and Supabase Postgres Best Practices informed the implementation. A [Made Good Designs editor reference](https://madegooddesigns.com/inspiration/ui/editor-toolbar-web-minimal-8e84e2cc6deb) was consulted; the delivered UI uses native Homey components and tokens. Supabase Swift API guidance was checked for the pinned 2.53.0 version and validated by compilation.

## 2. V2 activation and actual call sites

`RecipeV2Capability.hosted` is `.available`. The temporary `RecipeSaveRouting` switch and retained V1 save branches are gone. Uninjected services still default to unavailable, and SDK calls validate authentication and captured context. There is no V2-to-V1 fallback.

| Workflow | Final implementation |
| --- | --- |
| Manual Home creation, existing Home editing, drafts | `MealEditorViewModel.saveDraft/saveMeal` → `saveModern` → retained `HomeyRecipeSaveCoordinator` → `save_meal_recipe_v2` |
| Website import | Existing `import-recipe-url`; shared `MealEditorDraft(importedResponse:)` preserves source/text quantities; existing editor reviews and uses the same owner |
| Community-only / Home + Community | Same editor owner; separate `save_global_recipe_v2` stage with acknowledgment of the reviewed draft |
| Community Add to Home | Retained `add_global_meal_to_home`; retained copy coordinator loads the actual Home revision before a V2 photo attachment |
| Copied Home edit | Existing Home editor loads revision and full content; ordinary edits retain SQL-owned original lineage |
| Selected/imported photo attachment, replacement, removal | Same Home UUID and revision-aware owner; upload and attachment stages reconcile independently |
| Scanner save | One retained owner per reviewed page; independent Home/Community confirmations and retry state |

New Home recipes have a stable meal UUID and expected revision 0. Existing recipes use the loaded revision. Returned revisions are adopted verbatim; tests intentionally return increments of seven. Each intended write retains its request UUID and immutable encoded request across uncertain replies. A pending request is reconciled before changed content creates a new intent. SQLSTATE 40001 blocks further writes until reload. Definite rejection differs from an uncertain transport outcome. Home/account generations, membership/session state, cancellation, and stale responses are checked around asynchronous work.

Home and Community successes are independent. A partial Home success remains visible when Community fails. Photo upload/attachment retries preserve the created recipe and confirmed upload. Import tracking remains a separate scoped operation, with no post-save content patch.

## 3. Quantities, source attribution, lineage, and privacy

V2 recipe `schema_version` remains **1**. Missing ingredient amounts encode `quantity_text: null` explicitly. Original expressions remain strings: `1/2`, `1 1/2`, `½`, `1½`, `1–2`, `½–¾`, `to taste`, and absent amounts. The client does not replace ranges with midpoints or unknown amounts with zero. Home numeric quantity hints and Community textual quantity / numeric `quantity_value` remain distinct read representations; original text takes precedence.

Canonical origins are `instagram`, `website`, `user`, and `cookbook`. Historical source names are adapted only at read boundaries. Recipe title is separate from book title/author/page; attribution is editable in review. Imported raw yield/time fields, sections, preparation, optional ingredients, and private source-line evidence survive draft mapping. Community candidates carry actual eligible revisions before new origin selection. Ordinary existing-Home edits let SQL preserve original lineage.

Home-only is the normal editor default and never implies publication. Community saving requires an explicit acknowledgment. Public serialization excludes Home notes, ingredient notes, raw OCR source lines, Home photo/step-photo paths, private lineage overrides, and imported/cookbook narrative descriptions. Page photographs are never uploaded as Community recipe images. Attribution does not grant publication rights; the scanner explains this before contribution.

## 4. Cookbook capture and iPad review

New implementation lives in `Homey/Features/Meals/Cookbook/`:

- `CookbookCapture.swift`: native VisionKit document capture and bounded PhotosPicker file transfer.
- `CookbookOCR.swift`: ImageIO downsampling/orientation normalization, Vision OCR, conservative local recipe evidence.
- `CookbookContracts.swift`: shared request/response and match validation.
- `CookbookBackend.swift`: scoped lookup, candidate reload, and the shared extraction endpoint.
- `CookbookScannerModel.swift`: page queue, cancellation, lookup/extraction/review/save state.
- `CookbookScannerView.swift`: cookbook setup, capture controls, adaptive batch cards, existing-editor review, explicit destinations and consent.

A batch supports up to **15 one-recipe pages**. Required book title and author precede processing; each page has an optional positive printed page number. Camera support and permission are checked, with Settings/photo alternatives. Photo selection supports multiple images. Pages have thumbnails, reorder controls, remove, replace, retake, skip/include, progress, independent errors, and retries. Narrow layouts and accessibility text sizes use a single flexible column; wider layouts use adaptive cards. Existing iPad editor layout, text entry, keyboard navigation, ingredient sections, and instruction sections are reused.

Images are imported one provider file at a time. Inputs over 20 MiB are rejected before decoding. Processed page JPEGs are bounded to 2.4 MB each, thumbnails to 128 KB, and retained processed page data to 36 MB per batch. These are payload limits, not a claim about total native-camera/Vision process memory. Provider copies use complete file protection and are deleted after use. Full page images are released after successful OCR/evidence preparation; OCR/images are cleared after confirmed saves or terminal batch close. Batches are ephemeral and are not silently persisted across app restarts.

Opening review does not save or upload. `MealEditorView` has a draft-only completion path that validates and returns content before the persistence branch, with save-destination controls suppressed. Cookbook title, author, printed page, ingredients, and instructions can be corrected. Save remains a separate scanner action. Pending/confirmed page owners prevent replacement or removal that would discard reconciliation state. Closing a batch warns about unsaved edits and uncertain saves; interactive dismissal is blocked while a batch exists.

## 5. Local OCR and Community-first policy

Vision uses accurate recognition with language correction disabled to avoid rewriting numeric evidence. ImageIO bakes EXIF orientation into bounded JPEGs. Recognition can try upright, right, upside-down, and left orientations, retaining the best result and stopping at a sufficiently confident result. Work is sequential and cancellation is checked between passes and after Vision returns. A synchronous Vision pass may finish before cancellation is observed; stale results cannot repopulate the cancelled batch.

Empty and low-confidence text require retake or explicit correction. Recognized text is editable; a conservative local parser preserves original ingredient expressions and private source lines. Unrecognized layouts remain available for manual review.

Community lookup always precedes extraction. Each result must match its page ID, allowed status, contract marker, and candidate limits. Network/Auth/server failures remain errors and do not become `no_candidates`. Strong reuse requires complete OCR evidence, matching title/ingredient/instruction/source signals, cookbook identity, and optional page agreement. Ambiguous results require review. A candidate is reloaded and must remain active, explicitly visible, and at the expected revision. Even a strong match still requires review before saving.

Only a verified no-candidate result or explicit rejection of reviewed candidates exposes extraction. Neither queue processing nor retries automatically invoke paid AI. Community Recipes remains the only reusable shared library; no separate cache was introduced.

## 6. Exact shared extraction integration and dependency

Read-only sources: final iPhone readiness report, six final scanner files, V2 contracts/coordinator, and `supabase/functions/homey-cookbook-extractor/{README.md,schema.ts,handler.ts,openai.ts}`. The iPad consumes the same endpoint and field names, with no duplicate backend implementation or fabricated Instagram URL.

`POST /functions/v1/homey-cookbook-extractor`, through the existing authenticated Supabase functions client:

```json
{"schema_version":1,"page_id":"<UUID>","book":{"title":"<book>","author":"<author>","page_number":null},"ocr_text":"<recognized text>"}
```

Book strings are bounded to 256 characters, optional page to a positive Int32. OCR is bounded to 20,000 characters / 64,000 UTF-8 bytes and the complete request to 96,000 bytes. No images, Home IDs, notes, or invented URLs are sent. Response input to decoding is bounded to 256,000 bytes; schema/page/book/success and required quantity keys are validated. Ingredient quantities must appear verbatim in their exact OCR source line. Ingredient/instruction counts and sizes are bounded, with mandatory draft review.

The inspected server independently authenticates the bearer, fails closed on Auth/rate configuration failure, claims the existing rate limiter at 30 requests, and records existing recipe usage accounting without OCR/book/title contents. Success returns `request_id`, `extraction_version: homey-cookbook-v1.0.0`, book, recipe, and null error. Errors use the same envelope with HTTP status and retryability. The provider adapter uses one text-only Responses request, a strict output schema, `store=false`, no tools, a 25-second timeout, 6,000 output tokens, and a 512,000-byte provider-response bound. No automatic client extraction retry is installed. 404/503 show unavailable; 401 and 429 have sign-in/limit messaging; uncertain extraction failure warns that another attempt may incur another request. Server usage-accounting failure can follow a paid provider call.

**Read-only live function listing contains no `homey-cookbook-extractor`.** Deploy only through a separately authorized iPhone-owned workflow, retaining normal JWT verification and handler Auth/rate/usage controls. Local OCR/manual review/V2 save and Community lookup/reuse are independent of that deployment. Hosted extraction, rate accounting, and actual recipe acceptance were not tested here.

## 7. Community Hide/Show

Creator management and visibility UI are active in Explore and View All. Public trending/browse/search/detail reads require `status=active` and `display_on_community=true`. Direct details render only revalidated public content, clear stale snapshots on failure, and revalidate on relevant lifecycle/visibility events. Pagination generations prevent pre-hide responses from reinserting hidden content. Detail polling is bounded to one task for the open foreground detail and pauses during confirmation/mutation.

Creators can Hide after confirmation, inspect minimal own-recipe metadata, and Show an active hidden recipe from My Community recipes. Management is bounded to 100 rows and explicitly does not claim completeness. Scope/creator/status/returned identity checks guard state changes. Unknown results invalidate public snapshots and reconcile metadata. There is no direct Community DELETE method, button, service call, or error fallback. Existing private Home copies remain intact.

## 8. Removed V1 and duplicate code

Removed old Home/Community save DTOs, ownerless content writers, `save_meal_recipe` / `save_global_recipe` calls, numeric-only ingredient conversion, source/lineage post-save patches, old Community DELETE, temporary routing selection, unused compatibility writer aliases, old imported-preview editor widgets/DTOs, duplicate import mapping, and raw recipe/debug response logging. Website mapping now has one full-draft implementation used by the actual editor and tests. Pure decoding models/helpers are explicitly nonisolated where needed under the project's default actor isolation.

Retained favorites, collections, archive/delete lifecycle, planner/leftovers, photo upload/rows/signing lifecycle, import tracking, Auth/Home membership, Calendar, Chores, and Trips. `add_global_meal_to_home`, `create_home`, and unrelated hosted APIs/SQL are untouched. No V1 SQL function was dropped.

## 9. Refactor and security findings

Imported/copy photos now share the inspected iPhone bounded HTTPS downloader: ephemeral session, no app Auth headers/cookies/cache, redirect validation, unsuitable/numeric/local host rejection, streamed 12 MiB cap, and bounded JPEG preparation. Selected editor photos use bounded provider files before decoding. Existing photo paths are preserved without downloading and reuploading signed Home photos. Old-scope cached copy owners are invalidated. Editor loading and photo-selection responses reject stale Home/account generations.

The built Release client configuration resolves to the intended Supabase project and a non-placeholder client-safe key; no service-role/secret key is bundled. Eleven dependency privacy manifests are present. No scan/test/source/log/SQL assets were found bundled. Camera purpose text was checked in the generated artifact and now describes **both profile photos and cookbook scanning**; the existing build-setting override was corrected in Debug and Release. PhotosPicker uses selection-scoped access, without adding broad Photo Library permission.

Read-only live catalog verification confirmed migration `20261206062344`, exact V2 signatures, authenticated execution for the five V2 APIs plus retained copy RPC, RLS enabled on `global_recipes` and `meals`, and ordinary authenticated DELETE revoked on `global_recipes`. No household/profile/Auth/Storage records were read and no application RPC was invoked for testing.

### Cross-platform parity

A normalized comparison confirms the final iPhone and iPad book/request/response DTO declarations are identical. Both use schema version 1, explicit nullable quantities and printed page, the same shared Edge endpoint, Community-first matching, mandatory review and public consent, retained request/revision ownership, and independent destination recovery. iPad maps into its existing MealEditorDraft/editor/HomeService architecture and adaptive cards. It adds local rotation fallback and scoped backend checks while preserving the wire contract. No iPad Share Extension, Groceries module, new Instagram flow, or second extraction backend was added.

## 10. Automated checks and outcomes

All final checks passed against local production code with synthetic boundaries:

| Check | Outcome |
| --- | --- |
| `python3 Tests/run-recipe-v2-checks.py` | 81 contract/capability assertions |
| Same runner, `RecipeSaveCoordinatorChecks.swift` | 55 owner/request/revision/conflict/photo/copy/scope assertions |
| Same runner, `RecipeSaveEditorChecks.swift` | 25 actual editor/import/draft-review/partial-save assertions |
| `python3 Tests/run-community-visibility-checks.py` | 52 visibility/creator/confirmation/query/stale-state assertions plus wiring checks |
| V2 runner, `CookbookScannerChecks.swift` | 63 queue/OCR/image/lookup/review/privacy/save/retry/scope assertions |
| `python3 Tests/check-final-recipe-readiness.py` | 43 source/privacy/configuration assertions |
| All 13 existing shell regression runners | Passed |
| `git diff --check` | Passed |

The scanner suite executes real ImageIO and Apple Vision on synthetic text pages in four orientations, with no camera/app/simulator runtime. It also verifies uncertain-save cancellation followed by an identical request replay, partial Home/Community recovery, lookup error versus miss, explicit ambiguity rejection, consent, quantity evidence, protected payload separation, and batch ordering/skip/cleanup. Local Vision/CoreVideo and device-unlock preference tests required normal local system access outside the restricted compiler sandbox; they passed with that access. No hosted or paid requests were used.

The 13 regressions cover account passkeys, Apple sign-in, device unlock, display names, email verification, Google sign-in, household invitation, password recovery, profile photos, Apple Calendar, Google Calendar OAuth, Quick Meals/Auto Plan/loading/menu routes, and Trips. Chores sources are unchanged and compile in both configurations; a dedicated Chores runtime/unit runner is not present, so no Chores device behavior claim is made.

Obsolete V1-routing assertions were replaced with final V2-only/absence checks; retained contract, quantity, receipt, scope, and permission assertions continue to execute. Tests that mirrored removed adapters now exercise the shared production Website mapping or actual editor instead.

## 11. Normal builds and configuration

Both commands used `build` only, never `archive`:

```sh
xcodebuild -project Homey.xcodeproj -scheme Homey \
  -configuration Debug -destination 'generic/platform=iOS' \
  -derivedDataPath /tmp/homey-ipad-final-build \
  -clonedSourcePackagesDirPath /Users/johnnylaroco/Library/Developer/Xcode/DerivedData/Homey-apzdvihsafurvvasgfrgiofobiyn/SourcePackages \
  -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile \
  CODE_SIGNING_ALLOWED=NO build
```

The same command with `-configuration Release` passed as a normal optimized Release build. These are generic physical iOS device builds, not simulator builds. Logs: `/tmp/homey-ipad-final-debug.log` and `/tmp/homey-ipad-final-release.log`; hashes/results are in the evidence JSON. Signing was disabled only on the verification command line; project signing settings were preserved.

| Setting | Verified value |
| --- | --- |
| Project / scheme / target | Homey.xcodeproj / Homey / Homey |
| Bundle identifier | `JohnnyLaroco.HomeyiPad` |
| Marketing version / build | **1.0.0 (12)**; existing developer build selection retained |
| Target family | 2, iPad |
| Effective target minimum / built plist | iOS **27.0**; project-level 26.5 does not override the target setting |
| Signing | Automatic; team `JA38J3EZWJ`; existing identity configuration preserved |
| Archive scheme configuration | Release, unchanged |
| Entitlements | Apple Sign-In Default and `webcredentials:homeyfamilyapp.com`, unchanged |
| Auth callbacks | Existing `homeyipad` and Google reversed client-ID schemes preserved |
| Dependencies | Supabase Swift 2.53.0; GoogleSignIn 10.1.0; existing resolved pins unchanged |
| Source membership | Synchronized Homey source group; all six scanner Swift files compiled in Homey |

No blocking compiler errors remain. Existing warnings remain in unrelated Chores/Trips actor isolation and Google Calendar presentation-anchor APIs, plus UIRequiresFullScreen deprecation and AppIntents metadata notices. They were not hidden or addressed through an unrelated module rewrite. No recipe-module warning was present in the final builds.

Signed distribution/provisioning, App Store validation, and whether build 12 already exists in App Store Connect were not checked. If that version/build has already been uploaded, the developer must choose an unused build number before distribution; this task did not increment it.

## 12. Manual Xcode archive and distribution

1. Open `/Users/johnnylaroco/Desktop/Homey-iPad/Homey.xcodeproj` in Xcode 27.2 or a compatible installed toolchain.
2. Select the **Homey** scheme and **Any iOS Device (arm64)** or a compatible connected iPad, rather than a simulator.
3. Confirm target Homey, bundle `JohnnyLaroco.HomeyiPad`, automatic signing/team `JA38J3EZWJ`, existing entitlements, and resolved client configuration. Confirm 1.0.0 (12) is unused for upload.
4. The developer selects **Product → Archive**. This task has not created an archive.
5. The developer performs Organizer validation, App Store Connect distribution/upload, and TestFlight group selection. No export/upload/distribution action has been automated here.
6. Arrange the separately authorized extraction deployment if AI extraction is required for the acceptance run; otherwise unavailable/manual behavior is intentional.

## 13. Physical iPad / TestFlight acceptance checklist

- Sign in/restoration, Apple/Google sign-in, verified-account routing, passkeys, local unlock/privacy cover, logout and Home switching.
- Manual creation, draft, existing edit, Website import, Home-only, Community-only, both destinations, permission rejection, conflicts, duplicate taps, lost replies and partial recovery.
- Photo attach/replace/remove, imported image failure, existing signed-photo preservation, copy → photo retry → edit, and original lineage/quantities.
- Camera permission/support/denial, Photos multi-selection, 10–15-page batches, thumbnails/order/skip/retake/replace/remove, cancellation and close warning.
- Real printed pages, varied fonts/languages, upright/rotated pages, low-confidence/empty text, raw fractions/ranges, manual correction, and actual scan memory/latency.
- Community lookup hit/miss/ambiguity/error, hidden/inactive/stale candidate rejection, review-only opening with no persistence, explicit paid extraction and unavailable/401/429/retry behavior.
- Once deployed: real issued-user extraction, JWT/rate/usage behavior and exact response acceptance; inspect protected-content authorization before public contributions.
- Creator Hide/Show, own metadata, Explore/View All/search/direct links, foreground revalidation and stale pagination across devices; existing private copies remain usable.
- Keyboard, Dynamic Type, VoiceOver, narrow multitasking, landscape, sheet dismissal and capture interruptions.
- Quick Meals/Auto Plan, leftovers/favorites/collections, Apple/Google Calendar, Chores, Trips and household permission changes.

## 14. Remaining limitations and V1 SQL retirement

The extraction function deployment, signed Apple distribution, real hosted workflow acceptance, and physical iPad UI/accessibility/performance testing remain external to this local task. Ephemeral batches do not provide automatic resume after termination; after an uncertain save and terminal close, inspect Homey before starting a new batch. Native camera memory and real-world OCR quality need device testing. Existing nonblocking compiler warnings are recorded above. Existing Home deletion retains Storage objects for a later authorized backend cleanup workflow; this task did not broaden client Storage deletion permissions.

V1 **client recipe-content persistence is removed**, while V1 SQL remains hosted as instructed. Retire hosted V1 SQL only in a separately reviewed backend task after both iPhone and iPad builds have physical/TestFlight acceptance, old-client usage/dependencies are checked, and retained lifecycle/general APIs are distinguished from obsolete content persistence. No SQL retirement or permission weakening occurred here.
