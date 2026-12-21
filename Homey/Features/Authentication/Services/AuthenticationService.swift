import Auth
import Combine
import Foundation
import PostgREST
@_spi(Experimental) import Supabase
import AuthenticationServices
import UIKit

@MainActor
final class AuthenticationService: ObservableObject, FamilyHubQRAuthenticating {
    // MARK: - Published State

    @Published private(set) var session: Session?
    private(set) var householdHubExpectedHomeID: UUID?
    private var householdHubExpectedSessionID: UUID?
    private var isFamilyHubQRSigningIn = false
    private let familyHubQROneUseLedger = FamilyHubQROneUseLedger()
    @Published private(set) var householdHubPrincipal: HouseholdHubPrincipal?
    @Published private(set) var currentUser: UserProfile?
    @Published private(set) var authenticationState: AuthenticationState = .loading
    @Published private(set) var isLoading = false
    @Published private(set) var isSigningInWithGoogle = false
    @Published private(set) var isUploadingAvatar = false
    @Published var errorMessage: String?

    @Published private(set) var isPasskeyOperationInProgress = false
    @Published private(set) var accountPasskeys: [AccountPasskey] = []
    @Published private(set) var hasLoadedPasskeys = false
    @Published private(set) var isRefreshingPasskeys = false
    @Published private(set) var passkeyStatusRevision = 0
    private var pendingPasskeyStatusRefresh = false
    private let passkeyRemoval = AccountPasskeyRemoval()

    var hasRegisteredAccountPasskey: Bool {
        authenticationState == .authenticated && householdHubPrincipal == nil && !accountPasskeys.isEmpty
    }

    var canSetUpAccountPasskey: Bool {
        authenticationState == .authenticated && householdHubPrincipal == nil && hasLoadedPasskeys && accountPasskeys.isEmpty
            && !isLoading && !isPasskeyOperationInProgress && !isRefreshingPasskeys
    }
    var accountPasskeyAction: AccountPasskeyAction {
        .resolve(hasRegisteredPasskey: hasRegisteredAccountPasskey, hasLoaded: hasLoadedPasskeys)
    }

    var canManageAccountPasskeys: Bool {
        authenticationState == .authenticated && householdHubPrincipal == nil && !isLoading && !isPasskeyOperationInProgress
            && !isRefreshingPasskeys
    }

    @Published private(set) var passkeyMessage: String?
    @Published private(set) var shouldOfferPasskeySetup = false

    // MARK: - Private Properties

    let verification = EmailVerificationService()
    private var authRevision: UInt64 = 0
    private(set) var recipeSaveGeneration = UUID()
    private var appleAttempt: AppleSignInAttempt?
    private var pendingAppleNames: (userID: UUID, names: [String: String])?
    private var pendingGoogleNames: (userID: UUID, names: [String: String])?
    private var handlingVerification = false
    private var restoringSession = false
    private var queuedVerificationURL: URL?
    private let client = SupabaseManager.shared.client
    private let deviceUnlock: DeviceUnlockService
    private var authStateChangesTask: Task<Void, Never>?

    // MARK: - Lifecycle

    init(deviceUnlock: DeviceUnlockService? = nil) {
        self.deviceUnlock = deviceUnlock ?? DeviceUnlockService()
        subscribeToAuthStateChanges()
    }

    deinit {
        authStateChangesTask?.cancel()
    }

    // MARK: - Session

    func restoreSession() async {
        guard !isPasskeyOperationInProgress, !handlingVerification, !isLoading,
              authenticationState != .authenticated else { return }
        let wasRestricted = householdHubPrincipal != nil || authenticationState == .restrictedUnavailable
        authRevision &+= 1
        let revision = authRevision
        isLoading = true
        clearError()
        restoringSession = true
        defer {
            restoringSession = false
            if revision == authRevision { finishAuthenticationOperation() }
        }
        do {
            let restoredSession = try await client.auth.session
            await applySession(restoredSession, revision: revision)
        } catch {
            guard revision == authRevision else { return }
            clearSession(state: wasRestricted ? .restrictedUnavailable : (verification.pending == nil ? .unauthenticated : .emailVerificationRequired))
        }
    }

    /// Exclusive OTP setup operation; SDK signedIn events cannot enter ordinary bootstrap.
    func redeemFamilyHubQR(_ credential: FamilyHubQRCredential) async throws -> HouseholdHubPrincipal {
        guard FamilyHubQRActivation.liveEnabled else { credential.clear(); throw FamilyHubQRError.unavailable }
        guard session == nil, currentUser == nil, client.auth.currentSession == nil,
              !isLoading, !handlingVerification, !isPasskeyOperationInProgress, !verification.isBusy else {
            credential.clear(); throw FamilyHubQRError.personalSession
        }
        try Task.checkCancellation()
        authRevision &+= 1
        let revision = authRevision
        handlingVerification = true; isFamilyHubQRSigningIn = true; isLoading = true
        defer {
            credential.clear(); handlingVerification = false; isFamilyHubQRSigningIn = false
            if revision == authRevision { finishAuthenticationOperation() }
        }
        do {
            let principal = try await SupabaseFamilyHubQRAuth(ledger: familyHubQROneUseLedger).redeem(credential)
            try Task.checkCancellation()
            guard revision == authRevision, let candidate = client.auth.currentSession,
                  candidate.user.id == principal.userID,
                  HouseholdHubPrincipal.sessionIdentifier(in: candidate.accessToken) == principal.sessionID else { throw FamilyHubQRError.identity }
            householdHubExpectedHomeID = credential.homeID
            householdHubExpectedSessionID = principal.sessionID
            await applySession(candidate, revision: revision)
            guard revision == authRevision, authenticationState == .authenticated,
                  householdHubPrincipal?.sameSession(as: principal) == true else { throw FamilyHubQRError.identity }
            return principal
        } catch {
            // This operation exclusively acquired an initially absent SDK session. Clear a
            // mismatched/late result before releasing Auth-event suppression; no personal fallback.
            if revision == authRevision {
                try? await client.auth.signOut(scope: .local)
                clearSession(state: .unauthenticated)
            }
            throw (error as? FamilyHubQRError ?? .identity)
        }
    }

