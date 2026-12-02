import SwiftUI

/// Provider-neutral routing preserves Google's server-side redaction behavior.
struct ExternalCalendarEventDetailView: View {
    let event: CalendarEvent
    var body: some View {
        if event.isAppleEvent { AppleCalendarEventDetailView(event: event) }
        else { GoogleCalendarEventDetailView(event: event) }
    }
}

struct ExternalCalendarSourceLabel: View {
    let event: CalendarEvent
    var body: some View {
        if let provider = event.externalProviderName {
            Label(event.appleOccurrence.map { "\(provider) · \($0.sourceLabel)" } ?? provider, systemImage: "lock")
                .font(.caption2)
                .foregroundStyle(HomeyTheme.success)
                .lineLimit(1)
        }
    }
}

private struct AppleCalendarEventDetailView: View {
    let event: CalendarEvent
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var model: AppleCalendarLibrary
    @EnvironmentObject private var homeService: HomeService
    private var isVisible: Bool {
        guard model.isConfigured(for: event.homeId), model.authorization == .authorized,
              let occurrence = event.appleOccurrence else { return false }
        return model.selected.contains(occurrence.calendarID) && model.occurrences.contains(occurrence)
    }
    private var calendar: Calendar {
        var value = Calendar.autoupdatingCurrent
        if let zone = homeService.selectedHome()?.timezone.flatMap(TimeZone.init(identifier:)) { value.timeZone = zone }
        return value
    }
    private func formatted(_ date: Date, includeTime: Bool) -> String {
        var style = Date.FormatStyle(date: .abbreviated, time: includeTime ? .shortened : .omitted)
        style.calendar = calendar; style.timeZone = calendar.timeZone
        return date.formatted(style)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if isVisible {
                    VStack(alignment: .leading, spacing: 20) {
                        Label("Apple Calendar · Read Only", systemImage: "lock").font(.subheadline)
                        Text(event.title).font(.title2.bold())
                        if event.isAllDay {
                            Text("All Day")
                            Text(formatted(event.startsAt, includeTime: false))
                            if calendar.dateComponents([.day], from: event.startsAt, to: event.endsAt).day ?? 0 > 1 {
                                Text("Through \(formatted(event.endsAt.addingTimeInterval(-1), includeTime: false))")
                            }
                        } else {
                            Text(formatted(event.startsAt, includeTime: true))
                            Text("Ends \(formatted(event.endsAt, includeTime: true))")
                        }
                        Text(event.timezone).font(.caption).foregroundStyle(HomeyTheme.textSecondary)
                        if let occurrence = event.appleOccurrence { Text(occurrence.sourceLabel).font(.subheadline) }
                        if let location = event.location, !location.isEmpty { Label(location, systemImage: "mappin.and.ellipse") }
                        if let notes = event.notes, !notes.isEmpty { Text(notes) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(24)
                }
            }
            .background(HomeyTheme.backgroundPrimary)
            .foregroundStyle(HomeyTheme.textPrimary)
            .navigationTitle("Event Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .onReceive(NotificationCenter.default.publisher(for: .appleCalendarProjectionChanged)) { _ in
            if !isVisible { dismiss() }
        }
    }
}
