import SwiftUI

/// Presentation remains local to the initiating window. The existing unlock
/// service owns eligibility, duplicate suppression and device authentication.
struct BiometricSetupOfferPresentation: ViewModifier {
    let readyAccountID: UUID?
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var deviceUnlock: DeviceUnlockService
    @StateObject private var anchor = PasskeyWindowAnchor()
    @State private var offer: BiometricSetupOffer?
    @State private var presentedAccountID: UUID?

    private var candidateAccountID: UUID? {
        guard scenePhase == .active, !deviceUnlock.isEnabled,
              !deviceUnlock.isAuthenticating,
              !deviceUnlock.isAccountAuthenticationInProgress else { return nil }
        return readyAccountID
    }

    func body(content: Content) -> some View {
        content
            .background(PasskeyPresentationAnchor(anchor: anchor).frame(width: 0, height: 0))
            .sheet(item: Binding(get: { offer }, set: { value in
                // An interactive dismissal has the same meaning as Not Now.
                if value == nil, let offer {
                    deviceUnlock.dismissAutomaticBiometricOffer(for: offer.accountID)
                }
                offer = value
            }), onDismiss: finishPresentation) { offer in
                BiometricSetupOfferView(offer: offer) {
                    self.offer = nil
                }
                .presentationSizing(.form)
                .presentationDragIndicator(.visible)
            }
            .task(id: candidateAccountID) {
                guard let id = candidateAccountID else { return }
                // Login/onboarding may have just dismissed a native controller.
                // Wait for this window, rather than presenting over it or using
                // another scene's key window. Cancellation follows root readiness.
                while !Task.isCancelled, offer == nil {
                    if let window = anchor.window,
                       window.windowScene?.activationState == .foregroundActive,
                       let controller = window.rootViewController,
                       controller.presentedViewController == nil,
                       !controller.isBeingPresented, !controller.isBeingDismissed {
                        if let claimed = deviceUnlock.claimAutomaticBiometricOffer(for: id) {
                            presentedAccountID = id
                            offer = claimed
                        }
                        // Temporary biometric failures retry on the next foreground;
                        // they never consume the persistent dismissal preference.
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
                // Keep the offer through LocalAuthentication's inactive phase.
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

struct BiometricSetupOfferView: View {
    let offer: BiometricSetupOffer
    let onClose: () -> Void
    @EnvironmentObject private var deviceUnlock: DeviceUnlockService
    @State private var isEnabling = false

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Image(systemName: offer.kind.symbol)
                    .font(.largeTitle)
                    .foregroundStyle(HomeyTheme.primary)
                    .padding(20)
                    .background(HomeyTheme.sand, in: RoundedRectangle(cornerRadius: HomeyRadius.card))
                    .accessibilityHidden(true)
                Text(offer.needsSystemEnrollment
                     ? "Set Up \(offer.kind.rawValue) on Your iPad"
                     : "Enable \(offer.kind.rawValue) for Homey?")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(offer.needsSystemEnrollment
                     ? "Configure \(offer.kind.rawValue) in iPadOS Settings first. You can then enable device unlock in Homey’s Settings whenever you’re ready."
                     : "Unlock Homey quickly and securely using \(offer.kind.rawValue).")
                    .foregroundStyle(HomeyTheme.textSecondary)
                Text("Anyone with an enrolled biometric or the iPad passcode can unlock Homey. This does not identify a household member or change their permissions.")
                    .font(.footnote)
                    .foregroundStyle(HomeyTheme.textSecondary)
                if let error = deviceUnlock.errorMessage {
                    Text(error)
                        .font(.callout)
                        .foregroundStyle(HomeyTheme.textSecondary)
                        .accessibilityLabel("Setup unsuccessful. \(error)")
                }
                if !offer.needsSystemEnrollment {
                    Button {
                        guard !isEnabling else { return }
                        isEnabling = true
                        Task { @MainActor in
                            defer { isEnabling = false }
                            // Recheck the account captured by the presentation.
                            await deviceUnlock.enableAutomaticBiometricOffer(for: offer.accountID)
                            if deviceUnlock.isEnabled { onClose() }
                        }
                    } label: {
                        HStack {
                            if isEnabling { ProgressView().tint(.white) }
                            Text(isEnabling ? "Verifying…" : "Enable \(offer.kind.rawValue)")
                        }
                    }
                    .buttonStyle(HomeyPrimaryButtonStyle())
                    .disabled(isEnabling || deviceUnlock.isAccountAuthenticationInProgress)
                }
                Button {
                    deviceUnlock.dismissAutomaticBiometricOffer(for: offer.accountID)
                    onClose()
                } label: {
                    Text("Not Now")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(AuthenticationSecondaryButtonStyle())
                .disabled(isEnabling)
            }
            .multilineTextAlignment(.center)
            .padding(32)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .background(HomeyTheme.backgroundPrimary)
        .foregroundStyle(HomeyTheme.textPrimary)
        .interactiveDismissDisabled(isEnabling)
    }
}
