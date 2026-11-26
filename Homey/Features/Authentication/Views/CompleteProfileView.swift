import Auth
import SwiftUI

/// Required account details are completed before loading Homes or invitations.
struct CompleteProfileView: View {
    @EnvironmentObject private var authenticationService: AuthenticationService
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var displayName = ""

    var body: some View {
        ZStack {
            AuthenticationBackground()
            ScrollView {
                AuthenticationFormCard {
                    VStack(spacing: 20) {
                        AuthenticationFormHeader(title: "Complete Your Profile",
                            subtitle: "Add your name before continuing to your Home.")
                        nameField("First Name", text: nameBinding($firstName))
                            .textContentType(.givenName)
                        nameField("Last Name", text: nameBinding($lastName))
                            .textContentType(.familyName)
                        nameField("Display Name", text: $displayName)
                            .textContentType(.name)
                        if let message = authenticationService.errorMessage {
                            AuthenticationErrorView(message: message)
                        }
                        Button("Continue") {
                            Task {
                                _ = await authenticationService.updateCurrentUserProfile(
                                    firstName: firstName, lastName: lastName, displayName: displayName)
                            }
                        }
                        .buttonStyle(HomeyPrimaryButtonStyle())
                        .disabled(!ProfileNameFormatter.isComplete(firstName: firstName,
                            lastName: lastName, displayName: displayName))
                        Button("Back to Log In") {
                            Task { await authenticationService.signOut(scope: .local) }
                        }
                        .buttonStyle(AuthenticationSecondaryButtonStyle())
                    }
                    .disabled(authenticationService.isLoading)
                }
                .padding(24)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear {
            firstName = authenticationService.currentUser?.firstName ?? ""
            lastName = authenticationService.currentUser?.lastName ?? ""
            displayName = authenticationService.currentUser?.displayName ?? ""
        }
    }

    private func nameField(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.medium))
            TextField(title, text: text)
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .accessibilityLabel(title)
        }
    }

    private func nameBinding(_ field: Binding<String>) -> Binding<String> {
        Binding(get: { field.wrappedValue }, set: { value in
            guard field.wrappedValue != value else { return }
            field.wrappedValue = value
            displayName = ProfileNameFormatter.displayNameAfterNameChange(
                displayName: displayName, firstName: firstName, lastName: lastName)
        })
    }
}
