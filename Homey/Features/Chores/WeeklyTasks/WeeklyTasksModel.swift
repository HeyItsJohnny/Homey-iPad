import Combine
import Foundation

@MainActor protocol WeeklyTasksReading {
    func load(scope: WeeklyTasksScope, week: WeeklyTasksWeek) async throws -> WeeklyTasksSnapshot
}

@MainActor final class WeeklyTasksModel: ObservableObject {
    @Published private(set) var week: WeeklyTasksWeek?
    @Published private(set) var rows: [WeeklyTaskRow] = []
    @Published private(set) var members: [WeeklyTaskMember] = []
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    private(set) var scope: WeeklyTasksScope?
    private let reader: any WeeklyTasksReading
    private let now: () -> Date
    private var requestID = UUID()
    var currentTime: Date { now() }
    init(reader: any WeeklyTasksReading, now: @escaping () -> Date = { Date() }) {
        self.reader = reader; self.now = now
    }
    func configure(_ scope: WeeklyTasksScope?) async {
        if self.scope != scope {
            invalidate(); self.scope = scope
            if let scope {
                do { week = try WeeklyTasksWeek(containing: now(), timezone: scope.timezone) }
                catch { errorMessage = error.localizedDescription; return }
            }
        }
        await refresh()
    }
    func invalidate() {
        requestID = UUID(); scope = nil; week = nil; rows = []; members = []
        isLoading = false; errorMessage = nil
    }
    func selectDay(_ day: Date) { week?.select(day) }
    func moveWeek(_ offset: Int) async {
        week?.move(offset); rows = []; await refresh()
    }
    func showToday() async {
        guard let scope else { return }
        do { week = try WeeklyTasksWeek(containing: now(), timezone: scope.timezone); rows = []; await refresh() }
        catch { errorMessage = error.localizedDescription }
    }
    func refresh() async {
        guard let scope, let requestedWeek = week else { return }
        let token = UUID(); requestID = token; isLoading = true; errorMessage = nil
        defer { if requestID == token { isLoading = false } }
        do {
            let snapshot = try await reader.load(scope: scope, week: requestedWeek)
            try Task.checkCancellation()
            guard requestID == token, self.scope == scope, week?.start == requestedWeek.start else { return }
            rows = WeeklyTasksProjection.rows(snapshot, scope: scope, week: requestedWeek)
            var seen: Set<UUID> = []
            members = snapshot.members.filter { $0.homeID == scope.homeID && seen.insert($0.id).inserted }
        } catch is CancellationError { return }
        catch {
            guard requestID == token, self.scope == scope else { return }
            rows = []; members = []; errorMessage = error.localizedDescription
        }
    }
    func selectedRows(for member: WeeklyTaskMember) -> [WeeklyTaskRow] {
        guard let week else { return [] }
        return rows.filter { $0.member.id == member.id && week.calendar.isDate($0.occurrence.dueAt, inSameDayAs: week.selected) }
    }
    var pendingApprovalRows: [WeeklyTaskRow] {
        guard let week else { return [] }
        return rows.filter { $0.status == .awaitingApproval && week.calendar.isDate($0.occurrence.dueAt, inSameDayAs: week.selected) }
    }
}