    func handleEmailVerification(_ url: URL) async {
        guard EmailVerification.isCallback(url), !handlingVerification else { return }
        if (isLoading && !restoringSession) || isPasskeyOperationInProgress || verification.isBusy {
            queuedVerificationURL = url
            return
        }
        // A verification callback supersedes startup restoration. Auth events emitted
        // by exchangeCodeForSession must not publish an intermediate session.
        authRevision &+= 1
        let revision = authRevision
        handlingVerification = true
        isLoading = true
        defer { handlingVerification = false; finishAuthenticationOperation() }
        if let identity = await verification.handle(url, using: SupabaseEmailVerificationAuth()),
           revision == authRevision, let candidate = client.auth.currentSession,
           candidate.user.id == identity.userID {
            await applySession(candidate, revision: revision)
        } else if revision == authRevision, verification.errorMessage != nil,
                  authenticationState != .authenticated {
            clearSession(state: verification.pending == nil ? .unauthenticated : .emailVerificationRequired)
            errorMessage = verification.errorMessage
        }
    }

    func resendVerificationEmail() async {
        guard !isLoading, !isPasskeyOperationInProgress, !verification.isBusy else { return }
        clearError()
        await verification.resend(using: SupabaseEmailVerificationAuth())
        drainVerificationCallback()
    }

    /// A local unlock never creates a Supabase session. Confirm the existing user
    /// with Auth before exposing protected content; keep locked on network errors.
    func validateSessionForDeviceUnlock() async -> Bool {
        guard authenticationState == .authenticated, let expectedID = session?.user.id else { return false }
        do {
            let restored = try await client.auth.session
            let verifiedUser = try await client.auth.user(jwt: restored.accessToken)
            guard authenticationState == .authenticated, session?.user.id == expectedID,
                  restored.user.id == expectedID, verifiedUser.id == expectedID else { return false }
            guard let active = client.auth.currentSession, !active.isExpired else { return false }
            let restricted = try HomeyAuthBootstrap.restrictedPrincipal(candidateToken: restored.accessToken,
                activeToken: active.accessToken, userID: expectedID, verifiedUserID: verifiedUser.id,
                activeUserID: active.user.id, verifiedRole: verifiedUser.role, project: "czddjigvnliclcjyxqoc", now: Date())
            if let restricted {
                guard householdHubPrincipal?.sameSession(as: restricted) == true,
                      HouseholdHubActivation.authHookVerified, HouseholdHubActivation.enrollmentEnabled else { return false }
            } else if householdHubPrincipal != nil { return false }
            guard isVerified(user: verifiedUser), !restored.isExpired else {
                if restricted != nil { clearSession(state: .restrictedUnavailable); return false }
                clearSession(state: .emailVerificationRequired)
                verification.begin(email: verifiedUser.email ?? "")
                return false
            }
            self.session = restored
            return authenticationState == .authenticated
        } catch {
            guard session?.user.id == expectedID else { return false }
            if let authError = error as? AuthError {
                let invalidSession: Bool
                switch authError {
                case .sessionMissing, .jwtVerificationFailed:
                    invalidSession = true
                case .api(_, let code, _, let response):
                    invalidSession = [401, 403].contains(response.statusCode)
                        || [.badJWT, .userNotFound, .sessionNotFound, .sessionExpired,
                            .refreshTokenNotFound, .refreshTokenAlreadyUsed, .userBanned].contains(code)
                default:
                    invalidSession = false
                }
                if invalidSession {
                    clearSession(state: .unauthenticated)
                    // Supabase removes the Keychain session before its logout request,
                    // including when that request fails. Do not revive rejected credentials.
                    try? await client.auth.signOut(scope: .local)
                }
            }
            return false
        }
    }

    func refreshSession() async {
        guard !isPasskeyOperationInProgress, !isLoading, !handlingVerification, !verification.isBusy else { return }
        authRevision &+= 1
        let revision = authRevision
        isLoading = true
        clearError()

        do {
            let refreshedSession = try await client.auth.refreshSession()
            await applySession(refreshedSession, revision: revision)
            offerPasskeySetupIfNeeded()
        } catch {
            guard revision == authRevision else { return }
            logCompleteError(error, context: "REFRESH SESSION FAILED")
            if householdHubPrincipal != nil || authenticationState == .restrictedUnavailable {
                clearSession(state: .restrictedUnavailable)
                errorMessage = "Family Hub could not verify this session. Try again or sign out."
            } else {
                errorMessage = authErrorMessage(for: error)
                authenticationState = .profileInitializationRequired
            }
        }

        if revision == authRevision { finishAuthenticationOperation() }
    }

    // MARK: - Authentication

    // Native Apple authentication shares the existing session/profile pipeline.
    func prepareAppleSignIn(_ request: ASAuthorizationAppleIDRequest) -> String? {
        guard !isLoading, !isPasskeyOperationInProgress, !verification.isBusy,
              authenticationState == .unauthenticated,
              deviceUnlock.beginAccountAuthentication() else { return nil }
        do {
            let nonce = try AppleSignInSupport.nonce()
            authRevision &+= 1
            let id = UUID().uuidString
            appleAttempt = AppleSignInAttempt(id: id, nonce: nonce, revision: authRevision)
            isLoading = true
            clearError()
            request.requestedScopes = [.email, .fullName]
            request.nonce = AppleSignInSupport.hash(nonce)
            request.state = id
            return id
        } catch {
            deviceUnlock.endAccountAuthentication()
            errorMessage = "Couldn't start Sign in with Apple. Please try again."
            return nil
        }
    }

    func cancelAppleAuthorization(attemptID: String?) {
        guard let attemptID, let attempt = appleAttempt, attempt.id == attemptID,
              !attempt.isExchanging else { return }
        appleAttempt = nil
        authRevision &+= 1
        deviceUnlock.endAccountAuthentication()
        finishAuthenticationOperation()
    }

