# Homey-iPad Task & Chore Icons implementation

December 16, 2026. **Production icon integration complete; `TaskIconActivation.hostedContractsVerified = false`.** The standard Homey generic physical-device Release build passes. All 81 approved SVG assets, generated catalog, shared picker, presentation DTOs and reviewed persistence routes are integrated. No Debug application, simulator, Xcode Run, hosted mutation/business canary, archive, upload or installation occurred. Homey-iPhone was read only and prior working-tree changes were preserved.

## 1. Exact shared catalog/assets

- Copied all **81** `TaskIcon-*.imageset` sets with identical asset names, stable IDs, `Contents.json` and SVG bytes from Homey-iPhone. Universal template rendering and vector-preservation settings remain intact.
- `SharedTaskIcons/catalog.v1.json` is authoritative; `TaskIconCatalog.swift` remains byte-identical to the approved generated iPhone catalog. No second handwritten mapping exists. The copied generator changes only its output paths from `Homey-iPhone` to `Homey`; a disposable regeneration test reproduces the identical Swift catalog.
- `Homey/Resources/TaskIcons/catalog.v1.json` and the full `Tabler-LICENSE.txt` are bundled. Attribution: Tabler Icons, copyright 2020–2026 Paweł Kuna, MIT, pinned upstream commit `e38c1c2c9bce814509e68e0da4c02e1438d9231c`. Source license/catalog also remain in `SharedTaskIcons`.
- Final product inspection finds all **81 distinct compiled icon names** in Assets.car and byte-identical bundled catalog/license. All 81 SVGs independently render nonempty at **72×72** using native host graphics offline. No runtime asset downloads, paid dependency or AI icon selection was introduced.

## 2. Shared picker and parent editing

One `TaskIconField` / `TaskIconPicker` serves Chore editing, Room Chore Quick Setup, Daily Task editing and the generic existing-record icon editor. It uses local search, all ten catalog categories, large previews, optional Default, explicit selected checkmarks/outlines, staged Cancel/Done and raw-key preservation. Cancel does not modify the parent binding; Done commits only to its draft. Selection and Done remain disabled while the literal icon gate is OFF.

