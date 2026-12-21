import Foundation
import Supabase
import Security

@MainActor
struct FamilyMemberService {
    private let client = SupabaseManager.shared.client
    private func actor() async throws -> (id: UUID, sid: UUID) {
        guard FamilyMembersActivation.backendInstalled else { throw FamilyMemberError.unavailable }
        let user = try await client.auth.user()
        guard user.role == "authenticated", !user.isAnonymous, user.emailConfirmedAt != nil else { throw FamilyMemberError.changedAccount }
        let session = try await client.auth.session
        guard session.user.id == user.id, !session.isExpired,
              try HomeyAuthBootstrap.kind(in: session.accessToken) == .personal else { throw FamilyMemberError.changedAccount }
        guard let active = client.auth.currentSession,
              let sid = HouseholdHubPrincipal.sessionIdentifier(in: session.accessToken),
              try HomeyAuthBootstrap.restrictedPrincipal(candidateToken: session.accessToken, activeToken: active.accessToken,
                userID: user.id, verifiedUserID: user.id, activeUserID: active.user.id, verifiedRole: user.role,
                project: "czddjigvnliclcjyxqoc", now: Date()) == nil else { throw FamilyMemberError.changedAccount }
        return (user.id, sid)
    }
    private func check(_ actor: (id: UUID, sid: UUID)) async throws {
        try Task.checkCancellation()
        let active = try await client.auth.session
        guard active.user.id == actor.id, !active.isExpired, HouseholdHubPrincipal.sessionIdentifier(in: active.accessToken) == actor.sid else { throw FamilyMemberError.changedAccount }
    }
    func members(homeID: UUID) async throws -> [FamilyMemberRecord] {
        let user = try await actor()
        let response = try await client.rpc("get_family_members", params: FamilyHomeParameters(homeID: homeID)).execute()
        guard response.data.count <= 2_500_000 else { throw FamilyMemberError.invalidResponse }
        let result = try JSONDecoder().decode(FamilyMembersResponse.self, from: response.data)
        try await check(user)
        return try result.validated(homeID: homeID)
    }
    func save(_ parameters: SaveFamilyMemberParameters) async throws -> FamilyMemberRecord {
        let user = try await actor()
        let result: FamilyMemberResponse = try await client.rpc("save_family_member", params: parameters).execute().value
        try await check(user)
        let member = try result.validated(homeID: parameters.homeID)
        guard parameters.memberID == nil || member.id == parameters.memberID else { throw FamilyMemberError.invalidResponse }
        NotificationCenter.default.post(name: Notification.Name("homeyMembersDidChange"), object: parameters.homeID)
        NotificationCenter.default.post(name: Notification.Name("homeyChoresDidChange"), object: nil)
        NotificationCenter.default.post(name: Notification.Name("homeyDailyTasksDidChange"), object: nil)
        return member
    }
    func connect(_ parameters: FamilyConnectionParameters) async throws -> FamilyConnectionResponse {
        let user = try await actor()
        let result: FamilyConnectionResponse = try await client.rpc("create_family_member_login_connection", params: parameters).execute().value
        try await check(user)
        guard result.contractVersion == 1, result.homeID == parameters.homeID, result.memberID == parameters.memberID, result.challengeID == parameters.challengeID, let expiry = result.expiry, expiry > Date() else { throw FamilyMemberError.invalidResponse }
        return result
    }
    func claim(_ parameters: FamilyClaimParameters) async throws -> FamilyMemberRecord {
        let user = try await actor()
        let result: FamilyMemberResponse = try await client.rpc("claim_family_member_login_connection", params: parameters).execute().value
        try await check(user)
        let member = try result.validated()
        guard member.authUserID == user.id, member.role == .member else { throw FamilyMemberError.invalidResponse }
        NotificationCenter.default.post(name: Notification.Name("homeyMembersDidChange"), object: member.homeID)
        return member
    }
    static func secret() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { throw FamilyMemberError.unavailable }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }
}

extension FamilyMemberService {
    func participantID(homeID: UUID, authUserID: UUID) async throws -> UUID {
        guard FamilyMembersActivation.backendInstalled else { return authUserID }
        let rows = try await members(homeID: homeID)
        guard let person = rows.first(where: { $0.authUserID == authUserID }) else { throw FamilyMemberError.changedAccount }
        return person.id
    }
}
