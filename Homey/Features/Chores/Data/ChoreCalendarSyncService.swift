import Foundation

@MainActor
final class ChoreCalendarSyncService {
    init(choresRepository: ChoresRepository, calendarService: CalendarService? = nil) {}

    /// No authoritative occurrence/event link or atomic mirror endpoint is installed.
    /// Do not create events first and then attempt an unsupported link (or retry duplicates).
    /// Chores retain their own authoritative dated occurrences. Standalone Calendar is unchanged.
    func syncMissingCalendarEvents(homeId: UUID, occurrences: [ChoreOccurrence]) async throws -> [ChoreOccurrence] {
        return occurrences
    }

    func rescheduleOccurrence(
        occurrenceId: UUID,
        dueAt: Date,
        endAt: Date,
        dueLocalDate: Date,
        dueTime: ChoreLocalTime?,
        isAllDay: Bool,
        timezone: String
    ) async throws -> ChoreOccurrence {
        throw ChoreRepositoryError.calendarLinkUnavailable
    }
}
