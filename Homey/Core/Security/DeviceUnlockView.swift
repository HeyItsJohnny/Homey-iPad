import SwiftUI

struct DeviceUnlockView: View {
    @EnvironmentObject private var deviceUnlock: DeviceUnlockService
    @EnvironmentObject private var authentication: AuthenticationService

    var body: some View {
        ZStack {
            HomeyTheme.backgroundPrimary.ignoresSafeArea()
            VStack(spacing: 22) {
                Image(systemName: "lock.shield")
                    .font(.system(size: 52, weight: .light))
                    .foregroundStyle(HomeyTheme.primary)
                    .accessibilityHidden(true)
                Text("Homey is locked")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                Text("Unlock this shared iPad with \(deviceUnlock.biometricName) or the device passcode.")
                    .foregroundStyle(HomeyTheme.textSecondary)
                Text("Device unlock does not identify a household member or change anyone’s permissions.")
                    .font(.footnote)
                    .foregroundStyle(HomeyTheme.textSecondary)
                if let error = deviceUnlock.errorMessage {
                    Text(error).font(.callout).foregroundStyle(HomeyTheme.textSecondary)
                }
                Button {
                    Task { await deviceUnlock.unlock(using: authentication) }
                } label: {
                    HStack {
                        if deviceUnlock.isAuthenticating { ProgressView().tint(.white) }
                        Text(deviceUnlock.isAuthenticating ? "Verifying…" : "Unlock Homey")
                    }
                }
                .buttonStyle(HomeyPrimaryButtonStyle())
                .disabled(deviceUnlock.isAuthenticating || authentication.isLoading || deviceUnlock.isAccountAuthenticationInProgress)
                Button("Sign out of Homey") {
                    Task { await authentication.signOut() }
                }
                .disabled(authentication.isLoading)
                .frame(minHeight: 44)
            }
            .multilineTextAlignment(.center)
            .padding(32)
            .frame(maxWidth: 480)
        }
    }
}

/// The local-unlock row embedded in Profile's shared security card.
struct DeviceUnlockSettingsView: View {
    @EnvironmentObject private var deviceUnlock: DeviceUnlockService
    @EnvironmentObject private var authentication: AuthenticationService
    @State private var isUpdating = false

    private var title: String {
        switch deviceUnlock.biometricSetupAvailability {
        case .available(let kind), .notEnrolled(let kind): return "Use \(kind.rawValue)"
        case .temporarilyUnavailable, .unsupported:
            return deviceUnlock.biometricName == "Face ID / Touch ID"
                ? "Use Device Unlock" : "Use \(deviceUnlock.biometricName)"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(title, isOn: Binding(
                get: { deviceUnlock.isEnabled },
                set: { enabled in
                    guard !isUpdating, let accountID = authentication.currentUser?.id else { return }
                    isUpdating = true
                    Task { @MainActor in
                        defer { isUpdating = false }
                        guard authentication.currentUser?.id == accountID else { return }
                        await deviceUnlock.setEnabled(enabled)
                    }
                }
            ))
            .frame(minHeight: 44)
            .disabled(isUpdating || authentication.isLoading || deviceUnlock.isAuthenticating
                      || deviceUnlock.isAccountAuthenticationInProgress
                      || (!deviceUnlock.isEnabled && !deviceUnlock.canAuthenticate))
            .accessibilityHint("Controls local Homey app locking on this iPad.")
            if isUpdating || deviceUnlock.isAuthenticating {
                ProgressView("Confirming device owner…")
            }
            if let error = deviceUnlock.errorMessage {
                Text(error).font(.callout).foregroundStyle(HomeyTheme.textSecondary)
            }
        }
        .onAppear { deviceUnlock.refreshAvailability() }
    }
}
