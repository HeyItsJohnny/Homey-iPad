# Phase 5K — iPad Task Icons activation

December 17, 2026. Official Homey Release source now requires task icons ON. This supersedes the historical OFF activation instructions in HomeyTaskChoreIconsiPadImplementation.md. Homey-iPhone was read-only throughout.

## Activation and preserved boundaries

`TaskIconActivation.hostedContractsVerified = true` in `Homey/Features/Chores/Icons/TaskIconCatalog.swift`. `SharedTaskIcons/generate.py` emits the same true declaration; disposable regeneration reproduces the production catalog exactly. The standard Release validator now requires true, and its negative mutation turns it false and must fail. The official Homey scheme, project, signing configuration, bundle identity and build number were not changed.

Family Members and all nine supported restricted Household Hub gates remain ON. All five separate personal Weekly Tasks gates remain OFF. Photo-required completion/review and future recurrence replacement remain OFF. Parent PIN stays authoritative V2 with no legacy fallback. Native restricted-session authorization, QR/provisioning and capability/Keychain boundaries are unchanged. No unrestricted parent writer was added to the restricted transport.

## Reviewed backend evidence

Read the newer iPhone `Docs/HomeyPhase5JTaskIconsHostedVerification.md` and `Docs/HomeyPhase5JResidualCleanup.md`. The installed icon contracts are transaction **16092 committed**; the genuine-token report records **13/13 hosted write/read/security tests passing**, including atomic saves, permanent multi-assignees, explicit NULL, invalid keys, structural preservation, cross-Home/Member rejection and native restricted writer denial. Those are reviewed prior hosted results, not new hosted requests in this task.

The later cleanup report supersedes the historical failed-cleanup section: **16291 committed**, 56 scoped SQL deletions, three successful Auth Admin hard deletions with cascades, original final SQL verifier PASS and independent database/API absence verification. The frozen wrapper's numeric Auth404 parsing false negative remains documented; neither wrapper is claimed passed. No cleanup, canary, Auth account, hosted business operation or SQL mutation was run here. No further cleanup is required.

The enrolled capability-scoped restricted board has **not been physically tested**; this remains explicit controlled TestFlight acceptance.

## Catalog and production behavior

All **81** stable IDs, labels/categories/keywords, asset names, SVG SHA-256 hashes, image-set options, bundled catalog and full Tabler MIT license are preserved and checked against Homey-iPhone. Native host rendering verifies 81 nonempty 72×72 SVG tiles. The parity check permits only the independently authorized per-platform activation declaration to differ; every generated mapping still matches. No artwork or metadata changed.

Reviewed actual existing production paths:

- Family Hub seven-day/member-specific rows: `HouseholdHubRootView`, current optional assignment/template key through the original capability-scoped week reader. The restricted transport contains no icon setter/parent writer.
- Chore lists/member cards/completion/details: `ChoresHomeHubView`, `HouseChoresView`, `MyChoresView`, `ChoreOccurrenceDetailView`, 60–72-point tiles with readable task labels.
- Daily Tasks and existing editing: existing Daily row/service projection and `DailyTaskEditorView`; shared fields in `ChoreEditorView`, room quick setup and metadata editor.
- Picker: 72-point art, accessible labels/selected traits, large-text column adaptation, wrapping labels, search/categories, staged selection, Cancel dismissal, explicit Done and Default; current Homey Sky & Sand tokens.

Optional missing keys remain nil; unknown raw keys remain retained while rendering default artwork. Production-ON tests exercise actual catalog, DTOs and persistence with inert SDK fixtures: one atomic 27/28/6-parameter modern save, exact four-parameter metadata setter and explicit nullable key. Modern failure never retries a legacy route. Isolated OFF coverage denies unsupported selection/setter before SDK calls and retains legitimate legacy nil-key saves.

Permanent Family Member IDs remain task beneficiaries; genuine Auth IDs remain requester/reviewer/device/PIN identities. Icons do not change recurrence, completion status, approvals or points. Rewards wallet values are not derived from task-point snapshots.

## Files modified in this phase

