import Foundation

extension AppleCalendarLibrary {
    static let shared = AppleCalendarLibrary(reader: AppleCalendarEventKit())

    func loadForDisplay(homeID: UUID, start: Date, end: Date) async {
        guard isConfigured(for: homeID) else { return }
        await load(start: start, end: end)
    }

    /// Re-project at publication time so a selection/account change during an
    /// unrelated Homey request can never put an old private snapshot back onscreen.
    func replacingAppleEvents(in events: [CalendarEvent], homeID: UUID?,
                              start: Date, end: Date, calendar: Calendar) -> [CalendarEvent] {
        var result = events.filter { !$0.isAppleEvent }
        guard let homeID, isConfigured(for: homeID), authorization == .authorized else { return result }
        result += occurrences.compactMap { occurrence in
            guard selected.contains(occurrence.calendarID), let interval = occurrence.interval(calendar: calendar),
                  interval.start < end,
                  interval.end > start || (interval.duration == 0 && interval.start >= start) else { return nil }
            return CalendarEvent(apple: occurrence, homeID: homeID, interval: interval)
        }
        return result.sortedForCalendarDisplay()
    }
}
