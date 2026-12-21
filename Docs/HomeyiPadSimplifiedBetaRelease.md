# Simplified Homey-iPad beta release workflow

December 17, 2026. Custom Homey Release gatekeeping is removed from the official project. Workflow: **Codex implements → operator changes Version/Build in Xcode → Product Archive → operator uploads to TestFlight.** This report supersedes earlier instructions requiring the custom Release guard or its mutation suite.

## Build graph changes

Removed the Homey target's `Validate Official Release` Run Script phase, object `64E203AFD422456BA3FE8741`, including its buildPhases entry, script invocation, input paths and input-file-list reference. This was the only PBXShellScriptBuildPhase in the project. It was policy-only, not a compiler/resource/signing dependency.

The target now has its original **Sources → Frameworks → Resources** phases. Standard compilation, synchronized-folder resources, package linking and Xcode signing behavior are preserved. Shared Homey scheme and its Release Archive action remain byte-identical. There are no alternate schemes/configurations or replacement validation steps.

Removed obsolete files:

- `Scripts/validate-release-build.py`
- `Scripts/validate-release-build.sh`
- `Scripts/ReleaseValidationInputs.xcfilelist`
- `Tests/check-official-release-contracts.py`

Removed unused Release setting `HOMEY_LAST_UPLOADED_BUILD`; Xcode no longer has a custom uploaded-build floor. No active project, Scripts or Tests reference remains to those retired policies. Existing historical reports/evidence are preserved as history, not current release instructions. The unrelated standalone `Tests/check-release-cleanup-contracts.py` checks app privacy/fixture boundaries; it is not a Build/Archive dependency and was not run as a required beta gate.

No alternate release validator or conditional gate was created. The removed Homey validation script cannot execute from the current Build/Archive graph because both its phase and executable files are gone.

## Version and Build

The operator-selected **MARKETING_VERSION 3.0.0 / CURRENT_PROJECT_VERSION 1** were present at task start and remain unchanged in both target Debug/Release settings. Project-level configurations declare no competing version/build values. There are no xcconfigs, competing explicit CFBundleVersion setting or custom version script. Xcode generates the app's version/build from its ordinary target settings.

The old 1.0.0/build16/build17 assumptions and custom Python format/train rules have been deleted. Future valid Apple version/build choices require only ordinary Xcode edits. App Store Connect's normal format/uniqueness requirements remain Apple's responsibility; this project adds no custom policy.

A settings-only `xcodebuild -showBuildSettings` query resolved alternate values **4.2.1 / 9.2**, with script sandboxing YES. These were temporary command-line settings for inspection, not written to the project and not compiled/distributed. The actual Release compilation used the saved 3.0.0(1).

## Preserved app and Apple configuration

Compared every file under `Homey`, `SharedTaskIcons`, shared schemes and shared workspace/package data against task-start SHA-256 snapshots: unchanged. A parsed project comparison permits exactly the removed policy object/reference and unused upload-floor setting; all other project objects/settings match.

Preserved Family Members, Task Icons and all 81 local Tabler assets/catalog/full MIT license; current restricted Family Hub/QR, Chores, Weekly/Daily Tasks, Rewards, Parent PIN V2, Auth roles/sessions, Meals/Recipes, Calendar, Trips and Sky & Sand design. All runtime feature flags remain exactly as found. No authentication/transport/fallback/security behavior changed.

Bundle `JohnnyLaroco.HomeyiPad`, team `JA38J3EZWJ`, automatic signing, entitlements, callback URLs, Keychain/capability storage, privacy descriptions, normal Release optimization, package pins and resources remain unchanged. `ENABLE_USER_SCRIPT_SANDBOXING=YES` remains enabled. No global signing or script-sandbox setting was disabled. Unsigned local compilation alone uses `CODE_SIGNING_ALLOWED=NO` at the command line.

## Verification

- PASS: `plutil -lint Homey.xcodeproj/project.pbxproj`.
- PASS: parsed project exact-delta comparison; all remaining object references/settings preserved.
- PASS: no shell-script build phase, obsolete invocation/input-list reference or custom version policy in the active graph; shared Archive action still Release.
- PASS: all runtime/resource/shared scheme/package hashes match task-start snapshots.
- PASS: settings-only alternate Version/Build query with standard sandboxing; saved Version/Build untouched.
- **PASS**: actual production-ON icon checks, 51 assertions in each standalone mode; isolated OFF, 47 assertions; all81 SVG/catalog hashes, iPhone parity, full license, resource bytes and generator reproducibility.
- **PASS**: Family Members, Auth bootstrap, PIN V2 successor, restricted Household Hub, QR, S7 restricted approvals, Weekly Tasks and Phase4D Chores/Daily Tasks/Rewards/Calendar compatibility suites. All eight runners returned0, preserving their disabled variants and security-boundary checks.
- **PASS**: `git diff --check`.
- **Release compilation FAILED (exit65)** on the existing `Homey/Features/Meals/Views/MealPlannerView.swift:1221:25`: “the compiler is unable to type-check this expression in reasonable time.” This is the existing meal-card VStack expression. The file is byte-identical to task start; no unrelated Meals refactor was made. Other existing concurrency/deprecation warnings remain, including Trips actor-isolation warnings. No signing failure was reached or signing validation attempted.
- **PASS**: the actual build log contains no `Validate Official Release`, `validate-release-build` or `ReleaseValidationInputs` invocation. The custom policy barrier is removed, but the compiler error must be addressed before a successful Archive can be expected.

No obsolete Release-gate mutation tests were run. Existing offline regression executables may compile both synthetic Debug/optimized modes; these are not Debug app testing. No simulator, app launch or Xcode Run was used.

Logs use `/private/tmp/homey-ipad-simplified-beta-*`; task-start copies/hashes are at `/private/tmp/homey-ipad-simplified-beta-before`. Retained results: [HomeyiPadSimplifiedBetaReleaseEvidence.json](HomeyiPadSimplifiedBetaReleaseEvidence.json).

The attempted build command was:

```sh
xcodebuild -project Homey.xcodeproj -scheme Homey -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath /private/tmp/homey-ipad-simplified-beta-release \
  -clonedSourcePackagesDirPath /private/tmp/homey-ipad-final-build/SourcePackages \
  -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile \
  CODE_SIGNING_ALLOWED=NO build
```

## Operator handoff

Save/reload the current project in Xcode so any open pre-change build graph is discarded. Change Version/Build normally, choose the standard Homey/Release Archive workflow, then manage signing and TestFlight yourself. A Clean Build Folder is available if Xcode retains stale state; there is no custom validation script to update, bypass or satisfy.

No archive, signing, export, upload, distribution, Supabase operation, database reset or iPhone modification was performed. Actual signed Archive/upload remains the operator's verification; no signed archive is claimed.
