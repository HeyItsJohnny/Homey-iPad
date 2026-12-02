import SwiftUI

// UI by Made Good Designs — connected account grouping reference:
// https://madegooddesigns.com/inspiration/ui/integration-connect-connected-web-minimal-f1ee84c37c67
// Native iPad controls and Homey's existing Sky and Sand tokens take precedence.
struct GoogleCalendarSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: GoogleCalendarStore
    @EnvironmentObject private var oauth: GoogleCalendarOAuthCoordinator
    @State private var disconnectAccount: GoogleCalendarAccount?
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: { Label("Back", systemImage: "chevron.left") }
                    .frame(minWidth: 64, minHeight: 44, alignment: .leading)
                Spacer(minLength: 8)
                Menu {
                    Button("Refresh Connection Status", systemImage: "arrow.clockwise") {
                        Task { await store.refreshConnectionStatus() }
                    }
                    Button("Sync Calendars", systemImage: "arrow.triangle.2.circlepath") { store.sync() }
                        .disabled(!store.accounts.contains { store.canSync(connection: $0.id) })
                    Button("Refresh Calendars", systemImage: "calendar") {
                        Task { await store.refresh(discover: true) }
                    }
                } label: {
                    Image(systemName: "arrow.clockwise").frame(minWidth: 64, minHeight: 44, alignment: .trailing)
                }
                .accessibilityLabel("Refresh Google Calendar")
                .disabled(store.isRefreshing || oauth.isBusy)
            }
            .overlay { Text("Google Calendar").font(.headline).lineLimit(1).padding(.horizontal, 80).accessibilityAddTraits(.isHeader).allowsHitTesting(false) }
            .padding(.horizontal, 20)
            .padding(.vertical, 6)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if store.isRefreshing { ProgressView("Refreshing calendars") }
                    if let error = store.errorMessage { Text(error).foregroundStyle(HomeyTheme.danger) }
                    if let message = oauth.state.message {
                        Text(message).font(.subheadline).foregroundStyle(HomeyTheme.textSecondary)
                    }
                    ForEach(store.accounts) { account in
                        accountCard(account)
                    }
                    Button(store.accounts.isEmpty ? "Connect Google Calendar" : "Connect Another Google Account") { oauth.connect() }
                        .buttonStyle(HomeyPrimaryButtonStyle())
                        .disabled(oauth.isBusy || store.isRefreshing || !store.hasLoaded)
                    if oauth.isBusy {
                        Button("Cancel Authorization") { oauth.cancel() }.buttonStyle(HomeySecondaryButtonStyle())
                    }
                }
                .padding(20)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
        }
        .background(HomeyTheme.backgroundPrimary.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .task { await store.refresh(discover: true) }
        .confirmationDialog("Disconnect Google Calendar?", isPresented: Binding(
            get: { disconnectAccount != nil }, set: { if !$0 { disconnectAccount = nil } }), titleVisibility: .visible) {
                Button("Disconnect", role: .destructive) {
                    if let account = disconnectAccount { store.disconnect(connection: account.id) }
                    disconnectAccount = nil
                }
            } message: { Text("Imported events will be removed from Homey. Your original Google events are preserved.") }
    }
    private func accountCard(_ account: GoogleCalendarAccount) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            ViewThatFits(in: .horizontal) {
                HStack { Text(account.heading).font(.headline); Spacer(); GoogleCalendarStatusBadge(text: account.statusLabel, connected: account.connected, intermediate: !["active", "disconnected"].contains(account.status)) }
                VStack(alignment: .leading) { Text(account.heading).font(.headline); GoogleCalendarStatusBadge(text: account.statusLabel, connected: account.connected, intermediate: !["active", "disconnected"].contains(account.status)) }
            }
            ForEach(store.sources[account.id] ?? []) { source in
                VStack(alignment: .leading, spacing: 6) {
                    Toggle(source.title, isOn: Binding(get: {
                        store.sources[account.id]?.first { $0.id == source.id }?.selected ?? source.selected
                    }, set: { store.select(source, connection: account.id, selected: $0) }))
                    .disabled(store.isRefreshing || store.isSaving(source.id) || !account.connected || (!source.available && !source.selected))
                    .tint(HomeyTheme.success)
                    if source.selected {
                        let activity = store.activities[source.id] ?? store.statuses[source.id]?.activity ?? .waiting
                        HStack {
                            Text(activity.rawValue).font(.caption).foregroundStyle(HomeyTheme.textSecondary)
                            if activity == .failed {
                                Button("Retry Sync") { store.retry(source: source.id, connection: account.id) }
                                    .font(.caption.weight(.semibold))
                            }
                        }
                    }
                }
            }
            if (store.sources[account.id] ?? []).contains(where: \.selected) {
                GoogleCalendarSyncProgress(activity: store.progressActivity(account.id))
            }
            HStack {
                if account.status == "reauthorization_required" {
                    Button("Reconnect") { oauth.connect() }.disabled(oauth.isBusy)
                }
                Spacer()
                Button("Disconnect", role: .destructive) { disconnectAccount = account }
                    .disabled(store.isRefreshing)
            }
        }
        .padding(22)
        .dashboardCard(cornerRadius: HomeyRadius.card)
    }
}

