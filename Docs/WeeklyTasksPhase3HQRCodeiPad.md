# Weekly Tasks Phase 3H — Family Hub QR scanner and restricted sign-in

December 12, 2026. **Implemented locally; all production enrollment, QR sign-in, Weekly Tasks and PIN V2 gates remain OFF.** No hosted SQL execution, Auth verification request, account creation, credential issuance, pairing, deployment, Auth-hook change, archive/export/upload or paid AI call occurred. Homey-iPhone was read only.

## Setup route and preserved personal authentication

The signed-out Login form now has a Debug-only **Set Up as Family Hub** action labeled **Local preview · No sign-in**. It opens a full-screen local scanner/validator. It cannot redeem credentials, sign in, claim a household capability or show sample tasks as live data. The non-JSON iPhone sample is rejected. A syntactically valid QR only produces an explicit local-format-validation message.

A separate future live route is prepared behind `FamilyHubQRActivation.liveEnabled`, requiring its new immutable `signInEnabled` plus the existing verified-hook/enrollment gates. All are false. Normal Release exposes no new QR sign-in action. Personal email/password, Apple, Google, passkey and recovery controls remain. The route requires signed-out published state, and the actual Auth operation separately requires no SDK session/current user and no other Auth operation. An existing personal account must use explicit normal logout; it is never silently reused, overwritten or retained as hub authority.

The existing Phase 3C restricted Root branch is reused. QR redemption is serialized by `AuthenticationService` before the SDK can emit a signed-in event into ordinary bootstrap. `handlingVerification` suppresses those events throughout verification/cleanup; an operation revision and session-ID checks reject stale results. The QR path stays mounted during verification instead of routing to the normal loading/profile experience. After authoritative Auth-user/email checks, it enters the gated restricted branch before profiles, Home selection, member management, Calendar or dashboard reads. QR mismatch or unverified/expired identity fails back to setup, never personal profile creation.

## Native scanner and camera lifecycle

`FamilyHubQRScanner` embeds a focused UIKit controller using public `AVCaptureSession`, `AVCaptureDeviceInput`, `AVCaptureMetadataOutput` and `AVCaptureVideoPreviewLayer`. Only `.qr` metadata is enabled, with the rear wide-angle video camera and no microphone, photo output or photo-library access.

Session configuration, start/stop and metadata callbacks share a private serial queue. The capture worker is explicitly Sendable with queue-confined mutable state; UIKit preview/permission state stays on MainActor. A metadata candidate stops the session **before** forwarding its text to validation. Duplicate frames cannot trigger another redemption. Invalid content leaves the camera stopped and offers Scan Again. A valid live candidate proceeds automatically to validation/redemption without a second confirmation; the Debug route only validates locally.

The preview fills the screen against black, with a white reticle, minimal bottom instruction and subtle Cancel capsule. It has no white navigation header. Error/status content scrolls and wraps; actions have native accessibility labels and minimum touch targets. Public scene orientation/video-rotation APIs update the preview for layout changes. Sky and Sand's existing primary action color is retained.

Permission denied/restricted, missing camera, configuration/start failure, runtime error and capture interruption have nontechnical messages. Permission results are ignored after dismissal/background. Cancel, disappearance, representable dismantling, inactive scene state and capture errors stop the session and cancel pending permission work. Resuming requires an explicit scan action. No QR is opened as a URL.

The existing camera usage purpose was extended to mention scanning a parent's Family Hub QR, preserving profile-photo and cookbook wording in `Info.plist` and both target configurations. No photo-library permissions, entitlements, private camera views or undocumented controls were added. Physical-camera timing, readability, reticle/orientation and accessibility remain untested.

## Exact QR decoding contract

The current iPhone production `HouseholdDeviceProvisioningContracts.swift`, QR setup/report and Phase 3F HTTP handler were inspected. The iPhone serializer uses exactly eight fields; its timestamps come unchanged from JavaScript `Date.toISOString()` in the reviewed handler. The tests also compile a read-only copy of that actual iPhone credential/serializer and feed its synthetic output into the iPad decoder.

| Field | Required validation |
| --- | --- |
| `contract_version` | Integer JSON literal `1`, without string/bool/float coercion |
| `project` | Exactly `czddjigvnliclcjyxqoc` |
| `home_id`, `device_user_id` | Canonical hyphenated UUIDs; case-insensitive UUID spelling accepted |
| `type` | Exactly `email` |
| `token_hash` | 32–2,048 printable non-whitespace ASCII bytes; opaque bearer, no hex reinterpretation |
| `issued_at`, `auth_expires_at` | Exact millisecond UTC `yyyy-MM-dd'T'HH:mm:ss.SSS'Z'`, parsed strictly and round-tripped |