    func completeAppleSignIn(_ result: Result<ASAuthorization, Error>, attemptID: String?) async {
        guard appleAttempt?.consume(id: attemptID, revision: authRevision) == true,
              let attempt = appleAttempt else { return }
        defer {
            appleAttempt = nil
            deviceUnlock.endAccountAuthentication()
            finishAuthenticationOperation()
        }
        do {
            let authorization = try result.get()
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  credential.state == attempt.id else { throw AppleSignInSupport.Failure.invalidResponse }
            // Capture first-authorization names before any suspension. Never use
            // credential.email or Apple's opaque user identifier as Homey identity.
            let names = AppleSignInSupport.names(credential.fullName)
            let token = try AppleSignInSupport.identityToken(credential.identityToken)
            let candidate = try await client.auth.signInWithIdToken(
                credentials: .init(provider: .apple, idToken: token, nonce: attempt.nonce))
            guard attempt.revision == authRevision,
                  client.auth.currentSession?.user.id == candidate.user.id else { return }
            pendingAppleNames = (candidate.user.id, names)
            verification.clear()
            await applySession(candidate, revision: attempt.revision)
        } catch {
            guard attempt.revision == authRevision else { return }
            if let auth = error as? AuthError,
               [.identityAlreadyExists, .emailExists, .userAlreadyExists].contains(auth.errorCode) {
                errorMessage = "Use your existing sign-in method for this account. Homey doesn't merge accounts or Homes automatically."
            } else {
                errorMessage = AppleSignInSupport.message(for: error)
            }
        }
    }

    func signInWithGoogle(presentationWindow: UIWindow?) async {
        guard !isLoading, !isPasskeyOperationInProgress, !handlingVerification, !verification.isBusy,
              authenticationState == .unauthenticated else { return }
        guard let window = presentationWindow, window.windowScene?.activationState == .foregroundActive,
              var presenter = window.rootViewController else {
            errorMessage = "Return to this Homey window and try again."
            return
        }
        while let presented = presenter.presentedViewController { presenter = presented }
        guard deviceUnlock.beginAccountAuthentication() else { return }
        authRevision &+= 1
        let revision = authRevision
        isLoading = true
        isSigningInWithGoogle = true
        clearError()
        defer {
            isSigningInWithGoogle = false
            deviceUnlock.endAccountAuthentication()
            finishAuthenticationOperation()
        }
        do {
            let nonce = try AppleSignInSupport.nonce()
            let google = try await NativeGoogleSignIn.signIn(presenting: presenter,
                                                             nonceHash: AppleSignInSupport.hash(nonce))
            try Task.checkCancellation()
            guard revision == authRevision else { return }
            let candidate = try await client.auth.signInWithIdToken(credentials: .init(
                provider: .google, idToken: google.idToken, accessToken: google.accessToken, nonce: nonce))
            guard revision == authRevision,
                  client.auth.currentSession?.user.id == candidate.user.id else { return }
            pendingGoogleNames = (candidate.user.id, google.names)
            verification.clear()
            await applySession(candidate, revision: revision)
        } catch {
            guard revision == authRevision else { return }
            if let auth = error as? AuthError,
               [.identityAlreadyExists, .emailExists, .userAlreadyExists].contains(auth.errorCode) {
                errorMessage = "Use your existing sign-in method for this account. Homey doesn't merge accounts or Homes automatically."
            } else {
                errorMessage = NativeGoogleSignIn.message(for: error)
            }
        }
    }

    func signIn(email: String, password: String) async {
        guard !isLoading, !isPasskeyOperationInProgress, !verification.isBusy else { return }
        guard validate(email: email, password: password) else {
            return
        }

        authRevision &+= 1
        let revision = authRevision
        verification.clear()
        isLoading = true
        clearError()

        do {
            let signedInSession = try await client.auth.signIn(
                email: EmailVerification.normalize(email),
                password: password
            )
            await applySession(signedInSession, revision: revision)
            offerPasskeySetupIfNeeded()
        } catch {
            guard revision == authRevision else { return }
            logCompleteError(error, context: "SIGN IN FAILED")
            clearSession(state: .unauthenticated)
            if let authError = error as? AuthError, authError.errorCode == .emailNotConfirmed {
                verification.begin(email: email)
                authenticationState = .emailVerificationRequired
            } else {
                errorMessage = authErrorMessage(for: error)
            }
        }

        if revision == authRevision { finishAuthenticationOperation() }
    }

    func signUp(email: String, password: String, firstName: String, lastName: String, displayName: String) async {
        guard !isLoading, !isPasskeyOperationInProgress, !verification.isBusy else { return }
        guard validate(email: email, password: password) else {
            return
        }

        let normalizedProfile = NormalizedProfileInput(
            firstName: firstName,
            lastName: lastName,
            displayName: displayName
        )

        guard normalizedProfile.firstName != nil else {
            errorMessage = "Enter your first name."
            return
        }

        guard normalizedProfile.lastName != nil else {
            errorMessage = "Enter your last name."
            return
        }

        guard normalizedProfile.displayName != nil else {
            errorMessage = ProfileNameFormatter.requiredDisplayNameMessage
            return
        }

        isLoading = true
        clearError()

        authRevision &+= 1
        let revision = authRevision
        let normalizedEmail = EmailVerification.normalize(email)
        do {
            if client.auth.currentSession != nil {
                try await client.auth.signOut(scope: .local)
            }
            clearSession(state: .unauthenticated, resetDeviceProtection: true)
            // Save context before the request: termination or a lost response must
            // still let the user resend without storing a password or fake profile.
            verification.begin(email: normalizedEmail, sent: true)
            let response = try await client.auth.signUp(
                email: normalizedEmail,
                password: password,
                data: SignupNames(firstName: firstName, lastName: lastName, displayName: displayName)
                    .metadata.mapValues { .string($0) },
                redirectTo: EmailVerification.redirectURL
            )
            guard revision == authRevision else { return }
            // The database trigger owns initial profile creation. A sessionless
            // response (including an obfuscated duplicate signup) is not failure.
            if let candidate = response.session {
                await applySession(candidate, revision: revision)
            } else {
                clearSession(state: .emailVerificationRequired)
            }
        } catch {
            guard revision == authRevision else { return }
            if let authError = error as? AuthError, [.userAlreadyExists, .emailExists].contains(authError.errorCode) {
                clearSession(state: .emailVerificationRequired)
            } else {
                clearSession(state: .unauthenticated)
                if let authError = error as? AuthError,
                   authError.errorCode == .weakPassword {
                    errorMessage = authError.message
                } else {
                    errorMessage = "We couldn't complete signup. Check your connection and password, or wait a minute before trying again. If you've already signed up, check your email or return to Log In."
                }
            }
        }

        finishAuthenticationOperation()
    }

