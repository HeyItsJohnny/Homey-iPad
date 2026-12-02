import Foundation

actor DeviceCalendars: AppleCalendarReading {
    var status: AppleCalendarAuthorization = .authorized
    var choices: [AppleDeviceCalendar] = []
    var values: [AppleCalendarOccurrence] = []
    var fetches: [Set<String>] = []
    var ranges: [DateInterval] = []
    var pending: CheckedContinuation<[AppleCalendarOccurrence], Error>?
    var suspend = false
    var fail = false
    var accessRequests = 0
    var suspendDiscovery = false
    var pendingDiscovery: CheckedContinuation<[AppleDeviceCalendar], Never>?
    func authorization() -> AppleCalendarAuthorization { status }
    func requestAccess() -> Bool { accessRequests += 1; return status == .authorized }
    func calendars() async -> [AppleDeviceCalendar] {
        if suspendDiscovery { return await withCheckedContinuation { pendingDiscovery = $0 } }
        return choices
    }
    func setSuspendDiscovery(_ value: Bool) { suspendDiscovery = value }
    func waitingDiscovery() -> Bool { pendingDiscovery != nil }
    func releaseDiscovery() { pendingDiscovery?.resume(returning: choices); pendingDiscovery = nil }
    func events(calendarIDs: Set<String>, start: Date, end: Date) async throws -> [AppleCalendarOccurrence] {
        fetches.append(calendarIDs)
        ranges.append(DateInterval(start: start, end: end))
        if fail { throw URLError(.cannotLoadFromNetwork) }
        if suspend { return try await withCheckedThrowingContinuation { pending = $0 } }
        return values.filter { calendarIDs.contains($0.calendarID) }
    }
    func configure(_ calendars: [AppleDeviceCalendar], _ events: [AppleCalendarOccurrence]) { choices = calendars; values = events }
    func setStatus(_ value: AppleCalendarAuthorization) { status = value }
    func setSuspend(_ value: Bool) { suspend = value }
    func setFail(_ value: Bool) { fail = value }
    func release(_ events: [AppleCalendarOccurrence]? = nil) { pending?.resume(returning: events ?? values); pending = nil }
    func waiting() -> Bool { pending != nil }
}

