import Auth
import SwiftUI

private struct SecuritySetupOffer: Identifiable {
    let accountID: UUID
    let biometric: BiometricSetupOffer?
    let includesPasskey: Bool
    var id: UUID { accountID }
}

/// Window-local presentation with a shared service claim to avoid competing iPad sheets.
struct SecuritySetupOfferPresentation: ViewModifier {
    let readyAccountID: UUID?
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var deviceUnlock: DeviceUnlockService
    @EnvironmentObject private var authentication: AuthenticationService
    @StateObject private var anchor = PasskeyWindowAnchor()
    @State private var offer: SecuritySetupOffer?
    @State private var presentedAccountID: UUID?

    private var candidateAccountID: UUID? {
        guard scenePhase == .active, !(deviceUnlock.isEnabled && deviceUnlock.isLocked),
              !deviceUnlock.isAuthenticating,
              !deviceUnlock.isAccountAuthenticationInProgress else { return nil }
        return readyAccountID
    }

    func body(content: Content) -> some View {
        content
            .background(PasskeyPresentationAnchor(anchor: anchor).frame(width: 0, height: 0))
            .sheet(item: Binding(get: { offer }, set: { value in
                // Only an intentional dismissal persists. Background/account changes
                // clear the item directly without consuming the user's preference.
                if value == nil, let offer {
                    deviceUnlock.dismissAutomaticSecurityOffer(for: offer.accountID)
                }
                offer = value
            }), onDismiss: finishPresentation) { offer in
                SecuritySetupOfferView(offer: offer)
                    .presentationSizing(.form)
                    .presentationDragIndicator(.visible)
            }
            .task(id: candidateAccountID) {
                guard let id = candidateAccountID, offer == nil else { return }
                await authentication.loadAccountPasskeys()
                guard !Task.isCancelled, authentication.session?.user.id == id else { return }
                // Wait for login/onboarding controllers in this window to finish.
                while !Task.isCancelled, offer == nil {
                    if let window = anchor.window,
                       window.windowScene?.activationState == .foregroundActive,
                       let controller = window.rootViewController,
                       controller.presentedViewController == nil,
                       !controller.isBeingPresented, !controller.isBeingDismissed {
                        if deviceUnlock.claimAutomaticSecurityOffer(
                            for: id, passkeyNeedsSetup: authentication.isAutomaticPasskeySetupEligible
                        ) {
                            presentedAccountID = id
                            offer = SecuritySetupOffer(
                                accountID: id,
                                biometric: deviceUnlock.automaticBiometricOption(for: id),
                                includesPasskey: authentication.isAutomaticPasskeySetupEligible
                                    || !authentication.hasLoadedPasskeys
                            )
                        }
                        return
                    }
                    do { try await Task.sleep(for: .milliseconds(300)) }
                    catch { return }
                }
            }
            .onChange(of: readyAccountID) { _, id in
                if let offer, offer.accountID != id { self.offer = nil }
            }
            .onChange(of: scenePhase) { _, phase in
                // Keep the sheet through native authentication's inactive phase.
                if phase == .background { offer = nil }
            }
            .onDisappear { finishPresentation() }
    }

    private func finishPresentation() {
        if let id = presentedAccountID {
            deviceUnlock.finishAutomaticBiometricOffer(for: id)
            presentedAccountID = nil
        }
    }
}

private struct SecuritySetupOfferView: View {
    let offer: SecuritySetupOffer
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var deviceUnlock: DeviceUnlockService
    @EnvironmentObject private var authentication: AuthenticationService
    @StateObject private var anchor = PasskeyWindowAnchor()
    @State private var isEnabling = false
    @State private var isSettingUpPasskey = false

    private var isBusy: Bool {
        isEnabling || isSettingUpPasskey || deviceUnlock.isAuthenticating
            || deviceUnlock.isAccountAuthenticationInProgress
            || authentication.isPasskeyOperationInProgress || authentication.isRefreshingPasskeys
    }

    private var isCurrentAccount: Bool {
        authentication.session?.user.id == offer.accountID
            && authentication.currentUser?.id == offer.accountID
            && authentication.authenticationState == .authenticated
    }

