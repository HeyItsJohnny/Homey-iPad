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

struct GoogleCalendarStatusBadge: View {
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

struct GoogleCalendarSyncIcon: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let activity: GoogleCalendarActivity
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

struct GoogleCalendarSyncProgress: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let activity: GoogleCalendarActivity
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
            Text(activity.rawValue).font(.caption).foregroundStyle(HomeyTheme.textSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Google Calendar synchronization")
        .accessibilityValue(activity.rawValue)
    }
}

/// Anchored popover supports independently animated, accessible account actions.
struct GoogleCalendarMenuButton: View {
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
                    if store.accounts.isEmpty {
                        Text(store.hasLoaded ? "Not Connected" : "Loading connections…").foregroundStyle(HomeyTheme.textSecondary)
                    }
                    ForEach(store.accounts.filter(\.connected)) { account in
                        Button { store.sync(connection: account.id) } label: {
                            HStack(spacing: 16) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(account.heading).foregroundStyle(HomeyTheme.textPrimary)
                                    Text(store.accountActivity(account.id).rawValue).font(.caption).foregroundStyle(HomeyTheme.textSecondary)
                                }
                                Spacer(minLength: 8)
                                GoogleCalendarSyncIcon(activity: store.accountActivity(account.id))
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(!store.canSync(connection: account.id))
                        .accessibilityLabel("Sync \(account.heading)")
                    }
                    if let error = store.errorMessage { Text(error).font(.caption).foregroundStyle(HomeyTheme.danger) }
                }
                .padding(20)
            }
            .frame(idealWidth: 360, maxHeight: 480)
            .presentationCompactAdaptation(.popover)
            .task { await store.refresh(discover: false) }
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
