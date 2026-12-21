# Homey-iPad Archive build identity correction

December 17, 2026. The saved operator build number is **17**, preserved unchanged. The failing Xcode Archive actually exported **16**. This was a genuine build-plan/project mismatch, not an Archive-specific validator false rejection.

## Evidence and root cause

- Saved project: target Homey Debug and Release both `CURRENT_PROJECT_VERSION = 17`, `MARKETING_VERSION = 1.0.0`. The project-level configurations declare no competing build-number values. Release records `HOMEY_LAST_UPLOADED_BUILD = 15`; this historical record was preserved, not refreshed from App Store Connect.
- Latest failing iPad Archive log: `~/Library/Developer/Xcode/DerivedData/Homey-apzdvihsafurvvasgfrgiofobiyn/Logs/Build/31D845DB-3E1B-4EDC-87CE-65BFF0E618B4.xcactivitylog`.
- Failing `PhaseScriptExecution Validate Official Release` selected the correct `/Users/johnnylaroco/Desktop/Homey-iPad/Homey.xcodeproj`, target **Homey**, configuration **Release**, `ACTION=install`, but exported `CURRENT_PROJECT_VERSION=16`, version1.0.0 and recorded latest15.
- Its retained build description, `ArchiveIntermediates/Homey/IntermediateBuildFilesPath/XCBuildData/d4f96ef70c90e78b0c7bcbadc4c75a96.xcbuilddata/manifest.json`, independently retains build16 for that script. The matching build-request.json selects Release/install; its only override section is synthesized and contains no explicit CURRENT_PROJECT_VERSION override.
- Fresh `xcodebuild -showBuildSettings -json` resolves Homey Release to **17**. No xcconfig/baseConfigurationReference, explicit `INFOPLIST_KEY_CFBundleVersion`, or current shell build-number override was found. ArchiveAction remains Release. Info.plist generation uses the target build setting; no competing static CFBundleVersion was found.

The retained Archive plan/environment is stale relative to the saved project. The current project already contains a consistent manual increment to17; it must not be reset to16. The artifacts establish the mismatching values, but do not establish exactly when the operator changed the number or which Xcode UI/cache event retained16. No unsupported claim about that timing is needed to resolve the mismatch.

The validator correctly resolves the PBXNativeTarget named Homey and its Release configuration, rather than a project-level or other-target value. Input list and script sandbox permissions are sufficient; there was no sandbox read denial or missing-input error.

## Small targeted correction

Only these source files changed:

1. `Scripts/validate-release-build.py`: keep exact equality checks; on mismatch print the actual build environment and Homey/Release project values, with a reload instruction. Nothing is rewritten or accepted automatically.
2. `Tests/check-official-release-contracts.py`: replace the obsolete hardcoded16 valid fixture with the saved Homey target identity; derive an unexpected increment from that value. Add Archive install-context acceptance, stale Archive rejection, consistent saved operator increment acceptance, stale environment rejection after that increment, and Debug/Release inconsistency rejection.
3. This report and `Docs/HomeyiPadArchiveBuildIdentityEvidence.json`.

The test-only operator increment is confined to a temporary copied project. Actual project.pbxproj and ReleaseValidationInputs.xcfilelist are byte-identical to this task's initial snapshots. No build number, signing/provisioning setting, entitlement, Auth callback, Supabase project, scheme or application feature source was changed.

## Before/after validator behavior

| Context | Before | After |
| --- | --- | --- |
| Replayed actual failed Archive environment16 against current project17 | Reject, generic mismatch | Reject, identifies environment16/project17 |
| Fresh effective Release environment17 | Accept | Accept |
| Fresh environment17 with Archive-like install/deployment settings | Accept | Accept |
| Consistently saved operator increment in isolated project | Exact match required | Accepted only when environment matches saved value |
| Unexpected environment-only increment or inconsistent Debug/Release | Reject | Reject |

The guard is not relaxed: identity equality, build-train ordering, Release optimization, feature gates, assets/license and all existing security checks remain mandatory. The 81 Tabler assets remain untouched. Family Members, Task Icons and nine restricted gates stay ON; five personal Weekly Tasks gates, photo completion/review and future recurrence replacement stay OFF. Parent PIN V2 and native restricted security remain unchanged.

## Validation

- **PASS**:49 Release environment/source mutation checks, plus actual shell entry point.
- **PASS**:2,956 existing cleanup/privacy/source-boundary checks.
- **PASS**: replay of the sanitized actual failing build environment reproduces failure both before and after the diagnostic change; fresh effective build17 and Archive-like context pass both validators.
- **PASS**: consistent saved manual increment and inconsistent/override negatives in isolated copies.
- **PASS**:`git diff --check`.
- **BUILD SUCCEEDED**: standard Homey/Release, generic physical iOS, unsigned arm64. Product Info.plist is **JohnnyLaroco.HomeyiPad / 1.0.0 (17)**; no signature directory. Build log: `/private/tmp/homey-ipad-archive-fix-release.log`.
- **PASS**: an additional Xcode `-showBuildSettings` query with `ACTION=install DEPLOYMENT_LOCATION=YES SKIP_INSTALL=NO` resolves17 and passes the actual guard, with script sandboxing YES. This is settings inspection only; no install/archive action was executed. Xcode notes the ACTION-setting inspection form is deprecated; actual archiving remains your manual Xcode action.
- Sanitized retained evidence: [HomeyiPadArchiveBuildIdentityEvidence.json](HomeyiPadArchiveBuildIdentityEvidence.json).

The initial sandboxed settings query could not read Xcode package caches; it was rerun with normal cache access and succeeded. No app, simulator, Xcode Run, archive, signing, export or upload was performed.

## Manual Archive handoff

1. Stop any queued build/archive. Save the intended project settings. Close and reopen this exact Homey-iPad project in Xcode so it reloads the saved settings.
2. Confirm **Homey target → Build Settings → Release → Current Project Version =17**, and Debug agrees. Confirm Homey scheme Archive uses Release. If selecting a different intended number, save it consistently in both configurations; the validator follows that saved value without source edits.
3. Use **Product → Clean Build Folder** for this project to regenerate the stale build plan. Select the normal generic physical iOS destination and perform your manual Archive with your existing signing.
4. If the mismatch persists, stop and inspect the now-explicit environment/project values; remove any unintended build-setting override rather than weakening validation. Retain the new Archive log for investigation.
5. Verify the resulting archive's Info.plist version/build and manage TestFlight upload/distribution yourself. Recorded latest15 is historical, not a new upload availability assertion.

The source/test correction and non-Archive contexts are verified. A fresh **manual Archive is still required** to verify Xcode has discarded its stale plan and to exercise signing/packaging; no successful archive is claimed.
