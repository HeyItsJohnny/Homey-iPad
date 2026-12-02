import Foundation

@MainActor final class CalendarFixtureBackend: GoogleCalendarBackend {
    let connection = UUID(), otherConnection = UUID(), sourceID = UUID(), otherSourceID = UUID()
    let extraSourceID = UUID()
    var includeExtraCalendar = false, extraSelected = false
    var metadataSelected: Bool?
    var primaryConnected = true, otherConnected = true
    let attempt = UUID(), proof = String(repeating: "p", count: 43)
    var selected = false, otherSelected = true
    var published: Date?, lease = false, cooldown: Date?, errorCode: String?
    var begins = 0, completes = 0, discoveries = 0, selections = 0
    var syncCalls: [(UUID, UUID)] = [], requestedUsers: [UUID] = []
    var syncFails = false, selectFails = false, queueOnly = false, accountsFail = false
    var onSelect: (() -> Void)?, onEvents: (() -> Void)?
    var slowSync = false, pauseEvents = false
    var eventPages: [GoogleCalendarEventPage] = []
    var eventRequests = 0, snapshots: [String?] = [], cursors: [GoogleCalendarCursor?] = []
    var snapshotFailure = false
    var authorizationURL: URL {
        var parts = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        parts.queryItems = ["client_id": "fixture.apps.googleusercontent.com", "redirect_uri": "https://czddjigvnliclcjyxqoc.supabase.co/functions/v1/homey-google-calendar-oauth/callback", "response_type": "code", "response_mode": "form_post", "scope": "openid email https://www.googleapis.com/auth/calendar.calendarlist.readonly https://www.googleapis.com/auth/calendar.events.readonly", "access_type": "offline", "code_challenge_method": "S256", "state": String(repeating: "s", count: 43), "nonce": String(repeating: "n", count: 43), "code_challenge": String(repeating: "c", count: 43)].map { URLQueryItem(name: $0.key, value: $0.value) }
        return parts.url!
    }
    func begin(user: UUID) async throws -> GoogleCalendarBegin {
        begins += 1; requestedUsers.append(user)
        return GoogleCalendarBegin(attempt_id: attempt, authorization_url: authorizationURL, completion_proof: proof)
    }
    func complete(attempt: UUID, proof: String, user: UUID) async throws -> GoogleCalendarCompletion {
        precondition(attempt == self.attempt && proof == self.proof)
        completes += 1; requestedUsers.append(user)
        return GoogleCalendarCompletion(connection_id: connection, status: "connected", selected_calendars: 0, sharing: "private")
    }
    func accounts(user: UUID) async throws -> [GoogleCalendarAccount] {
        if accountsFail { throw GoogleCalendarError.unavailable }
        return [GoogleCalendarAccount(connection_id: connection, account_email: "one@example.test", status: primaryConnected ? "active" : "disconnected"),
                GoogleCalendarAccount(connection_id: otherConnection, account_email: "two@example.test", status: otherConnected ? "active" : "disconnected")]
    }
    func source(_ other: Bool = false) -> GoogleCalendarSource {
        GoogleCalendarSource(source_id: other ? otherSourceID : sourceID, summary: "Fixture calendar", timezone: "America/Los_Angeles", access_role: "reader", selected: other ? otherSelected : (metadataSelected ?? selected), status: "available", shared_home_ids: [])
    }
    func sources(connection: UUID, discover: Bool, user: UUID) async throws -> [GoogleCalendarSource] {
        if discover { discoveries += 1 }
        var result = [source(connection == otherConnection)]
        if includeExtraCalendar && connection == self.connection {
            result.append(GoogleCalendarSource(source_id: extraSourceID, summary: "Fixture calendar", timezone: "UTC",
                access_role: "reader", selected: extraSelected, status: "available", shared_home_ids: []))
        }
        return result
    }
    func state(_ other: Bool = false) -> GoogleCalendarSyncStatus {
        GoogleCalendarSyncStatus(source_id: other ? otherSourceID : sourceID, selected: other ? otherSelected : selected,
            connection_status: (other ? otherConnected : primaryConnected) ? "active" : "disconnected", source_status: "available", syncing: lease,
            last_success_at: published?.ISO8601Format(), next_attempt_at: cooldown?.ISO8601Format(), error_code: errorCode,
            projection_visible: published != nil, sync_state: lease ? "syncing" : (published == nil ? "loading" : "fresh"), is_stale: published == nil)
    }
    func statuses(connection: UUID, user: UUID) async throws -> [GoogleCalendarSyncStatus] {
        var result = [state(connection == otherConnection)]
        if includeExtraCalendar && connection == self.connection {
            result.append(GoogleCalendarSyncStatus(source_id: extraSourceID, selected: extraSelected,
                connection_status: primaryConnected ? "active" : "disconnected", source_status: "available", syncing: lease,
                last_success_at: published?.ISO8601Format(), next_attempt_at: cooldown?.ISO8601Format(), error_code: errorCode,
                projection_visible: published != nil, sync_state: "fresh", is_stale: false))
        }
        return result
    }
    func select(source: UUID, selected: Bool, user: UUID) async throws {
        selections += 1; onSelect?()
        if selectFails { throw GoogleCalendarError.unavailable }
        if source == sourceID { self.selected = selected }
        else if source == extraSourceID { extraSelected = selected }
        else { otherSelected = selected }
    }
    func sync(connection: UUID, source: UUID, user: UUID) async throws -> GoogleCalendarSyncResult {
        syncCalls.append((connection, source))
        if slowSync { try await Task.sleep(for: .milliseconds(40)) }
        if syncFails { throw GoogleCalendarError.unavailable }
        if !queueOnly { published = (published ?? Date()).addingTimeInterval(2) }
        return GoogleCalendarSyncResult(source_id: source, status: queueOnly ? "already_syncing_or_not_due" : "synchronized")
    }
    func disconnect(connection: UUID, user: UUID) async throws { selected = false }
    func events(home: UUID, start: Date, end: Date, cursor: GoogleCalendarCursor?, snapshot: String?, user: UUID) async throws -> GoogleCalendarEventPage {
        eventRequests += 1; snapshots.append(snapshot); cursors.append(cursor); onEvents?()
        if pauseEvents { try await Task.sleep(for: .milliseconds(30)) }
        if snapshotFailure { snapshotFailure = false; throw GoogleCalendarError.snapshotChanged }
        return eventPages.isEmpty ? GoogleCalendarEventPage(snapshot_token: "empty", has_more: false, next_cursor: nil, items: []) : eventPages.removeFirst()
    }
}
@MainActor final class CalendarFixtureBrowser: GoogleCalendarConsentBrowser {
    var continuation: CheckedContinuation<URL, Error>?
    var opened = 0
    func authenticate(_ url: URL) async throws -> URL {
        opened += 1
        return try await withCheckedThrowingContinuation { continuation = $0 }
    }
    func resume(with url: URL) { let next = continuation; continuation = nil; next?.resume(returning: url) }
    func cancel() { let next = continuation; continuation = nil; next?.resume(throwing: CancellationError()) }
}

