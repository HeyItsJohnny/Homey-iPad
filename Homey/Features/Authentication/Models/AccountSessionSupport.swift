import Foundation

nonisolated enum AccountSessionError: Error { case changed, invalidResponse }

nonisolated enum AccountDate {
    static func timestamp(_ value: String) throws -> Date {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = f.date(from: value) ?? ISO8601DateFormatter().date(from: value) else { throw AccountSessionError.invalidResponse }
        return date
    }
    static func logical(_ value: String, timezone: String) throws -> Date {
        guard let zone = TimeZone(identifier: timezone) else { throw AccountSessionError.invalidResponse }
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = zone; f.dateFormat = "yyyy-MM-dd"; f.isLenient = false
        guard value.count == 10, let date = f.date(from: value), f.string(from: date) == value else { throw AccountSessionError.invalidResponse }
        return date
    }
    static func string(_ value: Date, calendar: Calendar) -> String {
        let f = DateFormatter(); f.calendar = calendar; f.timeZone = calendar.timeZone
        f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f.string(from: value)
    }
}
