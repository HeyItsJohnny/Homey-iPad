import Combine
import Foundation

extension Notification.Name {
    static let appleCalendarProjectionChanged = Notification.Name("appleCalendarProjectionChanged")
}

nonisolated enum AppleCalendarAuthorization: Sendable {
    case notDetermined, authorized, denied, restricted, unavailable
    var label: String {
        switch self {
        case .authorized: "Connected"
        case .notDetermined: "Not Set Up"
        case .denied: "Not Connected"
        case .restricted: "Restricted"
        case .unavailable: "Unavailable"
        }
    }
}

nonisolated struct AppleCalendarSource: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
}
nonisolated struct AppleDeviceCalendar: Identifiable, Hashable, Sendable {
    let id: String
    let source: AppleCalendarSource
    let title: String
}

/// Value snapshots only: no EventKit objects or device events enter Homey's persistence/backend.
nonisolated struct AppleCalendarOccurrence: Identifiable, Hashable, Sendable {
    let calendarID: String
    let occurrenceID: String
    let sourceLabel: String
    let title: String
    let startsAt: Date
    let endsAt: Date
    let isAllDay: Bool
    let startDay: DateComponents?
    let endDay: DateComponents?
    let timezone: String
    let location: String?
    let notes: String?
    var id: String { "apple:\(calendarID.utf8.count):\(calendarID):\(occurrenceID)" }
    func interval(calendar: Calendar) -> DateInterval? {
        let start = isAllDay ? startDay.flatMap { calendar.date(from: $0) } : startsAt
        let end = isAllDay ? endDay.flatMap { calendar.date(from: $0) } : endsAt
        guard let start, let end, end >= start, !isAllDay || end > start else { return nil }
        return DateInterval(start: start, end: end)
    }
    func overlaps(_ date: Date, calendar: Calendar) -> Bool {
        guard let interval = interval(calendar: calendar), let day = calendar.dateInterval(of: .day, for: date) else { return false }
        return interval.start < day.end && (interval.end > day.start || interval.duration == 0 && interval.start >= day.start)
    }
}

nonisolated protocol AppleCalendarReading: Sendable {
    func authorization() async -> AppleCalendarAuthorization
    func requestAccess() async throws -> Bool
    func calendars() async throws -> [AppleDeviceCalendar]
    func events(calendarIDs: Set<String>, start: Date, end: Date) async throws -> [AppleCalendarOccurrence]
}

@MainActor final class AppleCalendarLibrary: ObservableObject {
    enum Activity { case loading, completed, failed }
    @Published private(set) var authorization: AppleCalendarAuthorization = .notDetermined
    @Published private(set) var calendars: [AppleDeviceCalendar] = []
    @Published private(set) var selected: Set<String> = []
    @Published private(set) var occurrences: [AppleCalendarOccurrence] = [] {
        didSet {
            if oldValue != occurrences {
                NotificationCenter.default.post(name: .appleCalendarProjectionChanged, object: nil)
            }
        }
    }
    @Published private(set) var calendarActivities: [String: Activity] = [:]
    private(set) var calendarCompletedAt: [String: Date] = [:]
    // Settings retains its source-level controls; their state aggregates actual calendar work.
    var activities: [String: Activity] {
        Dictionary(uniqueKeysWithValues: sources.compactMap { source in
            let values = enabledCalendars.filter { $0.source.id == source.id }.compactMap { calendarActivities[$0.id] }
            guard !values.isEmpty else { return nil }
            let activity: Activity = values.contains(.loading) ? .loading : values.contains(.failed) ? .failed : .completed
            return (source.id, activity)
        })
    }
    @Published private(set) var errorMessage: String?
    @Published private(set) var isDiscovering = false
    @Published private(set) var isConnecting = false
    private let reader: any AppleCalendarReading
    private let defaults: UserDefaults
    private let userProvider: (() -> UUID?)?
    private var configuredUserID: UUID?
    private(set) var homeID: UUID?
    private var userID: UUID?
    private var generation = UUID()
    private var connectionToken = UUID()
    private var discoveryToken = UUID()
    private var requests: [String: UUID] = [:]
    private var refreshedAt: [String: Date] = [:]
    private var range: DateInterval?
    private var discoveryTask: Task<Void, Never>?
    private var isApplicationActive = true
    private var observers: Set<AnyCancellable> = []
    var sources: [AppleCalendarSource] { Array(Set(calendars.map(\.source))).sorted { ($0.title, $0.id) < ($1.title, $1.id) } }
    var isLoading: Bool { calendarActivities.values.contains(.loading) }
    var hasSelection: Bool { !selected.isEmpty }
    /// Settings and the menu use the same validated, user/device-scoped identifier set.
    var enabledCalendars: [AppleDeviceCalendar] {
        guard isApplicationActive, userID != nil, currentUserID() == userID, authorization == .authorized else { return [] }
        return calendars.filter { selected.contains($0.id) }
    }

