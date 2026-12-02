import EventKit
import Foundation

/// Owns EventKit objects on one executor. Only immutable snapshots leave this adapter.
actor AppleCalendarEventKit: AppleCalendarReading {
    private var store: EKEventStore?
    private func eventStore() -> EKEventStore {
        if let store { return store }
        let value = EKEventStore(); store = value; return value
    }
    func authorization() -> AppleCalendarAuthorization {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .authorized
        case .notDetermined: .notDetermined
        case .denied, .writeOnly: .denied
        case .restricted: .restricted
        @unknown default: .unavailable
        }
    }
    func requestAccess() async throws -> Bool {
        let granted = try await eventStore().requestFullAccessToEvents()
        store?.reset()
        return granted
    }
    func calendars() throws -> [AppleDeviceCalendar] {
        guard authorization() == .authorized else { throw CocoaError(.fileReadNoPermission) }
        let store = eventStore()
        store.reset()
        return store.calendars(for: .event).map {
            AppleDeviceCalendar(id: $0.calendarIdentifier,
                source: AppleCalendarSource(id: $0.source.sourceIdentifier, title: $0.source.title), title: $0.title)
        }.sorted { ($0.source.title, $0.title, $0.id) < ($1.source.title, $1.title, $1.id) }
    }
    func events(calendarIDs: Set<String>, start: Date, end: Date) throws -> [AppleCalendarOccurrence] {
        guard authorization() == .authorized else { throw CocoaError(.fileReadNoPermission) }
        guard end > start, end.timeIntervalSince(start) <= 400 * 86400 else { throw CocoaError(.fileReadCorruptFile) }
        let store = eventStore()
        let calendars = store.calendars(for: .event).filter { calendarIDs.contains($0.calendarIdentifier) }
        guard !calendars.isEmpty else { return [] } // nil calendars would fetch everything.
        let predicate = store.predicateForEvents(withStart: start.addingTimeInterval(-172800), end: end.addingTimeInterval(172800), calendars: calendars)
        var seen = Set<String>()
        return store.events(matching: predicate).compactMap { event in
            guard event.status != .canceled, let begin = event.startDate, let finish = event.endDate,
                  finish >= begin, let calendar = event.calendar else { return nil }
            var dateCalendar = Calendar(identifier: .gregorian)
            dateCalendar.timeZone = event.timeZone ?? .current
            let occurrence = event.occurrenceDate ?? begin
            let result = AppleCalendarOccurrence(calendarID: calendar.calendarIdentifier,
                occurrenceID: "\(event.calendarItemIdentifier):\(occurrence.timeIntervalSinceReferenceDate)",
                sourceLabel: "\(calendar.source.title) · \(calendar.title)",
                title: event.title?.isEmpty == false ? event.title : "Untitled event",
                startsAt: begin, endsAt: finish, isAllDay: event.isAllDay,
                startDay: event.isAllDay ? dateCalendar.dateComponents([.year, .month, .day], from: begin) : nil,
                endDay: event.isAllDay ? dateCalendar.dateComponents([.year, .month, .day], from: finish) : nil,
                timezone: event.timeZone?.identifier ?? "Floating / device timezone",
                location: event.location, notes: event.notes)
            return seen.insert(result.id).inserted ? result : nil
        }
    }
}
