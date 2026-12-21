import Foundation
import Supabase

/// Called exclusively within AuthenticationService's serialized setup operation.
@MainActor struct SupabaseFamilyHubQRAuth: FamilyHubQRAuthTransport {
    private let ledger: FamilyHubQROneUseLedger
    init(ledger: FamilyHubQROneUseLedger? = nil) { self.ledger = ledger ?? FamilyHubQROneUseLedger() }
    func redeem(_ credential: FamilyHubQRCredential) async throws -> HouseholdHubPrincipal {
        guard FamilyHubQRActivation.liveEnabled else { credential.clear(); throw FamilyHubQRError.unavailable }
        return try await FamilyHubQRRedemption(port: SupabaseFamilyHubQRSessionPort(), now: { Date() }, ledger: ledger).run(credential)
    }
}
@MainActor private struct SupabaseFamilyHubQRSessionPort: FamilyHubQRSessionPort {
    private let client = SupabaseManager.shared.client
    var current: FamilyHubQRSession? {
        guard let session = client.auth.currentSession else { return nil }
        return .init(userID: session.user.id, accessToken: session.accessToken, isExpired: session.isExpired)
    }
    func verify(tokenHash: String) async throws {
        let attempt = try FamilyHubQRHTTPAttemptGate.shared.begin()
        defer { FamilyHubQRHTTPAttemptGate.shared.end(attempt) }
        let response = try await client.auth.verifyOTP(tokenHash: tokenHash, type: .email)
        guard response.session != nil else { throw FamilyHubQRError.identity }
    }
    func verifiedUserID(accessToken: String) async throws -> UUID { try await client.auth.user(jwt: accessToken).id }
    func clearSession() async { try? await client.auth.signOut(scope: .local) }
}
