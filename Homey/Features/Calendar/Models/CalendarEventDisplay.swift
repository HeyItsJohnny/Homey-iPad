import Foundation

extension CalendarEvent {
    func overlapsDay(_ day: Date, calendar: Calendar) -> Bool {
        let startOfDay = calendar.startOfDay(for: day)
        guard let startOfNextDay = calendar.date(byAdding: .day, value: 1, to: startOfDay) else {
            return false
        }

        return occurrenceStartsAt < startOfNextDay && (occurrenceEndsAt > startOfDay || occurrenceEndsAt == occurrenceStartsAt && occurrenceStartsAt >= startOfDay)
    }

    func overlapsRange(start: Date, end: Date) -> Bool {
        occurrenceStartsAt < end && (occurrenceEndsAt > start || occurrenceEndsAt == occurrenceStartsAt && occurrenceStartsAt >= start)
    }
}

extension Array where Element == CalendarEvent {
    func sortedForAgenda() -> [CalendarEvent] {
        sortedForCalendarDisplay(allDayFirst: true)
    }

    func sortedForCalendarDisplay(allDayFirst: Bool = false) -> [CalendarEvent] {
        sorted { lhs, rhs in
            if allDayFirst && lhs.isAllDay != rhs.isAllDay {
                return lhs.isAllDay && !rhs.isAllDay
            }

            if lhs.occurrenceStartsAt != rhs.occurrenceStartsAt {
                return lhs.occurrenceStartsAt < rhs.occurrenceStartsAt
            }

            if lhs.updatedAt != rhs.updatedAt {
                return lhs.updatedAt > rhs.updatedAt
            }

            return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
        }
    }
}
