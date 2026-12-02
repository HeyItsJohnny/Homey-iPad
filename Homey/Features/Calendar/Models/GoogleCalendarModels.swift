import Foundation

// Deployed Homey contracts, deliberately independent of native Google Sign-In.
nonisolated struct GoogleCalendarAccount: Decodable, Identifiable, Sendable {
    let connection_id: UUID
    let account_email: String?
    let status: String
    var id: UUID { connection_id }
    var heading: String {
        let email = account_email?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return email.isEmpty ? "Google Calendar" : email
    }
    var connected: Bool { status == "active" }
    var statusLabel: String {
        switch status {
        case "active": "Connected"
        case "reauthorization_required": "Reconnect Required"
        case "disconnecting": "Disconnecting"
        case "disconnected": "Not Connected"
        default: "Pending"
        }
    }
}

nonisolated struct GoogleCalendarSource: Decodable, Identifiable, Sendable {
    let source_id: UUID
    let summary: String?
    let timezone: String
    let access_role: String
    var selected: Bool
    let status: String
    let shared_home_ids: [UUID]
    var id: UUID { source_id }
    var title: String { summary.flatMap { $0.isEmpty ? nil : $0 } ?? "Untitled calendar" }
    var available: Bool { status == "available" && ["owner", "writer", "writerWithoutPrivateAccess", "reader"].contains(access_role) }
}

/// A menu projection of the existing backend-owned selection, not another selection store.
nonisolated struct GoogleCalendarMenuCalendar: Identifiable, Sendable {
    let connectionID: UUID
    let accountHeading: String
    let source: GoogleCalendarSource
    var id: String { "google:\(connectionID.uuidString):\(source.id.uuidString)" }
}

nonisolated struct GoogleCalendarSyncStatus: Decodable, Sendable {
    let source_id: UUID
    let selected: Bool
    let connection_status: String
    let source_status: String
    let syncing: Bool
    let last_success_at: String?
    let next_attempt_at: String?
    let error_code: String?
    let projection_visible: Bool
    let sync_state: String
    let is_stale: Bool
    var successDate: Date? { last_success_at.flatMap(GoogleCalendarDates.instant) }
    func eligible(at date: Date) -> Bool {
        selected && connection_status == "active" && source_status == "available" && !syncing
            && (next_attempt_at == nil || next_attempt_at.flatMap(GoogleCalendarDates.instant).map { $0 <= date } == true)
    }
    var activity: GoogleCalendarActivity {
        if !selected { return .idle }
        if syncing { return .syncing }
        if connection_status != "active" || source_status != "available" || error_code != nil { return .failed }
        if !eligible(at: .now) { return .cooldown }
        if projection_visible && successDate != nil && !is_stale { return .completed }
        return .waiting
    }
}

nonisolated enum ExternalCalendarActivity: String, Equatable, Sendable {
    case idle = "Ready", saving = "Saving", waiting = "Waiting", syncing = "Syncing"
    case completed = "Completed", failed = "Sync Failed", cooldown = "Waiting for Cooldown", unknown = "Refresh Sync Status"
    var pending: Bool { self == .saving || self == .waiting || self == .syncing }
}

typealias GoogleCalendarActivity = ExternalCalendarActivity

nonisolated struct GoogleCalendarSyncResult: Decodable, Sendable { let source_id: UUID?; let status: String }
nonisolated struct GoogleCalendarCursor: Codable, Hashable, Sendable { let source_id: UUID; let occurrence_key: String }
nonisolated struct GoogleCalendarEventPage: Decodable, Sendable {
    let snapshot_token: String
    let has_more: Bool
    let next_cursor: GoogleCalendarCursor?
    let items: [GoogleCalendarOccurrence]
}

nonisolated struct GoogleCalendarOccurrence: Codable, Hashable, Identifiable, Sendable {
    let source_id: UUID
    let occurrence_key: String
    let source_label: String
    let read_only: Bool
    let is_all_day: Bool
    let starts_at: String?
    let ends_at: String?
    let start_date: String?
    let end_date: String?
    let timezone: String
    let title: String
    let description: String?
    let location: String?
    let html_link: String?
    let details_redacted: Bool
    var id: String { "google:\(source_id.uuidString.lowercased()):\(occurrence_key)" }
    var displayTitle: String { details_redacted ? "Busy" : title }
    func interval(calendar: Calendar) -> DateInterval? {
        let start = is_all_day ? start_date.flatMap { GoogleCalendarDates.day($0, calendar: calendar) } : starts_at.flatMap(GoogleCalendarDates.instant)
        let end = is_all_day ? end_date.flatMap { GoogleCalendarDates.day($0, calendar: calendar) } : ends_at.flatMap(GoogleCalendarDates.instant)
        guard read_only, let start, let end, end >= start, !is_all_day || end > start else { return nil }
        return DateInterval(start: start, end: end)
    }
    var safeLink: URL? {
        guard !details_redacted, let html_link, let url = URL(string: html_link),
              url.scheme == "https", ["calendar.google.com", "www.google.com"].contains(url.host ?? ""),
              url.user == nil, url.password == nil, url.port == nil else { return nil }
        return url
    }
}

nonisolated enum GoogleCalendarDates {
    static func instant(_ value: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: value) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: value)
    }
    static func day(_ value: String, calendar: Calendar) -> Date? {
        let formatter = DateFormatter()
        formatter.calendar = calendar; formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        guard let date = formatter.date(from: value), formatter.string(from: date) == value else { return nil }
        return date
    }
}

nonisolated enum GoogleCalendarError: Error, LocalizedError {
    case authentication, invalidResponse, unavailable, snapshotChanged, cancelled, expired
    var errorDescription: String? {
        switch self {
        case .authentication: "Your Homey session is unavailable. Sign in and try again."
        case .invalidResponse: "Google Calendar couldn't be verified. Refresh and try again."
        case .snapshotChanged: "Calendars changed while loading. Please retry."
        case .cancelled: "Google Calendar setup was cancelled."
        case .expired: "Google Calendar setup expired. Start again."
        case .unavailable: "Google Calendar is unavailable. Check your connection and retry."
        }
    }
}

@MainActor protocol GoogleCalendarBackend {
    func begin(user: UUID) async throws -> GoogleCalendarBegin
    func complete(attempt: UUID, proof: String, user: UUID) async throws -> GoogleCalendarCompletion
    func accounts(user: UUID) async throws -> [GoogleCalendarAccount]
    func sources(connection: UUID, discover: Bool, user: UUID) async throws -> [GoogleCalendarSource]
    func statuses(connection: UUID, user: UUID) async throws -> [GoogleCalendarSyncStatus]
    func select(source: UUID, selected: Bool, user: UUID) async throws
    func sync(connection: UUID, source: UUID, user: UUID) async throws -> GoogleCalendarSyncResult
    func disconnect(connection: UUID, user: UUID) async throws
    func events(home: UUID, start: Date, end: Date, cursor: GoogleCalendarCursor?, snapshot: String?, user: UUID) async throws -> GoogleCalendarEventPage
}