Input is bounded to 8,192 UTF-8 bytes. A small flat JSON grammar rejects duplicate/missing/unknown keys, nested values, malformed escapes, trailing content/commas and numeric coercion before creating a credential. URLs/deep links, arbitrary recipe text and `HOMEY SAMPLE ONLY - NOT A SIGN-IN CREDENTIAL` are rejected as invalid content before Auth.

The iPhone's current timing policy is preserved: issue time may be at most 10 seconds ahead for clock skew, expiry must follow issue time and be within 24 hours, and both native expiry and **`issued_at + 60 seconds`** must still be in the future. The 60-second handoff window does not invent/revoke a different native Auth lifetime. Validation repeats immediately before consuming the credential; scanning an old QR never bypasses the window.

## One-use Auth adapter and reconciliation

Pinned **Supabase Swift 2.53.0** source confirms `verifyOTP(tokenHash: String, type: EmailOTPType) async throws -> AuthResponse` and that a returned session is stored/emits signed-in. `SupabaseFamilyHubQRAuth` uses that API with **`.email`**, the existing shared client and existing Auth storage. It constructs no second Auth client/provider and uses no parent JWT, service credential, device email/password or Admin API.

The live adapter gate runs before SDK-port/client/session access. Tests call the production one-use orchestration with inert session ports, leaving production flags false. Before redemption it rejects any existing session. The hash can be consumed once and is cleared immediately from its credential object. A bounded in-memory SHA-256 digest ledger also prevents rescanning/reformatting the same hash into a new credential instance and submitting it again during the service lifetime. The ledger stores no redeemable value, is never persisted/logged and is not household authorization.

On a successful or uncertain verification result, the operation inspects the actual current SDK session once, requires a genuine Auth response/session path and verifies the user through the Auth user endpoint. It checks project issuer, exact expected device subject, UUID session ID, future expiry and exact `homey_household_hub` role using the existing `HouseholdHubPrincipal`. It reparses the active session after the await, rejecting changes to role/project/subject/session/expiry. Local JWT parsing is a compatibility check, not signature verification or proof of a physical child's identity. Server authorization remains mandatory.

An uncertain result does not blindly resend a potentially consumed credential. A matching current, verified restricted session can be reconciled; absent/mismatched state produces a sanitized error and requires a fresh setup QR. A cancelled/late/mismatched acquired session is cleared before Auth-event suppression is released. There are no optimistic claims of sign-in or capability issuance.

### Pinned SDK's internal POST retry behavior

The matching 2.53.0 `Auth/Internal/APIClient.swift` adds POST to its retry interceptor, including certain network errors and 5xx responses. Calling `verifyOTP` once alone would not prove one physical verification request.

`FamilyHubQROneAttemptNetwork` therefore prepares a narrowly scoped public-Foundation `URLProtocol` guard. The existing `SupabaseManager` still owns one Auth client and PKCE configuration. **With gates OFF its session factory returns the exact `URLSession.shared` object**, preserving current production networking. Only a future enabled build registers the guard.

The native QR port owns an exclusive, non-secret request lease around `verifyOTP`. During that lease, only HTTPS POST to the configured project's exact `/auth/v1/verify` endpoint is intercepted. One atomic permit allows a single forwarding request; SDK retries cannot obtain another permit. Matching does not depend on `httpBody` being available rather than a body stream. Outside the lease, normal Auth traffic is untouched. The one forwarding session is ephemeral, uncached and cookie/credential-storage-free, with a 20-second deadline and redirects refused. Failure yields a body-free non-URL error, avoiding the pinned SDK's retryable-error/status categories, and returns to session reconciliation.

Tests cover permit exclusivity, duplicate/stale lease rejection, exact endpoint scoping, ordinary traffic outside a lease, nonretryable error identity and the gates-off shared-session identity. Actual iOS URLProtocol forwarding and the full pinned-SDK/gateway error pipeline still require isolated integration/physical validation before activation; no real HTTP verification was sent in this task.

## Separate household authorization and Keychain

QR verification only signs the dedicated device into Supabase. The expected QR Home is retained as a **non-secret session-bound hint**, cleared on logout/session change; the QR credential/hash is not retained with it. The existing restricted hub now guides the parent to **iPhone → Household Devices → Authorize Device**, then asks for the **Household authorization code**.

`claim_household_hub` remains separate and sends only `requested_authorization_code`. Its reviewed one-row response remains `capability_token`, `expires_at`, `home_id`. The controller verifies current restricted account/session/operation epoch and now checks an expected QR Home **before** accepting/saving the response. Wrong-Home results clear authorization and require parent reauthorization. Restoration also receives the expected Home when available. No QR token is passed to claim, and no Auth session alone enables completion.