    func signOut(scope: SignOutScope = .global) async {
        guard appleAttempt?.isExchanging != true, !isSigningInWithGoogle else { return }
        cancelAppleAuthorization(attemptID: appleAttempt?.id)
        guard !isPasskeyOperationInProgress, !handlingVerification, !verification.isBusy else { return }
        authRevision &+= 1
        verification.clear()
        queuedVerificationURL = nil
        isLoading = true
        clearError()

        do {
            try await client.auth.signOut(scope: scope)
        } catch {
            logCompleteError(error, context: "SIGN OUT FAILED")
            errorMessage = authErrorMessage(for: error)
        }

        clearSession(state: .unauthenticated, resetDeviceProtection: true)
        finishAuthenticationOperation()
    }

    func clearError() {
        errorMessage = nil
    }

    func refreshCurrentUserProfile() async {
        guard let currentUser else {
            return
        }

        let revision = authRevision
        do {
            let profile = try await fetchProfile(userID: currentUser.id, email: currentUser.email)
            guard self.currentUser?.id == currentUser.id, authRevision == revision,
                  session?.user.id == currentUser.id else { return }
            self.currentUser = profile.withAvatarURL(profile.avatarURL.map(cacheBustedURL))
        } catch {
            logCompleteError(error, context: "FETCH PROFILE FAILED")
        }
    }

    func updateCurrentUserProfile(firstName: String, lastName: String, displayName: String) async -> Bool {
        guard let currentUser else {
            errorMessage = "Your session has expired. Please sign in again."
            return false
        }

        let normalizedProfile = NormalizedProfileInput(
            firstName: firstName,
            lastName: lastName,
            displayName: displayName
        )

        guard normalizedProfile.firstName != nil else {
            errorMessage = "Enter your first name."
            return false
        }

        guard normalizedProfile.lastName != nil else {
            errorMessage = "Enter your last name."
            return false
        }

        guard normalizedProfile.displayName != nil else {
            errorMessage = ProfileNameFormatter.requiredDisplayNameMessage
            return false
        }

        guard !isLoading, !isUploadingAvatar else {
            return false
        }

        let revision = authRevision
        isLoading = true
        clearError()
        defer { finishAuthenticationOperation() }

        do {
            try await upsertProfile(userID: currentUser.id, email: currentUser.email, profile: normalizedProfile)
            let refreshed = try await fetchProfile(userID: currentUser.id, email: currentUser.email)
            guard authRevision == revision, self.currentUser?.id == currentUser.id,
                  session?.user.id == currentUser.id else { return false }
            self.currentUser = refreshed.withAvatarURL(refreshed.avatarURL.map(cacheBustedURL))
            return true
        } catch {
            guard authRevision == revision, self.currentUser?.id == currentUser.id else { return false }
            logCompleteError(error, context: "UPDATE PROFILE FAILED")
            errorMessage = "We could not update your account. Please try again."
            return false
        }
    }

    func uploadCurrentUserAvatar(imageData: Data) async -> Bool {
        guard let currentUser else {
            errorMessage = "Your session has expired. Please sign in again."
            return false
        }

        guard !isUploadingAvatar, !isLoading,
              authenticationState == .authenticated, session?.user.id == currentUser.id else {
            return false
        }

        guard !imageData.isEmpty else {
            errorMessage = "We could not prepare that photo. Please choose another image."
            return false
        }

        let revision = authRevision
        let isCurrent = {
            self.authRevision == revision && self.authenticationState == .authenticated
                && self.currentUser?.id == currentUser.id && self.session?.user.id == currentUser.id
        }
        isUploadingAvatar = true
        clearError()
        defer { isUploadingAvatar = false }

        let avatarPath = avatarObjectPath(for: currentUser.id)

        do {
            #if DEBUG
            print("Uploading avatar")
            #endif

            try await client.storage
                .from("avatars")
                .upload(
                    avatarPath,
                    data: imageData,
                    options: FileOptions(
                        cacheControl: "3600",
                        contentType: "image/jpeg",
                        upsert: true
                    )
                )

            guard isCurrent(), !Task.isCancelled else { return false }
            let publicURL = try client.storage
                .from("avatars")
                .getPublicURL(path: avatarPath)

            do {
                try await updateAvatarURL(publicURL, userID: currentUser.id)
            } catch {
                #if DEBUG
                print("Avatar profile update failed after upload; retrying once")
                #endif

                guard isCurrent(), !Task.isCancelled else { return false }
                do {
                    try await updateAvatarURL(publicURL, userID: currentUser.id)
                } catch {
                    guard isCurrent(), !Task.isCancelled else { return false }
                    logCompleteError(error, context: "UPDATE AVATAR URL FAILED")
                    errorMessage = "Your photo uploaded, but we could not connect it to your profile. Please try again."
                    return false
                }
            }

            guard isCurrent(), !Task.isCancelled else { return false }
            let refreshedProfile = try await fetchProfile(userID: currentUser.id, email: currentUser.email)
            guard isCurrent(), !Task.isCancelled else { return false }
            guard refreshedProfile.avatarURL == publicURL else {
                errorMessage = "Your photo uploaded, but we couldn't confirm the profile update. Please try again."
                return false
            }
            self.currentUser = refreshedProfile.withAvatarURL(cacheBustedURL(publicURL))
            return true
        } catch {
            guard isCurrent(), !Task.isCancelled else { return false }
            logCompleteError(error, context: "UPLOAD AVATAR FAILED")
            errorMessage = avatarErrorMessage(for: error)
            return false
        }
    }

