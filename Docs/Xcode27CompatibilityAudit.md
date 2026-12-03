# Homey iPad — Xcode 27 / iOS 27 SDK compatibility audit

Audit date: December 2, 2026 (America/Los_Angeles). Repository: `/Users/johnnylaroco/Desktop/Homey-iPad`. Target and shared scheme: `Homey`.

## Verdict

**PASS — Verified:** Clean Debug iPad simulator and no-sign Release iOS device compilation succeed with Xcode 27.2 and the iOS 27.2 SDK using the existing package pins. The final Debug build includes the fixes below and launches to the login screen.

**BLOCKED — Distribution certification:** Compilation and a simulator launch do not establish full functional or App Store readiness. A local development-signed archive was created and its app signature verified; App Store distribution export/validation was not performed. Provider authentication, physical-device biometrics/passkeys, authenticated feature regression, and App Store validation remain unverified. No upload or submission was performed.

Categories: **PASS** = verified within the stated boundary; **FIXED** = verified defect corrected; **WARNING** = non-blocking issue under the current configuration; **BLOCKED** = verification unavailable; **NOT TESTED** = manual/runtime validation still required.

## 1. Toolchain installation and selection

| Check | Result | Evidence |
| --- | --- | --- |
| macOS / architecture | PASS | `sw_vers`: macOS 27.2.1, build 26B131; `uname -m`: arm64 |
| Initial developer selection | WARNING | `xcode-select -p`: `/Library/Developer/CommandLineTools`; unqualified `xcodebuild -version` fails because this is not a full Xcode installation |
| Environment override | PASS | `DEVELOPER_DIR` was initially unset; no override selecting Xcode 26 |
| Installed full Xcode | PASS | `/Applications/Xcode.app`, Xcode 27.2, build 27B52 |
| Audit selection | PASS | Every Xcode operation used command-scoped `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`; no system-wide change |
| Swift compiler | PASS | Selected Xcode: Apple Swift 6.4.2, swiftlang-6.4.2.1.9, clang-2100.4.1.1; initial Command Line Tools: Swift 6.3.3 |
| Device SDK | PASS | `xcrun --sdk iphoneos --show-sdk-version`: 27.2; path `/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS27.2.sdk` |
| Simulator runtime | PASS | Standard iOS 27.2 (24B8117), `com.apple.CoreSimulator.SimRuntime.iOS-27-2`; an additional iPhone Duo runtime 24B91016s is installed but unused |
| Selected simulator | PASS | iPad Pro 11-inch (M5), UUID `C66E5964-3469-4BB3-A125-B48EA2E280FA`, iOS 27.2 |
| First-launch initialization | PASS | Selected `xcodebuild -checkFirstLaunchStatus` exited 0 |

Initial sandbox calls could not connect to CoreSimulator. Access-approved retries enumerated runtimes/devices, booted, installed, launched and captured the simulator successfully. These initial service errors were environmental, not compiler errors. Existing Xcode/runtime installations were retained.

## 2. Project configuration — Debug and Release

| Setting | Debug | Release |
| --- | --- | --- |
| Target / device family | Homey / 2 (iPad) | Homey / 2 (iPad) |
| Base SDK | `iphoneos` (current SDK) | `iphoneos` (current SDK) |
| Project deployment minimum | 26.5 | 26.5 |
| Effective app deployment minimum | 27.0 | 27.0 |
| Swift language mode | 5.0 | 5.0 |
| Default actor isolation | MainActor | MainActor |
| Approachable concurrency | YES | YES |
| Optimization | Debug inherited `-Onone` | Whole module / optimized |
| Bundle identifier | `JohnnyLaroco.HomeyiPad` | `JohnnyLaroco.HomeyiPad` |
| Version / build | 1.0.0 / 10 | 1.0.0 / 10 |
| Signing | Automatic, Apple Development | Automatic, Apple Development |
| Entitlements | `Homey/Homey.entitlements` | `Homey/Homey.entitlements` |

