import SwiftUI

struct CalendarConnectionStatusBadge: View {
    let text: String
    var connected = false
    var intermediate = false
    private var color: Color { connected ? HomeyTheme.success : (intermediate ? HomeyTheme.textSecondary : HomeyTheme.danger) }
    var body: some View {
        Text(text).font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct CalendarSyncIcon: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let activity: ExternalCalendarActivity
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || !activity.pending)) { context in
            Image(systemName: symbol)
                .foregroundStyle(activity == .failed ? HomeyTheme.danger : HomeyTheme.success)
                .rotationEffect(.degrees(!reduceMotion && activity == .syncing ? context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.4) / 1.4 * 360 : 0))
                .opacity(!reduceMotion && (activity == .waiting || activity == .saving) ? 0.65 + 0.35 * sin(context.date.timeIntervalSinceReferenceDate * 3) : 1)
                .frame(width: 28, height: 28)
        }
        .accessibilityLabel(activity.rawValue)
    }
    private var symbol: String {
        switch activity {
        case .completed: "checkmark.circle"
        case .failed: "exclamationmark.circle"
        case .cooldown: "clock"
        default: "arrow.triangle.2.circlepath"
        }
    }
}

typealias GoogleCalendarStatusBadge = CalendarConnectionStatusBadge
typealias GoogleCalendarSyncIcon = CalendarSyncIcon
typealias GoogleCalendarSyncProgress = CalendarSyncProgress

struct CalendarSyncProgress: View {
    var statusText: String? = nil
    var accessibilityTitle = "Google Calendar synchronization"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let activity: ExternalCalendarActivity
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || !activity.pending)) { context in
                GeometryReader { geometry in
                    let width = geometry.size.width
                    Capsule().fill(HomeyTheme.success.opacity(0.12))
                    Capsule().fill(HomeyTheme.success)
                        .frame(width: activity.pending ? width * 0.28 : (activity == .completed ? width : 0))
                        .offset(x: activity.pending && !reduceMotion
                            ? (width * 0.72) * (0.5 + 0.5 * sin(context.date.timeIntervalSinceReferenceDate * 2)) : 0)
                }
            }
            .frame(height: 4)
            .accessibilityHidden(true)
            Text(statusText ?? activity.rawValue).font(.caption).foregroundStyle(HomeyTheme.textSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityValue(statusText ?? activity.rawValue)
    }
}