    func removeCurrentUserAvatar() async -> Bool {
        guard let currentUser else {
            errorMessage = "Your session has expired. Please sign in again."
            return false
        }

        guard !isUploadingAvatar, !isLoading,
              authenticationState == .authenticated, session?.user.id == currentUser.id else {
            return false
        }

        let revision = authRevision
        let isCurrent = {
            self.authRevision == revision && self.authenticationState == .authenticated
                && self.currentUser?.id == currentUser.id && self.session?.user.id == currentUser.id
        }
        isUploadingAvatar = true
        clearError()
        defer { isUploadingAvatar = false }

        let avatarPath = avatarObjectPath(for: currentUser.id)

        do {
            #if DEBUG
            print("Removing avatar")
            #endif

            _ = try? await client.storage
                .from("avatars")
                .remove(paths: [avatarPath])

            guard isCurrent(), !Task.isCancelled else { return false }
            try await updateAvatarURL(nil, userID: currentUser.id)
            let refreshed = try await fetchProfile(userID: currentUser.id, email: currentUser.email)
            guard isCurrent(), !Task.isCancelled else { return false }
            guard refreshed.avatarURL == nil else {
                errorMessage = "We couldn't confirm that your profile photo was removed. Please try again."
                return false
            }
            self.currentUser = refreshed
            return true
        } catch {
            guard isCurrent(), !Task.isCancelled else { return false }
            logCompleteError(error, context: "REMOVE AVATAR FAILED")
            errorMessage = avatarErrorMessage(for: error)
            return false
        }
    }

    // MARK: - Optional account passkeys

    private func passkeyOfferKey(for id: UUID) -> String {
        "homey.passkeySetupOfferDismissed.\(id.uuidString)"
    }

    var isAutomaticPasskeySetupEligible: Bool {
        guard authenticationState == .authenticated, householdHubPrincipal == nil, let session, !session.user.isAnonymous else { return false }
        return hasLoadedPasskeys && !hasRegisteredAccountPasskey
            && !UserDefaults.standard.bool(forKey: passkeyOfferKey(for: session.user.id))
    }

    private func offerPasskeySetupIfNeeded() {
        guard authenticationState == .authenticated, householdHubPrincipal == nil, let session, !session.user.isAnonymous else { return }
        shouldOfferPasskeySetup = !UserDefaults.standard.bool(forKey: passkeyOfferKey(for: session.user.id))
    }

    func dismissPasskeySetupOffer() {
        guard let id = session?.user.id else { return }
        // Presentation preference only; never treated as proof of enrollment.
        UserDefaults.standard.set(true, forKey: passkeyOfferKey(for: id))
        shouldOfferPasskeySetup = false
    }

    private func clearPasskeyPresentationState() {
        accountPasskeys = []
        hasLoadedPasskeys = false
        passkeyMessage = nil
        shouldOfferPasskeySetup = false
        pendingPasskeyStatusRefresh = false
        passkeyStatusRevision += 1
    }

    private func beginPasskeyOperation(anchor: UIWindow? = nil, requiresAnchor: Bool = false) -> Bool {
        guard !isPasskeyOperationInProgress, !isLoading, !verification.isBusy else { return false }
        if requiresAnchor {
            guard let anchor, !anchor.isHidden,
                  anchor.windowScene?.activationState == .foregroundActive else {
                passkeyMessage = "Return to this Homey window and try again."
                return false
            }
        }
        if requiresAnchor {
            guard deviceUnlock.beginAccountAuthentication() else { return false }
        } else {
            guard !deviceUnlock.isAuthenticating, !deviceUnlock.isAccountAuthenticationInProgress else { return false }
        }
        isPasskeyOperationInProgress = true
        isLoading = true
        passkeyMessage = nil
        clearError()
        return true
    }

    private func endPasskeyOperation() {
        isPasskeyOperationInProgress = false
        finishAuthenticationOperation()
        deviceUnlock.endAccountAuthentication()
        resumePendingPasskeyStatusRefresh()
    }

    private func resumePendingPasskeyStatusRefresh() {
        guard pendingPasskeyStatusRefresh, !isRefreshingPasskeys, !isPasskeyOperationInProgress else { return }
        pendingPasskeyStatusRefresh = false
        Task { await loadAccountPasskeys() }
    }

    func signInWithPasskey(presentationAnchor: UIWindow?) async {
        guard let presentationAnchor else {
            errorMessage = "Return to this Homey window and try again."
            return
        }
        guard authenticationState == .unauthenticated else { return }
        guard beginPasskeyOperation(anchor: presentationAnchor, requiresAnchor: true) else {
            if let passkeyMessage { errorMessage = passkeyMessage }
            return
        }
        defer { endPasskeyOperation() }
        do {
            let response = try await client.auth.signInWithPasskey(presentationAnchor: presentationAnchor)
            guard let signedInSession = response.session else {
                errorMessage = "No Homey session was returned. Please use email and password or try again."
                return
            }
            authRevision &+= 1
            verification.clear()
            await applySession(signedInSession, revision: authRevision)
            if authenticationState == .authenticated { dismissPasskeySetupOffer() }
        } catch {
            if !isPasskeyCancellation(error) {
                errorMessage = "Passkey sign-in could not be completed. Try again or use email and password."
            }
        }
    }

    func registerPasskey(presentationAnchor: UIWindow?) async {
        guard let presentationAnchor else {
            passkeyMessage = "Return to this Homey window and try again."
            return
        }
        guard authenticationState == .authenticated, householdHubPrincipal == nil, let expectedID = session?.user.id,
              !isRefreshingPasskeys,
              beginPasskeyOperation(anchor: presentationAnchor, requiresAnchor: true) else { return }
        defer { endPasskeyOperation() }
        do {
            // Confirm the server's current account before starting native registration.
            let user = try await client.auth.user()
            guard session?.user.id == expectedID, user.id == expectedID,
                  isVerified(user: user), !user.isAnonymous,
                  authenticationState == .authenticated else {
                passkeyMessage = "Sign in with a confirmed Homey account before setting up a passkey."
                return
            }
            // Recheck the account on the server before opening Apple UI, including
            // when setup was requested from the optional post-login offer.
            guard await fetchAccountPasskeys(expectedID: expectedID) else { return }
            guard accountPasskeys.isEmpty else { return }
            _ = try await client.auth.registerPasskey(presentationAnchor: presentationAnchor)
            guard session?.user.id == expectedID, authenticationState == .authenticated else { return }
            hasLoadedPasskeys = false
            if await fetchAccountPasskeys(expectedID: expectedID), hasRegisteredAccountPasskey {
                dismissPasskeySetupOffer()
                passkeyMessage = "Passkey added to this Homey account."
            }
        } catch {
            guard session?.user.id == expectedID else { return }
            if !isPasskeyCancellation(error) {
                passkeyMessage = "Passkey setup could not be completed. Your existing sign-in method is still available."
            }
        }
    }

