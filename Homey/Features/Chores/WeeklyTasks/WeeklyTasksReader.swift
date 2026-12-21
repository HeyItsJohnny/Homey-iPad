import Foundation
import Supabase

/// Future read-only adapter. No caller can activate hosted reads through initializer arguments.
@MainActor final class HostedWeeklyTasksReader: WeeklyTasksReading {
    private let members: () -> [WeeklyTaskMember]
    private let isCurrent: (WeeklyTasksScope) -> Bool
    init(members: @escaping () -> [WeeklyTaskMember], isCurrent: @escaping (WeeklyTasksScope) -> Bool) {
        self.members = members; self.isCurrent = isCurrent
    }
    func load(scope: WeeklyTasksScope, week: WeeklyTasksWeek) async throws -> WeeklyTasksSnapshot {
        // Must precede client/auth/query access: S2 is installed, but hosted Weekly Tasks activation is still separately gated.
        guard WeeklyTasksActivation.classificationInstalled, WeeklyTasksActivation.hostedReadsEnabled else {
            throw WeeklyTasksError.unavailable
        }
        try check(scope)
        let client = SupabaseManager.shared.client
        let session = try await client.auth.session
        guard session.user.id == scope.userID else { throw WeeklyTasksError.scopeChanged }
        try check(scope)
        let templates: [WeeklyTaskTemplate] = try await pages(maximum: 1_000, scope: scope) { offset in
            try await client.from("chore_templates").select(TaskIconActivation.columns("id,home_id,item_type"))
                .eq("home_id", value: scope.homeID.uuidString).eq("item_type", value: ChoreItemType.task.rawValue)
                .order("id", ascending: true).range(from: offset, to: offset + 199).execute().value
        }
        // Include classified historical/paused definitions; occurrence dates determine weekly visibility.
        guard !templates.isEmpty else { return .init(templates: [], occurrences: [], assignments: [], members: members()) }
        var occurrences: [WeeklyTaskOccurrence] = try await pages(maximum: 2_000, scope: scope) { offset in
            try await client.from("chore_occurrences")
                .select("id,home_id,template_id,title_snapshot,due_at,due_local_date,points_value_snapshot,requires_approval_snapshot,requires_photo_snapshot")
                .eq("home_id", value: scope.homeID.uuidString)
                .gte("due_at", value: ChoreTimestampFormatter.string(from: week.start))
                .lt("due_at", value: ChoreTimestampFormatter.string(from: week.end))
                .order("due_at", ascending: true).order("id", ascending: true)
                .range(from: offset, to: offset + 199).execute().value
        }
        if TaskIconActivation.hostedContractsVerified {
            let keys = Dictionary(uniqueKeysWithValues: templates.map { ($0.id, $0.iconKey) })
            for index in occurrences.indices { occurrences[index].iconKey = keys[occurrences[index].templateID] ?? nil }
        }
        let ids = occurrences.map { $0.id.uuidString }
        var assignments: [WeeklyTaskAssignment] = []
        // Bound URL size and paginate member rows without collapsing occurrence identities.
        for offset in stride(from: 0, to: ids.count, by: 100) {
            let chunk = Array(ids[offset..<min(offset + 100, ids.count)])
            let batch: [WeeklyTaskAssignment] = try await pages(maximum: 5_000, scope: scope) { page in
                try await client.from("chore_occurrence_assignees").select("occurrence_id,user_id,status")
                    .in("occurrence_id", values: chunk).order("occurrence_id", ascending: true).order("user_id", ascending: true)
                    .range(from: page, to: page + 199).execute().value
            }
            assignments.append(contentsOf: batch)
            guard assignments.count <= 5_000 else { throw WeeklyTasksError.incompleteRead }
        }
        try check(scope)
        return .init(templates: templates, occurrences: occurrences, assignments: assignments, members: members())
    }
    private func pages<T>(maximum: Int, scope: WeeklyTasksScope, fetch: (Int) async throws -> [T]) async throws -> [T] {
        var result: [T] = [], offset = 0
        while true {
            try check(scope)
            let page = try await fetch(offset)
            try check(scope)
            result.append(contentsOf: page)
            guard result.count <= maximum else { throw WeeklyTasksError.incompleteRead }
            if page.count < 200 { return result }
            offset += page.count
        }
    }
    private func check(_ scope: WeeklyTasksScope) throws {
        try Task.checkCancellation()
        guard isCurrent(scope) else { throw WeeklyTasksError.scopeChanged }
    }
}