    func menuSubtitle(for calendar: AppleDeviceCalendar) -> String? {
        let duplicates = enabledCalendars.filter { $0.title.localizedCaseInsensitiveCompare(calendar.title) == .orderedSame }
        guard duplicates.count > 1 else { return nil }
        if duplicates.filter({ $0.source.title == calendar.source.title }).count > 1 {
            return "\(calendar.source.title) · \(calendar.id.suffix(6))"
        }
        return calendar.source.title
    }

    private var selectionKey: String? { userID.map { "homey.appleCalendar.selection.v1.\($0.uuidString)" } }

    init(reader: any AppleCalendarReading, defaults: UserDefaults = .standard, currentUserID: (() -> UUID?)? = nil) {
        self.reader = reader; self.defaults = defaults; self.userProvider = currentUserID
    }

    private func currentUserID() -> UUID? {
        if let userProvider { return userProvider() }
        return configuredUserID
    }

    /// Homey's iPad uses app-owned services instead of the iPhone AppSession.
    func configure(user: UUID?, home: UUID?) {
        configuredUserID = user
        let accountChanged = user != userID
        if accountChanged { reset(); _ = bindUser() }
        guard accountChanged || home != homeID else { return }
        homeID = home
        invalidate(); range = nil
        if user != nil, home != nil, isApplicationActive {
            discoveryTask?.cancel()
            discoveryTask = Task { [weak self] in await self?.discover() }
        }
    }

    func isConfigured(for home: UUID) -> Bool {
        homeID == home && userID != nil && currentUserID() == userID && isApplicationActive
    }

