import Foundation
import Supabase

nonisolated enum HomeAdminPINContract { case legacy, v2
    // S3 is verified. V2 is the only installed contract in every configuration.
    // The legacy identifier is retained solely to reject stale callers before transport access.
    static var installed: Self { .v2 }
}

nonisolated struct HomeAdminUnlockV2Response: Decodable {
    enum Outcome: String, Decodable { case ok, incorrectPIN = "incorrect_pin", locked }
    let outcome: Outcome
    let retry_after: String?
    let session_token: String?
    let admin_user_id: UUID?
    let admin_role: HomeMemberRole?
    let admin_display_name: String?
    let expires_at: String?

    @MainActor func session(now: Date) throws -> HomeAdminSession {
        switch outcome {
        case .ok:
            guard retry_after == nil, let token = session_token, !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let user = admin_user_id, let role = admin_role, role == .owner || role == .admin,
                  let name = admin_display_name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let date = expires_at,
                  let expiration = try? HouseholdHubDate.timestamp(date), expiration > now else { throw HomeAdminSessionError.invalidResponse }
            return .init(token: token, adminUserID: user, role: role, displayName: name, expiresAt: expiration)
        case .incorrectPIN, .locked:
            guard session_token == nil, admin_user_id == nil, admin_role == nil,
                  admin_display_name == nil, expires_at == nil else { throw HomeAdminSessionError.invalidResponse }
            if outcome == .locked {
                guard let date = retry_after, let until = try? HouseholdHubDate.timestamp(date), until > now else { throw HomeAdminSessionError.invalidResponse }
                throw HomeAdminSessionError.locked(until)
            }
            guard retry_after == nil else { throw HomeAdminSessionError.invalidResponse }
            throw HomeAdminSessionError.incorrectPIN
        }
    }
}

@MainActor protocol HomeAdminPINTransport {
    func unlock(homeID: UUID, pin: String, contract: HomeAdminPINContract) async throws -> Data
    func lock(homeID: UUID, token: String) async
}
@MainActor struct SupabaseHomeAdminPINTransport: HomeAdminPINTransport {
    func unlock(homeID: UUID, pin: String, contract: HomeAdminPINContract) async throws -> Data {
        guard contract == HomeAdminPINContract.installed else { throw HomeAdminSessionError.contractUnavailable }
        // Contract choice is explicit and immutable in production. Never retry via the old RPC.
        let client = SupabaseManager.shared.client
        let requester = try await client.auth.session
        guard !requester.isExpired,
              let sessionID = HouseholdHubPrincipal.sessionIdentifier(in: requester.accessToken) else { throw HomeAdminSessionError.unlockFailed }
        let result = try await client.rpc("unlock_home_admin_v2", params: HomeAdminUnlockParameters(homeID: homeID, pin: pin)).execute()
        guard let active = client.auth.currentSession, !active.isExpired, active.user.id == requester.user.id,
              HouseholdHubPrincipal.sessionIdentifier(in: active.accessToken) == sessionID else { throw HomeAdminSessionError.unlockFailed }
        return result.data
    }
    func lock(homeID: UUID, token: String) async {
        _ = try? await SupabaseManager.shared.client.rpc("lock_home_admin_session",
            params: HomeAdminLockParameters(homeID: homeID, sessionToken: token)).execute()
    }
}
@MainActor protocol HomeAdminSessionServing {
    func unlock(homeID: UUID, pin: String) async throws -> HomeAdminSession
    func lock(homeID: UUID, sessionToken: String) async
}
@MainActor struct HomeAdminSessionService: HomeAdminSessionServing {
    private let transport: any HomeAdminPINTransport
    private let contract: HomeAdminPINContract
    private let now: () -> Date
    init(transport: (any HomeAdminPINTransport)? = nil, contract: HomeAdminPINContract = .installed,
         now: @escaping () -> Date = { Date() }) { self.transport = transport ?? SupabaseHomeAdminPINTransport(); self.contract = contract; self.now = now }
    func unlock(homeID: UUID, pin: String) async throws -> HomeAdminSession {
        guard contract == HomeAdminPINContract.installed else { throw HomeAdminSessionError.contractUnavailable }
        guard Self.isValidPIN(pin) else { throw HomeAdminSessionError.incorrectPIN }
        do {
            let data = try await transport.unlock(homeID: homeID, pin: pin, contract: contract)
            let rows = try JSONDecoder().decode([HomeAdminUnlockV2Response].self, from: data)
            guard rows.count == 1, let row = rows.first else { throw HomeAdminSessionError.invalidResponse }
            return try row.session(now: now())
        } catch let error as HomeAdminSessionError { throw error }
        catch is CancellationError { throw CancellationError() }
        catch let error as PostgrestError {
            if error.code == "0A000" { throw HomeAdminSessionError.clientUpdateRequired }
            if contract == .v2, error.code == "PGRST202" || error.code == "42883" {
                throw HomeAdminSessionError.serviceUnavailable
            }
            let message = error.message.lowercased()
            if message.contains("incorrect pin") || message.contains("invalid pin") { throw HomeAdminSessionError.incorrectPIN }
            if message.contains("too many") || message.contains("rate limit") { throw HomeAdminSessionError.tooManyAttempts }
            throw HomeAdminSessionError.unlockFailed
        } catch { throw HomeAdminSessionError.unlockFailed }
    }
    func lock(homeID: UUID, sessionToken: String) async { await transport.lock(homeID: homeID, token: sessionToken) }
    static func isValidPIN(_ pin: String) -> Bool { pin.count == 4 && pin.allSatisfy { "0123456789".contains($0) } }
}

/// Non-secret server retry deadlines only. No PIN, parent token or device capability is persisted here.
@MainActor protocol HomeAdminLockoutStoring {
    func deadline(key: String) -> Date?
    func set(_ deadline: Date?, key: String)
}
@MainActor struct HomeAdminLockoutStore: HomeAdminLockoutStoring {
    private let defaults = UserDefaults.standard
    func deadline(key: String) -> Date? { defaults.object(forKey: "homey.parent-pin.retry.\(key)") as? Date }
    func set(_ deadline: Date?, key: String) { defaults.set(deadline, forKey: "homey.parent-pin.retry.\(key)") }
}

/// Server revocation/membership failures must clear local privileged state, regardless
/// of whether their text happens to contain the old "admin session expired" phrase.
nonisolated enum HomeAdminAuthorizationFailure {
    static func requiresRelock(_ error: Error) -> Bool {
        if let code = (error as? PostgrestError)?.code,
           ["42501", "PGRST301", "PGRST302", "PGRST303"].contains(code) { return true }
        let message = ((error as? PostgrestError)?.message ?? error.localizedDescription).lowercased()
        return message.contains("admin session") &&
            (message.contains("invalid") || message.contains("expired") || message.contains("revoked"))
    }
}
