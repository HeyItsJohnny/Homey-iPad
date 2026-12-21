import Auth
import SwiftUI

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var authenticationService: AuthenticationService
    @EnvironmentObject private var passwordRecovery: PasswordRecoveryService
    @EnvironmentObject private var deviceUnlock: DeviceUnlockService
    @EnvironmentObject private var homeService: HomeService
    @AppStorage("selectedHomeID") private var storedSelectedHomeID = ""

    @State private var loadedHomeUserID: UUID?

    var body: some View {
        Group {
            if passwordRecovery.state.isPresented {
                ResetPasswordView()
            } else {
                normalContent
            }
        }
        .background {
            PrivacySnapshotShield(deviceUnlock: deviceUnlock)
                .frame(width: 0, height: 0)
        }
        .task {
            await authenticationService.restoreSession()
        }
        .modifier(SecuritySetupOfferPresentation(readyAccountID: securityOfferReadyAccountID))
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, authenticationService.authenticationState == .emailVerificationRequired,
               authenticationService.session != nil {
                Task { await authenticationService.restoreSession() }
            }
        }
        .onChange(of: homeService.selectedHomeID) { _, selectedHomeID in
            storedSelectedHomeID = selectedHomeID?.uuidString ?? ""
        }
        .onChange(of: authenticationService.currentUser?.id) { previousID, currentID in
            if previousID != nil, previousID != currentID {
                loadedHomeUserID = nil
                storedSelectedHomeID = ""
                homeService.clearAuthenticatedState()
            }
        }
        .onChange(of: authenticationService.authenticationState) { _, state in
            if state == .unauthenticated || state == .emailVerificationRequired || state == .profileInitializationRequired || state == .restrictedUnavailable {
                loadedHomeUserID = nil
                storedSelectedHomeID = ""
                homeService.clearAuthenticatedState()
            }
        }
    }

    private var securityOfferReadyAccountID: UUID? {
        guard !passwordRecovery.state.isPresented,
              authenticationService.authenticationState == .authenticated,
              // Registration temporarily marks auth busy without leaving this account.
              (!authenticationService.isLoading || authenticationService.isPasskeyOperationInProgress),
              let session = authenticationService.session, !session.isExpired,
              let user = authenticationService.currentUser, user.id == session.user.id,
              user.isComplete, loadedHomeUserID == user.id,
              !homeService.isLoading,
              homeService.selectedHome() != nil else { return nil }
        return user.id
    }

    @ViewBuilder
    private var normalContent: some View {
        switch authenticationService.authenticationState {
        case .loading:
            ProgressView()
        case .unauthenticated:
            AuthenticationView()
        case .emailVerificationRequired:
            NavigationStack {
                VerifyEmailView(onBackToLogin: {})
            }
        case .profileInitializationRequired:
            ZStack {
                AuthenticationBackground()
                VStack(spacing: 24) {
                    Text("Finish Setting Up Your Account").font(.title.bold())
                    Text(authenticationService.errorMessage ?? "We couldn't load your profile. Please try again.")
                    Button("Try Again") {
                        Task { await authenticationService.retryAccountInitialization() }
                    }
                    .buttonStyle(HomeyPrimaryButtonStyle())
                    Button("Back to Log In") {
                        Task { await authenticationService.signOut(scope: .local) }
                    }
                    .buttonStyle(AuthenticationSecondaryButtonStyle())
                }
                .disabled(authenticationService.isLoading)
                .multilineTextAlignment(.center)
                .padding(32)
                .frame(maxWidth: 560)
            }
        case .restrictedUnavailable:
            restrictedUnavailableContent
        case .authenticated:
            if let principal = authenticationService.householdHubPrincipal {
                if HouseholdHubActivation.authHookVerified && HouseholdHubActivation.enrollmentEnabled {
                    if deviceUnlock.isEnabled && deviceUnlock.isLocked {
                        DeviceUnlockView()
                    } else {
                        HouseholdHubRootView(principal: principal, accountGeneration: authenticationService.recipeSaveGeneration)
                    }
                } else {
                    restrictedUnavailableContent
                }
            } else if deviceUnlock.isEnabled && deviceUnlock.isLocked {
                DeviceUnlockView()
            } else if authenticationService.currentUser?.isComplete != true {
                CompleteProfileView()
                    .id(authenticationService.currentUser?.id)
            } else {
                authenticatedContent
            }
        }
    }

    private var restrictedUnavailableContent: some View {
        ZStack {
            AuthenticationBackground()
            VStack(spacing: 24) {
                Text("Family Hub Unavailable").font(.title.bold())
                Text(authenticationService.errorMessage ?? "Family Hub is not available on this iPad yet.")
                Button("Try Again") { Task { await authenticationService.retryAccountInitialization() } }
                    .buttonStyle(HomeyPrimaryButtonStyle())
                Button("Sign Out") { Task { await authenticationService.signOut(scope: .local) } }
                    .buttonStyle(AuthenticationSecondaryButtonStyle())
            }
            .disabled(authenticationService.isLoading)
            .multilineTextAlignment(.center)
            .padding(32).frame(maxWidth: 560)
        }
    }

    private var authenticatedContent: some View {
        Group {
            if homeService.isLoading || loadedHomeUserID != authenticationService.currentUser?.id {
                ProgressView()
            } else if homeService.homes.isEmpty && !homeService.myPendingInvitations.isEmpty {
                HomeInvitationOnboardingView()
            } else if homeService.homes.isEmpty {
                HomeOnboardingView()
            } else {
                HomeyMainView()
            }
        }
        .task(id: authenticationService.currentUser?.id) {
            await loadHomesForAuthenticatedUser()
        }
    }

    private func loadHomesForAuthenticatedUser() async {
        guard authenticationService.authenticationState == .authenticated,
              authenticationService.currentUser?.isComplete == true,
              let userID = authenticationService.currentUser?.id else {
            return
        }

        loadedHomeUserID = nil
        homeService.restoreSelectedHome(from: storedSelectedHomeID)
        await homeService.loadHomes(for: userID)
        await homeService.loadMyPendingInvitations(for: userID)
        guard !Task.isCancelled, authenticationService.authenticationState == .authenticated,
              authenticationService.currentUser?.id == userID else { return }
        storedSelectedHomeID = homeService.selectedHomeID?.uuidString ?? ""
        loadedHomeUserID = userID
    }
}
