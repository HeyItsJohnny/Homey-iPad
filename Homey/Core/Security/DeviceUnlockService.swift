import Combine
import Foundation
import LocalAuthentication

enum HomeyBiometricKind: String {
    case faceID = "Face ID"
    case touchID = "Touch ID"

    var symbol: String { self == .faceID ? "faceid" : "touchid" }
}

enum BiometricSetupAvailability: Equatable {
    case available(HomeyBiometricKind)
    case notEnrolled(HomeyBiometricKind)
    case temporarilyUnavailable
    case unsupported
}

struct BiometricSetupOffer: Identifiable {
    let accountID: UUID
    let kind: HomeyBiometricKind
    let needsSystemEnrollment: Bool
    var id: UUID { accountID }
}

/// A device-owner gate only. Never changes Homey profiles, memberships, or roles.
@MainActor
final class DeviceUnlockService: ObservableObject {
    private static let preferenceKey = "homey.deviceUnlock.accountID"

    @Published private(set) var isEnabled: Bool
    @Published private(set) var isLocked: Bool
    @Published private(set) var isAuthenticating = false
    @Published private(set) var biometricName = "Face ID / Touch ID"
    @Published private(set) var canAuthenticate = false
    @Published private(set) var availabilityMessage = ""
    @Published private(set) var errorMessage: String?
    @Published private(set) var biometricSetupAvailability: BiometricSetupAvailability = .unsupported
    // Shared across iPad windows; view refreshes and auth notifications cannot
    // claim a second offer for the same account during this process.
    private var offeredAccountIDs: Set<UUID> = []
    @Published private(set) var automaticOfferAccountID: UUID?

