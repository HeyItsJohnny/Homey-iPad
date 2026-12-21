import Foundation

/// Sample materialized occurrences, not a recurrence engine or production data source.
@MainActor struct WeeklyTasksFixtureReader: WeeklyTasksReading {
    let isFixture = true
    func load(scope: WeeklyTasksScope, week: WeeklyTasksWeek) async throws -> WeeklyTasksSnapshot {
        try Task.checkCancellation()
        return Self.snapshot(scope: scope, week: week)
    }
    static func snapshot(scope: WeeklyTasksScope, week: WeeklyTasksWeek) -> WeeklyTasksSnapshot {
        let childA = UUID(uuidString: "20000000-0000-0000-0000-000000000001")!
        let childB = UUID(uuidString: "20000000-0000-0000-0000-000000000002")!
        let members = [WeeklyTaskMember(id: childA, homeID: scope.homeID, name: "Sample Child A"),
                       WeeklyTaskMember(id: childB, homeID: scope.homeID, name: "Sample Child B")]
        let templates = (0..<6).map { index in
            WeeklyTaskTemplate(id: UUID(uuidString: String(format: "30000000-0000-0000-0000-%012d", index))!,
                               homeID: scope.homeID, itemType: index == 5 ? nil : index == 4 ? .chore : .task)
        }
        var occurrences: [WeeklyTaskOccurrence] = [], assignments: [WeeklyTaskAssignment] = []
        func add(_ template: Int, day: Int, title: String, users: [(UUID, ChoreAssigneeStatus)], points: Int = 2,
                 approval: Bool = false, photo: Bool = false) {
            let date = week.days[day]
            let parts = week.calendar.dateComponents([.year,.month,.day], from: date)
            let dateNumber = parts.year! * 10000 + parts.month! * 100 + parts.day!
            let id = UUID(uuidString: "40000000-0000-0000-0000-" + String(format: "%08d%04d", dateNumber, template))!
            let localDate = String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
            occurrences.append(.init(id: id, homeID: scope.homeID, templateID: templates[template].id, title: title,
                dueAt: week.calendar.date(bySettingHour: 8, minute: 0, second: 0, of: date)!, localDate: localDate,
                points: points, requiresApproval: approval, requiresPhoto: photo))
            assignments.append(contentsOf: users.map { .init(occurrenceID: id, userID: $0.0, status: $0.1) })
        }
        for day in 0..<5 {
            add(0, day: day, title: "Get school snacks ready", users: [(childA, day == 1 ? .completed : .assigned), (childB,.assigned)])
            add(2, day: day, title: "Prepare backpack", users: [(childB, day == 1 ? .awaitingApproval : .assigned)], points: 3, approval: true)
        }
        for day in 0..<7 {
            add(1, day: day, title: "Make bed", users: [(childA, day == 1 ? .completed : .assigned), (childB, day == 0 ? .inProgress : .assigned)], points: 1)
        }
        add(3, day: 2, title: "Share project photo", users: [(childA,.assigned)], points: 0, approval: true, photo: true)
        add(4, day: 5, title: "House chore — excluded", users: [(childA,.assigned)])
        add(5, day: 0, title: "Daily task name does not classify this", users: [(childA,.assigned)], points: 0)
        return .init(templates: templates, occurrences: occurrences, assignments: assignments, members: members)
    }
}
