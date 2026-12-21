import Foundation

nonisolated enum HouseholdHubActivation {
    static let authHookVerified = true
    static let enrollmentEnabled = true
    static let boardReadsEnabled = true
    static let completionEnabled = true
    static let pinV2Authoritative = true
}

/// A bearer secret is encoded only for its reviewed RPC or device-only Keychain record.
nonisolated struct HouseholdHubSecret: Codable, Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    let value: String
    var description: String { "<redacted>" }
    var debugDescription: String { description }
}

nonisolated enum HouseholdHubError: Error, LocalizedError, Equatable {
    case unavailable, restrictedSessionRequired, expired, denied, invalidResponse, wrongHome, stale
    case offline, uncertain, reauthorizationRequired, storageLocked, storageFailed, photoUnavailable
    var errorDescription: String? {
        switch self {
        case .unavailable: "Household hub setup is not available yet."
        case .restrictedSessionRequired: "Sign in with the designated household device account."
        case .expired: "Household access expired. Ask a parent to authorize this device again."
        case .denied: "Household access is unavailable. Ask a parent to check this device's authorization."
        case .wrongHome: "This device is enrolled in a different Home."
        case .stale: "The account or household session changed."
        case .invalidResponse: "Household tasks could not be verified."
        case .offline: "Could not connect. Check your connection and refresh."
        case .uncertain: "Completion could not be confirmed. Refresh tasks before trying again."
        case .reauthorizationRequired: "Ask a parent for a new device authorization code."
        case .storageLocked: "Unlock this iPad to access household tasks."
        case .storageFailed: "Household access could not be stored securely. Authorize the device again."
        case .photoUnavailable: "This task requires a photo. Photo completion is not available on this device yet."
        }
    }
}

/// Parsed only from the existing SDK-issued session. This is a client compatibility check,
/// not signature verification or evidence of the physical child's identity. The server authorizes every call.
nonisolated struct HouseholdHubPrincipal: Codable, Equatable, Sendable {
    static let role = "homey_household_hub"
    let project: String
    let userID, sessionID: UUID
    let authExpiresAt: Date
    static func parse(accessToken: String, userID: UUID, project: String, now: Date) throws -> Self {
        let parts = accessToken.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { throw HouseholdHubError.restrictedSessionRequired }
        var payload = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        struct Claims: Decodable { let sub: UUID; let session_id: UUID; let role: String; let exp: Double; let iss: String }
        guard let data = Data(base64Encoded: payload), let claims = try? JSONDecoder().decode(Claims.self, from: data),
              claims.sub == userID, claims.role == role,
              claims.iss == "https://\(project).supabase.co/auth/v1" else { throw HouseholdHubError.restrictedSessionRequired }
        let expiry = Date(timeIntervalSince1970: claims.exp)
        guard expiry > now else { throw HouseholdHubError.expired }
        return .init(project: project, userID: userID, sessionID: claims.session_id, authExpiresAt: expiry)
    }
    static func sessionIdentifier(in token: String) -> UUID? {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var text = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        text += String(repeating: "=", count: (4 - text.count % 4) % 4)
        guard let data = Data(base64Encoded: text), let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let raw = object["session_id"] as? String else { return nil }
        return UUID(uuidString: raw)
    }
    func sameSession(as other: Self) -> Bool { project == other.project && userID == other.userID && sessionID == other.sessionID }
}

nonisolated struct HouseholdHubCapability: Codable, Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    let principal: HouseholdHubPrincipal
    let homeID: UUID
    let token: HouseholdHubSecret
    let issuedAt, expiresAt: Date
    var description: String { "<scoped household capability>" }
    var debugDescription: String { description }
    func validate(principal current: HouseholdHubPrincipal, now: Date) throws {
        guard principal.sameSession(as: current) else { throw HouseholdHubError.stale }
        guard current.authExpiresAt > now, expiresAt > now else { throw HouseholdHubError.expired }
        guard !token.value.isEmpty, issuedAt <= now,
              expiresAt.timeIntervalSince(issuedAt) <= 7 * 86400 else { throw HouseholdHubError.invalidResponse }
    }
}