1. `Homey/Features/Chores/Icons/TaskIconCatalog.swift` — authorized true gate only.
2. `SharedTaskIcons/generate.py` — retain true on regeneration.
3. `Scripts/validate-release-build.py` — require icons ON.
4. `Tests/check-official-release-contracts.py` — reject icons OFF, preserve all other mutations.
5. `Tests/run-task-icon-checks.py` — actual production ON in both standalone modes, isolated OFF; exact catalog parity allowing only platform gate difference.
6. `Tests/TaskIconChecks.swift` — accurate ON/OFF result labels.
7. This report and its evidence JSON.

Existing working-tree work was preserved. The six pre-edit files are snapshotted under `/private/tmp/homey-ipad-phase5k-before`. No generated assets, resources, application UI, transport, identity, Auth or project configuration was changed in this phase.

## Validation

All final checks **PASS**. Logs: `/private/tmp/homey-ipad-phase5k-*.log`. Retained summary: [HomeyPhase5KiPadTaskIconsEvidence.json](HomeyPhase5KiPadTaskIconsEvidence.json).

| Check | Result |
| --- | --- |
| Icon asset/catalog/generator/license parity | 81/81; byte-identical shared data and reproducible ON declaration |
| Actual production-ON icon core | 51 assertions in each standalone compilation mode |
| Isolated OFF core | 47 assertions; denied before unsupported transport |
| Native SVG render | 81/81 nonempty at 72×72 |
| Family Members / Auth bootstrap / PIN successor | PASS: 33 / 47 / 27 assertions per mode, plus boundaries and disabled variants |
| Restricted Hub / QR / S7 approvals | PASS: 114 / 113 / 67 active assertions per mode, disabled variants and source boundaries |
| Weekly Tasks / Chores-Daily-Rewards compatibility | PASS: 65 / 91 assertions per mode plus 54 / 49 source boundaries |
| Release guard / mutation / cleanup | PASS: 44 negative/environment cases plus shell entry; 2,956 source/privacy checks |
| Ordinary Auth/Home and unrelated modules | Apple/Google sign-in, email verification, recovery, passkey, device unlock, invitations, Apple/Google Calendar, Trips, Recipe V2, Community and cookbook checks PASS |
| Working diff | `git diff --check` PASS |

Standalone synthetic executables, including a compiler mode named Debug, are offline core checks, not Debug app testing. No app was launched; no simulator or Xcode Run was used. Device-unlock initially failed the separate-process UserDefaults assertion inside the filesystem sandbox; rerunning the unchanged suite with macOS preference-service access passed all 84 service checks and source contracts. Both outcomes are retained in the logs.

## Standard unsigned Release

**BUILD SUCCEEDED** — standard **Homey / Release / generic physical iOS**, unsigned arm64 with optimized whole-module compilation and no DEBUG condition. Product verified **JohnnyLaroco.HomeyiPad / 1.0.0 (16)**. No signature directory is present. All **81** expected icon names are compiled into Assets.car; bundled catalog and full license match source bytes. The existing scheme, team/signing settings, callbacks and entitlements were preserved. Existing unrelated warnings remain.

Build log: `/private/tmp/homey-ipad-phase5k-release.log`.

```sh
xcodebuild -project Homey.xcodeproj -scheme Homey -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath /private/tmp/homey-ipad-phase5k-release \
  -clonedSourcePackagesDirPath /private/tmp/homey-ipad-final-build/SourcePackages \
  -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile \
  CODE_SIGNING_ALLOWED=NO build
```

No archive, signing, installation, upload, App Store Connect operation or build-number change occurred.

## Remaining controlled TestFlight acceptance

- On a genuinely enrolled restricted iPad, verify seven-day/current-template icons and member-specific assignments through `get_household_hub_week(requested_capability, requested_week_start)`. Confirm parent writers remain inaccessible.
- Verify real picker search/categories/Cancel/Done/Default and save/reload in Chores and Daily Tasks, current-template updates, unknown/default retention and cross-platform artwork parity.
- Check 60–80-point recognition, VoiceOver, accessibility text sizes, light/dark Sky & Sand colors and child usability on hardware.
- Verify eligible PIN-free completion, independent sibling pending states, PIN V2/S7 Approve and Request Redo, authoritative status/Rewards refresh, and Home/account/background/expiry/revocation cleanup.
- Keep distribution under the existing controlled release process; signing/archive/upload and real-device tests remain developer actions under separate authorization. Build 16 is unchanged, not a fresh App Store Connect availability claim.