@main struct AppleCalendarChecks {
    @MainActor static func main() async throws {
        let device = DeviceCalendars()
        let suite = "homey.apple.tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let source = AppleCalendarSource(id: "icloud", title: "iCloud")
        let otherSource = AppleCalendarSource(id: "work", title: "Work")
        let first = AppleDeviceCalendar(id: "a", source: source, title: "Personal")
        let second = AppleDeviceCalendar(id: "b", source: otherSource, title: "Office")
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let start = calendar.date(from: DateComponents(year: 2026, month: 3, day: 8))!
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        func event(_ id: String, calendarID: String = "a", allDay: Bool = false) -> AppleCalendarOccurrence {
            .init(calendarID: calendarID, occurrenceID: id, sourceLabel: "iCloud · Personal", title: "Synthetic",
                  startsAt: start, endsAt: end, isAllDay: allDay,
                  startDay: allDay ? DateComponents(year: 2026, month: 3, day: 8) : nil,
                  endDay: allDay ? DateComponents(year: 2026, month: 3, day: 9) : nil,
                  timezone: "America/Los_Angeles", location: nil, notes: nil)
        }
        let fallStart = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1))!
        let fallEnd = calendar.date(from: DateComponents(year: 2026, month: 11, day: 2))!
        let fallAllDay = AppleCalendarOccurrence(calendarID: "a", occurrenceID: "fall", sourceLabel: "iCloud · Personal",
            title: "Synthetic", startsAt: fallStart, endsAt: fallEnd, isAllDay: true,
            startDay: DateComponents(year: 2026, month: 11, day: 1), endDay: DateComponents(year: 2026, month: 11, day: 2),
            timezone: "America/Los_Angeles", location: nil, notes: nil)
        precondition(fallAllDay.interval(calendar: calendar)?.duration == 25 * 3600, "Fall DST all-day stays 25 hours")
        var tokyo = calendar; tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let tokyoDay = tokyo.date(from: DateComponents(year: 2026, month: 11, day: 1))!
        precondition(fallAllDay.interval(calendar: tokyo)?.start == tokyoDay, "All-day dates retain their day in the Home timezone")
        precondition(event("same").id != event("same", calendarID: "b").id, "Occurrence identities remain calendar-local")
        let recurring = event("series:occurrence1"), moved = event("series:exception2"), allDay = event("all-day", allDay: true)
        let work = event("work-event", calendarID: "b")
        await device.configure([first, second], [recurring, moved, allDay, work])
        var user: UUID? = UUID()
        let originalUser = user
        let library = AppleCalendarLibrary(reader: device, defaults: defaults, currentUserID: { user })
        await library.discover()
        precondition(library.sources.count == 2 && library.selected.isEmpty && library.occurrences.isEmpty)
        let initialRequests = await device.accessRequests
        precondition(initialRequests == 0, "Discovery must never prompt")
        await library.load(start: start, end: end)
        await library.setSelected(first, selected: true)
        precondition(library.events(on: start, calendar: calendar).count == 3)
        precondition(Set(library.occurrences.map(\.id)).count == 3 && recurring.id.hasPrefix("apple:"))
        precondition(allDay.interval(calendar: calendar)!.duration == 23 * 3600, "DST day must remain date-only")
        precondition(!allDay.overlaps(end, calendar: calendar), "Exclusive all-day end")
        precondition(!recurring.overlaps(end, calendar: calendar), "Timed exclusive end")
        let before = await device.fetches.count
        await library.load(start: start, end: end)
        let after = await device.fetches.count
        precondition(before == after, "Unchanged range uses fresh snapshots")
        await library.setSelected(second, selected: true)
        await library.refresh(sourceID: source.id)
        let last = await device.fetches.last!
        precondition(last == ["a"], "Source refresh must not load other accounts")
        precondition(library.occurrences.contains(work))
        await device.setSuspendDiscovery(true)
        let oldDiscovery = Task { await library.discover() }
        while !(await device.waitingDiscovery()) { await Task.yield() }
        precondition(library.isDiscovering)
        await library.load(start: start, end: end.addingTimeInterval(86400))
        await device.releaseDiscovery(); await oldDiscovery.value
        precondition(!library.isDiscovering, "Range change cannot leave stale discovery busy")
        await device.setSuspendDiscovery(false)
        await device.setSuspend(true)
        let stale = Task { await library.refresh(sourceID: source.id) }
        while !(await device.waiting()) { await Task.yield() }
        await library.setSelected(first, selected: false)
        precondition(!library.occurrences.contains { $0.calendarID == "a" })
        await device.release(); await stale.value
        precondition(!library.occurrences.contains { $0.calendarID == "a" }, "Disabled events must not return")
        await device.setSuspend(false)
        library.reset(); await library.discover()
        precondition(library.selected == ["b"], "Per-user choices survive reset")
        user = UUID(); await library.discover()
        precondition(library.selected.isEmpty && library.occurrences.isEmpty, "Other users start private and empty")
        user = originalUser; await library.discover()
        await device.configure([first], [recurring])
        await library.discover()
        precondition(library.selected.isEmpty, "Removed calendar identifiers are pruned")
        await library.setSelected(first, selected: true)
        await device.setFail(true); await library.refresh()
        precondition(library.activities[source.id] == .failed && library.errorMessage != nil)
        await device.setFail(false); await library.refresh()
        precondition(library.activities[source.id] == .completed && library.errorMessage == nil)
        for status: AppleCalendarAuthorization in [.denied, .restricted, .notDetermined, .unavailable] {
            await device.setStatus(status); await library.checkAuthorization()
            precondition(library.authorization == status && library.occurrences.isEmpty && library.calendars.isEmpty)
        }
        await device.setStatus(.authorized); await library.connect()
        let prompts = await device.accessRequests
        precondition(prompts == 1 && library.authorization == .authorized)
        await device.setSuspend(true)
        let logout = Task { await library.refresh() }
        while !(await device.waiting()) { await Task.yield() }
        user = nil; library.reset()
        await device.release(); await logout.value
        precondition(library.occurrences.isEmpty && library.activities.isEmpty)
        user = originalUser
        await device.setSuspend(false)
        await library.discover()
        let changed = Notification.Name("synthetic.calendar.changed")
        let foreground = Notification.Name("synthetic.calendar.foreground")
        let background = Notification.Name("synthetic.calendar.background")
        library.observe(changes: changed, foreground: foreground, background: background)
        await library.load(start: start, end: end)
        precondition(!library.occurrences.isEmpty)
        NotificationCenter.default.post(name: background, object: nil)
        try await Task.sleep(for: .milliseconds(100))
        precondition(library.occurrences.isEmpty, "Background evicts private snapshots")
        NotificationCenter.default.post(name: foreground, object: nil)
        try await Task.sleep(for: .milliseconds(400))
        precondition(!library.occurrences.isEmpty, "Foreground refresh works without a settings view")
        await device.configure([first, second], [work])
        NotificationCenter.default.post(name: changed, object: nil)
        try await Task.sleep(for: .milliseconds(400))
        precondition(library.calendars.count == 2 && library.occurrences.isEmpty, "Store changes rediscover and discard stale snapshots")
        await device.setStatus(.denied)
        NotificationCenter.default.post(name: changed, object: nil)
        try await Task.sleep(for: .milliseconds(400))
        precondition(library.authorization == .denied && library.occurrences.isEmpty)
        // iPad: concurrent calendar surfaces share a bounded containing range.
        await device.setStatus(.authorized)
        await device.configure([first, second], [recurring, recurring, moved, allDay, work])
        await library.discover()
        await library.setSelected(first, selected: true)
        await library.setSelected(second, selected: true)
        precondition(Set(library.occurrences.map(\.id)).count == library.occurrences.count,
                     "Repeated provider-local occurrences are deduplicated")
        let wideEnd = calendar.date(byAdding: .day, value: 90, to: start)!
        await library.load(start: start, end: wideEnd)
        let wideFetchCount = await device.fetches.count
        await library.load(start: start, end: end)
        let narrowFetchCount = await device.fetches.count
        precondition(wideFetchCount == narrowFetchCount, "Today/agenda reuses the dashboard containing range")
        let overBoundEnd = start.addingTimeInterval(401 * 86400)
        await library.load(start: start, end: overBoundEnd)
        let boundedFetchCount = await device.fetches.count
        precondition(boundedFetchCount == narrowFetchCount, "Unbounded ranges rejected")

        let homeA = UUID(), homeB = UUID()
        library.configure(user: user, home: homeA)
        await Task.yield()
        await library.load(start: start, end: end)
        precondition(library.isConfigured(for: homeA))
        await library.discover()
        let projected = library.replacingAppleEvents(in: [], homeID: homeA, start: start, end: end, calendar: calendar)
        precondition(projected.count == 4 && projected.allSatisfy { $0.isAppleEvent && $0.isExternalEvent })
        precondition(projected.first(where: { $0.appleOccurrence == allDay })?.endsAt == end,
                     "Apple projection preserves DST/exclusive all-day interval")
        let wrongHome = library.replacingAppleEvents(in: projected, homeID: homeB, start: start, end: end, calendar: calendar)
        precondition(wrongHome.isEmpty, "A cached projection cannot cross a Home boundary")
        let google = GoogleCalendarOccurrence(source_id: UUID(), occurrence_key: "same-title-time", source_label: "Google",
            read_only: true, is_all_day: false, starts_at: nil, ends_at: nil, start_date: nil, end_date: nil,
            timezone: "America/Los_Angeles", title: "Synthetic", description: nil, location: nil,
            html_link: nil, details_redacted: false)
        let googleEvent = CalendarEvent(google: google, homeID: homeA, interval: DateInterval(start: start, end: end))
        let merged = library.replacingAppleEvents(in: [googleEvent] + projected, homeID: homeA,
            start: start, end: end, calendar: calendar)
        precondition(merged.count == 5 && Set(merged.map(\.id)).count == 5,
                     "Same title/time across providers is preserved, Apple projections are not double counted")
        await library.setSelected(first, selected: false)
        let deselected = library.replacingAppleEvents(in: merged, homeID: homeA, start: start, end: end, calendar: calendar)
        precondition(deselected.count == 2 && deselected.contains(where: \.isGoogleEvent),
                     "Deselection immediately strips old Apple snapshots and preserves Google")
        await library.setSelected(first, selected: true)
        await device.setSuspend(true)
        let oldHomeFetch = Task { await library.refresh(sourceID: source.id) }
        while !(await device.waiting()) { await Task.yield() }
        await device.setSuspend(false)
        library.configure(user: user, home: homeB)
        precondition(library.occurrences.isEmpty && !library.isConfigured(for: homeA), "Home switch immediately evicts events")
        await device.release([event("stale-home-event")]); await oldHomeFetch.value
        precondition(!library.occurrences.contains { $0.occurrenceID == "stale-home-event" },
                     "Home switch rejects an older in-flight snapshot")
        await library.discover()
        await device.setSuspend(true)
        let coalesced = Task { await library.refresh(sourceID: source.id) }
        while !(await device.waiting()) { await Task.yield() }
        let pendingCount = await device.fetches.count
        precondition(library.isLoading && library.activities[source.id] == .loading && !library.canRefresh(source.id),
                     "Source activity tracks the real pending EventKit read")
        await library.refresh(sourceID: source.id)
        let coalescedCount = await device.fetches.count
        precondition(pendingCount == coalescedCount, "Repeated refresh does not start a second read")
        await device.release(); await coalesced.value
        await device.setSuspend(false)
        precondition(!library.isLoading && library.activities[source.id] == .completed,
                     "Completion stops pending progress")
        let captured = library.replacingAppleEvents(in: [], homeID: homeB, start: start, end: end, calendar: calendar)
        library.configure(user: nil, home: nil)
        // This fixture uses an injected current-user provider, as the iPhone does.
        user = nil; library.reset()
        precondition(library.replacingAppleEvents(in: captured, homeID: homeB, start: start, end: end, calendar: calendar).isEmpty,
                     "Logout removes even captured view-model projections")
        precondition(defaults.dictionaryRepresentation().filter { $0.key.hasPrefix("homey.appleCalendar.") }
            .allSatisfy { $0.value is [String] }, "Only selected identifiers may be persisted")
        await menuChecks()
        print("PASS: iPad bounded concurrent ranges, source-local deduplication, read-only projection, cross-provider identity, immediate removal, Home-switch stale fetch and logout projection guards")
        print("PASS: Apple discovery, permission states, private selection, scoped persistence, immediate fetch/removal, stale result guards, cache reuse, per-source refresh, recurrence identities, exclusive all-day/DST, retry, logout and notification/foreground/background lifecycle")
    }
    @MainActor static func menuChecks() async {
        let device = DeviceCalendars()
        let suite = "homey.apple.menu.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var user: UUID? = UUID()
        let source = AppleCalendarSource(id: "icloud", title: "iCloud")
        let other = AppleCalendarSource(id: "work", title: "Work")
        let a = AppleDeviceCalendar(id: "a", source: source, title: "Shared")
        let b = AppleDeviceCalendar(id: "b", source: source, title: "Shared")
        let c = AppleDeviceCalendar(id: "c", source: other, title: "Office")
        let disabled = AppleDeviceCalendar(id: "off", source: other, title: "Disabled")
        func occurrence(_ id: String) -> AppleCalendarOccurrence {
            .init(calendarID: id, occurrenceID: "event", sourceLabel: "Fixture", title: "Synthetic",
                  startsAt: .now, endsAt: .now.addingTimeInterval(3600), isAllDay: false,
                  startDay: nil, endDay: nil, timezone: "UTC", location: nil, notes: nil)
        }
        let values = [occurrence("a"), occurrence("b"), occurrence("c"), occurrence("off")]
        await device.configure([a, b, c, disabled], values)
        let model = AppleCalendarLibrary(reader: device, defaults: defaults, currentUserID: { user })
        await model.discover(refreshEvents: false)
        precondition(model.enabledCalendars.isEmpty, "Discovered calendars are not enabled menu rows")
        await model.setSelected(a, selected: true)
        precondition(model.enabledCalendars.map(\.id) == ["a"] && model.menuSubtitle(for: a) == nil,
                     "One enabled calendar uses its name without an unnecessary subtitle")
        let firstFetch = await device.fetches.last
        precondition(firstFetch == ["a"], "Selection automatically loads only that calendar")
        await model.setSelected(b, selected: true)
        await model.setSelected(c, selected: true)
        precondition(Set(model.enabledCalendars.map(\.id)) == ["a", "b", "c"],
                     "Individual selected calendars under one/multiple sources all appear, disabled calendars stay hidden")
        precondition(model.menuSubtitle(for: a) != model.menuSubtitle(for: b) && model.menuSubtitle(for: c) == nil,
                     "Duplicate names get distinguishing source subtitles only when needed")
        let before = await device.fetches.count
        let completed = model.calendarCompletedAt
        await model.discover(refreshEvents: false)
        let reopened = await device.fetches.count
        precondition(before == reopened && model.calendarCompletedAt == completed,
                     "Menu metadata refresh preserves activity and does not refetch all enabled calendars")
        await model.refresh(calendarID: "a")
        let exact = await device.fetches.last
        precondition(exact == ["a"] && Set(model.occurrences.map(\.calendarID)) == ["a", "b", "c"],
                     "Per-calendar refresh preserves siblings in the same source and other sources")
        let disabledCount = await device.fetches.count
        await model.refresh(calendarID: "off")
        let disabledAfter = await device.fetches.count
        precondition(disabledAfter == disabledCount, "Disabled calendar cannot trigger a read")
        await device.setSuspend(true)
        let refreshA = Task { await model.refresh(calendarID: "a") }
        while !(await device.waiting()) { await Task.yield() }
        precondition(model.calendarActivities["a"] == .loading && model.calendarActivities["b"] == .completed,
                     "Only the exact calendar's row animates")
        precondition(!model.canRefresh(calendarID: "a") && model.canRefresh(calendarID: "b"),
                     "One pending calendar does not disable a selected sibling")
        let pending = await device.fetches.count
        await model.refresh(calendarID: "a")
        let duplicate = await device.fetches.count
        precondition(pending == duplicate, "Duplicate calendar refresh coalesced")
        await model.setSelected(a, selected: false)
        precondition(!model.enabledCalendars.contains { $0.id == "a" } && !model.occurrences.contains { $0.calendarID == "a" })
        await device.release(values); await refreshA.value
        precondition(!model.occurrences.contains { $0.calendarID == "a" }, "Stale deselected reply cannot reinsert a calendar")
        await device.setSuspend(false)
        await device.setFail(true)
        await model.refresh(calendarID: "b")
        precondition(model.calendarActivities["b"] == .failed && model.calendarActivities["c"] == .completed,
                     "Failure status is isolated to the requested calendar")
        await device.setFail(false); await model.refresh(calendarID: "b")
        precondition(model.calendarActivities["b"] == .completed)
        await device.configure([c, disabled], values)
        await model.discover(refreshEvents: false)
        precondition(model.enabledCalendars.map(\.id) == ["c"] && !model.selected.contains("b"),
                     "Removed identifiers are pruned; newly discovered/disabled calendars remain off")
        await device.setStatus(.denied); await model.checkAuthorization()
        precondition(model.enabledCalendars.isEmpty && model.calendarActivities.isEmpty,
                     "Permission revocation removes all menu rows and activity")
        await device.setStatus(.authorized)
        user = UUID(); await model.discover(refreshEvents: false)
        precondition(model.enabledCalendars.isEmpty && model.selected.isEmpty, "Another user cannot inherit local menu selection")
        user = nil; model.reset()
        precondition(model.enabledCalendars.isEmpty)
        print("PASS: Apple selected-only individual menu rows, duplicate names, exact-calendar reads, sibling preservation, independent activity, menu reopening, deselection races, removal/revocation and user/logout isolation")
    }

}
