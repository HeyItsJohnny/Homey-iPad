import Foundation

/// S1/S2 are installed. Normal House Chores must never fall back to unclassified reads.
nonisolated enum HouseChoreCompatibility {
    static let itemType = "chore"
    static let futureScheduleEditsAvailable = false

    static func historyPage(_ activities: [ChoreHistoryActivity], visibleOccurrenceIDs: Set<UUID>) -> ChoreHistoryPage {
        // Non-occurrence financial activity stays in the existing shared history.
        // Task/unknown occurrence activity must not enter the legacy Chores surface.
        .init(activities: activities.filter { row in
            row.occurrenceId.map { visibleOccurrenceIDs.contains($0) } ?? true
        }, scannedCount: activities.count)
    }

    static func requireChore(_ template: ChoreTemplate) throws {
        guard template.itemType == .chore else { throw ChoreRepositoryError.classificationUnavailable }
    }
    static func requireSupportedEditor(_ template: ChoreTemplate, assignees: [UUID]) throws {
        try requireChore(template)
        let supported: ChoreCompletionMode = template.assignmentMode == .open || assignees.count <= 1 ? .single : .everyone
        guard template.completionMode == supported else { throw ChoreRepositoryError.unsupportedEditing }
    }

    /// Reject rule shapes this editor would otherwise normalize by discarding hidden fields.
    static func requireSupportedRecurrence(_ rule: ChoreRecurrenceRule) throws {
        guard rule.intervalValue > 0, rule.durationMinutes > 0,
              TimeZone(identifier: rule.timezone) != nil,
              rule.isAllDay ? rule.dueTime == nil : rule.dueTime != nil else {
            throw ChoreRepositoryError.unsupportedEditing
        }
        let fieldsSupported: Bool
        switch rule.frequency {
        case .none:
            fieldsSupported = rule.intervalValue == 1 && rule.weekdays.isEmpty && rule.dayOfMonth == nil && rule.monthOfYear == nil && rule.endType == .afterCount && rule.occurrenceCount == 1
        case .daily:
            fieldsSupported = rule.weekdays.isEmpty && rule.dayOfMonth == nil && rule.monthOfYear == nil
        case .weekly:
            fieldsSupported = !rule.weekdays.isEmpty && rule.weekdays.allSatisfy { (0...6).contains($0) } && Set(rule.weekdays).count == rule.weekdays.count && rule.dayOfMonth == nil && rule.monthOfYear == nil
        case .monthly:
            fieldsSupported = rule.weekdays.allSatisfy { (0...6).contains($0) } && Set(rule.weekdays).count == rule.weekdays.count && (rule.dayOfMonth == nil || rule.dayOfMonth.map { (1...31).contains($0) } == true) && rule.monthOfYear == nil
        case .yearly:
            fieldsSupported = rule.weekdays.isEmpty && rule.dayOfMonth.map { (1...31).contains($0) } == true && rule.monthOfYear.map { (1...12).contains($0) } == true
        }
        let endSupported: Bool
        switch rule.endType {
        case .never: endSupported = rule.endsOn == nil && rule.occurrenceCount == nil
        case .onDate: endSupported = rule.endsOn != nil && rule.occurrenceCount == nil
        case .afterCount: endSupported = rule.endsOn == nil && (rule.occurrenceCount ?? 0) > 0
        }
        guard fieldsSupported && endSupported else { throw ChoreRepositoryError.unsupportedEditing }
    }
}
