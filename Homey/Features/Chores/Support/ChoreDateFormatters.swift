import Foundation

struct ChoreLocalTime: Codable, Hashable, Sendable, RawRepresentable {
    let rawValue: String

    init?(rawValue: String) {
        let trimmedValue = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ChoreLocalTimeFormatter.isValid(trimmedValue) else {
            return nil
        }
        self.rawValue = trimmedValue
    }

    init(hour: Int, minute: Int, second: Int = 0) {
        self.rawValue = String(format: "%02d:%02d:%02d", hour, minute, second)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let value = try container.decode(String.self)
        guard let time = ChoreLocalTime(rawValue: value) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid Postgres time value: \(value)"
            )
        }
        self = time
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

enum ChoreDateOnlyFormatter {
    static func display(_ date: Date, timezone: String, dateStyle: DateFormatter.Style = .medium, timeStyle: DateFormatter.Style = .none) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar(timezone: timezone)
        formatter.timeZone = formatter.calendar.timeZone
        formatter.locale = .autoupdatingCurrent
        formatter.dateStyle = dateStyle; formatter.timeStyle = timeStyle
        return formatter.string(from: date)
    }
    static func calendar(timezone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timezone) ?? TimeZone(secondsFromGMT: 0)!
        return calendar
    }
    static func date(from value: String, timezone: String) -> Date? {
        guard let zone = TimeZone(identifier: timezone), value.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil else { return nil }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian); formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zone; formatter.dateFormat = "yyyy-MM-dd"; formatter.isLenient = false
        guard let date = formatter.date(from: value), formatter.string(from: date) == value else { return nil }
        return date
    }

    static func string(from date: Date, timezone: String) -> String {
        CalendarDateOnlyFormatter.string(from: date, timezone: timezone)
    }

    static func date(from value: String) -> Date? {
        CalendarDateOnlyFormatter.date(from: value)
    }
}

enum ChoreTimestampFormatter {
    private static let fractionalFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    static func string(from date: Date) -> String {
        fractionalFormatter.string(from: date)
    }
}

enum ChoreLocalTimeFormatter {
    private static let pattern = /^([01]\d|2[0-3]):[0-5]\d(:[0-5]\d)?$/

    static func isValid(_ value: String) -> Bool {
        value.wholeMatch(of: pattern) != nil
    }
}

enum ChoreWeekdayMapping {
    static func postgresDow(from date: Date, calendar: Calendar) -> Int {
        postgresDow(fromSwiftCalendarWeekday: calendar.component(.weekday, from: date))
    }

    static func postgresDow(fromSwiftCalendarWeekday weekday: Int) -> Int {
        guard (1...7).contains(weekday) else {
            return 0
        }

        return weekday - 1
    }

    static func postgresDow(fromPreferredCleaningWeekday weekday: ChorePreferredCleaningWeekday?) -> Int? {
        weekday.map { postgresDow(fromSwiftCalendarWeekday: $0.rawValue) }
    }

    static func swiftCalendarWeekday(fromPostgresDow dow: Int) -> Int {
        ((dow % 7) + 7) % 7 + 1
    }
}
