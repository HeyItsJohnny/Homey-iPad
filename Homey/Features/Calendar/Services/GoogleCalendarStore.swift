import Combine
import Foundation

extension Notification.Name {
    static let googleCalendarProjectionChanged = Notification.Name("googleCalendarProjectionChanged")
}

/// One app-owned integration store. Server jobs outlive every view and popover.
@MainActor final class GoogleCalendarStore: ObservableObject {
    @Published private(set) var accounts: [GoogleCalendarAccount] = []
    @Published private(set) var sources: [UUID: [GoogleCalendarSource]] = [:]
    @Published private(set) var statuses: [UUID: GoogleCalendarSyncStatus] = [:]
    @Published private(set) var activities: [UUID: GoogleCalendarActivity] = [:]
    @Published private(set) var errorMessage: String?
    @Published private(set) var eventErrorMessage: String?
    @Published private(set) var hasLoaded = false
    @Published private(set) var isRefreshing = false
    @Published private(set) var revision = UUID()
    private(set) var userID: UUID?
    private var homeID: UUID?
    private(set) var homeTimezone: TimeZone?
    private let backend: any GoogleCalendarBackend
    private let wait: () async throws -> Void
    private var foreground = true
    private var saving = Set<UUID>()
    private var syncing = Set<UUID>()
    private var accountOperations = Set<UUID>()
    @Published private var sourceOperations = Set<UUID>()
    private var pending: [UUID: Date] = [:]
    private var localFailures: [UUID: Date] = [:]
    private var pendingChecks: [UUID: Int] = [:]
    private var selectionRevisions: [UUID: UUID] = [:]
    private var completedAt: [UUID: Date] = [:]
    private var observation: Task<Void, Never>?
    private var operations: [UUID: Task<Void, Never>] = [:]
    private var dataRevision = UUID()
    private var stateRevision = UUID()
    private var observing = false
    private var blockedSources = Set<UUID>()