Tiles use Homey Sky and Sand semantic colors, default to 72 points and use 60 points in narrower member lists, with 48-point form previews. Text labels wrap, accessibility-size grids widen, selection has VoiceOver traits, and shape/checkmarks supplement color. Theme tokens remain authoritative; no new fonts or palette. UI reference only: [UI by Made Good Designs — category grid](https://madegooddesigns.com/inspiration/ui/ecommerce-website-mobile-playful-0fd17bf30b56).

The personal Chores Home board now offers Owner/Admin **Add Daily Task** and an existing-task **Edit Daily Task** context action, using the existing separate Daily Task engine and permanent-member selector. Its icon field uses the same picker; ordinary name/points/assignment saves use the existing API while the icon gate is OFF. Once verified/activated, structural saves use the atomic icon wrapper. This adds a parent editor to the existing engine, not a second Daily Task system.

Existing Chore details expose a gate-controlled **Change Icon** sheet. It has only icon presentation controls and works independently of structural recurrence support, so advanced existing templates can receive metadata-only edits without changing their recurrence or assignments. Closing the sheet reloads authoritative details. Supported Chore forms also recognize an icon-only difference before their structural save path. Frozen payloads prevent switching operations or changing fields during a partial structural save. An uncertain new creation stops further writes until the user closes and refreshes; it does not blindly repeat a nil-ID create. Known-template scheduling recovery remains in its original flow.

The iPad's separate personal Weekly Tasks editor/read rollout remains OFF as required; this task does not activate or build another task-management system. Weekly models, the active restricted seven-day board, reusable picker and exact classified atomic-save payload/route are ready. There is no unrestricted parent editor placed on the restricted device.

## 3. Persistence and RPC parity

Added optional raw `iconKey` / `icon_key` to actual Chore template/occurrence projections, Chore drafts, Weekly template/occurrence models, restricted assignments and Daily Task rows/member projections. Missing fields decode nil. Unknown identifiers render the default checklist while retaining the stored raw key; no decoder rewrites it to a known ID or NULL.

Chore reads append the template column only behind the icon gate. Occurrence reads use the existing template relation to project its **current** icon, not an occurrence database snapshot. The active restricted S3 response carries the optional current-template key through its snapshot/member projection. Weekly reader template mapping and Daily row combination preserve the raw optional key.

| Purpose | Reviewed route / exact extension |
| --- | --- |
| Chore structural save | `save_chore_template_with_icon`: original 26 named parameters plus explicit nullable `requested_icon_key` = 27. |
| Classified Weekly Task/Chore save | `save_classified_chore_template_with_icon`: original 27 parameters plus explicit nullable `requested_icon_key` = 28. Typed classified payload prepends `requested_item_type`; original save contracts remain intact. |
| Daily structural save | `save_daily_task_with_icon`: `requested_home_id`, nullable `requested_task_id`, `requested_name`, `requested_points`, permanent `requested_assignee_ids`, explicit nullable `requested_icon_key` = 6. |
| Daily read | Gate ON: `get_daily_tasks_with_icons(requested_home_id, requested_date)`. Gate OFF: original `get_daily_tasks` with its two original arguments. |
| Pure metadata | `set_task_icon(requested_home_id, requested_record_id, requested_engine, requested_icon_key)`; typed engine is `template` or `daily`, key explicitly encoded even when NULL. |

`TaskIconPersistence` uses the existing shared Supabase client and closed, typed save-route enum. It verifies the genuine server user/native ordinary Auth role, project, active user/SID/expiry and rejects changed scopes. Parent authorization remains enforced by the reviewed SQL Owner/Admin checks. Structural writes make **one atomic wrapper request**, never save-then-set. Pure icon writes call only `set_task_icon`; no generation/replacement, assignment refresh, completion, approval or points operation is invoked. A failed modern call never falls back to legacy. While OFF, nonnil new selections/metadata writes fail closed; legacy saves omit icon arguments and preserve existing server values.

Live metadata exposed that `archived_at` is not a current template column; explicit legacy projections use actual existing columns, retaining the optional model's backward compatibility instead of querying that nonexistent field. No original RPC signature or backend object was modified by this task.

## 4. Family Hub and other displays

Large local tiles now accompany the seven-day Family Hub task/chore titles and member-specific rows. House Chores lists, ordinary member task/chore cards, My Chores and Chore completion/details carry the same presentation. People and tasks without icons remain visible with default artwork and readable titles. Selection/completion controls and independent sibling statuses are retained.

The Family Hub still uses its existing capability-scoped board/completion allowlist; it has **no** call to the new general-parent icon writers. Icons are display data, not authority or identity. Permanent Family Member IDs remain beneficiaries; real Auth IDs remain device/requester/reviewer/PIN identities. No child Auth session, participant substitution or new points system was introduced. Rewards balances are not calculated from task-point snapshots.

## 5. Backend status and activation condition

The original iPhone icon handoff described an undeployed package. During this implementation, fresh metadata first showed the retained APIs and later showed the new columns/APIs. The newer read-only iPhone `HomeyTaskChoreIconsBackendInstallation.md` now records the separately approved installation. **The backend is installed, not an outstanding SQL installer step.**

Fresh independent read-only catalog comparison confirms **all 71 function definition hashes/owners/ACLs** in the original frozen icon verifier match. The five new API catalog rows plus retained `get_household_hub_week(text,date)` have xmin **16092**, independently `committed`. Actual new writer/reader signatures match the reviewed package; postgres owns them, empty search paths/SECURITY DEFINER remain, and their client EXECUTE grant is authenticated-only. The restricted role receives no new parent permissions. Evidence: [InstalledContracts.json](HomeyTaskChoreIconsiPadEvidence/InstalledContracts.json).

Installer SHA-256: `5b60f2634f1a22d03f4b369f93932789fbe1acf30d998cdb6e6678c97e181b30`. No installer, application RPC or hosted fixture was run here. Catalog/commit verification does not replace genuine authenticated create/edit/reload tests.

**The icon gate stays OFF.** Remaining requirements are the separately approved bounded genuine Owner/Admin create/edit/reload/default/rejection canary, verified identity/recurrence/assignment/points preservation, restricted denial/board checks, and corresponding iPhone client readiness/coordinated activation. Do not reinstall the already committed SQL or enable icons solely because offline tests or metadata pass.

All existing Family Members and nine supported restricted gates remain ON. All five personal Weekly Tasks gates and future recurrence replacement remain OFF. Photo-required task completion/review remain denied; icon/profile artwork does not enable evidence-photo workflows. Parent PIN is still unconditional V2 with no legacy fallback. Auth bootstrap, signing, callbacks, Calendar/Trips identities and Supabase configuration are preserved.

The Release guard independently requires the icon declaration OFF, verifies all 81 asset hashes/vector settings, bundled catalog version/count and full MIT license, and declares these inputs in the existing sandboxed xcfilelist. All prior identity/PIN/feature/source checks remain. Mutation coverage rejects premature activation, changed artwork and missing license in addition to existing security negatives.

## 6. Offline validation

All final checks **PASS**. Standalone synthetic Debug/optimized Release executables are not Debug app runs. No simulator, device interaction, genuine Auth business canary or paid AI test was performed.

| Check | Result |
| --- | --- |
| `Tests/run-task-icon-checks.py` | All **81** source/catalog/asset hashes, exact iPhone asset options, full license/resource parity and generator reproducibility pass. **47 production-OFF assertions in each mode**, **51 isolated-ON assertions** on actual catalog, legacy/default/unknown decoding, search/categories, exact 26/27/28/6/4 payloads, explicit NULL, sibling/member projections, separate Daily engine, one atomic request, metadata-only request, restricted-actor denial and no legacy retry. |
| `Tests/TaskIconRasterChecks.swift` host executable | **81/81** local SVGs render nonempty at 72×72. |
| Family Members | **33 per mode** plus isolated OFF denial and boundaries; permanent IDs, private roster, images and lifecycle. |
| Restricted bootstrap / PIN successor | **47 / 27 per mode**, server-verified routing, V2-only and failure/no fallback. |
| Restricted Hub | **114 per active mode / 115 disabled**, 52 boundaries. Completion, pending/sibling state, capability/Keychain and revocation retained. |
| QR / protected S7 approvals | **113 / 67 per mode and disabled variants**, 104 / 63 boundaries; real transport shapes, PIN scope and review/redo unchanged. |
| Weekly Tasks / Chores-Reward compatibility | **65 / 91 per mode**, 54 / 49 boundaries. Existing standalone runners gained the new catalog/type dependencies without weakening negative tests. |
| Normal Auth/Home and unrelated modules | Apple, Google, email verification, recovery, passkey, device unlock, invitations, Apple/Google Calendar, Trips, Recipe V2, Community and cookbook suites all pass. |
| Release guard / cleanup | **44** environment/source-mutation cases plus actual shell entry; **2,956** source/privacy checks. `git diff --check` passes. |

The local SQL package's earlier 73 assertions/four concurrent sessions remain iPhone preparation evidence; they were not rerun or presented as genuine hosted results here. This task's fresh backend verification is metadata-only. Initial compile failures were a missing display proxy and test compilation dependencies/regex compiler option; fixed and final runs pass. The final asset/product inspection verifies compiled names and byte-exact resources, not physical accessibility/child recognition.

## 7. Standard Release result

**BUILD SUCCEEDED**, standard **Homey / Release / generic physical iOS** destination, Xcode 27.2 / iOS 27.2 SDK. Verified arm64, `-O -whole-module-optimization`, no DEBUG condition; product **JohnnyLaroco.HomeyiPad / 1.0.0 (16)**, unsigned. Existing team **JA38J3EZWJ**, automatic signing/entitlements/callbacks, one official scheme and build identity remain unchanged. No archive/upload/install occurred. Existing unrelated compiler warnings remain.

```sh
xcodebuild -project Homey.xcodeproj -scheme Homey -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath /private/tmp/homey-ipad-icons-release \
  -clonedSourcePackagesDirPath /private/tmp/homey-ipad-final-build/SourcePackages \
  -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile \
  CODE_SIGNING_ALLOWED=NO build
```

Final log: `/private/tmp/homey-ipad-icons-release-verified.log`. [ProductVerification.json](HomeyTaskChoreIconsiPadEvidence/ProductVerification.json) records the 81 compiled names, resource parity and identity. Regression logs use `/private/tmp/homey-ipad-icons-*`; retained final summary: [RegressionResults.json](HomeyTaskChoreIconsiPadEvidence/RegressionResults.json).

## 8. Files changed

- New `Homey/Features/Chores/Icons/`: generated catalog/readiness/parameters, shared tile/field/picker, typed persistence, presentation-only metadata editor and separate-engine Daily editor.
- New 81 `Homey/Assets.xcassets/TaskIcons` image sets; canonical `SharedTaskIcons` catalog/generator/license; bundled `Homey/Resources/TaskIcons` catalog/license.
- Chore template/occurrence/draft models and repository, Daily models/service, Weekly models/reader, restricted assignment/snapshot/root: optional key and current-template projections, atomic save routing and visible artwork.
- `ChoreEditorView`, `ChoreQuickSetupView`, `ChoreOccurrenceDetailView`, `ChoresHomeHubView`, `MyChoresView`, `HouseChoresView`: shared selection, metadata-only editing, save/reload/frozen retries and readable tiles.
- Release validator/input list and negative tests; new icon production-core/raster tests, dependency additions to Weekly/Phase 4D runners; report and evidence.

Task-start hashes/snapshot: `/private/tmp/homey-ipad-icons-before`. No prior files were removed; no Homey-iPhone, hosted backend, Auth/PIN/S7/provisioning source, project identity or unrelated-module source was intentionally changed.

## 9. Coordinated activation and physical acceptance

1. Keep `TaskIconActivation.hostedContractsVerified=false`. SQL transaction 16092 is committed and fresh catalog parity verified; do not blindly rerun installation.
2. Obtain separate authorization for a bounded genuine hosted icon canary using the reviewed ordinary Owner/Admin flow. Verify authorized atomic create/edit/reload, NULL/default, pure metadata-only edits, advanced/recurring definitions, multiple permanent assignees, separate Daily Tasks, negative roles/cross-Home/invalid keys, and unchanged assignment/points/approval/recurrence behavior. Verify actual restricted board metadata and refusal of parent writers.
3. Confirm corresponding iPhone readiness, then coordinate explicit client-gate and exact Release-guard expectation changes in both platforms. Re-run offline/security/asset checks and normal generic physical Release builds. No personal Weekly Tasks, photo-evidence or recurrence gate is implicitly enabled.
4. Under separate release authorization, confirm a unique build and distribution hold before signing/archiving/uploading standard Release. Local build 16 is not a reservation or a fresh App Store Connect history check.
5. On controlled TestFlight devices, test picker search/categories/selected state/Cancel/Done/Default, offline local artwork, unknown/default retention, save/reload across both platforms, pure icon-only advanced/recurring edits, sibling rows/completion/pending PIN approvals/redo/once-only Rewards, and account/Home/background/revocation behavior. Check 60–80-point recognition, VoiceOver, large text, light/dark appearance and real child recognition. Hold distribution if acceptance fails; do not weaken security or add runtime fallback data.
