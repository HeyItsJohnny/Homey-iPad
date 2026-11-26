import SwiftUI

struct GoogleAuthenticationButton: View {
    @EnvironmentObject private var authenticationService: AuthenticationService
    @StateObject private var presentationAnchor = PasskeyWindowAnchor()
    @ScaledMetric(relativeTo: .body) private var buttonHeight = 50

    var body: some View {
        VStack(spacing: 8) {
            Button {
                Task {
                    await authenticationService.signInWithGoogle(presentationWindow: presentationAnchor.window)
                }
            } label: {
                HStack(spacing: 12) {
                    Image("GoogleSignInLogo")
                        .renderingMode(.original)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 20, height: 20)
                        .accessibilityHidden(true)
                    Text("Continue with Google")
                        .font(.custom("GoogleSans-Regular_Medium", size: 17, relativeTo: .body))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: max(50, buttonHeight))
            }
            .buttonStyle(GoogleAuthenticationButtonStyle())
            .accessibilityLabel("Continue with Google")
            .disabled(authenticationService.isLoading || authenticationService.isPasskeyOperationInProgress)

            if authenticationService.isSigningInWithGoogle {
                ProgressView("Signing in with Google…")
                    .font(.footnote)
                    .tint(HomeyTheme.primary)
                    .accessibilityLabel("Signing in with Google")
            }
        }
        .background(PasskeyPresentationAnchor(anchor: presentationAnchor).frame(width: 0, height: 0))
    }
}

private struct GoogleAuthenticationButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color(red: 31 / 255, green: 31 / 255, blue: 31 / 255))
            .background(.white, in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color(red: 116 / 255, green: 119 / 255, blue: 117 / 255), lineWidth: 1)
            }
            .overlay {
                if configuration.isPressed {
                    RoundedRectangle(cornerRadius: 12).fill(.black.opacity(0.08))
                }
            }
            .opacity(isEnabled ? 1 : 0.55)
    }
}