    init(backend: any GoogleCalendarBackend,
         wait: @escaping () async throws -> Void = { try await Task.sleep(for: .seconds(3)) }) {
        self.backend = backend; self.wait = wait
    }
    func configure(user: UUID?, home: UUID?, timezone: String? = nil) {
        let previousZone = homeTimezone
        homeTimezone = timezone.flatMap(TimeZone.init(identifier:))
        guard user != userID || home != homeID else {
            if previousZone != homeTimezone { changed() }
            return
        }
        revision = UUID(); dataRevision = UUID(); stateRevision = UUID()
        observation?.cancel(); observation = nil
        for task in operations.values { task.cancel() }; operations = [:]
        accounts = []; sources = [:]; statuses = [:]; activities = [:]
        saving = []; syncing = []; accountOperations = []; sourceOperations = []; pending = [:]; selectionRevisions = [:]
        localFailures = [:]; pendingChecks = [:]; completedAt = [:]; blockedSources = []; observing = false
        hasLoaded = false; isRefreshing = false; errorMessage = nil; eventErrorMessage = nil
        userID = user; homeID = home
        changed()
        if user != nil { Task { await refresh(discover: false) } }
        startObservation()
    }
    private func valid(_ token: UUID, _ user: UUID) -> Bool {
        revision == token && userID == user && !Task.isCancelled
    }
    func setForeground(_ active: Bool) {
        foreground = active
        observation?.cancel(); observation = nil
        if active {
            // Invalidate in-flight event pages; re-fetch even when Settings has never opened.
            changed()
            Task { await refresh(discover: false) }
            startObservation()
        }
    }
    private func changed() {
        dataRevision = UUID()
        NotificationCenter.default.post(name: .googleCalendarProjectionChanged, object: nil)
        NotificationCenter.default.post(name: .homeyCalendarEventsDidChange, object: nil)
    }
    func refreshConnectionStatus() async {
        guard let user = userID, !isRefreshing, saving.isEmpty else { return }
        let token = revision, stateToken = stateRevision
        do {
            let result = try await backend.accounts(user: user)
            guard valid(token, user), stateRevision == stateToken else { return }
            let old = Set(accounts.filter(\.connected).map(\.id))
            let active = Set(result.filter(\.connected).map(\.id))
            accounts = result; hasLoaded = true
            if old != active {
                for id in old.subtracting(active) {
                    removeConnectionSources(id)
                }
                changed()
            }
            await observeStatuses()
            if active.contains(where: { sources[$0] == nil }), syncing.isEmpty, accountOperations.isEmpty {
                await refresh(discover: false)
            }
        } catch { if valid(token, user) { errorMessage = "Connection status couldn't be refreshed. Try again." } }
    }
    func refresh(discover: Bool) async {
        guard let user = userID, !isRefreshing, saving.isEmpty, syncing.isEmpty, accountOperations.isEmpty else { return }
        let token = revision
        isRefreshing = true; stateRevision = UUID(); errorMessage = nil
        defer { if revision == token { isRefreshing = false } }
        do {
            let loadedAccounts = try await backend.accounts(user: user)
            guard valid(token, user) else { return }
            var lists: [UUID: [GoogleCalendarSource]] = [:]
            var states: [UUID: GoogleCalendarSyncStatus] = [:]
            for account in loadedAccounts where account.connected {
                lists[account.id] = try await backend.sources(connection: account.id, discover: discover, user: user)
                guard valid(token, user) else { return }
                for status in try await backend.statuses(connection: account.id, user: user) { states[status.source_id] = status }
                guard valid(token, user) else { return }
            }
            accounts = loadedAccounts; sources = lists; hasLoaded = true
            localFailures = [:]
            blockedSources.formUnion(states.values.filter { !$0.selected }.map(\.source_id))
            for state in states.values where state.selected { blockedSources.remove(state.source_id) }
            apply(states)
            changed()
        } catch {
            if valid(token, user) { errorMessage = "Calendars couldn't be refreshed. Try again." }
        }
    }
    private func apply(_ states: [UUID: GoogleCalendarSyncStatus]) {
        var projectionChanged = false
        for (id, state) in states {
            let previous = statuses[id]
            statuses[id] = state
            if previous != nil, previous?.last_success_at != state.last_success_at,
               state.projection_visible, state.successDate != nil, !state.syncing, state.error_code == nil {
                completedAt[id] = .now
            }
            if state.selected { blockedSources.remove(id) } else { blockedSources.insert(id) }
            if let baseline = pending[id] {
                if state.projection_visible, let date = state.successDate, date > baseline, !state.syncing, state.error_code == nil {
                    pending[id] = nil; completedAt[id] = .now
                    activities[id] = .completed
                } else if state.error_code != nil || !state.selected || state.connection_status != "active" || state.source_status != "available" {
                    pending[id] = nil; activities[id] = state.selected ? .failed : .idle
                } else if !state.syncing && !state.eligible(at: .now) {
                    pending[id] = nil; activities[id] = .cooldown
                } else {
                    pendingChecks[id] = state.syncing ? 0 : (pendingChecks[id] ?? 0) + 1
                    if (pendingChecks[id] ?? 0) >= 30 {
                        pending[id] = nil; localFailures[id] = baseline; activities[id] = .failed
                        errorMessage = "Synchronization couldn't be confirmed. Retry Sync when available."
                    } else { activities[id] = state.syncing ? .syncing : .waiting }
                }
            } else if !saving.contains(id) && !syncing.contains(id) {
                if let baseline = localFailures[id], !(state.projection_visible && state.successDate.map { $0 > baseline } == true) {
                    activities[id] = .failed
                } else { localFailures[id] = nil; activities[id] = state.activity }
            }
            if previous?.last_success_at != state.last_success_at || previous?.projection_visible != state.projection_visible ||
                previous?.selected != state.selected || previous?.connection_status != state.connection_status || previous?.source_status != state.source_status {
                projectionChanged = true
            }
        }
        for connection in sources.keys {
            sources[connection] = sources[connection]?.map { source in
                var source = source
                if let state = states[source.id] { source.selected = state.selected }
                return source
            }
        }
        if projectionChanged { changed() }
    }
    func observeStatuses() async {
        guard let user = userID, !observing, !isRefreshing, saving.isEmpty else { return }
        let token = revision, stateToken = stateRevision
        observing = true
        defer { if revision == token { observing = false } }
        do {
            var next: [UUID: GoogleCalendarSyncStatus] = [:]
            for account in accounts where account.connected {
                let result = try await backend.statuses(connection: account.id, user: user)
                guard valid(token, user), stateRevision == stateToken else { return }
                let expected = Set((sources[account.id] ?? []).map(\.id))
                guard expected.isSubset(of: Set(result.map(\.source_id))) else { throw GoogleCalendarError.invalidResponse }
                for state in result where expected.contains(state.source_id) { next[state.source_id] = state }
            }
            guard valid(token, user), stateRevision == stateToken else { return }
            apply(next)
            accounts = accounts.map { account in
                guard let id = sources[account.id]?.first?.id, let state = next[id] else { return account }
                return GoogleCalendarAccount(connection_id: account.id, account_email: account.account_email, status: state.connection_status)
            }
        } catch {
            if valid(token, user), stateRevision == stateToken {
                errorMessage = "Sync status is unavailable. Refresh to try again."
                for source in sources.values.flatMap({ $0 }) where source.selected && !saving.contains(source.id) {
                    activities[source.id] = .unknown
                }
            }
        }
    }
    private func startObservation() {
        guard foreground, userID != nil, observation == nil else { return }
        let token = revision
        observation = Task { [weak self] in
            while let self, !Task.isCancelled, self.revision == token, self.foreground {
                do { try await self.wait() } catch { return }
                guard !Task.isCancelled else { return }
                await self.observeStatuses()
            }
        }
    }
    func isSaving(_ source: UUID) -> Bool { saving.contains(source) }
    func select(_ source: GoogleCalendarSource, connection: UUID, selected: Bool) {
        guard let user = userID, !isRefreshing, !saving.contains(source.id),
              sources[connection]?.contains(where: { $0.id == source.id && $0.selected != selected }) == true,
              !selected || source.available else { return }
        let id = source.id, token = revision, selection = UUID()
        selectionRevisions[id] = selection; stateRevision = UUID()
        saving.insert(id); activities[id] = .saving; errorMessage = nil
        let operationID = UUID()
        operations[operationID] = Task {
            defer { if revision == token { saving.remove(id); operations[operationID] = nil } }
            do {
                try await backend.select(source: id, selected: selected, user: user)
                guard valid(token, user), selectionRevisions[id] == selection else { return }
                sources[connection] = sources[connection]?.map { item in
                    var item = item; if item.id == id { item.selected = selected }; return item
                }
                statuses[id] = nil; pending[id] = nil; localFailures[id] = nil
                if selected { blockedSources.remove(id) } else { blockedSources.insert(id) }
                saving.remove(id); activities[id] = selected ? .waiting : .idle
                changed()
                if selected { await synchronize(source: id, connection: connection, user: user, token: token, selection: selection) }
            } catch {
                guard valid(token, user), selectionRevisions[id] == selection else { return }
                activities[id] = .failed
                errorMessage = "Selection couldn't be saved. Refresh before retrying."
            }
        }
    }
    var enabledCalendars: [GoogleCalendarMenuCalendar] {
        guard userID != nil, hasLoaded else { return [] }
        var seen = Set<String>()
        return accounts.filter(\.connected).flatMap { account in
            (sources[account.id] ?? []).filter { source in
                let status = statuses[source.id]
                return (status?.selected ?? source.selected) && source.available
                    && (status?.source_status ?? source.status) == "available"
                    && (status?.connection_status ?? account.status) == "active"
            }.map { GoogleCalendarMenuCalendar(connectionID: account.id, accountHeading: account.heading, source: $0) }
        }.filter { seen.insert($0.id).inserted }
    }