**WARNING:** Target-level `IPHONEOS_DEPLOYMENT_TARGET = 27.0` overrides were already present as uncommitted user changes before this audit; the committed project inherits 26.5. They were preserved. This audit did not raise the minimum or prove continued installation on iOS 26.5.

**PASS:** One native application target; no Share Extension in this iPad repository (not applicable). Standard Sources, Frameworks and Resources phases; synchronized Homey source folder, with Info.plist excluded from automatic resource membership. No custom build script phase or hardcoded iOS 26 SDK was found. Shared scheme uses Debug for running/testing and Release for profiling/archiving. No XCTest/UI-test target or populated testable list was found.

**PASS:** Apple sign-in entitlement `Default`, associated domain `webcredentials:homeyfamilyapp.com`, `homeyipad` URL scheme, Google reversed-client callback substitution, Google client ID substitutions, Face ID description and Calendar full-access description remain intact. Generated Info.plist settings include the existing camera description. Portrait phone settings, landscape iPad orientations and `UIRequiresFullScreen=YES` are preserved. No credentials, bundle IDs, capabilities or production signing settings were edited.

## 3. Dependencies

**PASS:** `-resolvePackageDependencies -onlyUsePackageVersionsFromResolvedFile` succeeded in a temporary package directory. Subsequent builds disabled automatic resolution and required the lockfile. No lockfile change or dependency upgrade occurred. Both direct packages and their transitive graph compile under the selected compiler/SDK; no resolution conflict or platform-minimum failure occurred.

| Package identity | Locked version | Revision |
| --- | --- | --- |
| app-check | 11.3.2 | `97f7d74dd0e8f3d0fe5fc75cc8957aa73bdc948a` |
| appauth-ios | 3.0.0 | `a972daac82d449d58ab119e91c68153e29ddac33` |
| googlesignin-ios | 10.1.0 | `bfaebbc04a4d13ed7a89b0fc1fb8ad66b362cc1c` |
| googleutilities | 8.1.5 | `5459ee5603def3db0fe14ca522185f42c48d978e` |
| gtm-session-fetcher | 3.5.0 | `a2ab612cb980066ee56d90d60d8462992c07f24b` |
| gtmappauth | 6.0.0 | `57094cd46bc8700d3a887e2a429f42b6e8ea3f0b` |
| interop-ios-for-google-sdks | 101.0.0 | `040d087ac2267d2ddd4cca36c757d1c6a05fdbfe` |
| promises | 2.4.1 | `f4a19a3c313dc2616c70bb49d29a799fb16be837` |
| supabase-swift | 2.53.0 | `6dcceb2ee7670bfccf96876d5e8fa83230e568bc` |
| swift-asn1 | 1.7.1 | `a9a5efd40eaf558a2bcd48d64b1d1646be686008` |
| swift-clocks | 1.1.0 | `72d749bf341b78851203066ab421869b783ec42a` |
| swift-concurrency-extras | 1.4.0 | `a90e2e40a7a840a853dd29e57cbef5dbb72c9d5b` |
| swift-crypto | 4.5.1 | `47d3869a7291f085c1fb9fb1e6d3b97a793f45c6` |
| swift-http-types | 1.6.0 | `db774a277f60063a32d854f2980299caf06da041` |
| xctest-dynamic-overlay | 1.11.0 | `8f6abcf4c8950e2679d5b2fee4ca284fd7c34886` |

Supabase 2.53.0 tagged documentation returned by Context7 specifies Xcode 16.4+, Swift 6.1+ and iOS 16+. Local GoogleSignIn 10.1.0 Package.swift specifies Swift tools 6.0 and iOS 15+. Neither forces an iOS 27 minimum. Successful builds provide concrete compilation evidence for these exact versions; live provider behavior remains untested. Local checkouts and dependency manifests were inspected. No duplicate/conflicting resolution was observed.

The Supabase changelog was consulted: v3 is a separate breaking alpha and does not require this pinned v2 app to migrate. No package upgrade is justified by the observed build results. Backend schemas, functions, RLS, OAuth settings and Cron deployment were neither queried nor changed.

## 4. Build execution

