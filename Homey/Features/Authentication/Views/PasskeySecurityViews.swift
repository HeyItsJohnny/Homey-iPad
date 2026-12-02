import Auth
import SwiftUI

struct SignInSecuritySettingsView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Sign-In & Security")
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)
            DeviceUnlockSettingsView()
            Divider().overlay(HomeyTheme.divider)
            AccountPasskeySettingsView()
        }
        .font(.subheadline)
        .foregroundStyle(HomeyTheme.textPrimary)
        .toggleStyle(.switch)
        .tint(HomeyTheme.primary)
        .padding(28)
        .dashboardCard(cornerRadius: HomeyRadius.page)
    }
}

private struct PasskeyManagementAccount: Identifiable {
    let id: UUID
}

/// Account-wide status, never a claim that a credential is present on this iPad.
struct AccountPasskeySettingsView: View {
    @EnvironmentObject private var authentication: AuthenticationService
    @EnvironmentObject private var deviceUnlock: DeviceUnlockService
    @StateObject private var anchor = PasskeyWindowAnchor()
    @State private var managementAccount: PasskeyManagementAccount?
    @State private var isSubmitting = false

    private var isBusy: Bool {
        isSubmitting || !authentication.canManageAccountPasskeys
            || deviceUnlock.isAuthenticating || deviceUnlock.isAccountAuthenticationInProgress
    }

    private var accessibilityStatus: String {
        let state = authentication.hasRegisteredAccountPasskey ? "On" : "Off"
        if isSubmitting || authentication.isPasskeyOperationInProgress { return "\(state), updating" }
        if !authentication.hasLoadedPasskeys {
            return authentication.hasRegisteredAccountPasskey ? "On, status needs checking" : "Status unavailable"
        }
        return state
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("Passkey", isOn: Binding(
                get: { authentication.hasRegisteredAccountPasskey },
                set: { enabled in
                    guard !isBusy, authentication.hasLoadedPasskeys,
                          let accountID = authentication.session?.user.id else { return }
                    if enabled {
                        guard authentication.canSetUpAccountPasskey else { return }
                        isSubmitting = true
                        Task { @MainActor in
                            defer { isSubmitting = false }
                            guard authentication.session?.user.id == accountID else { return }
                            await authentication.registerPasskey(presentationAnchor: anchor.window)
                        }
                    } else {
                        // The API cannot identify this device's credential. Let the
                        // user choose one; never infer an all-credentials deletion.
                        managementAccount = PasskeyManagementAccount(id: accountID)
                    }
                }
            ))
            .frame(minHeight: 44)
            .disabled(isBusy || !authentication.hasLoadedPasskeys || managementAccount != nil)
            .accessibilityValue(accessibilityStatus)
            .accessibilityHint("Account sign-in. Turning off opens registered passkeys so you can choose one to remove.")

            if isSubmitting || authentication.isPasskeyOperationInProgress || authentication.isRefreshingPasskeys {
                ProgressView("Updating account passkeys…")
            }
            if !authentication.hasLoadedPasskeys {
                Button("Check Passkey Status") {
                    Task { await authentication.loadAccountPasskeys() }
                }
                .frame(minHeight: 44)
                .disabled(isBusy)
            }
            if let message = authentication.passkeyMessage {
                Text(message).font(.callout).foregroundStyle(HomeyTheme.textSecondary)
            }
        }
        .background(PasskeyPresentationAnchor(anchor: anchor).frame(width: 0, height: 0))
        .task(id: authentication.passkeyStatusRevision) { await authentication.loadAccountPasskeys() }
        .sheet(item: $managementAccount) { account in
            AccountPasskeyManagementView(accountID: account.id)
                .presentationSizing(.form)
        }
        .onChange(of: authentication.session?.user.id) { _, _ in managementAccount = nil }
        .onChange(of: authentication.authenticationState) { _, _ in managementAccount = nil }
        .onChange(of: authentication.passkeyStatusRevision) { _, _ in managementAccount = nil }
    }
}

private struct AccountPasskeyManagementView: View {
    let accountID: UUID
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var authentication: AuthenticationService
    @State private var selectedPasskey: AccountPasskey?
    @State private var isRemoving = false

    private var isCurrentAccount: Bool {
        authentication.authenticationState == .authenticated
            && authentication.session?.user.id == accountID
            && authentication.currentUser?.id == accountID
    }