    func menuSubtitle(for calendar: GoogleCalendarMenuCalendar) -> String? {
        let duplicates = enabledCalendars.filter { $0.source.title.localizedCaseInsensitiveCompare(calendar.source.title) == .orderedSame }
        guard duplicates.count > 1 else { return nil }
        if duplicates.filter({ $0.connectionID == calendar.connectionID }).count > 1 {
            return "\(calendar.accountHeading) · \(calendar.source.id.uuidString.suffix(6))"
        }
        return calendar.accountHeading
    }

    func sourceActivity(_ source: UUID) -> GoogleCalendarActivity {
        activities[source] ?? statuses[source]?.activity ?? .unknown
    }

    func completionDate(for source: UUID) -> Date? { completedAt[source] }

    func canSync(source: UUID, connection: UUID) -> Bool {
        !isRefreshing && !accountOperations.contains(connection) && !sourceOperations.contains(source)
            && !saving.contains(source) && !syncing.contains(source) && pending[source] == nil
            && enabledCalendars.contains { $0.connectionID == connection && $0.source.id == source }
            && statuses[source]?.eligible(at: .now) == true
    }

    /// Exact-source entry point; all backend preflight/lease/cooldown/publication logic stays shared.
    func sync(source: UUID, connection: UUID) {
        guard canSync(source: source, connection: connection), let user = userID else { return }
        let token = revision, operationID = UUID()
        sourceOperations.insert(source)
        operations[operationID] = Task {
            defer {
                if revision == token { sourceOperations.remove(source); operations[operationID] = nil }
            }
            await synchronize(source: source, connection: connection, user: user, token: token,
                              selection: selectionRevisions[source])
        }
    }