Capabilities use the existing device-only `HouseholdHubKeychainStore`, with its project/Home/account/Auth-session scope, non-synchronizing `WhenUnlockedThisDeviceOnly` item and unchanged absolute seven-day expiry/rotation/revocation rules. QR credentials never go into that store or UserDefaults. Normal restricted-session restoration without a surviving QR hint remains constrained by the existing server-bound device principal/recipient pairing and Keychain scope; a QR hint is not server membership authority.

## Privacy and lifecycle boundaries

The credential is transient, non-Encodable, privately holds its hash and has redacted descriptions/reflection. App UI never displays raw scanned JSON/hash. There is no clipboard, URL credential, share/export, QR image, screenshot, analytics, Keychain or UserDefaults write for the QR. The setup view uses `.privacySensitive()` and clears/cancels on dismissal, inactive scene and Home/account context changes. Capture and Auth request leases are independent of parent PIN sessions or task completion capabilities.

Supported APIs do **not** guarantee screenshot prevention, secure erasure of Swift strings/framework/network buffers or cancellation of already committed server work. The implementation claims none of those guarantees. SDK Auth session persistence after valid verification is intentional and distinct from persisting the one-time QR hash.

Existing Weekly Tasks gates remain immutable false, including classification, ordinary hosted reads, completion, approvals, photos, restricted enrollment/board/completion, verified hook and PIN V2 cutover. No live route is enabled merely because code compiles. The active Daily Tasks/Chores model, Rewards, Calendar, sample Weekly Tasks view, admin PIN UI/services/review payloads and unrelated recipe work are preserved.

## Files changed

New under `Homey/Features/Chores/HouseholdHub/QR/`:

- `FamilyHubQRContract.swift` — immutable gate, strict payload validator and transient credential.
- `FamilyHubQRRedemption.swift` — injectable one-use/current-session verification orchestration and digest ledger.
- `SupabaseFamilyHubQRAuth.swift` — gated shared-SDK adapter and typed Auth port.
- `FamilyHubQRSetupModel.swift` — local/live stages and mockable camera event policy.
- `FamilyHubQRScanner.swift` — public AVFoundation capture/preview and teardown.
- `FamilyHubQRSetupView.swift` — signed-out immersive local/future-live setup UI.
- `FamilyHubQROneAttemptNetwork.swift` — gated shared-session factory and exclusive single-request forwarding guard.

Existing production changes:

- `AuthenticationService.swift` — serialized gated QR operation, restricted-only bootstrap/failure, non-secret expected Home/session binding.
- `AuthenticationView.swift`, `LoginView.swift` — signed-out Debug local preview and gated Release action.
- `SupabaseManager.swift` — gated network factory; same shared client/PKCE/current session behavior.
- `HouseholdHubController.swift`, `HouseholdHubRootView.swift` — separate-code instructions and expected Home check before Keychain/restoration.
- `Homey/Info.plist`, `Homey.xcodeproj/project.pbxproj` — camera purpose only.

Tests: new `Tests/FamilyHubQRChecks.swift` and `Tests/run-family-hub-qr-checks.py`; one additional wrong-Home claim regression in `Tests/RestrictedHouseholdHubChecks.swift`. This report is new. Prior Phase 0/2/3C files and Xcode UI-state working-tree changes are preserved. No iPhone file was modified; its current QR contract is copied only into temporary compiler inputs for the cross-platform test.

## Verification results

| Check | Actual result |
| --- | --- |
| QR core suite | **112 assertions in Debug and 112 in optimized Release**, passed |
| QR wiring/security boundaries | **104 checks**, passed |
| Current iPhone serializer → iPad parser | Actual read-only production serializer compiled with synthetic data; passed in both modes |
| Restricted hub / PIN suite | **110 assertions per configuration, 52 boundary checks**, passed; includes new wrong-Home claim rejection before storage |
| Existing Weekly Tasks suite | **65 assertions per configuration, 72 source checks**, passed |
| Existing Auth/Home/Calendar/Trips regressions | Nine suites passed: Apple sign-in, Google sign-in, email verification, password recovery, account passkeys, device unlock, household invitations, Apple Calendar and Trips hub |
| Existing cookbook native camera | `Tests/check-visionkit-cookbook-camera.py` passed |

The 30 requested areas are covered through executable strict parsing/time/target tests, mocked camera permission/capture/cancel events, inert SDK and session transports, source wiring/gate checks and task-start byte comparisons. The QR suite exercises sample/URL rejection, malformed/missing/duplicate/extra fields, version/project/UUID/timestamp failures, native and foreground expiry, redaction/clearing, one-use/rescan protection, wrong role/project/subject/session and late role changes, no personal reuse, unknown/lost response reconciliation, session-switch/cancellation cleanup, no SDK access with gates OFF and single-request network permits. These are not genuine Auth-hook, device camera, Keychain or hosted authorization tests.

