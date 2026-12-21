import Foundation

nonisolated enum FamilyMemberError: LocalizedError {
    case unavailable, invalidResponse, changedAccount, invalidCode
    var errorDescription: String? {
        switch self {
        case .unavailable: "Family Member setup is not available yet. You can still invite by email."
        case .invalidResponse: "Homey couldn't verify the Family Member response. Please refresh and try again."
        case .changedAccount: "Your account changed. Please try again in the selected Home."
        case .invalidCode: "Enter a valid Connect Login Account code."
        }
    }
}

nonisolated struct FamilyMemberRecord: Decodable, Hashable, Identifiable {
    let id: UUID
    let membershipID: UUID
    let homeID: UUID
    let joinedAt: String?
    let authUserID: UUID?
    let firstName: String?
    let lastName: String?
    let displayName: String
    let role: HomeMemberRole
    let loginConnected: Bool
    let email: String?
    let avatarURL: URL?
    let avatarBase64: String?
    let revision: Int64
    enum CodingKeys: String, CodingKey {
        case id, role, email, revision
        case joinedAt = "joined_at"
        case membershipID = "membership_id", homeID = "home_id", authUserID = "auth_user_id"
        case firstName = "first_name", lastName = "last_name", displayName = "display_name"
        case loginConnected = "login_connected", avatarURL = "avatar_url", avatarBase64 = "avatar_base64"
    }
    func validate(homeID: UUID) throws {
        guard self.homeID == homeID, revision > 0, loginConnected == (authUserID != nil),
              loginConnected || role == .member, !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              avatarBase64 == nil || ((avatarBase64?.utf8.count ?? 0) <= 22_400 && avatarData != nil && avatarData!.count <= 16_384)
        else { throw FamilyMemberError.invalidResponse }
    }
    var avatarData: Data? { avatarBase64.flatMap { Data(base64Encoded: $0, options: .ignoreUnknownCharacters) } }
    @MainActor func display(currentUserID: UUID) -> HomeMemberDisplay {
        HomeMemberDisplay(id: membershipID, homeId: homeID, userId: id, role: role, joinedAt: joinedAt,
            firstName: firstName, lastName: lastName, profileDisplayName: displayName, email: email,
            avatarURL: avatarURL, isCurrentUser: authUserID == currentUserID, familyRecord: self)
    }
}
nonisolated struct FamilyMembersResponse: Decodable {
    let contractVersion: Int
    let homeID: UUID
    let members: [FamilyMemberRecord]
    enum CodingKeys: String, CodingKey { case contractVersion = "contract_version", homeID = "home_id", members }
    func validated(homeID: UUID) throws -> [FamilyMemberRecord] {
        guard contractVersion == 1, self.homeID == homeID, members.count <= 100, Set(members.map(\.id)).count == members.count else { throw FamilyMemberError.invalidResponse }
        try members.forEach { try $0.validate(homeID: homeID) }
        return members
    }
}
nonisolated struct FamilyMemberResponse: Decodable {
    let contractVersion: Int
    let homeID: UUID
    let member: FamilyMemberRecord
    enum CodingKeys: String, CodingKey { case contractVersion = "contract_version", homeID = "home_id", member }
    func validated(homeID expected: UUID? = nil) throws -> FamilyMemberRecord {
        guard contractVersion == 1, expected == nil || homeID == expected else { throw FamilyMemberError.invalidResponse }
        try member.validate(homeID: homeID); return member
    }
}
nonisolated struct FamilyHomeParameters: Encodable {
    let homeID: UUID
    enum CodingKeys: String, CodingKey { case homeID = "requested_home_id" }
}
nonisolated struct SaveFamilyMemberParameters: Encodable, Equatable {
    let homeID: UUID; let memberID: UUID?; let requestID: UUID; let revision: Int64?
    let firstName: String; let lastName: String; let displayName: String; let avatarBase64: String?
    enum CodingKeys: String, CodingKey {
        case homeID = "requested_home_id", memberID = "requested_member_id", requestID = "requested_request_id", revision = "requested_revision"
        case firstName = "requested_first_name", lastName = "requested_last_name", displayName = "requested_display_name", avatarBase64 = "requested_avatar_base64"
    }
    // PostgreSQL requires named nullable arguments: encode explicit nulls, never omit them.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(homeID, forKey: .homeID); try c.encode(memberID, forKey: .memberID)
        try c.encode(requestID, forKey: .requestID); try c.encode(revision, forKey: .revision)
        try c.encode(firstName, forKey: .firstName); try c.encode(lastName, forKey: .lastName)
        try c.encode(displayName, forKey: .displayName); try c.encode(avatarBase64, forKey: .avatarBase64)
    }
}
nonisolated struct FamilyConnectionParameters: Encodable {
    let homeID: UUID; let memberID: UUID; let challengeID: UUID; let secret: String; let email: String
    enum CodingKeys: String, CodingKey {
        case homeID = "requested_home_id", memberID = "requested_member_id", challengeID = "requested_challenge_id", secret = "requested_secret", email = "requested_email"
    }
}
nonisolated struct FamilyClaimParameters: Encodable {
    let challengeID: UUID; let secret: String
    enum CodingKeys: String, CodingKey { case challengeID = "requested_challenge_id", secret = "requested_secret" }
    var code: String { "HFM1.\(challengeID.uuidString.lowercased()).\(secret)" }
    static func parse(_ code: String) throws -> Self {
        let parts = code.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0] == "HFM1", let id = UUID(uuidString: String(parts[1])),
              parts[2].count == 64, parts[2].allSatisfy({ "0123456789abcdef".contains($0) }) else { throw FamilyMemberError.invalidCode }
        return .init(challengeID: id, secret: String(parts[2]))
    }
}
nonisolated struct FamilyConnectionResponse: Decodable {
    let contractVersion: Int; let homeID: UUID; let memberID: UUID; let challengeID: UUID; let expiresAt: String
    enum CodingKeys: String, CodingKey { case contractVersion = "contract_version", homeID = "home_id", memberID = "member_id", challengeID = "challenge_id", expiresAt = "expires_at" }
    var expiry: Date? {
        let fractional = ISO8601DateFormatter(); fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: expiresAt) ?? ISO8601DateFormatter().date(from: expiresAt)
    }
}