    private var isBusy: Bool { isRemoving || !authentication.canManageAccountPasskeys }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Choose a registered passkey to remove. The Passkey switch stays on while any passkey remains registered for your Homey account.")
                    Text("Homey cannot identify which registered passkey belongs to this iPad.")
                        .foregroundStyle(HomeyTheme.textSecondary)
                }
                Section("Registered Passkeys") {
                    if authentication.accountPasskeys.isEmpty && authentication.hasLoadedPasskeys {
                        Text("No passkeys are registered for this Homey account.")
                    }
                    ForEach(authentication.accountPasskeys) { passkey in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(passkey.name).font(.headline)
                            Text("Created \(passkey.createdAt.formatted(date: .abbreviated, time: .shortened))")
                                .font(.subheadline)
                                .foregroundStyle(HomeyTheme.textSecondary)
                            // Distinguishes credentials with the same name/date without
                            // suggesting that the server knows their physical device.
                            Text("Credential ID: \(passkey.id)")
                                .font(.caption.monospaced())
                                .foregroundStyle(HomeyTheme.textSecondary)
                                .textSelection(.enabled)
                            Button("Remove Passkey", role: .destructive) {
                                guard isCurrentAccount, !isBusy else { return }
                                selectedPasskey = passkey
                            }
                            .frame(minHeight: 44)
                            .disabled(isBusy || !isCurrentAccount || !authentication.hasLoadedPasskeys)
                            .accessibilityLabel("Remove passkey \(passkey.name), created \(passkey.createdAt.formatted())")
                        }
                        .padding(.vertical, 6)
                    }
                }
                Section {
                    Text("Removing a passkey from Homey does not delete its saved copy from iCloud Keychain or Apple’s Passwords app.")
                    Text("Before removing your last passkey, make sure you have another working sign-in method or can recover your account.")
                }
                .font(.footnote)
                .foregroundStyle(HomeyTheme.textSecondary)
                if isRemoving || authentication.isPasskeyOperationInProgress || authentication.isRefreshingPasskeys {
                    Section { ProgressView("Updating account passkeys…") }
                }
                if let message = authentication.passkeyMessage {
                    Section { Text(message).font(.callout) }
                }
                if !authentication.hasLoadedPasskeys {
                    Section {
                        Button("Check Passkey Status") {
                            Task { await authentication.loadAccountPasskeys() }
                        }
                        .disabled(isBusy || !isCurrentAccount)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(HomeyTheme.backgroundPrimary)
            .foregroundStyle(HomeyTheme.textPrimary)
            .tint(HomeyTheme.primary)
            .navigationTitle("Manage Passkeys")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.disabled(isRemoving)
                }
            }
            .confirmationDialog("Remove Passkey?", isPresented: Binding(
                get: { selectedPasskey != nil },
                set: { if !$0 { selectedPasskey = nil } }
            ), titleVisibility: .visible, presenting: selectedPasskey) { passkey in
                Button("Remove Passkey", role: .destructive) {
                    guard isCurrentAccount, !isBusy else { return }
                    let confirmedIDs: Set<String> = [passkey.id]
                    selectedPasskey = nil
                    isRemoving = true
                    Task { @MainActor in
                        defer { isRemoving = false }
                        guard isCurrentAccount else { return }
                        await authentication.removeAccountPasskeys(confirmedIDs: confirmedIDs, accountID: accountID)
                    }
                }
                Button("Cancel", role: .cancel) { selectedPasskey = nil }
            } message: { passkey in
                Text(removalConfirmationMessage(for: passkey))
            }
        }
        .interactiveDismissDisabled(isRemoving)
        .onChange(of: authentication.session?.user.id) { _, _ in
            selectedPasskey = nil
            if !isCurrentAccount { dismiss() }
        }
        .onChange(of: authentication.authenticationState) { _, _ in
            selectedPasskey = nil
            if !isCurrentAccount { dismiss() }
        }
        .onChange(of: authentication.passkeyStatusRevision) { _, _ in selectedPasskey = nil }
    }

    private func removalConfirmationMessage(for passkey: AccountPasskey) -> String {
        let credential = "Remove “\(passkey.name)” (created \(passkey.createdAt.formatted()), credential ID \(passkey.id))?"
        let lastPasskey = authentication.accountPasskeys.count == 1
            ? "This is your last registered passkey. " : ""
        return credential + "\n\nYou’ll no longer be able to sign in to Homey using this passkey. "
            + lastPasskey + "Make sure you have another working sign-in method or can recover your account before continuing."
            + "\n\nThis removes only the selected passkey from Homey. Its saved copy may remain in iCloud Keychain or Apple’s Passwords app."
    }
}