    func loadAccountPasskeys() async {
        guard authenticationState == .authenticated, householdHubPrincipal == nil, let expectedID = session?.user.id,
              !Task.isCancelled else { return }
        guard !isPasskeyOperationInProgress, !isRefreshingPasskeys else {
            pendingPasskeyStatusRefresh = true
            return
        }
        pendingPasskeyStatusRefresh = false
        passkeyMessage = nil
        isRefreshingPasskeys = true
        defer {
            isRefreshingPasskeys = false
            resumePendingPasskeyStatusRefresh()
        }
        _ = await fetchAccountPasskeys(expectedID: expectedID)
    }

    /// Publish only server-confirmed data for the same account/authentication revision.
    /// Keep the last confirmed list on failure, but disable setup until refreshed.
    private func fetchAccountPasskeys(expectedID: UUID) async -> Bool {
        let revision = passkeyStatusRevision
        do {
            let passkeys = try await client.auth.listPasskeys()
            guard session?.user.id == expectedID, authenticationState == .authenticated,
                  passkeyStatusRevision == revision, !Task.isCancelled else { return false }
            accountPasskeys = passkeys.map {
                AccountPasskey(id: $0.id, name: $0.friendlyName ?? "Passkey", createdAt: $0.createdAt)
            }
            hasLoadedPasskeys = true
            return true
        } catch {
            guard session?.user.id == expectedID, passkeyStatusRevision == revision,
                  !Task.isCancelled else { return false }
            hasLoadedPasskeys = false
            passkeyMessage = "Could not check your passkey status. Please try again."
            return false
        }
    }

    func removeAccountPasskeys(confirmedIDs: Set<String>, accountID: UUID) async {
        guard authenticationState == .authenticated, session?.user.id == accountID,
              !isRefreshingPasskeys, !confirmedIDs.isEmpty,
              confirmedIDs.isSubset(of: Set(accountPasskeys.map(\.id))),
              beginPasskeyOperation() else { return }
        let revision = passkeyStatusRevision
        let authenticationRevision = authRevision
        let isCurrent = {
            self.authenticationState == .authenticated && self.session?.user.id == accountID
                && self.client.auth.currentSession?.user.id == accountID
                && self.passkeyStatusRevision == revision && self.authRevision == authenticationRevision
        }
        defer { endPasskeyOperation() }
        do {
            let remaining = try await passkeyRemoval.remove(confirmedIDs: confirmedIDs, isCurrent: isCurrent,
                list: {
                    try await self.client.auth.listPasskeys().map {
                        AccountPasskey(id: $0.id, name: $0.friendlyName ?? "Passkey", createdAt: $0.createdAt)
                    }
                }, delete: { id in try await self.client.auth.deletePasskey(id: id) })
            guard isCurrent(), let remaining else { return }
            accountPasskeys = remaining
            hasLoadedPasskeys = true
            if remaining.contains(where: { confirmedIDs.contains($0.id) }) {
                passkeyMessage = "The selected passkey is still registered. Please try removing it again."
            } else {
                passkeyMessage = remaining.isEmpty
                    ? "Passkey removed. You can set it up again anytime."
                    : "Passkey removed. Other registered passkeys remain available."
            }
        } catch {
            guard isCurrent() else { return }
            // Keep the last confirmed configured state, including after partial
            // deletion or a lost response. Never imply all credentials are gone.
            passkeyMessage = "We couldn't confirm passkey removal. Please try again."
        }
    }

    private func isPasskeyCancellation(_ error: Error) -> Bool {
        let error = error as NSError
        return error.domain == ASAuthorizationError.errorDomain
            && error.code == ASAuthorizationError.canceled.rawValue
    }

    // MARK: - Auth State Changes

    private func subscribeToAuthStateChanges() {
        authStateChangesTask = Task { [weak self] in
            guard let self else { return }

            for await change in client.auth.authStateChanges {
                handleAuthStateChange(event: change.event, session: change.session)
            }
        }
    }

    private func handleAuthStateChange(event: AuthChangeEvent, session: Session?) {
        guard !isLoading, !isPasskeyOperationInProgress, !handlingVerification else { return }
        switch event {
        case .initialSession, .signedIn, .tokenRefreshed, .userUpdated, .mfaChallengeVerified:
            // RootView owns initial restoration; do not race it with the SDK snapshot.
            if event == .initialSession { return }
            authRevision &+= 1
            let revision = authRevision
            if let session {
                Task { await applySession(session, revision: revision) }
            } else {
                clearSession(state: verification.pending == nil ? .unauthenticated : .emailVerificationRequired)
            }
        case .signedOut, .userDeleted:
            authRevision &+= 1
            clearSession(state: verification.pending == nil ? .unauthenticated : .emailVerificationRequired,
                         resetDeviceProtection: true)
        case .passwordRecovery:
            // Only the isolated recovery client and PasswordRecoveryService handle this.
            break
        }
    }

