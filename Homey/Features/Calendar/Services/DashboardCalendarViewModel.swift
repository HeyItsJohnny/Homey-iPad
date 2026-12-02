import Combine
import Foundation

@MainActor
final class DashboardCalendarViewModel: ObservableObject {
    @Published private(set) var eventsTodayCount = 0
    @Published private(set) var upcomingEvents: [CalendarEvent] = []
    @Published private(set) var categories: [CalendarCategory] = []
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    private let calendarService: CalendarService
    private var activeHomeId: UUID?
    private var loadTask: Task<Void, Never>?
    private var realtimeReloadTask: Task<Void, Never>?
    private var realtimeSubscription: CalendarRealtimeSubscription?
    private var loadGeneration = 0
    private let calendar: Calendar
    private var appleObservation: AnyCancellable?
    private var nativeToday: [CalendarEvent] = []
    private var nativeUpcoming: [CalendarEvent] = []
    private var projectionDate = Date()

    init(calendarService: CalendarService? = nil, calendar: Calendar = .autoupdatingCurrent) {
        self.calendarService = calendarService ?? CalendarService(calendar: calendar)
        self.calendar = calendar
        appleObservation = NotificationCenter.default.publisher(for: .appleCalendarProjectionChanged)
            .sink { [weak self] _ in self?.refreshAppleProjection() }
    }

    func load(homeId: UUID?) {
        guard let homeId else {
            Task { await clear() }
            return
        }

        if activeHomeId != homeId {
            Task {
                await stopRealtimeUpdates()
                clearCalendarData()
                activeHomeId = homeId
                await startRealtimeUpdates(homeId: homeId)
                scheduleLoad(homeId: homeId)
            }
        } else {
            scheduleLoad(homeId: homeId)
        }
    }

    func reload() {
        nativeToday.removeAll(where: \.isGoogleEvent)
        nativeUpcoming.removeAll(where: \.isGoogleEvent)
        upcomingEvents.removeAll(where: \.isGoogleEvent)
        load(homeId: activeHomeId)
    }

    func clear() async {
        loadTask?.cancel()
        await stopRealtimeUpdates()
        activeHomeId = nil
        clearCalendarData()
    }

    func stopRealtimeUpdates() async {
        realtimeReloadTask?.cancel()
        realtimeReloadTask = nil
        await realtimeSubscription?.cancel()
        realtimeSubscription = nil
    }

    private func scheduleLoad(homeId: UUID) {
        loadTask?.cancel()
        loadGeneration += 1
        let generation = loadGeneration
        loadTask = Task { [weak self] in
            await self?.loadCalendarData(homeId: homeId, generation: generation)
        }
    }

    private func loadCalendarData(homeId: UUID, generation: Int) async {
        isLoading = true
        errorMessage = nil
        defer {
            if loadGeneration == generation {
                isLoading = false
            }
        }

        do {
            let now = Date()
            async let todayEvents = calendarService.fetchEventsForDay(homeId: homeId, date: now)
            async let upcoming = calendarService.fetchUpcomingEvents(homeId: homeId, from: now, limit: Int.max)
            async let loadedCategories = calendarService.fetchCategories(homeId: homeId)

            let loadedTodayEvents = try await todayEvents
            let loadedUpcomingEvents = try await upcoming
            let resolvedCategories = try await loadedCategories

            guard !Task.isCancelled, loadGeneration == generation else {
                return
            }

            projectionDate = now
            nativeToday = loadedTodayEvents.filter { !$0.isAppleEvent }
            nativeUpcoming = loadedUpcomingEvents.filter { !$0.isAppleEvent }
            refreshAppleProjection()
            categories = resolvedCategories
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, loadGeneration == generation else {
                return
            }

            errorMessage = error.localizedDescription
            nativeToday = []; nativeUpcoming = []
            projectionDate = .now
            refreshAppleProjection()
        }
    }

    private func refreshAppleProjection() {
        var homeCalendar = calendar
        if let zone = GoogleCalendarStore.shared.homeTimezone { homeCalendar.timeZone = zone }
        let day = homeCalendar.startOfDay(for: projectionDate)
        guard let dayEnd = homeCalendar.date(byAdding: .day, value: 1, to: day),
              let upcomingEnd = homeCalendar.date(byAdding: .day, value: 90, to: projectionDate) else { return }
        let today = AppleCalendarLibrary.shared.replacingAppleEvents(in: nativeToday, homeID: activeHomeId,
            start: day, end: dayEnd, calendar: homeCalendar)
        eventsTodayCount = Set(today.filter { $0.overlapsDay(projectionDate, calendar: homeCalendar) }.map(\.id)).count
        upcomingEvents = Array(AppleCalendarLibrary.shared.replacingAppleEvents(in: nativeUpcoming, homeID: activeHomeId,
            start: projectionDate, end: upcomingEnd, calendar: homeCalendar)
            .filter { $0.occurrenceEndsAt > projectionDate }.sortedForCalendarDisplay().prefix(3))
    }

    private func startRealtimeUpdates(homeId: UUID) async {
        do {
            realtimeSubscription = try await calendarService.subscribeToCalendarChanges(homeId: homeId) { [weak self] in
                self?.scheduleRealtimeReload()
            }
        } catch {
            #if DEBUG
            print("Dashboard calendar Realtime unavailable: \(String(reflecting: error))")
            #endif
        }
    }

    private func scheduleRealtimeReload() {
        realtimeReloadTask?.cancel()
        realtimeReloadTask = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: 450_000_000)
            } catch {
                return
            }

            guard !Task.isCancelled else {
                return
            }

            await self?.loadCalendarDataForActiveHome()
        }
    }

    private func loadCalendarDataForActiveHome() async {
        guard let activeHomeId else {
            return
        }

        scheduleLoad(homeId: activeHomeId)
    }

    private func clearCalendarData() {
        loadGeneration += 1
        nativeToday = []; nativeUpcoming = []
        eventsTodayCount = 0
        upcomingEvents = []
        categories = []
        errorMessage = nil
        isLoading = false
    }
}

extension Notification.Name {
    static let homeyCalendarEventsDidChange = Notification.Name("homeyCalendarEventsDidChange")
}

enum HomeyCalendarRefreshReason {
    static let userInfoKey = "reason"
    static let calendarEventsChanged = "calendar_events_changed"
    static let choreEditSaved = "chore_edit_saved"
}
