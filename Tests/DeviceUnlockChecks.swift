import Foundation
import LocalAuthentication

@main
struct DeviceUnlockChecks {
    @MainActor
    static func main() async throws {
        let key = "homey.deviceUnlock.accountID"
        if CommandLine.arguments.count == 4 && CommandLine.arguments[1] == "--verify-persisted" {
            let defaults = UserDefaults(suiteName: CommandLine.arguments[2])!
            let gate = DeviceUnlockService(defaults: defaults)
            precondition(gate.isEnabled && gate.isLocked, "new process must start protected")
            precondition(defaults.string(forKey: key) == CommandLine.arguments[3], "new process must retain account preference")
            print("PASS: fresh-process preference restoration starts locked")
            return
        }
        if CommandLine.arguments.count == 4 && CommandLine.arguments[1] == "--verify-offer-dismissed" {
            let defaults = UserDefaults(suiteName: CommandLine.arguments[2])!
            let gate = DeviceUnlockService(defaults: defaults)
            let id = UUID(uuidString: CommandLine.arguments[3])!
            gate.bindAccount(id)
            precondition(gate.claimAutomaticBiometricOffer(for: id) == nil,
                         "dismissal survives process termination")
            print("PASS: fresh-process automatic offer dismissal")
            return
        }
        var count = 0
        func check(_ value: @autoclosure () -> Bool, _ label: String) {
            precondition(value(), label); count += 1
        }
        let suite = "homey.device-unlock-tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let userA = UUID(), userB = UUID()
        let gate = DeviceUnlockService(defaults: defaults)
        let auth = AuthenticationService()
        check(!gate.isEnabled && !gate.isLocked && defaults.string(forKey: key) == nil, "new install unconfigured")
        await gate.setEnabled(true)
        check(!gate.isEnabled, "cannot enable without confirmed account binding")
        gate.bindAccount(userA)
        await gate.setEnabled(true)
        check(gate.isEnabled && !gate.isLocked, "enable after successful device authentication")
        check(defaults.string(forKey: key) == userA.uuidString, "preference stores bound account id")
        check(LAContext.evaluatedPolicies == [.deviceOwnerAuthentication], "device passcode fallback is supported")

        // Use another process, not merely another service instance, to verify
        // UserDefaults survives destruction of the process owning the service.
        defaults.synchronize()
        let child = Process()
        child.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
        child.arguments = ["--verify-persisted", suite, userA.uuidString]
        try child.run(); child.waitUntilExit()
        check(child.terminationStatus == 0, "cold launch in separate process")
        let restored = DeviceUnlockService(defaults: defaults)
        check(restored.isEnabled && restored.isLocked, "force-quit/relaunch model starts locked before authentication")
        restored.bindAccount(userA)
        check(restored.isEnabled && restored.isLocked, "same-account restoration preserves protection")
        for _ in 0..<3 { restored.sessionBecameUnavailable() }
        check(restored.isEnabled && restored.isLocked && defaults.string(forKey: key) == userA.uuidString,
              "temporary offline/Supabase/nil-account failures never erase preference")
        await restored.setEnabled(false)
        check(restored.isEnabled && defaults.string(forKey: key) == userA.uuidString, "nil account cannot implicitly disable protection")
        restored.bindAccount(userA)
        check(restored.isEnabled && restored.isLocked, "same-account retry still requires local unlock")
        auth.validSession = false
        let before = LAContext.evaluatedPolicies.count
        await restored.unlock(using: auth)
        check(restored.isLocked && restored.isEnabled && LAContext.evaluatedPolicies.count == before,
              "unrestored/invalid session cannot reach biometrics or protected content")
        auth.authenticationState = .profileInitializationRequired
        await restored.unlock(using: auth)
        check(restored.isLocked && defaults.string(forKey: key) == userA.uuidString, "profile-loading failure retains protection")
        auth.authenticationState = .authenticated
        auth.validSession = true
        LAContext.outcome = .failure(MockAuthenticationError.cancelled)
        await restored.unlock(using: auth)
        check(restored.isLocked && restored.isEnabled && restored.errorMessage != nil, "biometric cancellation retains lock and preference")
        LAContext.outcome = .failure(MockAuthenticationError.failed)
        await restored.unlock(using: auth)
        check(restored.isLocked && defaults.string(forKey: key) == userA.uuidString, "biometric failure retains lock and preference")
        LAContext.outcome = .success(false)
        await restored.unlock(using: auth)
        check(restored.isLocked, "false device result cannot unlock")
        LAContext.outcome = .success(true)
        await restored.unlock(using: auth)
        check(!restored.isLocked && restored.isEnabled, "valid session and successful device authentication unlock")
        restored.sceneWillDeactivate()
        check(restored.isLocked, "deactivation immediately locks")
        restored.sceneDidEnterBackground(); restored.sceneDidActivate()
        check(restored.isEnabled && restored.isLocked, "background/foreground never auto-unlocks or disables")
        await restored.unlock(using: auth)
        restored.sceneDidConnect()
        check(restored.isLocked, "new iPad window cannot inherit unlocked content")
        await restored.unlock(using: auth)
        check(restored.beginAccountAuthentication(), "passkey ceremony starts independently")
        restored.sceneWillDeactivate()
        check(!restored.isLocked && restored.isEnabled, "native passkey sheet does not spuriously disable/lock app")
        restored.sceneDidEnterBackground()
        check(restored.isLocked && defaults.string(forKey: key) == userA.uuidString, "actual background still locks during passkey ceremony")
        restored.endAccountAuthentication(); restored.sceneDidActivate()
        check(!restored.isAccountAuthenticationInProgress, "passkey ceremony guard clears")

        LAContext.pauseEvaluation = true
        let unlocking = Task { await restored.unlock(using: auth) }
        while LAContext.continuation == nil { await Task.yield() }
        restored.sceneDidEnterBackground()
        LAContext.continuation!.resume(); LAContext.continuation = nil
        await unlocking.value
        check(restored.isLocked && restored.isEnabled, "late biometric success after background cannot unlock")
        LAContext.pauseEvaluation = false
        restored.sceneDidActivate()
        auth.pauseValidation = true
        let validating = Task { await restored.unlock(using: auth) }
        while auth.continuation == nil { await Task.yield() }
        restored.sessionBecameUnavailable()
        auth.continuation!.resume(); auth.continuation = nil
        await validating.value
        check(restored.isLocked && restored.isEnabled, "late session validation after temporary nil cannot unlock")
        auth.pauseValidation = false
        restored.bindAccount(userA)
        await restored.setEnabled(false)
        check(!restored.isEnabled && !restored.isLocked && defaults.string(forKey: key) == nil, "explicit user disable deletes preference")
        LAContext.testBiometry = .none
        await restored.setEnabled(true)
        check(restored.isEnabled && restored.biometricName == "Face ID / Touch ID", "passcode-only device can enable local protection")
        check(LAContext.evaluatedPolicies.last == .deviceOwnerAuthentication, "fallback uses device-owner policy")
        restored.reset()
        check(!restored.isEnabled && defaults.string(forKey: key) == nil, "explicit signout/security-reset primitive removes preference")
        restored.bindAccount(userA)
        LAContext.testBiometry = .touchID
        await restored.setEnabled(true)
        check(restored.biometricName == "Touch ID", "Touch ID supported")
        restored.sessionBecameUnavailable(); restored.bindAccount(userB)
        check(!restored.isEnabled && !restored.isLocked && defaults.string(forKey: key) == nil, "confirmed other account cannot inherit protection")
        let accountBLaunch = DeviceUnlockService(defaults: defaults)
        check(!accountBLaunch.isEnabled, "account switch removal persists across relaunch")
        LAContext.available = false
        accountBLaunch.bindAccount(userB)
        await accountBLaunch.setEnabled(true)
        check(!accountBLaunch.isEnabled, "unavailable device authentication cannot enable protection")

        // Exercise the production offer and setup workflow without native UI.
        LAContext.available = true
        LAContext.testBiometry = .faceID
        let offerGate = DeviceUnlockService(defaults: defaults)
        check(offerGate.claimAutomaticBiometricOffer(for: userA) == nil, "no offer without account binding")
        offerGate.bindAccount(userA)
        check(offerGate.claimAutomaticBiometricOffer(for: userB) == nil, "cannot offer for another account")
        LAContext.biometricError = .biometryLockout
        check(offerGate.claimAutomaticBiometricOffer(for: userA) == nil, "lockout defers the offer")
        check(offerGate.biometricSetupAvailability == .temporarilyUnavailable, "lockout is not missing enrollment")
        LAContext.biometricError = .biometryNotAvailable
        check(offerGate.claimAutomaticBiometricOffer(for: userA) == nil, "temporary failure defers without dismissal")
        LAContext.biometricError = nil
        offerGate.sceneWillDeactivate()
        check(offerGate.claimAutomaticBiometricOffer(for: userA) == nil, "inactive scene cannot claim")
        offerGate.sceneDidActivate()
        check(offerGate.beginAccountAuthentication(), "account ceremony starts before offer")
        check(offerGate.claimAutomaticBiometricOffer(for: userA) == nil, "account auth prevents competing offer")
        offerGate.endAccountAuthentication()
        let faceOffer = offerGate.claimAutomaticBiometricOffer(for: userA)
        check(faceOffer?.kind == .faceID && faceOffer?.needsSystemEnrollment == false, "Face ID offer after temporary recovery")
        check(offerGate.claimAutomaticBiometricOffer(for: userA) == nil, "duplicate auth notifications and windows cannot claim twice")
        LAContext.outcome = .failure(MockAuthenticationError.cancelled)
        await offerGate.enableAutomaticBiometricOffer(for: userA)
        check(!offerGate.isEnabled && defaults.string(forKey: key) == nil, "setup cancellation leaves preference disabled")
        LAContext.outcome = .failure(MockAuthenticationError.failed)
        await offerGate.enableAutomaticBiometricOffer(for: userA)
        check(!offerGate.isEnabled, "failed setup never enables")
        LAContext.biometricError = .biometryLockout
        let evaluationCount = LAContext.evaluatedPolicies.count
        await offerGate.enableAutomaticBiometricOffer(for: userA)
        check(!offerGate.isEnabled && LAContext.evaluatedPolicies.count == evaluationCount,
              "lockout between offer and Enable cannot fall back to passcode")
        LAContext.biometricError = nil
        LAContext.outcome = .success(true)
        await offerGate.enableAutomaticBiometricOffer(for: userA)
        check(offerGate.isEnabled && !offerGate.isLocked, "successful offer enables existing gate")
        check(LAContext.evaluatedPolicies.last == .deviceOwnerAuthenticationWithBiometrics,
              "automatic offer verifies actual biometrics")
        offerGate.finishAutomaticBiometricOffer(for: userA)
        check(offerGate.claimAutomaticBiometricOffer(for: userA) == nil, "enabled unlock never offered again")
        offerGate.sceneWillDeactivate(); offerGate.sceneDidActivate()
        await offerGate.unlock(using: auth)
        check(!offerGate.isLocked && LAContext.evaluatedPolicies.last == .deviceOwnerAuthentication,
              "subsequent access reuses existing session-validated passcode-capable gate")
        await offerGate.setEnabled(false)
        check(offerGate.claimAutomaticBiometricOffer(for: userA) == nil, "Settings disable does not trigger another automatic offer")
        offerGate.reset(); offerGate.bindAccount(userB)
        LAContext.testBiometry = .touchID
        let touchOffer = offerGate.claimAutomaticBiometricOffer(for: userB)
        check(touchOffer?.kind == .touchID, "second account independently receives Touch ID offer")
        offerGate.dismissAutomaticBiometricOffer(for: userB)
        offerGate.finishAutomaticBiometricOffer(for: userB)
        check(!offerGate.isEnabled && defaults.string(forKey: key) == nil, "Not Now never enables protection")
        defaults.synchronize()
        let dismissedChild = Process()
        dismissedChild.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
        dismissedChild.arguments = ["--verify-offer-dismissed", suite, userB.uuidString]
        try dismissedChild.run(); dismissedChild.waitUntilExit()
        check(dismissedChild.terminationStatus == 0, "Not Now persists in a fresh process")
        offerGate.reset(); offerGate.bindAccount(userB)
        check(offerGate.claimAutomaticBiometricOffer(for: userB) == nil, "logout/login retains per-account dismissal")
        await offerGate.setEnabled(true)
        check(offerGate.isEnabled, "Not Now preserves existing Settings activation")
        offerGate.reset()
        let unenrolledUser = UUID()
        offerGate.bindAccount(unenrolledUser)
        LAContext.biometricError = .biometryNotEnrolled
        let enrollmentOffer = offerGate.claimAutomaticBiometricOffer(for: unenrolledUser)
        check(enrollmentOffer?.needsSystemEnrollment == true && enrollmentOffer?.kind == .touchID,
              "unenrolled Touch ID explains iPadOS setup")
        await offerGate.enableAutomaticBiometricOffer(for: unenrolledUser)
        check(!offerGate.isEnabled, "system enrollment explanation cannot enable unlock")
        offerGate.dismissAutomaticBiometricOffer(for: unenrolledUser)
        offerGate.finishAutomaticBiometricOffer(for: unenrolledUser)
        let enrollmentRelaunch = DeviceUnlockService(defaults: defaults)
        enrollmentRelaunch.bindAccount(unenrolledUser)
        check(enrollmentRelaunch.claimAutomaticBiometricOffer(for: unenrolledUser) == nil,
              "unenrolled explanation does not repeatedly prompt")
        LAContext.biometricError = nil
        LAContext.testBiometry = .none
        let unsupported = DeviceUnlockService(defaults: defaults)
        unsupported.bindAccount(UUID())
        check(unsupported.biometricSetupAvailability == .unsupported, "hardware absence identified")
        let noHardwareUser = UUID()
        unsupported.bindAccount(noHardwareUser)
        check(unsupported.claimAutomaticBiometricOffer(for: noHardwareUser) == nil, "no automatic offer without hardware")

        LAContext.testBiometry = .faceID
        let staleGate = DeviceUnlockService(defaults: defaults)
        let staleUser = UUID(), newUser = UUID()
        staleGate.bindAccount(staleUser)
        check(staleGate.claimAutomaticBiometricOffer(for: staleUser) != nil, "stale setup starts eligible")
        staleGate.bindAccount(newUser)
        await staleGate.enableAutomaticBiometricOffer(for: staleUser)
        check(!staleGate.isEnabled, "old offer cannot enable another account")
        staleGate.finishAutomaticBiometricOffer(for: staleUser)
        check(staleGate.claimAutomaticBiometricOffer(for: newUser) != nil, "new account has independent eligibility")
        LAContext.pauseEvaluation = true
        let lateSetup = Task { await staleGate.enableAutomaticBiometricOffer(for: newUser) }
        while LAContext.continuation == nil { await Task.yield() }
        staleGate.sceneDidEnterBackground()
        LAContext.continuation!.resume(); LAContext.continuation = nil
        await lateSetup.value
        check(!staleGate.isEnabled && defaults.string(forKey: key) == nil,
              "late biometric setup success after background cannot persist preference")
        staleGate.sceneDidActivate()
        let switchedUser = UUID()
        let switchingSetup = Task { await staleGate.enableAutomaticBiometricOffer(for: newUser) }
        while LAContext.continuation == nil { await Task.yield() }
        staleGate.bindAccount(switchedUser)
        LAContext.continuation!.resume(); LAContext.continuation = nil
        await switchingSetup.value
        check(!staleGate.isEnabled && defaults.string(forKey: key) == nil,
              "late setup success after account switch cannot persist preference")
        LAContext.pauseEvaluation = false
        LAContext.biometricError = .biometryNotEnrolled
        let faceEnrollment = staleGate.claimAutomaticBiometricOffer(for: switchedUser)
        check(faceEnrollment?.kind == .faceID && faceEnrollment?.needsSystemEnrollment == true,
              "unenrolled Face ID uses device-specific explanation")
        LAContext.biometricError = nil
        print("Passed \(count) actual DeviceUnlockService checks with mocked auth and biometric boundaries")
    }
}