    private func applySession(_ candidate: Session, revision: UInt64) async {
        guard revision == authRevision else { return }
        let kind = try? HomeyAuthBootstrap.kind(in: candidate.accessToken)
        let alreadyReady = authenticationState == .authenticated && session?.user.id == candidate.user.id &&
            HouseholdHubPrincipal.sessionIdentifier(in: session?.accessToken ?? "") == HouseholdHubPrincipal.sessionIdentifier(in: candidate.accessToken)
        if !alreadyReady || kind != .personal {
            recipeSaveGeneration = UUID()
            if !isFamilyHubQRSigningIn { authenticationState = .loading }
        }
        // Unknown/malformed/restricted contexts must fail closed, never into personal profile recovery.
        var restrictedFailure = kind != .personal || householdHubPrincipal != nil || isFamilyHubQRSigningIn
        if restrictedFailure { currentUser = nil; clearPasskeyPresentationState() }
        do {
            let user = try await client.auth.user(jwt: candidate.accessToken)
            guard revision == authRevision else { return }
            guard let active = client.auth.currentSession else { throw HouseholdHubError.stale }
            restrictedFailure = restrictedFailure || user.role == HouseholdHubPrincipal.role ||
                (try? HomeyAuthBootstrap.kind(in: active.accessToken)) != .personal
            guard active.user.id == candidate.user.id, user.id == candidate.user.id,
                  (!isFamilyHubQRSigningIn || !Task.isCancelled) else { throw HouseholdHubError.stale }
            let restricted = try HomeyAuthBootstrap.restrictedPrincipal(candidateToken: candidate.accessToken,
                activeToken: active.accessToken, userID: candidate.user.id, verifiedUserID: user.id,
                activeUserID: active.user.id, verifiedRole: user.role, project: "czddjigvnliclcjyxqoc", now: Date())
            guard !active.isExpired else { throw HouseholdHubError.expired }
            if let restricted {
                guard EmailVerification.permitsHomeAccess(sessionID: candidate.user.id, userID: user.id,
                    email: user.email, emailConfirmed: user.emailConfirmedAt != nil,
                    anonymous: user.isAnonymous, expired: candidate.isExpired) else { throw HouseholdHubError.restrictedSessionRequired }
                if householdHubExpectedSessionID != restricted.sessionID {
                    householdHubExpectedHomeID = nil; householdHubExpectedSessionID = nil
                }
                session = candidate
                householdHubPrincipal = restricted
                currentUser = nil
                deviceUnlock.bindAccount(user.id)
                verification.clear()
                if HouseholdHubActivation.authHookVerified && HouseholdHubActivation.enrollmentEnabled {
                    authenticationState = .authenticated
                } else {
                    authenticationState = .restrictedUnavailable
                    errorMessage = "Family Hub setup is not available on this iPad yet."
                }
                return
            }
            guard householdHubPrincipal == nil, !isFamilyHubQRSigningIn else { throw HouseholdHubError.restrictedSessionRequired }
            guard EmailVerification.permitsHomeAccess(sessionID: candidate.user.id, userID: user.id,
                email: user.email, emailConfirmed: user.emailConfirmedAt != nil,
                anonymous: user.isAnonymous, expired: candidate.isExpired) else {
                session = candidate
                currentUser = nil
                verification.begin(email: user.email ?? "")
                authenticationState = .emailVerificationRequired
                return
            }
            if self.session?.user.id != user.id { clearPasskeyPresentationState() }
            session = candidate
            // Profile failures are recoverable, but never expose Home onboarding.
            let profile = try await initializeProfile(user: user, revision: revision)
            guard revision == authRevision else { return }
            guard let current = client.auth.currentSession else { throw HouseholdHubError.stale }
            restrictedFailure = restrictedFailure || (try? HomeyAuthBootstrap.kind(in: current.accessToken)) != .personal
            guard current.user.id == user.id,
                  try HomeyAuthBootstrap.kind(in: current.accessToken) == .personal,
                  try HomeyAuthBootstrap.restrictedPrincipal(candidateToken: candidate.accessToken,
                    activeToken: current.accessToken, userID: candidate.user.id, verifiedUserID: user.id,
                    activeUserID: current.user.id, verifiedRole: user.role, project: "czddjigvnliclcjyxqoc", now: Date()) == nil else { throw HouseholdHubError.stale }
            deviceUnlock.bindAccount(user.id)
            currentUser = profile.withAvatarURL(profile.avatarURL.map(cacheBustedURL))
            verification.clear()
            authenticationState = .authenticated
            hasLoadedPasskeys = false
            passkeyStatusRevision += 1
            offerPasskeySetupIfNeeded()
        } catch {
            guard revision == authRevision else { return }
            currentUser = nil
            if restrictedFailure {
                clearSession(state: isFamilyHubQRSigningIn ? .unauthenticated : .restrictedUnavailable)
                errorMessage = "Family Hub could not verify this session. Try again or sign out."
                return
            }
            authenticationState = .profileInitializationRequired
            errorMessage = "We couldn't finish loading your account. Check your connection and try again, or return to Log In."
        }
    }

    func retryAccountInitialization() async {
        guard !isLoading else { return }
        await restoreSession()
    }

    private func initializeProfile(user: User, revision: UInt64) async throws -> UserProfile {
        let appleNames: [String: String]
        if let pending = pendingAppleNames, pending.userID == user.id {
            appleNames = pending.names
        } else {
            appleNames = [:]
        }
        let isApple = user.identities?.contains { $0.provider == "apple" } == true
            || pendingAppleNames?.userID == user.id
        let metadata = user.userMetadata.compactMapValues { $0.stringValue }
        let googleNames = pendingGoogleNames?.userID == user.id ? pendingGoogleNames?.names ?? [:] : [:]
        let isGoogle = user.identities?.contains { $0.provider == "google" } == true
            || pendingGoogleNames?.userID == user.id
        let providerMetadata = isGoogle
            ? GoogleSignInSupport.names(metadata: metadata, googleNames: googleNames) : metadata
        let initialMetadata = providerMetadata.merging(appleNames) { saved, apple in
            saved.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? apple : saved
        }
        // Retry one transient failure. Conditional column updates preserve values
        // written concurrently by another client and never touch unrelated columns.
        for attempt in 0...1 {
            do {
                var profile: UserProfile
                do {
                    profile = try await fetchProfile(userID: user.id, email: user.email ?? "")
                } catch ProfileInitializationFailure.missingProfile {
                    guard revision == authRevision else { throw CancellationError() }
                    // Repair a missing trigger row only with the verified user's session.
                    // Ignore conflicts so a concurrent trigger/client insert is preserved.
                    let first = initialMetadata["first_name"] ?? ""
                    let last = initialMetadata["last_name"] ?? ""
                    let display = initialMetadata["display_name"] ?? ""
                    let initialNames = NormalizedProfileInput(
                        firstName: first, lastName: last,
                        displayName: isApple ? ProfileNameFormatter.displayNameAfterNameChange(
                            displayName: display, firstName: first, lastName: last) : display
                    )
                    try await client.from("profiles").upsert(
                        UpdateProfilePayload(id: user.id, firstName: initialNames.firstName,
                            lastName: initialNames.lastName, displayName: initialNames.displayName),
                        onConflict: "id", ignoreDuplicates: true
                    ).execute()
                    profile = try await fetchProfile(userID: user.id, email: user.email ?? "")
                }
                var existing: [String: String] = [:]
                existing["first_name"] = profile.firstName
                existing["last_name"] = profile.lastName
                existing["display_name"] = profile.displayName
                let repairs: [MissingProfileName]
                if isGoogle {
                    repairs = GoogleSignInSupport.profileRepairs(existing: existing, metadata: metadata, googleNames: googleNames)
                } else if isApple {
                    repairs = AppleSignInSupport.profileRepairs(existing: existing, metadata: metadata, appleNames: appleNames)
                } else {
                    repairs = MissingProfileName.repairs(existing: existing, metadata: metadata)
                }
                for repair in repairs {
                    guard revision == authRevision else { throw CancellationError() }
                    let query = try client.from("profiles").update([repair.column: repair.value])
                        .eq("id", value: user.id.uuidString)
                    if let previous = repair.previousValue {
                        try await query.eq(repair.column, value: previous).execute()
                    } else {
                        try await query.is(repair.column, value: nil).execute()
                    }
                }
                profile = try await fetchProfile(userID: user.id, email: user.email ?? "")
                guard profile.id == user.id else { throw ProfileInitializationFailure.missingProfile }
                if pendingAppleNames?.userID == user.id { pendingAppleNames = nil }
                if pendingGoogleNames?.userID == user.id { pendingGoogleNames = nil }
                return profile
            } catch {
                if attempt == 1 { throw error }
                try await Task.sleep(for: .milliseconds(300))
            }
        }
        throw ProfileInitializationFailure.missingProfile
    }