nonisolated enum HouseholdHubRequest: Encodable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    var description: String { name }
    var debugDescription: String { name }
    case familyMembers(capability: HouseholdHubSecret)
    case claim(code: HouseholdHubSecret)
    case rotate(capability: HouseholdHubSecret)
    case lock(capability: HouseholdHubSecret)
    case week(capability: HouseholdHubSecret, monday: String)
    case complete(capability: HouseholdHubSecret, occurrence: UUID, assignee: UUID)
    var name: String {
        switch self {
        case .familyMembers: "get_household_hub_family_members"
        case .claim: "claim_household_hub"
        case .rotate: "rotate_household_hub_capability"
        case .lock: "lock_household_hub"
        case .week: "get_household_hub_week"
        case .complete: "complete_household_hub_assignment"
        }
    }
    var enabled: Bool {
        guard HouseholdHubActivation.authHookVerified, HouseholdHubActivation.enrollmentEnabled else { return false }
        switch self {
        case .familyMembers: return FamilyMembersActivation.backendInstalled
        case .week: return HouseholdHubActivation.boardReadsEnabled
        case .complete: return HouseholdHubActivation.boardReadsEnabled && HouseholdHubActivation.completionEnabled
        default: return true
        }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        switch self {
        case .claim(let code): try c.encode(code.value, forKey: .code)
        case .rotate(let token), .lock(let token), .familyMembers(let token): try c.encode(token.value, forKey: .capability)
        case .week(let token, let monday):
            try c.encode(token.value, forKey: .capability); try c.encode(monday, forKey: .week)
        case .complete(let token, let occurrence, let assignee):
            try c.encode(token.value, forKey: .capability)
            try c.encode(occurrence, forKey: .occurrence); try c.encode(assignee, forKey: .assignee)
        }
    }
    enum Keys: String, CodingKey {
        case code = "requested_authorization_code", capability = "requested_capability", week = "requested_week_start"
        case occurrence = "requested_occurrence_id", assignee = "requested_assignee_user_id"
    }
}

