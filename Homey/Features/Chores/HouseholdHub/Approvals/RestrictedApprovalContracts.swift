import Foundation

/// S7 and genuine Auth/hook/provisioning readiness verified for the controlled Release beta.
/// None of these rollout assertions can be changed by UI/environment.
nonisolated enum RestrictedApprovalActivation {
    static let readContractInstalled = true
    static let queueReadsEnabled = true
    static let reviewEnabled = true
    static var available: Bool {
        readContractInstalled && queueReadsEnabled && HouseholdHubActivation.authHookVerified &&
            HouseholdHubActivation.enrollmentEnabled && HouseholdHubActivation.pinV2Authoritative
    }
}
nonisolated enum RestrictedApprovalError: Error, LocalizedError, Equatable {
    case unavailable, locked, invalidResponse, wrongHome, offline, uncertain, stale, photoUnavailable, limitReached
    var errorDescription: String? {
        switch self {
        case .unavailable: "Parent approvals are not available on this iPad yet."
        case .locked: "Parent access expired or changed. Enter your PIN again."
        case .invalidResponse: "The approval queue could not be verified. Refresh and try again."
        case .wrongHome: "This approval queue belongs to a different Home. Parent access was locked."
        case .offline: "Could not load approvals. Check your connection and refresh."
        case .uncertain: "The review could not be confirmed. Refresh to check the latest state before trying again."
        case .stale: "The Home or household session changed."
        case .photoUnavailable: "Photo review is not available on this iPad yet. Review this submission on iPhone."
        case .limitReached: "Review these submissions, then refresh to load more approvals."
        }
    }
}
nonisolated struct RestrictedApprovalContext: Hashable, Sendable {
    let principal: HouseholdHubPrincipal
    let homeID, accountGeneration, enrollmentGeneration: UUID
    func hash(into hasher: inout Hasher) {
        hasher.combine(principal.project); hasher.combine(principal.userID); hasher.combine(principal.sessionID)
        hasher.combine(principal.authExpiresAt); hasher.combine(homeID); hasher.combine(accountGeneration); hasher.combine(enrollmentGeneration)
    }
}
typealias RestrictedReviewDecision = ChoreApprovalDecision
nonisolated struct RestrictedApprovalCursor: Codable, Equatable, Hashable, Sendable {
    let submitted_at: String
    let submission_id: UUID
}
nonisolated struct RestrictedPendingApproval: Decodable, Equatable, Identifiable, Sendable {
    enum EvidenceStatus: String, Decodable, Sendable { case notRequired = "not_required", unavailable }
    let submission_id, occurrence_id, assignee_user_id: UUID
    let assignee_display_name, title: String
    let item_type: ChoreItemType
    let submission_status: ChoreSubmissionStatus
    let assignment_status: ChoreAssigneeStatus
    let points: Int
    let submitted_at: String
    let requires_approval, requires_photo: Bool
    let evidence_status: EvidenceStatus
    var id: UUID { submission_id }
    var cursor: RestrictedApprovalCursor { .init(submitted_at: submitted_at, submission_id: id) }
    func validate() throws {
        guard submission_status == .pending, assignment_status == .awaitingApproval, requires_approval, points >= 0,
              !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !assignee_display_name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              evidence_status == (requires_photo ? .unavailable : .notRequired) else { throw RestrictedApprovalError.invalidResponse }
        _ = try HouseholdHubDate.timestamp(submitted_at)
    }
}
/// Exact proposed JSON v1; this is not the ordinary get_pending_chore_approvals DTO.
nonisolated struct RestrictedApprovalPage: Decodable, Sendable {
    let contract_version: Int
    let home_id, requester_user_id, requester_session_id, admin_user_id: UUID
    let admin_role: HomeMemberRole
    let parent_expires_at, timezone: String
    let items: [RestrictedPendingApproval]
    let next_cursor: RestrictedApprovalCursor?
    enum CodingKeys: String, CodingKey {
        case contract_version, home_id, requester_user_id, requester_session_id, admin_user_id, admin_role
        case parent_expires_at, timezone, items, next_cursor
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        contract_version = try c.decode(Int.self, forKey: .contract_version)
        home_id = try c.decode(UUID.self, forKey: .home_id)
        requester_user_id = try c.decode(UUID.self, forKey: .requester_user_id)
        requester_session_id = try c.decode(UUID.self, forKey: .requester_session_id)
        admin_user_id = try c.decode(UUID.self, forKey: .admin_user_id)
        admin_role = try c.decode(HomeMemberRole.self, forKey: .admin_role)
        parent_expires_at = try c.decode(String.self, forKey: .parent_expires_at)
        timezone = try c.decode(String.self, forKey: .timezone)
        items = try c.decode([RestrictedPendingApproval].self, forKey: .items)
        guard c.contains(.next_cursor) else {
            throw DecodingError.keyNotFound(CodingKeys.next_cursor, .init(codingPath: decoder.codingPath, debugDescription: "Missing pagination contract"))
        }
        next_cursor = try c.decodeIfPresent(RestrictedApprovalCursor.self, forKey: .next_cursor)
    }
    @MainActor func validate(context: RestrictedApprovalContext, session: HomeAdminSession, after: RestrictedApprovalCursor?, now: Date) throws -> Date {
        guard home_id == context.homeID else { throw RestrictedApprovalError.wrongHome }
        guard requester_user_id == context.principal.userID, requester_session_id == context.principal.sessionID,
              admin_user_id == session.adminUserID, admin_role == session.role,
              admin_role == .owner || admin_role == .admin else { throw RestrictedApprovalError.locked }
        let expiry = try HouseholdHubDate.timestamp(parent_expires_at)
        guard expiry > now, session.expiresAt > now else { throw RestrictedApprovalError.locked }
        guard contract_version == 1, TimeZone(identifier: timezone) != nil, items.count <= 25,
              Set(items.map(\.id)).count == items.count else { throw RestrictedApprovalError.invalidResponse }
        for item in items { try item.validate() }
        if let after, items.contains(where: { $0.cursor == after }) { throw RestrictedApprovalError.invalidResponse }
        if let next_cursor {
            guard !items.isEmpty, items.last?.cursor == next_cursor, next_cursor != after else { throw RestrictedApprovalError.invalidResponse }
        }
        return min(expiry, session.expiresAt) // Never extend the locally confirmed server session.
    }
}
nonisolated struct RestrictedApprovalReadParameters: Encodable {
    let sessionToken: String
    let after: RestrictedApprovalCursor?
    enum Keys: String, CodingKey {
        case session = "requested_session_token", size = "requested_page_size"
        case time = "requested_after_submitted_at", id = "requested_after_submission_id"
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(sessionToken, forKey: .session); try c.encode(25, forKey: .size)
        if let after { try c.encode(after.submitted_at, forKey: .time); try c.encode(after.submission_id, forKey: .id) }
        else { try c.encodeNil(forKey: .time); try c.encodeNil(forKey: .id) }
    }
}
/// Same six parameter names, decisions, and explicit nulls as the existing authorized review route.
nonisolated struct RestrictedApprovalReviewParameters: Encodable {
    let homeID: UUID
    let sessionToken: String
    let submissionID: UUID
    let decision: RestrictedReviewDecision
    enum Keys: String, CodingKey {
        case home = "requested_home_id", session = "requested_session_token", submission = "requested_submission_id"
        case decision = "requested_decision", note = "requested_admin_note", points = "requested_points_awarded"
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(homeID, forKey: .home); try c.encode(sessionToken, forKey: .session)
        try c.encode(submissionID, forKey: .submission); try c.encode(decision, forKey: .decision)
        try c.encodeNil(forKey: .note); try c.encodeNil(forKey: .points)
    }
}
