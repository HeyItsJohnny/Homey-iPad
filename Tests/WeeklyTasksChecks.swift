import Foundation

@MainActor final class DeferredWeeklyReader: WeeklyTasksReading {
    let isFixture = true
    var pending: [CheckedContinuation<WeeklyTasksSnapshot, Error>] = []
    func load(scope: WeeklyTasksScope, week: WeeklyTasksWeek) async throws -> WeeklyTasksSnapshot {
        try await withCheckedThrowingContinuation { pending.append($0) }
    }
}

@main struct WeeklyTasksChecks {
    @MainActor static func main() async throws {
        var count = 0
        func check(_ condition: @autoclosure () -> Bool, _ message: String) {
            precondition(condition(), message); count += 1
        }
        func instant(_ string: String) -> Date { ISO8601DateFormatter().date(from: string)! }
        let now = instant("2026-03-03T20:00:00Z") // Tuesday, Los Angeles
        let scope = WeeklyTasksScope(homeID: UUID(), userID: UUID(), homeGeneration: UUID(), accountGeneration: UUID(), timezone: "America/Los_Angeles", role: "owner")
        var week = try WeeklyTasksWeek(containing: now, timezone: scope.timezone)
        check(week.days.map { week.calendar.component(.weekday, from: $0) } == [2,3,4,5,6,7,1], "Monday–Sunday")
        check(week.isSelected(now) && week.isToday(week.selected, now: now), "Today selected")
        check(week.calendar.component(.day, from: week.start) == 2, "Monday boundary")
        let selected = week.selected
        week.move(1)
        check(week.calendar.component(.day, from: week.selected) == 10, "next week keeps Tuesday")
        week.move(-1); check(week.selected == selected, "previous reverses next")
        week.select(week.end); check(week.selected == selected, "half-open week")
        let local = try WeeklyTasksWeek(containing: instant("2026-03-03T02:00:00Z"), timezone: scope.timezone)
        check(local.calendar.component(.day, from: local.selected) == 2, "household date differs from UTC")
        check(week.end.timeIntervalSince(week.start) == 167 * 3600, "spring DST 167 hours")
        var acrossDST = week
        acrossDST.move(1)
        check(acrossDST.selected.timeIntervalSince(week.selected) == 167 * 3600, "DST navigation uses calendar days")
        check(acrossDST.calendar.component(.hour, from: acrossDST.selected) == 0, "DST preserves local midnight")
        let fall = try WeeklyTasksWeek(containing: instant("2026-10-28T20:00:00Z"), timezone: scope.timezone)
        check(fall.end.timeIntervalSince(fall.start) == 169 * 3600, "fall DST 169 hours")
        var boundary = try WeeklyTasksWeek(containing: instant("2027-01-01T20:00:00Z"), timezone: scope.timezone)
        check(boundary.calendar.component(.year, from: boundary.start) == 2026, "year boundary")
        boundary.move(1); check(boundary.calendar.component(.day, from: boundary.selected) == 8, "year navigation")
        do { _ = try WeeklyTasksWeek(containing: now, timezone: "bad/timezone"); preconditionFailure("invalid zone") }
        catch WeeklyTasksError.invalidTimezone { count += 1 }
        check(ChoreItemType.legacyCompatible(nil) == nil, "missing classification stays unknown")
        check(ChoreItemType.legacyCompatible(.task) == .task, "explicit task")
        let legacy = try JSONDecoder().decode(WeeklyTaskTemplate.self, from: Data("{\"id\":\"\(UUID())\",\"home_id\":\"\(scope.homeID)\"}".utf8))
        check(legacy.classification == nil, "missing column never infers chore")
        do { _ = try JSONDecoder().decode(ChoreItemType.self, from: Data("\"weekly\"".utf8)); preconditionFailure("unknown type") }
        catch { count += 1 }
        let fixture = WeeklyTasksFixtureReader.snapshot(scope: scope, week: week)
        let rows = WeeklyTasksProjection.rows(fixture, scope: scope, week: week)
        check(rows.count == 30, "all task/person rows")
        check(Set(rows.map(\.id)).count == 30, "stable pair identities")
        check(Set(rows.map { $0.occurrence.localDate }).count == 7, "seven dates read")
        check(Set(rows.filter { $0.occurrence.title == "Make bed" }.map { $0.occurrence.id }).count == 7, "no first occurrence collapse")
        check(Set(rows.map { $0.member.id }).count == 2, "multiple children")
        check(rows.contains { $0.status == .completed && $0.statusTitle == "Completed" }, "completed visible")
        check(rows.contains { $0.status == .awaitingApproval && $0.statusTitle == "Awaiting Approval" }, "approval visible")
        check(rows.contains { $0.status == .inProgress }, "in progress visible")
        let snacks = rows.filter { $0.occurrence.title == "Get school snacks ready" && week.calendar.isDate($0.occurrence.dueAt, inSameDayAs: selected) }
        check(snacks.count == 2 && Set(snacks.map(\.status)) == Set([.completed, .assigned]), "independent status on shared occurrence")
        check(Set(snacks.map { $0.occurrence.id }).count == 1, "same occurrence, distinct people")
        let weekends = rows.filter { week.calendar.isDateInWeekend($0.occurrence.dueAt) }
        check(weekends.count == 4 && weekends.allSatisfy { $0.occurrence.title == "Make bed" }, "daily weekends, no weekday-only weekends")
        check(!rows.contains { $0.occurrence.title.contains("excluded") || $0.occurrence.title.contains("classify") }, "no title/points/frequency classification inference")
        check(rows.filter { $0.occurrence.requiresPhoto }.count == 1, "photo only explicit requirement")
        check(rows.filter { !$0.occurrence.requiresPhoto }.count == 29, "photos off normally")
        check(rows.first { $0.status == .awaitingApproval }?.occurrence.points == 3, "approval points snapshot retained without awarding")
        var duplicate = fixture
        duplicate.occurrences += fixture.occurrences
        duplicate.assignments += fixture.assignments
        duplicate.members += fixture.members
        check(WeeklyTasksProjection.rows(duplicate, scope: scope, week: week) == rows, "deduplicate pair cards")
        var altered = fixture
        altered.assignments = fixture.assignments.map { .init(occurrenceID: $0.occurrenceID, userID: $0.userID, status: .needsRedo) }
        check(WeeklyTasksProjection.rows(altered, scope: scope, week: week).allSatisfy { $0.statusTitle == "Needs Redo" }, "redo retained")
        for status in [ChoreAssigneeStatus.skipped, .cancelled] {
            altered.assignments = fixture.assignments.map { .init(occurrenceID: $0.occurrenceID, userID: $0.userID, status: status) }
            check(WeeklyTasksProjection.rows(altered, scope: scope, week: week).count == 30, "terminal status remains visible")
        }
        altered = fixture
        altered.templates = fixture.templates.map { .init(id: $0.id, homeID: UUID(), itemType: .task) }
        check(WeeklyTasksProjection.rows(altered, scope: scope, week: week).isEmpty, "foreign templates excluded")
        altered = fixture; altered.members = fixture.members.map { .init(id: $0.id, homeID: UUID(), name: $0.name) }
        check(WeeklyTasksProjection.rows(altered, scope: scope, week: week).isEmpty, "foreign members excluded")
        altered = fixture
        altered.occurrences = fixture.occurrences.map { .init(id: $0.id, homeID: UUID(), templateID: $0.templateID, title: $0.title, dueAt: $0.dueAt, localDate: $0.localDate, points: $0.points, requiresApproval: $0.requiresApproval, requiresPhoto: $0.requiresPhoto) }
        check(WeeklyTasksProjection.rows(altered, scope: scope, week: week).isEmpty, "foreign occurrences excluded")
        let model = WeeklyTasksModel(reader: WeeklyTasksFixtureReader(), now: { now })
        await model.configure(scope)
        check(model.rows.count == 30 && model.members.count == 2, "model loads complete snapshot")
        check(model.pendingApprovalRows.count == 1, "selected day's approval queue")
        model.selectDay(week.days[5]); await model.refresh()
        check(model.week?.selected == week.days[5], "refresh preserves selected day")
        check(model.selectedRows(for: model.members[0]).count == 1, "member day filtering")
        await model.moveWeek(1)
        check(model.week?.calendar.component(.weekday, from: model.week!.selected) == 7, "model next keeps Saturday")
        await model.showToday(); check(model.week?.selected == selected, "Today shortcut")
        let renewed = WeeklyTasksScope(homeID: scope.homeID, userID: scope.userID, homeGeneration: scope.homeGeneration, accountGeneration: UUID(), timezone: scope.timezone, role: scope.role)
        model.selectDay(week.days[5]); await model.configure(renewed)
        check(model.week?.selected == selected, "same-account authentication revision resets selection")
        let newRole = WeeklyTasksScope(homeID: scope.homeID, userID: scope.userID, homeGeneration: scope.homeGeneration, accountGeneration: renewed.accountGeneration, timezone: scope.timezone, role: "member")
        model.selectDay(week.days[5]); await model.configure(newRole)
        check(model.scope == newRole && model.week?.selected == selected, "role revision resets scoped state")
        let other = WeeklyTasksScope(homeID: UUID(), userID: UUID(), homeGeneration: UUID(), accountGeneration: UUID(), timezone: "Asia/Tokyo", role: "member")
        model.selectDay(week.days[5]); await model.configure(other)
        check(model.scope == other && model.week?.isSelected(now) == true, "Home/account/timezone resets today")
        check(model.rows.allSatisfy { $0.occurrence.homeID == other.homeID }, "new Home scoped data")
        model.invalidate(); check(model.rows.isEmpty && model.members.isEmpty && model.week == nil, "clear on departure")
        let deferred = DeferredWeeklyReader()
        // Reorder intentionally non-cancelling mock responses, as a real transport may ignore cancellation.
        let guarded = WeeklyTasksModel(reader: deferred, now: { now })
        let first = Task { await guarded.configure(scope) }
        while deferred.pending.count < 1 { await Task.yield() }
        let second = Task { await guarded.configure(other) }
        while deferred.pending.count < 2 { await Task.yield() }
        let otherWeek = try WeeklyTasksWeek(containing: now, timezone: other.timezone)
        deferred.pending[1].resume(returning: WeeklyTasksFixtureReader.snapshot(scope: other, week: otherWeek))
        await second.value
        deferred.pending[0].resume(returning: fixture); await first.value
        check(guarded.scope == other && guarded.rows.allSatisfy { $0.occurrence.homeID == other.homeID }, "stale Home response ignored")
        let oldError = Task { await guarded.refresh() }
        while deferred.pending.count < 3 { await Task.yield() }
        let next = Task { await guarded.moveWeek(1) }
        while deferred.pending.count < 4 { await Task.yield() }
        deferred.pending[3].resume(returning: WeeklyTasksFixtureReader.snapshot(scope: other, week: guarded.week!)); await next.value
        deferred.pending[2].resume(throwing: WeeklyTasksError.scopeChanged); await oldError.value
        check(guarded.errorMessage == nil && guarded.rows.count == 30, "stale week error ignored")
        let oldWeek = Task { await guarded.refresh() }
        while deferred.pending.count < 5 { await Task.yield() }
        let latestWeek = Task { await guarded.moveWeek(1) }
        while deferred.pending.count < 6 { await Task.yield() }
        let latestStart = guarded.week!.start
        deferred.pending[5].resume(returning: WeeklyTasksFixtureReader.snapshot(scope: other, week: guarded.week!)); await latestWeek.value
        deferred.pending[4].resume(returning: fixture); await oldWeek.value
        check(guarded.week?.start == latestStart && guarded.rows.allSatisfy { $0.occurrence.dueAt >= latestStart }, "stale week success ignored")
        let abandoned = Task { await guarded.refresh() }
        while deferred.pending.count < 7 { await Task.yield() }
        guarded.invalidate(); deferred.pending[6].resume(returning: fixture); await abandoned.value
        check(guarded.rows.isEmpty && guarded.scope == nil, "no publish after departure")
        let cancelled = Task { await guarded.configure(scope) }
        while deferred.pending.count < 8 { await Task.yield() }
        cancelled.cancel(); deferred.pending[7].resume(returning: fixture); await cancelled.value
        check(guarded.rows.isEmpty && !guarded.isLoading, "cancelled result ignored")
        let hosted = HostedWeeklyTasksReader(members: { preconditionFailure("member lookup must be gated") }, isCurrent: { _ in preconditionFailure("scope lookup must be gated") })
        do { _ = try await hosted.load(scope: scope, week: week); preconditionFailure("hosted gate") }
        catch WeeklyTasksError.unavailable { count += 1 }
        check(SDKProbe.accesses == 0, "no auth/query against undeployed column")
        check(!WeeklyTasksActivation.classificationInstalled && !WeeklyTasksActivation.hostedReadsEnabled && !WeeklyTasksActivation.completionEnabled && !WeeklyTasksActivation.approvalsEnabled && !WeeklyTasksActivation.photoCompletionReady, "all activation gates off")
        check(!WeeklyTasksActivation.classificationInstalled && !WeeklyTasksActivation.hostedReadsEnabled,
              "production task reads remain disabled in every configuration")
        try await checkGeneration(&count)
        print("Weekly Tasks: \(count) deterministic assertions passed")
    }
}
