import AuthenticationServices
import SwiftUI

struct AppleAuthenticationButton: View {
    @EnvironmentObject private var authenticationService: AuthenticationService
    @State private var attemptID: String?
    @ScaledMetric(relativeTo: .body) private var buttonHeight = 50

    var body: some View {
        SignInWithAppleButton(.continue) { request in
            attemptID = authenticationService.prepareAppleSignIn(request)
        } onCompletion: { result in
            let completedID = attemptID
            Task { await authenticationService.completeAppleSignIn(result, attemptID: completedID) }
        }
        .signInWithAppleButtonStyle(.black)
        .frame(height: max(50, buttonHeight))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .disabled(authenticationService.isLoading || authenticationService.isPasskeyOperationInProgress)
        .onDisappear { authenticationService.cancelAppleAuthorization(attemptID: attemptID) }
    }
}
