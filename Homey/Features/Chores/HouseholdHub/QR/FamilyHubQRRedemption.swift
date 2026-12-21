import Foundation
import CryptoKit

/// SDK session projection, transient and deliberately not Codable.
nonisolated struct FamilyHubQRSession: CustomStringConvertible, CustomDebugStringConvertible {
    let userID: UUID
    let accessToken: String
    let isExpired: Bool
    var description: String { "<private Auth session projection>" }
    var debugDescription: String { description }
}
@MainActor protocol FamilyHubQRSessionPort {
    var current: FamilyHubQRSession? { get }
    func verify(tokenHash: String) async throws
    func verifiedUserID(accessToken: String) async throws -> UUID
    func clearSession() async
}
/// Bounded, process-memory-only digests. They cannot redeem Auth credentials and are never persisted.
@MainActor final class FamilyHubQROneUseLedger {
    private var used: Set<SHA256Digest> = []
    func reserve(_ hash: String) -> Bool {
        guard used.count < 64 else { return false }
        return used.insert(SHA256.hash(data: Data(hash.utf8))).inserted
    }
}
/// Deterministic one-use orchestration; the production adapter gates before constructing its SDK port.
@MainActor struct FamilyHubQRRedemption {
    let port: any FamilyHubQRSessionPort
    let now: () -> Date
    private let ledger: FamilyHubQROneUseLedger
    init(port: any FamilyHubQRSessionPort, now: @escaping () -> Date, ledger: FamilyHubQROneUseLedger? = nil) {
        self.port = port; self.now = now; self.ledger = ledger ?? FamilyHubQROneUseLedger()
    }
    func run(_ credential: FamilyHubQRCredential) async throws -> HouseholdHubPrincipal {
        defer { credential.clear() }
        guard port.current == nil else { throw FamilyHubQRError.personalSession }
        try Task.checkCancellation()
        let hash = try credential.consume(now: now())
        guard ledger.reserve(hash) else { throw FamilyHubQRError.expired }
        do { try await port.verify(tokenHash: hash) }
        catch {
            // It may have committed. Inspect current session once, never verify the hash again.
            guard port.current != nil else { throw FamilyHubQRError.uncertain }
        }
        do {
            try Task.checkCancellation()
            guard let session = port.current, !session.isExpired, session.userID == credential.deviceUserID else { throw FamilyHubQRError.identity }
            let principal = try HouseholdHubPrincipal.parse(accessToken: session.accessToken, userID: session.userID,
                project: "czddjigvnliclcjyxqoc", now: now())
            let verified = try await port.verifiedUserID(accessToken: session.accessToken)
            try Task.checkCancellation()
            guard verified == credential.deviceUserID, let active = port.current,
                  active.userID == principal.userID, !active.isExpired,
                  let activePrincipal = try? HouseholdHubPrincipal.parse(accessToken: active.accessToken, userID: active.userID,
                    project: "czddjigvnliclcjyxqoc", now: now()),
                  activePrincipal.sameSession(as: principal) else { throw FamilyHubQRError.identity }
            return principal
        } catch {
            await port.clearSession()
            throw FamilyHubQRError.identity
        }
    }
}