    func canSync(connection: UUID) -> Bool {
        guard !isRefreshing, !accountOperations.contains(connection), accounts.contains(where: { $0.id == connection && $0.connected }) else { return false }
        return sources[connection]?.contains { source in
            source.selected && source.available && !saving.contains(source.id) && !syncing.contains(source.id)
                && pending[source.id] == nil && statuses[source.id]?.eligible(at: .now) == true
        } == true
    }
    func sync(connection: UUID? = nil) {
        let ids = accounts.filter { connection == nil || $0.id == connection }.map(\.id)
        for id in ids where canSync(connection: id) {
            guard let user = userID else { return }
            let token = revision, operationID = UUID()
            accountOperations.insert(id); stateRevision = UUID()
            operations[operationID] = Task {
                defer { if revision == token { accountOperations.remove(id); operations[operationID] = nil } }
                let list = sources[id] ?? []
                for source in list where source.selected && source.available {
                    guard valid(token, user) else { return }
                    await synchronize(source: source.id, connection: id, user: user, token: token, selection: selectionRevisions[source.id])
                }
            }
        }
    }
    func retry(source: UUID, connection: UUID) {
        guard let user = userID, !saving.contains(source), !syncing.contains(source), pending[source] == nil,
              !isRefreshing else { return }
        let token = revision, operationID = UUID()
        operations[operationID] = Task {
            await synchronize(source: source, connection: connection, user: user, token: token, selection: selectionRevisions[source])
            if revision == token { operations[operationID] = nil }
        }
    }
    private func synchronize(source id: UUID, connection: UUID, user: UUID, token: UUID, selection: UUID?) async {
        guard valid(token, user), !syncing.contains(id), pending[id] == nil,
              sources[connection]?.contains(where: { $0.id == id && $0.selected && $0.available }) == true else { return }
        syncing.insert(id); localFailures[id] = nil; activities[id] = .waiting; stateRevision = UUID()
        defer {
            if revision == token {
                syncing.remove(id)
                if selectionRevisions[id] != selection,
                   sources[connection]?.contains(where: { $0.id == id && $0.selected }) == true {
                    retry(source: id, connection: connection)
                }
            }
        }
        func current() -> Bool {
            valid(token, user) && accounts.contains(where: { $0.id == connection && $0.connected }) && selectionRevisions[id] == selection && sources[connection]?.contains(where: { $0.id == id && $0.selected }) == true
        }
        do {
            let states = try await backend.statuses(connection: connection, user: user)
            guard current() else { return }
            guard let before = states.first(where: { $0.source_id == id }) else { throw GoogleCalendarError.invalidResponse }
            statuses[id] = before
            guard before.eligible(at: .now) else { activities[id] = before.activity; return }
            let baseline = before.successDate ?? .distantPast
            pending[id] = baseline; pendingChecks[id] = 0
            let result = try await backend.sync(connection: connection, source: id, user: user)
            guard current() else { return }
            stateRevision = UUID()
            // A response means work was accepted, not that a projection was published.
            guard ["synchronized", "already_syncing_or_not_due", "temporary_failure", "rate_limited", "authorization_required", "privacy_changed", "resync_required", "calendar_unavailable", "queued", "syncing", "cooldown", "no_selected_calendar_due", "retry_scheduled", "failed", "unavailable"].contains(result.status) else {
                throw GoogleCalendarError.invalidResponse
            }
            let after = try await backend.statuses(connection: connection, user: user)
            guard current() else { return }
            guard let state = after.first(where: { $0.source_id == id }) else { throw GoogleCalendarError.invalidResponse }
            apply([id: state])
            if ["failed", "unavailable", "temporary_failure", "rate_limited", "authorization_required", "privacy_changed", "resync_required", "calendar_unavailable"].contains(result.status) { pending[id] = nil; activities[id] = .failed }
            if result.status == "cooldown" || result.status == "no_selected_calendar_due" { pending[id] = nil; activities[id] = .cooldown }
        } catch {
            guard current() else { return }
            pending[id] = nil; activities[id] = .failed
            localFailures[id] = statuses[id]?.successDate ?? .distantPast
            errorMessage = "The calendar remains selected. Synchronization failed; use Retry Sync."
        }
    }
    func progressActivity(_ connection: UUID) -> GoogleCalendarActivity {
        let activity = accountActivity(connection)
        if activity == .idle, (sources[connection] ?? []).contains(where: \.selected) {
            return (sources[connection] ?? []).filter(\.selected).allSatisfy { statuses[$0.id]?.activity == .completed || statuses[$0.id]?.activity == .cooldown } ? .completed : .idle
        }
        return activity
    }
    func accountActivity(_ connection: UUID) -> GoogleCalendarActivity {
        let list = (sources[connection] ?? []).filter(\.selected)
        if list.isEmpty { return .idle }
        let values = list.map { activities[$0.id] ?? statuses[$0.id]?.activity ?? .idle }
        for activity in [GoogleCalendarActivity.saving, .syncing, .failed, .unknown, .waiting, .cooldown] where values.contains(activity) { return activity }
        // A brief checkmark acknowledges only a newly confirmed publication.
        return list.contains { completedAt[$0.id].map { Date().timeIntervalSince($0) < 4 } == true } ? .completed : .idle
    }
    private func removeConnectionSources(_ connection: UUID) {
        for source in sources[connection] ?? [] {
            blockedSources.insert(source.id); statuses[source.id] = nil; activities[source.id] = nil
            pending[source.id] = nil; pendingChecks[source.id] = nil; localFailures[source.id] = nil
            completedAt[source.id] = nil; selectionRevisions[source.id] = UUID()
        }
        sources[connection] = nil
    }
    func disconnect(connection: UUID) {
        guard let user = userID, !accountOperations.contains(connection) else { return }
        let token = revision, operationID = UUID()
        accountOperations.insert(connection); stateRevision = UUID()
        operations[operationID] = Task {
            do {
                try await backend.disconnect(connection: connection, user: user)
                guard valid(token, user) else { return }
                removeConnectionSources(connection)
                accounts.removeAll { $0.id == connection }; changed()
            } catch { if valid(token, user) { errorMessage = "Disconnect couldn't be confirmed. Refresh the connection status." } }
            if revision == token { accountOperations.remove(connection); operations[operationID] = nil }
        }
    }
    /// No durable external-event cache. Every page is bound to this user, Home and revision.
    func events(home: UUID, start: Date, end: Date) async throws -> [GoogleCalendarOccurrence] {
        guard let user = userID, homeID == home else { return [] }
        let token = revision, dataToken = dataRevision
        for restart in 0..<3 {
            do {
                var cursor: GoogleCalendarCursor?, snapshot: String?, seen = Set<GoogleCalendarCursor>()
                var items: [String: GoogleCalendarOccurrence] = [:]
                for _ in 0..<1000 {
                    let page = try await backend.events(home: home, start: start, end: end, cursor: cursor, snapshot: snapshot, user: user)
                    guard valid(token, user), dataRevision == dataToken, homeID == home else { throw CancellationError() }
                    guard !page.snapshot_token.isEmpty, snapshot == nil || page.snapshot_token == snapshot else { throw GoogleCalendarError.snapshotChanged }
                    snapshot = page.snapshot_token
                    for item in page.items where !blockedSources.contains(item.source_id) && item.read_only { items[item.id] = item }
                    if !page.has_more { eventErrorMessage = nil; return Array(items.values) }
                    guard let next = page.next_cursor, seen.insert(next).inserted, !page.items.isEmpty else { throw GoogleCalendarError.invalidResponse }
                    cursor = next
                }
                throw GoogleCalendarError.invalidResponse
            } catch GoogleCalendarError.snapshotChanged where restart < 2 { continue }
            catch is CancellationError { throw CancellationError() }
            catch {
                if valid(token, user) { eventErrorMessage = "Google Calendar events couldn't be refreshed. Retry when connected." }
                throw error
            }
        }
        throw GoogleCalendarError.snapshotChanged
    }
}
