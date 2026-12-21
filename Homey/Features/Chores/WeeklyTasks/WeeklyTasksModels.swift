import Foundation

/// Shared with the iPhone classification proposal; never infer this from other template fields.
nonisolated enum ChoreItemType: String, Codable, Sendable {
    case task, chore
    static func legacyCompatible(_ value: Self?) -> Self? { value }
}

nonisolated enum WeeklyTasksActivation {
    static let classificationInstalled = false
    static let hostedReadsEnabled = false
    static let completionEnabled = false
    static let approvalsEnabled = false
    static let photoCompletionReady = false

}

nonisolated struct WeeklyTasksScope: Hashable, Sendable {
    let homeID, userID, homeGeneration, accountGeneration: UUID
    let timezone: String
    let role: String
}

nonisolated enum WeeklyTasksError: Error, LocalizedError {
    case unavailable, invalidTimezone, scopeChanged, incompleteRead
    var errorDescription: String? {
        switch self {
        case .unavailable: "Weekly Tasks is not connected to live tasks yet."
        case .invalidTimezone: "This Home needs a valid timezone."
        case .scopeChanged: "The Home or account changed. Reopen Weekly Tasks."
        case .incompleteRead: "There are too many tasks to load safely. No partial list is shown."
        }
    }
}

nonisolated struct WeeklyTasksWeek: Equatable, Sendable {
    let calendar: Calendar
    var selected: Date
    init(containing date: Date, timezone: String) throws {
        guard let zone = TimeZone(identifier: timezone) else { throw WeeklyTasksError.invalidTimezone }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone; calendar.firstWeekday = 2
        self.calendar = calendar; selected = calendar.startOfDay(for: date)
    }
    var start: Date {
        let offset = (calendar.component(.weekday, from: selected) + 5) % 7
        return calendar.date(byAdding: .day, value: -offset, to: selected)!
    }
    var end: Date { calendar.date(byAdding: .day, value: 7, to: start)! }
    var days: [Date] { (0..<7).map { calendar.date(byAdding: .day, value: $0, to: start)! } }
    var interval: DateInterval { .init(start: start, end: end) }
    mutating func move(_ weeks: Int) { selected = calendar.date(byAdding: .day, value: weeks * 7, to: selected)! }
    mutating func select(_ date: Date) {
        if date >= start && date < end { selected = calendar.startOfDay(for: date) }
    }
    func isSelected(_ date: Date) -> Bool { calendar.isDate(date, inSameDayAs: selected) }
    func isToday(_ date: Date, now: Date) -> Bool { calendar.isDate(date, inSameDayAs: now) }
    func text(_ date: Date, template: String) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar; formatter.timeZone = calendar.timeZone; formatter.locale = .autoupdatingCurrent
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: date)
    }
}

nonisolated struct WeeklyTaskTemplate: Decodable, Equatable, Sendable {
    var iconKey: String? = nil
    let id, homeID: UUID
    let itemType: ChoreItemType?
    var classification: ChoreItemType? { .legacyCompatible(itemType) }
    enum CodingKeys: String, CodingKey { case id; case homeID = "home_id", itemType = "item_type", iconKey = "icon_key" }
}

/// Read projection of existing occurrences. Keep the logical date as a date string, not UTC midnight.
nonisolated struct WeeklyTaskOccurrence: Decodable, Equatable, Sendable {
    let id, homeID, templateID: UUID
    let title: String
    let dueAt: Date
    let localDate: String
    let points: Int
    let requiresApproval, requiresPhoto: Bool
    var iconKey: String? = nil
    enum CodingKeys: String, CodingKey {
        case id; case homeID = "home_id", templateID = "template_id", title = "title_snapshot", dueAt = "due_at"
        case localDate = "due_local_date", points = "points_value_snapshot"
        case requiresApproval = "requires_approval_snapshot", requiresPhoto = "requires_photo_snapshot", iconKey = "icon_key"
    }
}

nonisolated struct WeeklyTaskAssignment: Decodable, Equatable, Sendable {
    let occurrenceID, userID: UUID
    let status: ChoreAssigneeStatus
    enum CodingKeys: String, CodingKey { case occurrenceID = "occurrence_id", userID = "user_id", status }
}

nonisolated struct WeeklyTaskMember: Identifiable, Equatable, Sendable {
    let id, homeID: UUID
    let name: String
}

nonisolated struct WeeklyTasksSnapshot: Sendable {
    var templates: [WeeklyTaskTemplate]
    var occurrences: [WeeklyTaskOccurrence]
    var assignments: [WeeklyTaskAssignment]
    var members: [WeeklyTaskMember]
}

nonisolated struct WeeklyTaskRow: Identifiable, Equatable, Sendable {
    struct ID: Hashable, Sendable { let occurrenceID, userID: UUID }
    let occurrence: WeeklyTaskOccurrence
    let member: WeeklyTaskMember
    let status: ChoreAssigneeStatus
    var id: ID { .init(occurrenceID: occurrence.id, userID: member.id) }
    var statusTitle: String {
        switch status {
        case .assigned: "To Do"
        case .inProgress: "In Progress"
        case .awaitingApproval: "Awaiting Approval"
        case .completed: "Completed"
        case .needsRedo: "Needs Redo"
        case .skipped: "Skipped"
        case .cancelled: "Cancelled"
        }
    }
}

nonisolated enum WeeklyTasksProjection {
    static func rows(_ snapshot: WeeklyTasksSnapshot, scope: WeeklyTasksScope, week: WeeklyTasksWeek) -> [WeeklyTaskRow] {
        let taskIDs = Set(snapshot.templates.filter { $0.homeID == scope.homeID && ($0.classification == .task || (FamilyMembersActivation.backendInstalled && scope.role == "homey_household_hub" && $0.classification == .chore)) }.map(\.id))
        let members = snapshot.members.filter { $0.homeID == scope.homeID }
        var result: [WeeklyTaskRow] = [], seen: Set<WeeklyTaskRow.ID> = []
        for occurrence in snapshot.occurrences where occurrence.homeID == scope.homeID && taskIDs.contains(occurrence.templateID)
            && occurrence.dueAt >= week.start && occurrence.dueAt < week.end {
            for assignment in snapshot.assignments where assignment.occurrenceID == occurrence.id {
                guard let member = members.first(where: { $0.id == assignment.userID }) else { continue }
                let row = WeeklyTaskRow(occurrence: occurrence, member: member, status: assignment.status)
                if seen.insert(row.id).inserted { result.append(row) }
            }
        }
        return result.sorted {
            if $0.occurrence.dueAt != $1.occurrence.dueAt { return $0.occurrence.dueAt < $1.occurrence.dueAt }
            if $0.occurrence.title != $1.occurrence.title { return $0.occurrence.title < $1.occurrence.title }
            return $0.member.id.uuidString < $1.member.id.uuidString
        }
    }
}