@main struct GoogleCalendarOAuthChecks {
    @MainActor static func until(_ predicate: () -> Bool) async {
        for _ in 0..<2000 { if predicate() { return }; try? await Task.sleep(for: .milliseconds(1)) }
        precondition(predicate(), "Asynchronous fixture timed out")
    }
    @MainActor static func main() async throws {
        let user = UUID(), home = UUID(), backend = CalendarFixtureBackend(), browser = CalendarFixtureBrowser()
        let oauth = GoogleCalendarOAuthCoordinator(backend: backend, browser: browser)
        oauth.setAuthenticatedUser(user)
        let callback = URL(string: "homeyipad://calendar/google/callback?attempt_id=\(backend.attempt.uuidString)")!
        precondition(GoogleCalendarOAuth.attemptID(from: callback) == backend.attempt)
        for raw in [callback.absoluteString + "&attempt_id=x", callback.absoluteString + "#token", callback.absoluteString + "&code=x", "homey://calendar/google/callback?attempt_id=\(backend.attempt)", "homeyipad://calendar:42/google/callback?attempt_id=\(backend.attempt)", "homeyipad://calendar/google/%63allback?attempt_id=\(backend.attempt)"] {
            precondition(GoogleCalendarOAuth.attemptID(from: URL(string: raw)!) == nil)
        }
        oauth.handle(callback, authenticatedUser: { user }); precondition(backend.completes == 0)
        oauth.connect(); oauth.connect()
        await until { browser.opened == 1 }
        oauth.handle(callback, authenticatedUser: { UUID() }); precondition(backend.completes == 0)
        oauth.handle(callback, authenticatedUser: { user }); oauth.handle(callback, authenticatedUser: { user })
        await until { oauth.state == .confirmed }
        precondition(backend.begins == 1 && backend.completes == 1)
        oauth.handle(callback, authenticatedUser: { user }); precondition(backend.completes == 1)
        oauth.connect(); await until { browser.opened == 2 }; oauth.cancel()
        await until { oauth.state == .cancelled }; precondition(backend.completes == 1)
        oauth.connect(); await until { browser.opened == 3 }; oauth.setAuthenticatedUser(UUID())
        oauth.handle(callback, authenticatedUser: { user }); precondition(backend.completes == 1 && oauth.state == .idle)
        let validURL = try backend.beginResponse().validatedURL()
        precondition(validURL.host == "accounts.google.com")
        let invalid = GoogleCalendarBegin(attempt_id: backend.attempt, authorization_url: URL(string: "https://evil.example.test/oauth")!, completion_proof: backend.proof)
        do { _ = try invalid.validatedURL(); preconditionFailure("Unsafe authorization URL accepted") } catch {}
        var date = Date()
        let expiryBrowser = CalendarFixtureBrowser()
        let expires = GoogleCalendarOAuthCoordinator(backend: backend, browser: expiryBrowser, now: { date })
        expires.setAuthenticatedUser(user); expires.connect(); await until { expiryBrowser.opened == 1 }
        date = date.addingTimeInterval(301); expiryBrowser.resume(with: callback)
        await until { !expires.isBusy }; precondition(backend.completes == 1)

        let store = GoogleCalendarStore(backend: backend)
        store.configure(user: user, home: home); store.setForeground(false)
        await until { store.hasLoaded && !store.isRefreshing }
        precondition(store.accounts.count == 2 && store.accounts[0].heading == "one@example.test")
        precondition(GoogleCalendarAccount(connection_id: UUID(), account_email: " ", status: "active").heading == "Google Calendar")
        await store.refresh(discover: true); precondition(backend.discoveries == 2)
        store.select(backend.source(), connection: backend.connection, selected: true)
        await until { store.activities[backend.sourceID] == .completed }
        precondition(backend.selected && backend.selections == 1 && backend.syncCalls.count == 1)
        precondition(store.sources[backend.connection]![0].shared_home_ids.isEmpty)
        backend.slowSync = true
        store.sync(connection: backend.otherConnection); store.sync(connection: backend.otherConnection)
        await until { backend.syncCalls.count == 2 }
        precondition(backend.syncCalls[1].0 == backend.otherConnection && backend.syncCalls[1].1 == backend.otherSourceID)
        await until { store.activities[backend.otherSourceID] == .completed }
        store.select(backend.source(), connection: backend.connection, selected: false)
        await until { !store.isSaving(backend.sourceID) && !store.sources[backend.connection]![0].selected }
        backend.syncFails = true
        store.select(backend.source(), connection: backend.connection, selected: true)
        await until { store.activities[backend.sourceID] == .failed }
        precondition(store.sources[backend.connection]![0].selected)
        await store.observeStatuses(); precondition(store.activities[backend.sourceID] == .failed)
        backend.syncFails = false
        store.retry(source: backend.sourceID, connection: backend.connection)
        await until { store.activities[backend.sourceID] == .completed }
        backend.cooldown = .now.addingTimeInterval(120)
        await store.observeStatuses(); let before = backend.syncCalls.count
        store.sync(connection: backend.connection)
        try await Task.sleep(for: .milliseconds(10))
        precondition(backend.syncCalls.count == before && !store.canSync(connection: backend.connection))
        backend.cooldown = nil; backend.lease = true; await store.observeStatuses()
        precondition(store.accountActivity(backend.connection) == .syncing && !store.canSync(connection: backend.connection))
        backend.lease = false; backend.published = nil; backend.queueOnly = true
        await store.observeStatuses(); store.sync(connection: backend.connection)
        await until { backend.syncCalls.count == before + 1 }
        await until { store.activities[backend.sourceID] == .waiting }
        precondition(store.activities[backend.sourceID] != .completed)
        backend.published = .now.addingTimeInterval(2); await store.observeStatuses()
        precondition(store.activities[backend.sourceID] == .completed)

        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let occurrence = GoogleCalendarOccurrence(source_id: backend.sourceID, occurrence_key: "recurring/moved/1", source_label: "Fixture", read_only: true, is_all_day: true, starts_at: nil, ends_at: nil, start_date: "2026-10-31", end_date: "2026-11-02", timezone: "America/Los_Angeles", title: "Private title", description: "Private notes", location: "Private place", html_link: "https://calendar.google.com/calendar/event", details_redacted: true)
        let interval = occurrence.interval(calendar: calendar)!
        precondition(interval.duration == 49 * 3600)
        let display = CalendarEvent(google: occurrence, homeID: home, interval: interval)
        precondition(display.id.hasPrefix("google:") && display.title == "Busy" && display.notes == nil && display.location == nil && occurrence.safeLink == nil)
        let cursor = GoogleCalendarCursor(source_id: backend.sourceID, occurrence_key: occurrence.occurrence_key)
        backend.eventPages = [GoogleCalendarEventPage(snapshot_token: "v1", has_more: true, next_cursor: cursor, items: [occurrence]), GoogleCalendarEventPage(snapshot_token: "v1", has_more: false, next_cursor: nil, items: [occurrence])]
        let events = try await store.events(home: home, start: interval.start, end: interval.end)
        precondition(events.count == 1 && backend.snapshots.last! == "v1" && backend.cursors.last! == cursor)
        backend.snapshotFailure = true
        let requests = backend.eventRequests
        _ = try await store.events(home: home, start: interval.start, end: interval.end)
        precondition(backend.eventRequests == requests + 2)
        // An off toggle invalidates an already-started page, not just the next fetch.
        backend.pauseEvents = true
        let offRequest = backend.eventRequests
        let offFlight = Task { try await store.events(home: home, start: interval.start, end: interval.end) }
        await until { backend.eventRequests > offRequest }
        store.select(backend.source(), connection: backend.connection, selected: false)
        await until { !store.sources[backend.connection]![0].selected }
        do { _ = try await offFlight.value; preconditionFailure("Deselected in-flight events published") } catch is CancellationError {}
        backend.pauseEvents = false
        backend.eventPages = [GoogleCalendarEventPage(snapshot_token: "v2", has_more: false, next_cursor: nil, items: [occurrence])]
        let offEvents = try await store.events(home: home, start: interval.start, end: interval.end)
        precondition(offEvents.isEmpty)
        backend.selectFails = true
        store.select(backend.source(), connection: backend.connection, selected: true)
        await until { !store.isSaving(backend.sourceID) && store.activities[backend.sourceID] == .failed }
        precondition(!store.sources[backend.connection]![0].selected)
        backend.selectFails = false; backend.queueOnly = false
        store.select(backend.source(), connection: backend.connection, selected: true)
        await until { store.activities[backend.sourceID] == .completed }
        // Reject cursor loops instead of appending a partial/stale snapshot.
        let looping = GoogleCalendarEventPage(snapshot_token: "loop", has_more: true, next_cursor: cursor, items: [occurrence])
        backend.eventPages = [looping, looping]
        do { _ = try await store.events(home: home, start: interval.start, end: interval.end); preconditionFailure("Cursor loop accepted") }
        catch GoogleCalendarError.invalidResponse {}
        let timed = GoogleCalendarOccurrence(source_id: backend.otherSourceID, occurrence_key: "recurring/moved/1", source_label: "Fixture", read_only: true, is_all_day: false, starts_at: "2026-11-29T12:00:00Z", ends_at: "2026-11-29T12:00:00Z", start_date: nil, end_date: nil, timezone: "UTC", title: "Instant", description: nil, location: nil, html_link: nil, details_redacted: false)
        precondition(timed.id != occurrence.id && timed.interval(calendar: calendar)?.duration == 0)
        let nativeJSON = """
        {"event_id":"\(backend.sourceID)","home_id":"\(home)","title":"Native event","starts_at":0,"ends_at":3600,"is_all_day":false,"timezone":"UTC","created_at":0,"updated_at":0}
        """
        let native = try JSONDecoder().decode(CalendarEvent.self, from: Data(nativeJSON.utf8))
        precondition(!native.isGoogleEvent && native.id != display.id && native.title == "Native event")
        backend.pauseEvents = true
        let stale = Task { try await store.events(home: home, start: interval.start, end: interval.end) }
        await until { backend.pauseEvents && !store.isRefreshing }
        try await Task.sleep(for: .milliseconds(5))
        store.configure(user: user, home: UUID())
        do { _ = try await stale.value; preconditionFailure("Stale Home response published") } catch is CancellationError {}
        store.configure(user: nil, home: nil)
        precondition(store.accounts.isEmpty && store.sources.isEmpty && store.statuses.isEmpty)
        await menuChecks()
        print("PASS: OAuth consent/replay/cancellation/expiry/user ownership, existing/multiple accounts, discovery, private selection, automatic sync, deselection, scoped manual sync, duplicate taps, retry/cooldown/lease/queued publication, snapshot pagination/restart, Busy redaction, all-day DST, namespaced recurring identity, stale Home/user reset")
    }
    @MainActor static func menuChecks() async {
        let backend = CalendarFixtureBackend()
        backend.includeExtraCalendar = true; backend.selected = true; backend.otherSelected = false
        backend.published = Date.now.addingTimeInterval(-60)
        let user = UUID(), home = UUID()
        let store = GoogleCalendarStore(backend: backend)
        store.configure(user: user, home: home); store.setForeground(false)
        await until { store.hasLoaded && !store.isRefreshing }
        precondition(store.enabledCalendars.count == 1 && store.menuSubtitle(for: store.enabledCalendars[0]) == nil,
                     "One selected Google calendar appears without an account subtitle")
        backend.otherSelected = true; await store.observeStatuses()
        precondition(Set(store.enabledCalendars.map { $0.source.id }) == [backend.sourceID, backend.otherSourceID],
                     "Google menu uses selected calendars across connected accounts, not every discovered calendar")
        precondition(Set(store.enabledCalendars.map(\.id)).count == 2 && store.enabledCalendars.allSatisfy { $0.id.hasPrefix("google:") })
        precondition(store.enabledCalendars.allSatisfy { store.menuSubtitle(for: $0) != nil },
                     "Duplicate calendar names carry account subtitles")
        backend.extraSelected = true; await store.observeStatuses()
        precondition(store.enabledCalendars.count == 3 && store.sources[backend.connection]?.last?.selected == true,
                     "Authoritative source-status selection updates Settings and menu together")
        backend.slowSync = true
        store.sync(source: backend.sourceID, connection: backend.connection)
        store.sync(source: backend.sourceID, connection: backend.connection)
        await until { backend.syncCalls.count == 1 }
        precondition(backend.syncCalls[0].0 == backend.connection && backend.syncCalls[0].1 == backend.sourceID,
                     "Per-calendar sync sends the exact connection/source pair only once")
        precondition(store.sourceActivity(backend.sourceID).pending && !store.sourceActivity(backend.extraSourceID).pending,
                     "A sibling selected calendar never inherits the requested calendar's animation")
        precondition(!store.canSync(source: backend.sourceID, connection: backend.connection)
                     && store.canSync(source: backend.extraSourceID, connection: backend.connection),
                     "Pending manual sync suppresses duplicate taps without blocking another calendar")
        await until { store.activities[backend.sourceID] == .completed && store.canSync(source: backend.sourceID, connection: backend.connection) }
        let completion = store.completionDate(for: backend.sourceID)
        await store.refreshConnectionStatus()
        precondition(backend.syncCalls.count == 1 && store.completionDate(for: backend.sourceID) == completion,
                     "Reopening/refreshing menu metadata does not restart synchronization or completion timing")
        backend.cooldown = .now.addingTimeInterval(120); await store.observeStatuses()
        store.sync(source: backend.sourceID, connection: backend.connection)
        precondition(!store.canSync(source: backend.sourceID, connection: backend.connection) && backend.syncCalls.count == 1,
                     "Exact-source action respects backend cooldown")
        backend.cooldown = nil; backend.lease = true; await store.observeStatuses()
        store.sync(source: backend.sourceID, connection: backend.connection)
        precondition(backend.syncCalls.count == 1 && store.sourceActivity(backend.sourceID) == .syncing,
                     "Backend lease/activity remain authoritative")
        backend.lease = false; backend.extraSelected = false; await store.observeStatuses()
        precondition(!store.enabledCalendars.contains { $0.source.id == backend.extraSourceID }, "Deselect removes menu row immediately after status publication")
        store.sync(source: backend.extraSourceID, connection: backend.connection)
        store.sync(source: backend.otherSourceID, connection: backend.connection)
        precondition(backend.syncCalls.count == 1, "Disabled sources and wrong connection/source pairs cannot synchronize")
        backend.metadataSelected = true; backend.selected = false
        await store.refresh(discover: false)
        precondition(store.sources[backend.connection]?.first?.selected == false
                     && !store.enabledCalendars.contains { $0.source.id == backend.sourceID },
                     "Latest backend selected status overrides stale metadata for both Settings and menu")
        backend.otherConnected = false; await store.observeStatuses()
        precondition(store.enabledCalendars.isEmpty, "Disconnected calendars and empty selections produce no menu rows")
        store.configure(user: user, home: UUID())
        precondition(store.enabledCalendars.isEmpty, "Home switch clears old menu rows synchronously")
        await until { store.hasLoaded && !store.isRefreshing }
        store.configure(user: UUID(), home: home)
        precondition(store.enabledCalendars.isEmpty, "Account switch cannot expose the previous user's menu state")
        store.configure(user: nil, home: nil)
        precondition(store.enabledCalendars.isEmpty)
        print("PASS: Google selected-only per-calendar menu, multi-account/name scoping, exact-source sync, independent activity, cooldown/leases, authoritative selection reconciliation and menu/Home/user/logout lifecycle")
    }

}
extension CalendarFixtureBackend {
    func beginResponse() -> GoogleCalendarBegin { GoogleCalendarBegin(attempt_id: attempt, authorization_url: authorizationURL, completion_proof: proof) }
}