    private let defaults: UserDefaults
    private var protectedAccountID: String?
    private var accountID: UUID?
    private var context: LAContext?
    private var attemptID: UUID?
    private var sceneIsActive = true
    @Published private(set) var isAccountAuthenticationInProgress = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        protectedAccountID = defaults.string(forKey: Self.preferenceKey)
        isEnabled = protectedAccountID != nil
        isLocked = protectedAccountID != nil
        refreshAvailability()
    }

    func bindAccount(_ id: UUID) {
        guard accountID != id else { return }
        cancelAuthentication()
        automaticOfferAccountID = nil
        accountID = id
        if let protectedAccountID, protectedAccountID != id.uuidString {
            reset()
            accountID = id
        }
        isLocked = isEnabled
    }

    func sessionBecameUnavailable() {
        cancelAuthentication()
        automaticOfferAccountID = nil
        accountID = nil
        isLocked = isEnabled
        errorMessage = nil
        // Keep the preference across a temporary restore/network failure. Only
        // logout or a different signed-in account may remove local protection.
    }

    func reset() {
        cancelAuthentication()
        automaticOfferAccountID = nil
        defaults.removeObject(forKey: Self.preferenceKey)
        protectedAccountID = nil
        accountID = nil
        isEnabled = false
        isLocked = false
        errorMessage = nil
    }

    func refreshAvailability() {
        let context = LAContext()
        var error: NSError?
        let biometricsAvailable = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        let kind: HomeyBiometricKind?
        switch context.biometryType {
        case .faceID: kind = .faceID
        case .touchID: kind = .touchID
        default: kind = nil
        }
        biometricName = kind?.rawValue ?? "Face ID / Touch ID"
        if let kind {
            if biometricsAvailable {
                biometricSetupAvailability = .available(kind)
            } else if error?.domain == LAError.errorDomain,
                      error?.code == LAError.biometryNotEnrolled.rawValue {
                biometricSetupAvailability = .notEnrolled(kind)
            } else {
                // Lockout, permissions and transient system failures are not
                // enrollment failures. Leave the automatic offer pending.
                biometricSetupAvailability = .temporarilyUnavailable
            }
        } else {
            biometricSetupAvailability = .unsupported
        }
        error = nil
        canAuthenticate = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
        if !canAuthenticate {
            availabilityMessage = "Set up an iPad passcode in Settings to enable device unlock."
        } else if context.biometryType == .none {
            availabilityMessage = "Biometrics are unavailable. Your iPad passcode can unlock Homey."
        } else {
            availabilityMessage = "Use \(biometricName) or your iPad passcode."
        }
    }

    func claimAutomaticBiometricOffer(for id: UUID) -> BiometricSetupOffer? {
        guard accountID == id, !isEnabled, !isAuthenticating,
              !isAccountAuthenticationInProgress, sceneIsActive,
              automaticOfferAccountID == nil, !offeredAccountIDs.contains(id),
              !defaults.bool(forKey: automaticOfferDismissalKey(for: id)) else { return nil }
        refreshAvailability()
        let kind: HomeyBiometricKind
        let needsEnrollment: Bool
        switch biometricSetupAvailability {
        case .available(let value): kind = value; needsEnrollment = false
        case .notEnrolled(let value): kind = value; needsEnrollment = true
        case .temporarilyUnavailable, .unsupported: return nil
        }
        offeredAccountIDs.insert(id)
        automaticOfferAccountID = id
        errorMessage = nil
        return BiometricSetupOffer(accountID: id, kind: kind, needsSystemEnrollment: needsEnrollment)
    }

    /// Shared, device-local presentation claim; enrollment remains in the existing services.
    func claimAutomaticSecurityOffer(for id: UUID, passkeyNeedsSetup: Bool) -> Bool {
        guard accountID == id, !(isEnabled && isLocked), !isAuthenticating,
              !isAccountAuthenticationInProgress, sceneIsActive,
              automaticOfferAccountID == nil, !offeredAccountIDs.contains(id),
              !defaults.bool(forKey: securityOfferDismissalKey(for: id)) else { return false }
        refreshAvailability()
        guard automaticBiometricOption(for: id) != nil || passkeyNeedsSetup else { return false }
        offeredAccountIDs.insert(id)
        automaticOfferAccountID = id
        errorMessage = nil
        return true
    }

    func automaticBiometricOption(for id: UUID) -> BiometricSetupOffer? {
        guard accountID == id, !isEnabled,
              !defaults.bool(forKey: automaticOfferDismissalKey(for: id)) else { return nil }
        switch biometricSetupAvailability {
        case .available(let kind):
            return BiometricSetupOffer(accountID: id, kind: kind, needsSystemEnrollment: false)
        case .notEnrolled(let kind):
            return BiometricSetupOffer(accountID: id, kind: kind, needsSystemEnrollment: true)
        case .temporarilyUnavailable, .unsupported:
            return nil
        }
    }

    func dismissAutomaticSecurityOffer(for id: UUID) {
        guard accountID == id, automaticOfferAccountID == id else { return }
        defaults.set(true, forKey: securityOfferDismissalKey(for: id))
    }

    private func securityOfferDismissalKey(for id: UUID) -> String {
        "homey.securitySetupOfferDismissed.\(id.uuidString)"
    }

    func dismissAutomaticBiometricOffer(for id: UUID) {
        guard accountID == id, automaticOfferAccountID == id else { return }
        defaults.set(true, forKey: automaticOfferDismissalKey(for: id))
    }

    func finishAutomaticBiometricOffer(for id: UUID) {
        if automaticOfferAccountID == id { automaticOfferAccountID = nil }
    }

    func enableAutomaticBiometricOffer(for id: UUID) async {
        guard accountID == id, automaticOfferAccountID == id else { return }
        await setEnabled(true, requiringBiometrics: true)
    }

    private func automaticOfferDismissalKey(for id: UUID) -> String {
        "homey.biometricSetupOfferDismissed.\(id.uuidString)"
    }

    func setEnabled(_ enabled: Bool, requiringBiometrics: Bool = false) async {
        guard !isAuthenticating, !isAccountAuthenticationInProgress, sceneIsActive, let accountID else { return }
        if !enabled {
            defaults.removeObject(forKey: Self.preferenceKey)
            protectedAccountID = nil
            isEnabled = false
            isLocked = false
            errorMessage = nil
            return
        }
        guard !isEnabled else { return }
        refreshAvailability()
        guard canAuthenticate else { errorMessage = availabilityMessage; return }
        if requiringBiometrics {
            guard case .available = biometricSetupAvailability else {
                errorMessage = "\(biometricName) is unavailable. Check iPadOS Settings or try again later."
                return
            }
        }
        let success = await authenticate(reason: "Enable device-owner unlock for this shared Homey iPad.",
            policy: requiringBiometrics ? .deviceOwnerAuthenticationWithBiometrics : .deviceOwnerAuthentication)
        guard success, self.accountID == accountID, sceneIsActive else { return }
        protectedAccountID = accountID.uuidString
        defaults.set(protectedAccountID, forKey: Self.preferenceKey)
        isEnabled = true
        isLocked = false
    }

    func unlock(using authentication: AuthenticationService) async {
        guard isEnabled, isLocked, !isAuthenticating, !isAccountAuthenticationInProgress, sceneIsActive else { return }
        // Validate Homey first. A device-owner result cannot revive an invalid session.
        let id = UUID()
        attemptID = id
        isAuthenticating = true
        errorMessage = nil
        let validSession = await authentication.validateSessionForDeviceUnlock()
        guard attemptID == id else { return }
        isAuthenticating = false
        attemptID = nil
        guard validSession, sceneIsActive, isEnabled else {
            if authentication.authenticationState == .authenticated {
                errorMessage = "Connect to the internet to verify your Homey session, then try again."
            }
            return
        }
        let expectedAccountID = accountID
        let success = await authenticate(reason: "Unlock this shared Homey iPad. This does not identify a household member.")
        guard success, sceneIsActive, accountID == expectedAccountID,
              authentication.authenticationState == .authenticated else { return }
        isLocked = false
    }

    func beginAccountAuthentication() -> Bool {
        guard !isAuthenticating, !isAccountAuthenticationInProgress else { return false }
        isAccountAuthenticationInProgress = true
        return true
    }

    func endAccountAuthentication() {
        isAccountAuthenticationInProgress = false
    }

    func sceneDidConnect() {
        // A new iPad window must not inherit an already-unlocked root hierarchy.
        // All windows share the device gate and a single authentication attempt.
        cancelAuthentication()
        if isEnabled { isLocked = true }
    }

    func sceneWillDeactivate() {
        sceneIsActive = false
        // The system authentication sheet itself makes the scene inactive.
        if isEnabled && !isAuthenticating && !isAccountAuthenticationInProgress { isLocked = true }
    }

    func sceneDidEnterBackground() {
        sceneIsActive = false
        if isEnabled { isLocked = true }
        cancelAuthentication()
    }

    func sceneDidActivate() {
        sceneIsActive = true
        refreshAvailability()
    }

    private func cancelAuthentication() {
        attemptID = nil
        context?.invalidate()
        context = nil
        isAuthenticating = false
    }

    private func authenticate(reason: String, policy: LAPolicy = .deviceOwnerAuthentication) async -> Bool {
        guard !isAuthenticating else { return false }
        let id = UUID()
        let context = LAContext()
        context.localizedCancelTitle = "Cancel"
        context.touchIDAuthenticationAllowableReuseDuration = 0
        self.context = context
        attemptID = id
        isAuthenticating = true
        errorMessage = nil
        defer {
            if attemptID == id {
                self.context = nil
                attemptID = nil
                isAuthenticating = false
            }
            context.invalidate()
        }
        do {
            let success = try await context.evaluatePolicy(policy, localizedReason: reason)
            guard attemptID == id else { return false }
            // Successful LocalAuthentication can return just before didActivate.
            // Allow success while inactive; background explicitly cancels this attempt.
            if success { sceneIsActive = true }
            return success
        } catch {
            guard attemptID == id else { return false }
            errorMessage = "Homey remains protected. Try again with biometrics or your iPad passcode."
            if !isEnabled { errorMessage = "Device unlock was not enabled. Authenticate successfully to turn it on." }
            return false
        }
    }
}