    func observe(changes: Notification.Name, foreground: Notification.Name, background: Notification.Name) {
        NotificationCenter.default.publisher(for: changes)
            .merge(with: NotificationCenter.default.publisher(for: foreground))
            .receive(on: RunLoop.main)
            .sink { [weak self] notification in
                guard let self else { return }
                if notification.name == foreground { self.isApplicationActive = true }
                // Immediately invalidate snapshots; notifications contain no changed-object list.
                self.invalidate()
                self.discoveryTask?.cancel()
                guard self.isApplicationActive else { return }
                self.discoveryTask = Task { [weak self] in
                    do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
                    await self?.discover()
                }
            }.store(in: &observers)
        NotificationCenter.default.publisher(for: background).receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.isApplicationActive = false
                self?.discoveryTask?.cancel()
                self?.invalidate()
            }.store(in: &observers)
        // Bound snapshot lifetime to six minutes even if Calendar stays open without notifications.
        Timer.publish(every: 60, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in
                guard let self, self.isApplicationActive else { return }
                let expired = Set(self.refreshedAt.filter { Date.now.timeIntervalSince($0.value) >= 300 }.keys)
                guard !expired.isEmpty else { return }
                self.occurrences.removeAll { expired.contains($0.calendarID) }
                for id in expired { self.refreshedAt[id] = nil }
                Task { [weak self] in await self?.refresh(force: false) }
            }.store(in: &observers)
    }

    func reset() {
        discoveryTask?.cancel(); generation = UUID(); discoveryToken = UUID(); connectionToken = UUID()
        userID = nil; homeID = nil; authorization = .notDetermined; calendars = []; selected = []; occurrences = []; calendarActivities = [:]; calendarCompletedAt = [:]
        requests = [:]; refreshedAt = [:]; range = nil; errorMessage = nil
        isDiscovering = false; isConnecting = false
    }
    private func bindUser() -> Bool {
        let current = currentUserID()
        if current != userID {
            reset(); userID = current
            if let key = selectionKey { selected = Set(defaults.stringArray(forKey: key) ?? []) }
        }
        return current != nil
    }
    func invalidate() {
        generation = UUID(); discoveryToken = UUID(); isDiscovering = false
        requests = [:]; refreshedAt = [:]; occurrences = []; calendarActivities = [:]; calendarCompletedAt = [:]
    }
    func checkAuthorization() async {
        guard bindUser() else { return }
        let token = generation
        let status = await reader.authorization()
        guard token == generation, currentUserID() == userID else { return }
        authorization = status
        if status != .authorized { invalidate(); calendars = [] }
    }
    func connect() async {
        guard isApplicationActive, bindUser(), !isConnecting else { return }
        isConnecting = true; errorMessage = nil
        let token = UUID(), user = userID
        connectionToken = token
        defer { if connectionToken == token { isConnecting = false } }
        do {
            _ = try await reader.requestAccess()
            guard token == connectionToken, currentUserID() == user else { return }
            await discover()
        } catch {
            guard token == connectionToken, currentUserID() == user else { return }
            errorMessage = "Apple Calendar access is unavailable. Try again."
            await checkAuthorization()
        }
    }
    func discover(refreshEvents: Bool = true) async {
        guard isApplicationActive, bindUser() else { return }
        let token = UUID(); discoveryToken = token
        let scope = generation
        isDiscovering = true; errorMessage = nil
        let status = await reader.authorization()
        guard discoveryToken == token, scope == generation, currentUserID() == userID else { return }
        authorization = status
        guard status == .authorized else { isDiscovering = false; invalidate(); calendars = []; return }
        do {
            let found = try await reader.calendars()
            guard discoveryToken == token, scope == generation, currentUserID() == userID else { return }
            calendars = found
            selected.formIntersection(Set(found.map(\.id)))
            persistSelection()
            let eligibleCalendars = Set(found.filter { selected.contains($0.id) }.map(\.id))
            requests = requests.filter { eligibleCalendars.contains($0.key) }
            calendarActivities = calendarActivities.filter { eligibleCalendars.contains($0.key) }
            calendarCompletedAt = calendarCompletedAt.filter { eligibleCalendars.contains($0.key) }
            refreshedAt = refreshedAt.filter { eligibleCalendars.contains($0.key) }
            occurrences.removeAll { !selected.contains($0.calendarID) }
            isDiscovering = false
            if refreshEvents { await refresh(force: true) }
        } catch {
            guard discoveryToken == token, scope == generation, currentUserID() == userID else { return }
            isDiscovering = false; errorMessage = "Unable to load device calendars. Refresh Calendars to retry."
            await checkAuthorization()
        }
    }
    private func persistSelection() { if let key = selectionKey { defaults.set(selected.sorted(), forKey: key) } }
    func setSelected(_ calendar: AppleDeviceCalendar, selected value: Bool) async {
        guard isApplicationActive, bindUser(), authorization == .authorized, calendars.contains(calendar) else { return }
        if value { selected.insert(calendar.id) } else { selected.remove(calendar.id) }
        persistSelection()
        requests[calendar.id] = nil; calendarActivities[calendar.id] = nil
        calendarCompletedAt[calendar.id] = nil; refreshedAt[calendar.id] = nil
        if !calendarActivities.values.contains(.failed) { errorMessage = nil }
        occurrences.removeAll { !selected.contains($0.calendarID) }
        await refresh(calendarID: calendar.id, force: true)
    }
    func load(start: Date, end: Date, force: Bool = false) async {
        guard isApplicationActive, bindUser(), end > start, end.timeIntervalSince(start) <= 400 * 86400 else { return }
        let requested = DateInterval(start: start, end: end)
        if let existing = range, existing.start <= start, existing.end >= end {
            // Concurrent dashboard/day/month consumers reuse the containing snapshot.
        } else {
            let combined = range.map { DateInterval(start: min($0.start, start), end: max($0.end, end)) } ?? requested
            invalidate()
            range = combined.duration <= 400 * 86400 ? combined : requested
        }
        await checkAuthorization()
        guard authorization == .authorized else { return }
        if calendars.isEmpty { await discover() } else { await refresh(force: force) }
    }
    func canRefresh(_ sourceID: String) -> Bool {
        !isDiscovering && activities[sourceID] != .loading && enabledCalendars.contains { $0.source.id == sourceID }
    }
    func canRefresh(calendarID: String) -> Bool {
        !isDiscovering && requests[calendarID] == nil && enabledCalendars.contains { $0.id == calendarID }
    }
    /// One shared read pipeline for a calendar, a Settings source, or all selected calendars.
    func refresh(sourceID: String? = nil, calendarID: String? = nil, force: Bool = true) async {
        guard isApplicationActive, bindUser(), authorization == .authorized else { return }
        if range == nil {
            let calendar = Calendar.current
            let start = calendar.date(byAdding: .month, value: -1, to: calendar.startOfDay(for: .now))!
            range = DateInterval(start: start, end: calendar.date(byAdding: .month, value: 3, to: start)!)
        }
        guard let range else { return }
        let scope = generation, user = userID
        let targets = enabledCalendars.filter {
            (sourceID == nil || $0.source.id == sourceID) && (calendarID == nil || $0.id == calendarID)
        }
        for calendar in targets {
            let id = calendar.id
            guard scope == generation, currentUserID() == user else { return }
            guard selected.contains(id), calendars.contains(where: { $0.id == id }), requests[id] == nil else { continue }
            if !force, let date = refreshedAt[id], Date.now.timeIntervalSince(date) < 60 { continue }
            let token = UUID()
            requests[id] = token; calendarCompletedAt[id] = nil; calendarActivities[id] = .loading
            do {
                let events = try await reader.events(calendarIDs: [id], start: range.start, end: range.end)
                let status = await reader.authorization()
                guard scope == generation, requests[id] == token, currentUserID() == user else { continue }
                requests[id] = nil
                authorization = status
                guard status == .authorized else { invalidate(); calendars = []; return }
                guard selected.contains(id), calendars.contains(where: { $0.id == id }) else { continue }
                var updated = occurrences.filter { $0.calendarID != id }
                var seen = Set(updated.map(\.id))
                updated += events.filter { $0.calendarID == id && seen.insert($0.id).inserted }
                occurrences = updated.sorted { $0.id < $1.id }
                calendarCompletedAt[id] = .now; refreshedAt[id] = .now; calendarActivities[id] = .completed
                if !calendarActivities.values.contains(.failed) { errorMessage = nil }
            } catch {
                guard scope == generation, requests[id] == token, currentUserID() == user else { continue }
                requests[id] = nil; calendarActivities[id] = .failed
                errorMessage = "Unable to load Apple Calendar events. Refresh this calendar to retry."
                await checkAuthorization()
            }
        }
    }
    func events(on date: Date, calendar: Calendar) -> [AppleCalendarOccurrence] {
        guard isApplicationActive, currentUserID() == userID, authorization == .authorized else { return [] }
        return occurrences.filter { selected.contains($0.calendarID) && $0.overlaps(date, calendar: calendar) }
    }
}