Final **Debug** and normal **Release** generic physical iOS device builds both reported **BUILD SUCCEEDED**, with zero warnings from the modified QR/Auth files. Products preserve `JohnnyLaroco.HomeyiPad`, **1.0.0 (15)**, iPad family and target minimum iOS **27.0**. Existing unrelated warnings remain. `CODE_SIGNING_ALLOWED=NO` was used; no signed install/runtime test is claimed.

Builds used scheme `Homey`, `generic/platform=iOS`, existing `/tmp/homey-ipad-final-build`/SourcePackages, `-disableAutomaticPackageResolution` and `-onlyUsePackageVersionsFromResolvedFile`. Final logs: `/tmp/homey-ipad-weekly-phase3h-debug.log`, `/tmp/homey-ipad-weekly-phase3h-release.log`; regression log: `/tmp/homey-ipad-weekly-phase3h-regressions.log`. Early checks corrected a URLProtocol property-name collision and camera callback capture warnings before final validation. Scanner layout is refreshed once its preview connection exists, so initial permission/configuration timing does not skip orientation setup.

The final snapshot audit checked **375 existing files**. Only the intended Phase 3H files and pre-existing Xcode UI state differ. Project/plist differences are exactly the camera-purpose wording; signing, entitlements, version/build and dependency pins are unchanged. The device-only capability Keychain store, PIN/review files, active Chores/Daily Tasks, Calendar/Home services, Root's existing restricted route and the Phase 2 weekly sample remain unchanged. An enrolled household with board reads still gated shows an explicit authorization-saved/not-yet-available status rather than asking to claim the code again. `git diff --check` passed.

No simulator runtime, physical-device runtime, genuine issued-session redemption or live pairing test was performed.

## Activation prerequisites and physical checks

The Phase 3E/3F provisioning backend, original hardening/classification/shared-hub packages, composed Auth hook, restricted-at-birth identity/ban/native OTP settings, trusted issuance and separate claim flow still need separately authorized deployment and genuine-session verification. This task deliberately performed **no hosted SQL, even catalog queries**, and does not refresh prior hosted readiness evidence. The PIN V2 deployment/older-client compatibility dependency from Phase 3C remains. No flag should change based on these offline tests/builds.

Before activation, verify on physical iPhone/iPad:

1. QR readability, distance/glare, portrait/landscape, narrow multitasking, permission denied/restricted/unavailable, interruption, first-candidate stop, Cancel/background/dismissal and no camera restart/leak after exit.
2. Dynamic Type/VoiceOver, reticle/instruction contrast and layout, accessible controls/status/error announcements and clear Debug/sample labeling.
3. Genuine native email-token-hash OTP settings/expiry, correct role from the first issued token, Auth user/issuer/device/session verification, no normal profile/Home/member/Calendar/dashboard access and explicit logout of any personal session.
4. Single physical verify under timeout/5xx/network interruption and body-stream URLSession behavior using approved isolated fixtures, followed by separately approved bounded genuine-session canaries. Confirm redirects are denied, no SDK retry forwards a second request, unknown outcomes reconcile once and scans of a consumed credential require a new QR.
5. Session/Home/account changes and cancellation during every await, late Auth responses, signed-device SDK storage/logout and no credentials in app diagnostics, caches, pasteboard or URLs. Confirm the limits of privacy-sensitive rendering rather than promising screenshot blocking.
6. Separate Authorize Device code, wrong-Home/device/recipient denial, expected Home checked before capability storage, seven-day expiry, Keychain locked-device behavior, revoked capability and reauthorization. Scanning/sign-in alone must never enable task completion.
7. Normal personal sign-in and the existing Daily Tasks/Chores/Rewards/PIN approve/redo flows, no new Release route while flags are OFF, and no PIN prompt for a future child's Complete action. Restricted approval-queue, photos, lifecycle/generation/ledger compatibility and eventual Daily Tasks cutover remain separate blockers from Phase 3C.

## References checked

- Current read-only iPhone Phase 3B/3E/3F/3G reports, credential/QR serializer and Phase 3F handler.
- Pinned [Supabase Swift v2.53.0 Auth client](https://github.com/supabase/supabase-swift/blob/v2.53.0/Sources/Auth/AuthClient.swift), [Auth HTTP configuration](https://github.com/supabase/supabase-swift/blob/v2.53.0/Sources/Auth/Internal/APIClient.swift) and matching local retry-interceptor/client-options source.
- Apple [AVCaptureMetadataOutput](https://developer.apple.com/documentation/avfoundation/avcapturemetadataoutput), [capture-session setup](https://developer.apple.com/documentation/avfoundation/setting-up-a-capture-session) and [URLProtocol](https://developer.apple.com/documentation/foundation/urlprotocol). Existing native controls and Homey styling were retained; no external palette, font or dependency was adopted.
