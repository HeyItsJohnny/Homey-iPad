import SwiftUI

struct AuthenticationView: View {
    @EnvironmentObject private var authentication: AuthenticationService
    @State private var showsFamilyHubSetup = false
    @State private var destination: AuthenticationDestination = .login

    var body: some View {
        NavigationStack {
            switch destination {
            case .login:
                LoginView(
                    onCreateAccount: { destination = .signUp },
                    onForgotPassword: { destination = .forgotPassword },
                    onFamilyHubSetup: familyHubSetupAction
                )
            case .signUp:
                SignUpView(
                    onBackToLogin: { destination = .login },
                    onVerificationRequired: { destination = .verifyEmail }
                )
            case .forgotPassword:
                ForgotPasswordView(
                    onBackToLogin: { destination = .login }
                )
            case .verifyEmail:
                VerifyEmailView(
                    onBackToLogin: { destination = .login }
                )
            }
        }
        .fullScreenCover(isPresented: $showsFamilyHubSetup) {
            if FamilyHubQRActivation.liveEnabled {
                FamilyHubQRSetupView(authentication: authentication)
            }
        }
    }
    private var familyHubSetupAction: (() -> Void)? {
        guard authentication.session == nil, !authentication.isLoading else { return nil }
        guard FamilyHubQRActivation.liveEnabled else { return nil }
        return { showsFamilyHubSetup = true }
    }
}

private enum AuthenticationDestination {
    case login
    case signUp
    case forgotPassword
    case verifyEmail
}