    private func clearSession(state: AuthenticationState, resetDeviceProtection: Bool = false) {
        recipeSaveGeneration = UUID()
        if resetDeviceProtection {
            pendingAppleNames = nil
            pendingGoogleNames = nil
            deviceUnlock.reset()
        } else {
            deviceUnlock.sessionBecameUnavailable()
        }
        clearPasskeyPresentationState()
        session = nil
        householdHubPrincipal = nil
        householdHubExpectedHomeID = nil; householdHubExpectedSessionID = nil
        currentUser = nil
        authenticationState = state
    }

    private func isVerified(user: User) -> Bool {
        user.emailConfirmedAt != nil && !user.isAnonymous && user.email != nil
    }

    private func finishAuthenticationOperation() {
        isLoading = false
        drainVerificationCallback()
    }

    private func drainVerificationCallback() {
        guard !isLoading, !handlingVerification, !isPasskeyOperationInProgress, !verification.isBusy,
              let url = queuedVerificationURL else { return }
        queuedVerificationURL = nil
        Task { await handleEmailVerification(url) }
    }

    private func validate(email: String, password: String) -> Bool {
        guard PasswordRecovery.validEmail(EmailVerification.normalize(email)) else {
            errorMessage = "Enter a valid email address."
            return false
        }

        guard !password.isEmpty else {
            errorMessage = "Enter your password."
            return false
        }

        return true
    }

    private func fetchProfile(userID: UUID, email: String) async throws -> UserProfile {
        let profiles: [ProfileResponse] = try await client
            .from("profiles")
            .select("id, first_name, last_name, display_name, avatar_url")
            .eq("id", value: userID.uuidString)
            .limit(1)
            .execute()
            .value

        guard let profile = profiles.first, profile.id == userID else {
            throw ProfileInitializationFailure.missingProfile
        }

        return UserProfile(
            id: profile.id,
            email: email,
            firstName: profile.firstName,
            lastName: profile.lastName,
            displayName: profile.displayName,
            avatarURL: profile.avatarURL
        )
    }

    private func upsertProfile(userID: UUID, email: String, profile: NormalizedProfileInput) async throws {
        try await client
            .from("profiles")
            .upsert(
                UpdateProfilePayload(
                    id: userID,
                    firstName: profile.firstName,
                    lastName: profile.lastName,
                    displayName: profile.displayName
                )
            )
            .execute()
    }

    private func avatarObjectPath(for userID: UUID) -> String {
        "\(userID.uuidString.lowercased())/profile.jpg"
    }

    private func cacheBustedURL(_ url: URL) -> URL {
        ProfileAvatarCache.freshURL(url)
    }

    private func updateAvatarURL(_ avatarURL: URL?, userID: UUID) async throws {
        guard currentUser?.id == userID, session?.user.id == userID,
              authenticationState == .authenticated, !Task.isCancelled else {
            throw CancellationError()
        }
        try await client
            .from("profiles")
            .update(UpdateAvatarURLPayload(avatarURL: avatarURL))
            .eq("id", value: userID.uuidString)
            .execute()
    }

    private func authErrorMessage(for error: Error) -> String {
        if let authError = error as? AuthError {
            return authError.message
        }

        if let postgrestError = error as? PostgrestError {
            return postgrestError.message
        }

        if let httpError = error as? HTTPError {
            return httpError.errorDescription ?? "HTTP request failed."
        }

        return error.localizedDescription
    }

    private func avatarErrorMessage(for error: Error) -> String {
        let message = authErrorMessage(for: error).lowercased()

        if message.contains("permission") || message.contains("policy") || message.contains("rls") || message.contains("unauthorized") || message.contains("forbidden") {
            return "We could not upload your photo. Please check your connection and try again."
        }

        return "Unable to update your photo. Please try again."
    }

    private func logCompleteError(_ error: Error, context: String) {
        #if DEBUG
        print("[Homey] AuthenticationService: diagnostic context omitted.")
        #endif
    }

}

private struct ProfileResponse: Decodable {
    let id: UUID
    let firstName: String?
    let lastName: String?
    let displayName: String?
    let avatarURL: URL?

    enum CodingKeys: String, CodingKey {
        case id
        case firstName = "first_name"
        case lastName = "last_name"
        case displayName = "display_name"
        case avatarURL = "avatar_url"
    }
}

private struct UpdateProfilePayload: Encodable {
    let id: UUID
    let firstName: String?
    let lastName: String?
    let displayName: String?

    enum CodingKeys: String, CodingKey {
        case id
        case firstName = "first_name"
        case lastName = "last_name"
        case displayName = "display_name"
    }
}

private struct UpdateAvatarURLPayload: Encodable {
    let avatarURL: URL?

    enum CodingKeys: String, CodingKey {
        case avatarURL = "avatar_url"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        if let avatarURL {
            try container.encode(avatarURL.absoluteString, forKey: .avatarURL)
        } else {
            try container.encodeNil(forKey: .avatarURL)
        }
    }
}

private enum ProfileInitializationFailure: Error { case missingProfile }