nonisolated struct HouseholdHubClaim: Decodable {
    let capability_token: String
    let expires_at: String
    let home_id: UUID
}
nonisolated struct HouseholdHubRotation: Decodable { let capability_token: String; let expires_at: String }
nonisolated struct HouseholdHubCompletion: Decodable {
    let contract_version: Int
    let occurrence_id, assignee_user_id: UUID
    let assignment_status: ChoreAssigneeStatus
    let approval_required: Bool
    func validate(row: HouseholdHubAssignment) throws {
        guard contract_version == 1, occurrence_id == row.occurrence_id, assignee_user_id == row.assignee_user_id,
              approval_required == row.requires_approval,
              assignment_status == (approval_required ? .awaitingApproval : .completed) else { throw HouseholdHubError.invalidResponse }
    }
}
nonisolated struct HouseholdHubAssignment: Decodable, Equatable, Identifiable, Sendable {
    var iconKey: String? = nil
    enum CodingKeys: String, CodingKey {
        case iconKey = "icon_key", occurrence_id, assignee_user_id, assignee_name, title, item_type, due_local_date, status, points, requires_approval, requires_photo
    }
    let occurrence_id, assignee_user_id: UUID
    let assignee_name, title: String
    let item_type: ChoreItemType
    let due_local_date: String
    let status: ChoreAssigneeStatus
    let points: Int
    let requires_approval, requires_photo: Bool
    var id: WeeklyTaskRow.ID { .init(occurrenceID: occurrence_id, userID: assignee_user_id) }
}
nonisolated struct HouseholdHubWeek: Decodable, Sendable {
    let contract_version: Int
    let home_id: UUID
    let week_start, timezone: String
    let assignments: [HouseholdHubAssignment]
    func validate(home: UUID, monday: String) throws {
        guard home_id == home else { throw HouseholdHubError.wrongHome }
        guard contract_version == 1, week_start == monday, TimeZone(identifier: timezone) != nil,
              assignments.count <= 2000, Set(assignments.map(\.id)).count == assignments.count else { throw HouseholdHubError.invalidResponse }
        let week = try WeeklyTasksWeek(containing: HouseholdHubDate.logical(monday, timezone: timezone), timezone: timezone)
        guard HouseholdHubDate.string(week.start, calendar: week.calendar) == monday else { throw HouseholdHubError.invalidResponse }
        let dates = Set(week.days.map { HouseholdHubDate.string($0, calendar: week.calendar) })
        guard assignments.allSatisfy({ dates.contains($0.due_local_date) && $0.points >= 0 }) else { throw HouseholdHubError.invalidResponse }
    }
    /// Read-only bridge to the existing weekly projection. The RPC supplies no template ID
    /// or due_at: occurrence IDs act as local grouping keys and local midnight as a day bucket.
    /// Neither surrogate is sent to the server or used for scheduling, editing or authorization.
    func snapshot() throws -> WeeklyTasksSnapshot {
        var occurrences: [WeeklyTaskOccurrence] = [], templates: [WeeklyTaskTemplate] = [], members: [WeeklyTaskMember] = []
        var assignees: [WeeklyTaskAssignment] = []
        var seenOccurrences: Set<UUID> = [], seenMembers: Set<UUID> = []
        for row in assignments where row.item_type == .task || (FamilyMembersActivation.backendInstalled && row.item_type == .chore) {
            if seenOccurrences.insert(row.occurrence_id).inserted {
                // Local adapter-only grouping key; never submitted as a backend template identity.
                templates.append(.init(id: row.occurrence_id, homeID: home_id, itemType: row.item_type))
                occurrences.append(.init(id: row.occurrence_id, homeID: home_id, templateID: row.occurrence_id, title: row.title,
                    dueAt: try HouseholdHubDate.logical(row.due_local_date, timezone: timezone), localDate: row.due_local_date,
                    points: row.points, requiresApproval: row.requires_approval, requiresPhoto: row.requires_photo, iconKey: row.iconKey))
            } else if let first = occurrences.first(where: { $0.id == row.occurrence_id }) {
                guard first.title == row.title, first.localDate == row.due_local_date, first.points == row.points,
                      first.requiresPhoto == row.requires_photo, first.requiresApproval == row.requires_approval, first.iconKey == row.iconKey else { throw HouseholdHubError.invalidResponse }
            }
            if seenMembers.insert(row.assignee_user_id).inserted {
                members.append(.init(id: row.assignee_user_id, homeID: home_id, name: row.assignee_name.isEmpty ? "Family member" : row.assignee_name))
            }
            assignees.append(.init(occurrenceID: row.occurrence_id, userID: row.assignee_user_id, status: row.status))
        }
        return .init(templates: templates, occurrences: occurrences, assignments: assignees, members: members)
    }
}
nonisolated enum HouseholdHubDate {
    static func timestamp(_ value: String) throws -> Date {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = f.date(from: value) ?? ISO8601DateFormatter().date(from: value) else { throw HouseholdHubError.invalidResponse }
        return date
    }
    static func logical(_ value: String, timezone: String) throws -> Date {
        guard let zone = TimeZone(identifier: timezone) else { throw HouseholdHubError.invalidResponse }
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = zone; f.dateFormat = "yyyy-MM-dd"; f.isLenient = false
        guard value.count == 10, let date = f.date(from: value), f.string(from: date) == value else { throw HouseholdHubError.invalidResponse }
        return date
    }
    static func string(_ value: Date, calendar: Calendar) -> String {
        let f = DateFormatter(); f.calendar = calendar; f.timeZone = calendar.timeZone
        f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f.string(from: value)
    }
}