All build output/package caches are under `/tmp/homey-xcode27-audit`, outside tracked source. Initial clean builds and final verification builds are separate logs.

| Check | Outcome | Log |
| --- | --- | --- |
| Locked package resolution | PASS | `resolve.log` |
| Clean Debug, explicit iOS 27.2 iPad simulator | PASS — BUILD SUCCEEDED | `debug.log` |
| Clean Release, generic iOS device, no signing | PASS — BUILD SUCCEEDED | `release.log` |
| Final Debug after fixes | PASS — BUILD SUCCEEDED | `debug-final.log` |
| Final Release after fixes | PASS — BUILD SUCCEEDED | `release-final.log` |
| Local signed Release archive | PASS — ARCHIVE SUCCEEDED (development signing) | `archive.log` |
| Simulator installation and launch | PASS — launched process 15209; login UI observed | `launch.png` |
| Share Extension | Not applicable — no extension target | Project inspection |

Reproduction (from repository root):

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild -resolvePackageDependencies -project Homey.xcodeproj -scheme Homey \
  -clonedSourcePackagesDirPath /tmp/homey-xcode27-audit/SourcePackages \
  -onlyUsePackageVersionsFromResolvedFile
xcodebuild -project Homey.xcodeproj -scheme Homey -configuration Debug \
  -destination 'platform=iOS Simulator,id=C66E5964-3469-4BB3-A125-B48EA2E280FA' \
  -derivedDataPath /tmp/homey-xcode27-audit/Debug \
  -clonedSourcePackagesDirPath /tmp/homey-xcode27-audit/SourcePackages \
  -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile \
  CODE_SIGNING_ALLOWED=NO clean build
xcodebuild -project Homey.xcodeproj -scheme Homey -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath /tmp/homey-xcode27-audit/Release \
  -clonedSourcePackagesDirPath /tmp/homey-xcode27-audit/SourcePackages \
  -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile \
  CODE_SIGNING_ALLOWED=NO clean build