/// Anchored popover supports independently animated, accessible account actions.
struct GoogleCalendarMenuButton: View {
    @EnvironmentObject private var appleCalendars: AppleCalendarLibrary
    @EnvironmentObject private var store: GoogleCalendarStore
    @State private var showing = false
    var body: some View {
        Button { showing.toggle() } label: {
            Image(systemName: "ellipsis").font(.headline).frame(width: 44, height: 44)
        }
        .accessibilityLabel("Calendar options")
        .popover(isPresented: $showing, arrowEdge: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Google Calendar").font(.headline).padding(.bottom, 6)
                    ForEach(store.enabledCalendars) { calendar in
                        GoogleCalendarMenuRow(calendar: calendar, store: store)
                    }
                    if store.enabledCalendars.isEmpty {
                        Text(store.hasLoaded ? "No calendars enabled." : "Loading calendars…")
                            .font(.subheadline).foregroundStyle(HomeyTheme.textSecondary)
                    }
                    Divider().padding(.vertical, 6)
                    Text("Apple Calendar").font(.headline).padding(.bottom, 6)
                    ForEach(appleCalendars.enabledCalendars) { calendar in
                        AppleCalendarMenuRow(calendar: calendar, model: appleCalendars)
                    }
                    if appleCalendars.enabledCalendars.isEmpty {
                        Text(appleCalendars.isDiscovering ? "Loading calendars…" : "No calendars enabled.")
                            .font(.subheadline).foregroundStyle(HomeyTheme.textSecondary)
                    }
                    if let error = store.errorMessage { Text(error).font(.caption).foregroundStyle(HomeyTheme.danger) }
                }
                .padding(20)
            }
            .frame(idealWidth: 360, maxHeight: 480)
            .presentationCompactAdaptation(.popover)
            .task {
                async let google: Void = store.refreshConnectionStatus()
                async let apple: Void = appleCalendars.discover(refreshEvents: false)
                _ = await (google, apple)
            }
        }
    }
}

struct GoogleCalendarEventDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var homeService: HomeService
    let event: CalendarEvent
    private var homeCalendar: Calendar {
        var value = Calendar.autoupdatingCurrent
        if let zone = homeService.selectedHome()?.timezone.flatMap(TimeZone.init(identifier:)) { value.timeZone = zone }
        return value
    }
    private func formatted(_ date: Date, includeTime: Bool) -> String {
        var style = Date.FormatStyle(date: .abbreviated, time: includeTime ? .shortened : .omitted)
        style.calendar = homeCalendar; style.timeZone = homeCalendar.timeZone
        return date.formatted(style)
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Label("Google Calendar · Read Only", systemImage: "lock").font(.subheadline)
                    Text(event.title).font(.title2.bold())
                    if event.isAllDay {
                        Text("All Day")
                        Text(event.occurrenceStartsAt, format: .dateTime.year().month().day())
                        if homeCalendar.dateComponents([.day], from: event.startsAt, to: event.endsAt).day ?? 0 > 1 {
                            Text("Through \(formatted(event.endsAt.addingTimeInterval(-1), includeTime: false))")
                        }
                    } else {
                        Text(event.occurrenceStartsAt, format: .dateTime.year().month().day().hour().minute())
                        Text("Ends \(formatted(event.occurrenceEndsAt, includeTime: true))")
                    }
                    Text(event.timezone).font(.caption).foregroundStyle(HomeyTheme.textSecondary)
                    if let occurrence = event.googleOccurrence, !occurrence.details_redacted {
                        Text(occurrence.source_label).font(.subheadline)
                        if let location = event.location, !location.isEmpty { Label(location, systemImage: "mappin.and.ellipse") }
                        if let notes = event.notes, !notes.isEmpty { Text(notes) }
                        if let link = occurrence.safeLink { Link("Open in Google Calendar", destination: link) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(24)
            }
            .background(HomeyTheme.backgroundPrimary)
            .environment(\.calendar, homeCalendar)
            .environment(\.timeZone, homeCalendar.timeZone)
            .navigationTitle("Event Details").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