    private var isComplete: Bool {
        (offer.biometric == nil || deviceUnlock.isEnabled)
            && (!offer.includesPasskey || (authentication.hasLoadedPasskeys
                && authentication.hasRegisteredAccountPasskey))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(spacing: 12) {
                    Image(systemName: "lock.shield")
                        .font(.largeTitle)
                        .foregroundStyle(HomeyTheme.primary)
                        .padding(20)
                        .background(HomeyTheme.sand, in: RoundedRectangle(cornerRadius: HomeyRadius.card))
                        .accessibilityHidden(true)
                    Text("Secure Your Homey Account")
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text("Set up faster access and secure sign-in.")
                        .foregroundStyle(HomeyTheme.textSecondary)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)

                if let biometric = offer.biometric {
                    biometricSection(biometric)
                }
                if offer.includesPasskey {
                    passkeySection
                }
                Text("You can change these options in Homey Settings. Anyone with an enrolled biometric or the iPad passcode can unlock this shared iPad; this does not identify a household member or change their permissions.")
                    .font(.footnote)
                    .foregroundStyle(HomeyTheme.textSecondary)
                Button(isComplete ? "Done" : "Not Now") {
                    guard isCurrentAccount, !isBusy else { return }
                    deviceUnlock.dismissAutomaticSecurityOffer(for: offer.accountID)
                    dismiss()
                }
                .buttonStyle(AuthenticationSecondaryButtonStyle())
                .frame(maxWidth: .infinity, minHeight: 44)
                .disabled(isBusy || !isCurrentAccount)
            }
            .padding(24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(HomeyTheme.backgroundPrimary)
        .foregroundStyle(HomeyTheme.textPrimary)
        .background(PasskeyPresentationAnchor(anchor: anchor).frame(width: 0, height: 0))
        .interactiveDismissDisabled(isBusy)
    }

    private func biometricSection(_ biometric: BiometricSetupOffer) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeading(biometric.kind.rawValue, symbol: biometric.kind.symbol)
            Text("Quickly unlock Homey when you open the app.")
                .foregroundStyle(HomeyTheme.textSecondary)
            if deviceUnlock.isEnabled {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(HomeyTheme.success)
                    .accessibilityLabel("\(biometric.kind.rawValue), Enabled")
            } else if biometric.needsSystemEnrollment {
                Text("Set up \(biometric.kind.rawValue) in iPadOS Settings first. Then enable it in Homey Settings.")
                    .font(.callout)
                    .foregroundStyle(HomeyTheme.textSecondary)
            } else {
                Button {
                    guard isCurrentAccount, !isBusy else { return }
                    isEnabling = true
                    Task { @MainActor in
                        defer { isEnabling = false }
                        await deviceUnlock.enableAutomaticBiometricOffer(for: offer.accountID)
                    }
                } label: {
                    HStack {
                        if isEnabling { ProgressView().tint(.white) }
                        Text(isEnabling ? "Verifying…" : "Enable Now")
                    }
                }
                .buttonStyle(HomeyPrimaryButtonStyle())
                .accessibilityLabel("Enable \(biometric.kind.rawValue) Now")
                .disabled(isBusy || !isCurrentAccount)
            }
            if let error = deviceUnlock.errorMessage, !deviceUnlock.isEnabled {
                Text(error).font(.callout).accessibilityLabel("Setup unsuccessful. \(error)")
            }
        }
        .padding(20)
        .dashboardCard(cornerRadius: HomeyRadius.card)
    }

    private var passkeySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeading("Passkey", symbol: "key.fill")
            Text("Sign into Homey securely without entering a password.")
                .foregroundStyle(HomeyTheme.textSecondary)
            if authentication.hasLoadedPasskeys && authentication.hasRegisteredAccountPasskey {
                completion("Set Up", feature: "Passkey")
                Text("Registered for your Homey account.")
                    .font(.footnote)
                    .foregroundStyle(HomeyTheme.textSecondary)
            } else {
                Button {
                    guard isCurrentAccount, !isBusy else { return }
                    isSettingUpPasskey = true
                    Task { @MainActor in
                        defer { isSettingUpPasskey = false }
                        guard isCurrentAccount, !Task.isCancelled else { return }
                        if authentication.hasLoadedPasskeys {
                            await authentication.registerPasskey(presentationAnchor: anchor.window)
                        } else {
                            await authentication.loadAccountPasskeys()
                        }
                    }
                } label: {
                    HStack {
                        if isSettingUpPasskey { ProgressView().tint(.white) }
                        Text(authentication.hasLoadedPasskeys ? "Set Up Now" : "Check Passkey Status")
                    }
                }
                .buttonStyle(HomeyPrimaryButtonStyle())
                .accessibilityLabel(authentication.hasLoadedPasskeys ? "Set Up Passkey Now" : "Check Passkey Status")
                .disabled(isBusy || !isCurrentAccount)
            }
            if let message = authentication.passkeyMessage {
                Text(message).font(.callout)
            }
        }
        .padding(20)
        .dashboardCard(cornerRadius: HomeyRadius.card)
    }

    private func sectionHeading(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.title3.bold())
            .accessibilityAddTraits(.isHeader)
    }

    private func completion(_ title: String, feature: String) -> some View {
        Label(title, systemImage: "checkmark.circle.fill")
            .font(.headline)
            .foregroundStyle(HomeyTheme.success)
            .accessibilityLabel("\(feature), \(title)")
    }
}