```

Build logs show XcodeDefault.xctoolchain/usr/bin/swiftc and the iPhoneOS27.2.sdk / iPhoneSimulator27.2.sdk paths. Homey uses `-swift-version 5`, default MainActor isolation and the existing approachable-concurrency settings. Running Swift 6.4.2 is distinct from enabling Swift 6 language mode.

## 5. Compiler diagnostics and minimal fixes

**FIXED:** `GoogleCalendarOAuth.swift`: the outer operation Task now explicitly captures `[self]`. The operation already retained the coordinator through implicit strong member access; making that ownership explicit resolves `ImplicitStrongCapture` for the nested weak expiry Task without weakening the active OAuth lifetime, changing cancellation checks, or changing backend requests. OAuth, Apple Calendar and quick-meal suites were rerun and passed with zero capture warnings.

**FIXED:** Added `Homey/PrivacyInfo.xcprivacy` declaring `NSPrivacyAccessedAPICategoryUserDefaults` reason `CA92.1` for app-local preferences. Existing app code uses UserDefaults/AppStorage for local security preference, Calendar selection and request receipts. The new file is included automatically by the synchronized target folder and was verified in the built app. This remedies a pre-existing submission-readiness omission, not an iOS 27 compiler defect. No unsupported assertion about all collected data or tracking was added. Full App Store privacy declarations still require product review.

**PASS:** No compiler errors occurred and no compiler-error fix was necessary. No concurrency-check suppression, unsafe annotation, language-mode change or dependency upgrade was introduced.

**WARNING:** Initial clean Debug and Release builds each emit 21 source diagnostics: 17 isolated Decodable conformance uses, two actor-isolated initializer calls, one deprecated presentation-anchor initializer and one capture-ownership warning. Final Release and archive builds emit 20 source warnings: the capture warning is fixed. All initial diagnostics are listed below with initial-build line numbers, including the now-fixed capture warning. They remain relevant even where an incremental final build does not recompile the file.

| Location | Diagnostic |
| --- | --- |
| `Homey/Features/Meals/Services/GlobalMealsService.swift:133:18` | main actor-isolated conformance of 'GlobalRecipe' to 'Decodable' cannot be used in @concurrent context; this is an error in the Swift 6 language mode [#IsolatedConformances] |
| `Homey/Features/Meals/Services/GlobalMealsService.swift:159:18` | main actor-isolated conformance of 'GlobalRecipe' to 'Decodable' cannot be used in @concurrent context; this is an error in the Swift 6 language mode [#IsolatedConformances] |
| `Homey/Features/Meals/Services/MealService.swift:73:18` | main actor-isolated conformance of 'Meal' to 'Decodable' cannot be used in @concurrent context; this is an error in the Swift 6 language mode [#IsolatedConformances] |
| `Homey/Features/Meals/Services/MealService.swift:90:18` | main actor-isolated conformance of 'Meal' to 'Decodable' cannot be used in @concurrent context; this is an error in the Swift 6 language mode [#IsolatedConformances] |
| `Homey/Features/Meals/Services/MealService.swift:110:18` | main actor-isolated conformance of 'Meal' to 'Decodable' cannot be used in @concurrent context; this is an error in the Swift 6 language mode [#IsolatedConformances] |
| `Homey/Features/Meals/Services/MealService.swift:362:18` | main actor-isolated conformance of 'MealCollection' to 'Decodable' cannot be used in @concurrent context; this is an error in the Swift 6 language mode [#IsolatedConformances] |
| `Homey/Features/Meals/Services/MealService.swift:382:18` | main actor-isolated conformance of 'MealCollection' to 'Decodable' cannot be used in @concurrent context; this is an error in the Swift 6 language mode [#IsolatedConformances] |
| `Homey/Features/Meals/Services/MealService.swift:543:18` | main actor-isolated conformance of 'MealRecipe' to 'Decodable' cannot be used in @concurrent context; this is an error in the Swift 6 language mode [#IsolatedConformances] |
| `Homey/Features/Meals/Services/MealService.swift:890:22` | main actor-isolated conformance of 'MealPhoto' to 'Decodable' cannot be used in @concurrent context; this is an error in the Swift 6 language mode [#IsolatedConformances] |
| `Homey/Features/Trips/Trips2Service.swift:67:36` | main actor-isolated conformance of 'TripIdeaIdentity' to 'Decodable' cannot be used in @concurrent context; this is an error in the Swift 6 language mode [#IsolatedConformances] |
| `Homey/Features/Trips/Trips2Service.swift:75:36` | main actor-isolated conformance of 'TripIdeaIdentity' to 'Decodable' cannot be used in @concurrent context; this is an error in the Swift 6 language mode [#IsolatedConformances] |
| `Homey/Features/Trips/Trips2Service.swift:81:36` | main actor-isolated conformance of 'TripIdeaIdentity' to 'Decodable' cannot be used in @concurrent context; this is an error in the Swift 6 language mode [#IsolatedConformances] |
| `Homey/Features/Trips/TripsView.swift:303:47` | call to main actor-isolated initializer 'init(idea:)' in a synchronous nonisolated context [#ActorIsolatedCall] |
| `Homey/Features/Trips/TripsView.swift:303:88` | call to main actor-isolated initializer 'init(trip:)' in a synchronous nonisolated context [#ActorIsolatedCall] |
| `Homey/Features/Meals/Services/RecipeImportService.swift:17:47` | main actor-isolated conformance of 'RecipeImportResponse' to 'Decodable' cannot be used in @concurrent context; this is an error in the Swift 6 language mode [#IsolatedConformances] |
| `Homey/Features/Chores/Data/ChoresRepository.swift:96:18` | main actor-isolated conformance of 'ChoreMutationIdResponse' to 'Decodable' cannot be used in @concurrent context; this is an error in the Swift 6 language mode [#IsolatedConformances] |
| `Homey/Features/Chores/Data/ChoresRepository.swift:168:18` | main actor-isolated conformance of 'ChoreMutationIdResponse' to 'Decodable' cannot be used in @concurrent context; this is an error in the Swift 6 language mode [#IsolatedConformances] |
| `Homey/Features/Chores/Data/ChoresRepository.swift:288:18` | main actor-isolated conformance of 'ChoreMutationIdResponse' to 'Decodable' cannot be used in @concurrent context; this is an error in the Swift 6 language mode [#IsolatedConformances] |
| `Homey/Features/Chores/Data/ChoresRepository.swift:1202:18` | main actor-isolated conformance of 'ChoreOccurrence' to 'Decodable' cannot be used in @concurrent context; this is an error in the Swift 6 language mode [#IsolatedConformances] |
| `Homey/Features/Calendar/Services/GoogleCalendarWebSession.swift:10:106` | 'init()' was deprecated in iOS 26.0: Use init(windowScene:) instead. [#DeprecatedDeclaration] |
| `Homey/Features/Calendar/Models/GoogleCalendarOAuth.swift:116:39` | 'weak' ownership of capture 'self' differs from implicitly-captured strong reference in outer scope [#ImplicitStrongCapture] |

The Decodable diagnostics cross existing MainActor-default model conformances into concurrent package decoding; they explicitly become errors under Swift 6 language mode. A migration must establish correct isolation for DTOs and their custom decoders before enabling that mode. No broad isolation rewrite was attempted in this SDK audit. The two TripIdeaDraft optional-map initializers also need actor-context review for that migration.

`ASPresentationAnchor()` is explicitly deprecated since iOS 26.0, so that deprecation predates iOS 27. It is a fallback in `GoogleCalendarWebSession.presentationAnchor`; the authentication entry path already requires a visible active window. No unverified replacement window or global scene lookup was introduced.

**BLOCKED:** A matched Xcode 26 build was not available (`/Applications` contains only Xcode.app 27.2). Except for the SDK's explicit iOS 26 deprecation date, diagnostics cannot honestly be classified as newly introduced by Xcode 27 versus previously emitted. They were present before this audit's fixes. No useful compiler diagnostics were hidden.

## 6. Existing automated checks

All 13 `Tests/run-*.sh` runners were inspected for scope and executed using selected Xcode's Swift 6.4.2. These compile focused Swift programs on macOS and run Python source-contract checks, with synthetic data/mocked provider boundaries. They are not iOS XCTest, live OAuth, biometric hardware or full UI tests. No personal household records or backend fixture/mutation scripts were used.

| Runner | Outcome / coverage boundary |
| --- | --- |
| `run-account-passkey-checks.sh` | PASS — account-scoped models, grouped switches, verified status, removal confirmation and onboarding wiring |
| `run-apple-calendar-checks.sh` | PASS — fake-reader permissions, selection, per-calendar reads, refresh/races, recurrence identity, exclusive all-day/DST, account/Home lifecycle and read-only/private source contracts |
| `run-apple-sign-in-checks.sh` | PASS — 27 policy checks plus nonce/token/profile/verification and routing source contracts |
| `run-device-unlock-checks.sh` | PASS on access-approved retry — 84 production-service checks with mocked LA/auth; persistence across child processes, locking, offers, stale response/reset policies |
| `run-display-name-checks.sh` | PASS — 39 name validation/normalization/restoration checks plus profile/signup contracts |
| `run-email-verification-checks.sh` | PASS — 66 checks plus signup/session/navigation/security wiring |
| `run-google-calendar-oauth-checks.sh` | PASS — fake OAuth proof/consent/replay/expiry/cancel, multiple accounts, selection, per-calendar sync, statuses, pagination and stale Home/user boundaries |
| `run-google-sign-in-checks.sh` | PASS — configuration/callback/name policies and nonce/token/provider wiring |
| `run-household-invitation-checks.sh` | PASS — 105 mocked invitation/redemption checks and scoped navigation/security contracts |
| `run-password-recovery-checks.sh` | PASS — fake PKCE recovery, duplicate/cooldown/retry, validation, expiry and single-use updates |
| `run-profile-photo-checks.sh` | PASS — current working-tree profile update policies and storage/readback/session/editor source contracts |
| `run-quick-meal-checks.sh` | PASS — quick meal payloads, Auto Plan, menu routing, loading isolation and Home/date guards |
| `run-trips-hub-checks.sh` | PASS — sorting/planning models, receipts, Calendar submission, lost-response reconciliation, duplicate guards and scoped source contracts |

The first device-unlock run failed at “new process must start protected” / “cold launch in separate process” because its UserDefaults child-process persistence was unavailable in the restricted environment. The identical unmodified runner passed outside that restriction, including fresh-process restoration and offer dismissal. No test was edited to hide this failure. Final affected reruns: Google Calendar OAuth, Apple Calendar and quick meal all passed after the capture change. Logs: `run-*.log`, `run-device-unlock-retry.log`, `final-*.log` in the temporary audit directory.

## 7. Authentication, Profile and Security

**PASS (compile/offline/source boundary):** Apple sign-in, native Google sign-in, email/password service, verification, separate recovery PKCE client, passkey login/registration/list/removal, local unlock, security onboarding, grouped toggle state, profile/photo workflows and logout code compile. Native Apple nonce/state/token exchange and Google nonce/token/callback routes retain revision/session guards. Root routing keeps recovery ahead of normal content, and local unlock ahead of protected content. App-level URL dispatch preserves Google native sign-in, Calendar OAuth, password reset and verification routes. Entitlements, associated domain and permission strings are unchanged.

**WARNING (existing behavior):** `AuthenticationService.restoreSession()` clears local session state on any failure reading the Supabase session. Offline/transient restoration behavior needs a device regression; this audit did not alter backend/session contracts or turn that into a new sign-out policy.

**NOT TESTED:** Real Apple/Google/email login; verification/recovery emails and callback delivery; expired/revoked/offline session recovery; physical Face ID/Touch ID/passcode and lock snapshots; actual passkey registration/removal/sign-in and associated-domain hosting; security offer sequencing after real onboarding; live profile/avatar readback; logout, account changes and Home switches with in-flight requests.

## 8. Google Calendar

**PASS (compile/offline/source boundary):** Coordinator and native web-session adapter compile. Store maintains user/Home revisions, multiple account/source dictionaries, per-calendar selection/sync operations, backend status observation, foreground refresh and event invalidation. Offline checks cover ordered Settings headers, three-dot menu with enabled calendars only, direct account menu, individual activity/progress/completion state, reduced-motion refresh animation, Home/user resets and read-only routing across Calendar surfaces.

**NOT TESTED:** Real consent/callbacks; multi-account provider permissions; deployed backend status/publication; live event readback and sync progress; background/foreground behavior with provider jobs. Backend Cron deployment was not assumed or verified. No Google credentials, Supabase functions or scheduler were changed.

## 9. Apple Calendar / EventKit

**PASS (compile/offline/source boundary):** `AppleCalendarEventKit` owns EKEventStore in an actor; only Sendable value snapshots leave it. Uses `requestFullAccessToEvents()` and full-access status with `NSCalendarsFullAccessUsageDescription`. Discovers event calendars/sources, requests selected calendar identifiers only, bounds date ranges and leaves external events read-only. Source-local occurrence identities distinguish recurring instances; all-day snapshots carry date components and exclusive ends. Library persists selected IDs only, clears snapshots on background/account/Home changes, observes EKEventStoreChanged/foreground notifications and projects private events into local display. Tests cover selection races, per-calendar refresh, DST, recurrences, stale responses and provider namespace isolation.

**PASS (source boundary):** No EventKit save/remove/commit or Supabase calls in the reader. Apple occurrence payload is excluded from Calendar Codable keys and external events are excluded from linked-event enrichment. No Apple event details were transmitted by this audit.

**WARNING:** Duplicate safeguards namespace Apple/Google occurrences and deduplicate within a source. They do not prove semantic cross-provider deduplication when the same Google calendar is also enabled in Apple Calendar; this requires a real-device overlap scenario.

**NOT TESTED:** Real permission prompt/denial/revocation, iCloud/Google subscribed sources, EventKit recurrence exceptions, device/Home timezone changes, all-day/DST events, OS notifications, locked/background snapshots, live selection reload and source refresh. No external Apple event was created, edited or deleted.

## 10. Functional regression boundaries

| Feature | Verified | Remaining manual/live scenarios |
| --- | --- | --- |
| Calendar | All day/week/month/editor source compiles; external read-only contracts and fake Calendar projections pass | Native create/edit/delete, recurrence exceptions and day/week/month navigation; real Google/Apple events |
| Meals | All services/views compile; quick adds, Auto Plan, routing and loading checks pass | Recipe CRUD, URL import, global/Home recipes, favorites, leftovers and Calendar persistence |
| Groceries | Source inspection | Existing iPad `GroceriesView` is a “Coming soon” placeholder; no functional grocery regression suite exists |
| Chores | Repository, hubs, attention/approval, recurrence, assignments, rewards/history and Calendar source compiles | No dedicated executable chore runner; creation/edit, recurrence, approvals/points/rewards/history and Calendar linkage are NOT TESTED |
| Trips | Hub/model and Calendar submission checks pass; views/services compile | Live Saved/Planned/Past, reviews/ratings, Instagram import, invitations/participants |
| Profile / Settings | Display-name/photo/unlock/passkey tests and source contracts pass | Actual edit/save/avatar, security toggles, Home membership and restoration |
| Home switching | Mock stale-response checks for Calendar, meals, trips and invitation wiring | Full authenticated cross-feature switch under concurrent loads is NOT TESTED |
| Invitations | Mocked workflow and source contracts pass | Real email delivery, accept/redeem/cancel and participant membership |
| iPhone Share / inbound import | Not applicable | No Share Extension in this iPad project; no sibling repository was changed or audited |

A passing focused runner is not a pass for every action in that feature. No dedicated full email-login, chore, general Calendar CRUD, recipe-library or authenticated cross-feature end-to-end runner exists in the discovered Tests directory.

## 11. iOS 27 UI compatibility

**PASS:** iOS 27.2 iPad app installs/launches and renders the unauthenticated landscape login composition, Sky and Sand background, artwork, email/password fields, login, Apple/Google and Create Account controls. Screenshot inspected at `/tmp/homey-xcode27-audit/launch.png`; simulator screenshot pixel orientation is rotated relative to displayed landscape UI. This is a startup smoke test only; no authenticated UI was reached.

**PASS (source boundary):** NavigationStack, sheets, toolbar actions, menus/popovers and scroll views compile. Recent Calendar headers/menu/progress, Profile/Edit Profile, security offers and Needs Attention source remain intact. Existing profile Save action has an accessibility label; Calendar progress/refresh honors Reduce Motion. No redesign was performed.

**WARNING (existing design constraints):** Root explicitly forces light appearance; this is not dark-mode certification. Custom 74-point rail, fixed columns and several custom point-size fonts need narrow-window and large-text validation. Compact popover adaptation is explicitly forced in existing screens. Full-screen/landscape constraints are preserved. These are inspection risks, not proven new iOS 27 regressions.

**NOT TESTED:** Authenticated navigation bars/toolbars, sheets/popovers/menu dismissal and anchoring, keyboard avoidance, safe-area/scroll behavior, window resizing, Dynamic Type at accessibility sizes, VoiceOver order/actions, pointer/keyboard access and real dark-system appearance. Recent Google/Apple Settings, three-dot menu, Profile/Edit Profile, security onboarding and Needs Attention approvals require rendered device checks.

Review references: Apple HIG `layout.md` (Adaptability), `accessibility.md` (Vision/Mobility), `typography.md` (Supporting Dynamic Type), `color.md`, `designing-for-ios.md`, `designing-for-ipados.md`, `toolbars.md`, `sheets.md` (Platform considerations), `popovers.md` (compact views) and `dark-mode.md` (Best practices). For example, HIG accessibility asks to “Support larger text sizes”; HIG popovers says “Avoid displaying popovers in compact views.” No broad HIG/design rewrite was authorized by this compatibility task.

## 12. Archive readiness

Release device compilation uses iOS 27.2 and preserves bundle ID, version/build, signing, entitlements, URL schemes and usage descriptions. An access-approved identity check found one Apple Development identity (the sandbox-only check incorrectly saw none). A local archive was attempted without `-allowProvisioningUpdates`, without changing developer accounts/profiles, and without exporting/uploading.

The local archive succeeded, and `codesign --verify --deep --strict --verbose=2` reported “valid on disk” and “satisfies its Designated Requirement”. Archived entitlements retain Apple sign-in and the webcredentials associated domain; `get-task-allow=true` identifies development signing. A development-signed local archive, if successful, is not an App Store distribution export or App Store Connect validation. App Store privacy metadata and production provisioning/capabilities still require release-owner verification.

## 13. Files modified and preservation

Audit-owned changes:

- `Homey/Features/Calendar/Models/GoogleCalendarOAuth.swift` — explicit capture list only.
- `Homey/PrivacyInfo.xcprivacy` — app-local UserDefaults reason declaration.
- `Docs/Xcode27CompatibilityAudit.md` — this report.

Pre-existing modified/untracked profile implementation/tests/report, project deployment overrides and Xcode user interface state were preserved. The sibling Homey repository, backend, OAuth/Apple developer configuration, dependency pins, production signing, bundle IDs and version/build numbers were not modified. No Xcode installation was deleted, no system-wide developer selection was changed, and no App Store upload/submission occurred.

## 14. Official references consulted

- [Xcode 27.2 release notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-27_2-release-notes) — selected SDK/compiler and known issues; Mac Catalyst-specific issues do not apply to this iPad-only target.
- [EventKit access](https://developer.apple.com/documentation/eventkit/accessing-calendar-using-eventkit-and-eventkitui) — full-access request/description requirements.
- [Required reason API declarations](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api) and [TN3183](https://developer.apple.com/documentation/technotes/tn3183-adding-required-reason-api-entries-to-your-privacy-manifest) — app-owned declaration and UserDefaults example.
- [Supabase 2.53.0 README](https://github.com/supabase/supabase-swift/blob/v2.53.0/README.md) — requirements, retrieved with version-scoped Context7 query.
- [Supabase v3 alpha changelog](https://supabase.com/changelog/supabase-swift-v3-alpha) — separate breaking upgrade, not performed.

## 15. Final verification results

- **PASS:** Final Debug and final Release builds succeeded, and the signed Release archive succeeded. Archive path: `/tmp/homey-xcode27-audit/Homey.xcarchive`.
- **PASS:** Local archived app signature verified. This does not validate an App Store export/provisioning profile or an App Store Connect submission.
- **PASS:** Built Debug, Release and archived Info.plist all retain bundle ID `JohnnyLaroco.HomeyiPad`, version/build `1.0.0` / `10`, minimum OS `27.0`, Calendar/Face ID/camera usage descriptions and SDK 27.2 metadata. App-owned privacy manifest matches the source in all three products; each product contains 11 privacy manifests including SDK resources.
- **PASS:** Final affected standalone suites contain no compiler warnings. All 13 discovered runners pass, with the device-unlock runner requiring the documented access-approved retry.
- **WARNING:** 20 source warnings remain in final Release/archive compilation (17 decoding isolation, two actor-context initializers and one iOS 26 deprecation). No compiler errors. Swift 6 language-mode readiness is not certified.
- **PASS:** File-hash comparison against the audit-start working tree identifies only the three audit-owned files listed above. Lockfile/project/user profile edits remained byte-for-byte unchanged by the audit; `git diff --check` passes. System developer selection remains Command Line Tools.
- **NOT TESTED:** Signed physical-device installation, live providers, authenticated feature/UI regression, App Store privacy review, distribution export and App Store Connect validation.

**Conclusion:** Homey is verified to compile and create a locally valid development-signed archive with Xcode 27.2 / iOS 27.2. It is not yet certified as fully functional or ready for App Store distribution. Complete the manual/live checks and distribution validation above before release. Temporary logs and archive are local audit artifacts and may be removed by system cleanup; this report preserves the findings.
