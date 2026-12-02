import SwiftUI

struct AppleCalendarSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @EnvironmentObject private var model: AppleCalendarLibrary

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    if dynamicTypeSize.isAccessibilitySize {
                        Image(systemName: "chevron.left").accessibilityLabel("Back")
                    } else { Label("Back", systemImage: "chevron.left") }
                }
                .frame(width: 80, alignment: .leading)
                .frame(minHeight: 44)
                Text("Apple Calendar").font(.headline).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)
                Menu {
                    Button("Refresh Connection Status", systemImage: "arrow.clockwise") {
                        Task { await model.checkAuthorization() }
                    }
                    Button("Sync Calendars", systemImage: "arrow.triangle.2.circlepath") {
                        Task { await model.refresh() }
                    }
                    .disabled(!model.hasSelection || model.isLoading || model.isDiscovering || model.authorization != .authorized)
                    Button("Refresh Calendars", systemImage: "calendar") {
                        Task { await model.discover() }
                    }
                    .disabled(model.isDiscovering || model.authorization != .authorized)
                } label: {
                    Image(systemName: "arrow.clockwise").frame(width: 80, alignment: .trailing).frame(minHeight: 44)
                }
                .menuOrder(.fixed)
                .accessibilityLabel("Refresh Apple Calendar")
                .disabled(model.isConnecting)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 6)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    connectionCard
                    ForEach(model.sources) { source in
                        VStack(alignment: .leading, spacing: 16) {
                            AppleCalendarSourceRefreshRow(source: source, model: model)
                            ForEach(model.calendars.filter { $0.source.id == source.id }) { calendar in
                                Toggle(calendar.title, isOn: Binding(
                                    get: { model.selected.contains(calendar.id) },
                                    set: { value in Task { await model.setSelected(calendar, selected: value) } }
                                ))
                                .frame(minHeight: 44)
                                .tint(HomeyTheme.success)
                                .disabled(model.isDiscovering || model.authorization != .authorized)
                                .accessibilityHint("Show this device calendar privately in Homey. Events are read-only.")
                            }
                            if model.activities[source.id] == .loading && model.calendars.contains(where: { $0.source.id == source.id && model.selected.contains($0.id) }) {
                                CalendarSyncProgress(statusText: "Loading device events…", accessibilityTitle: "Loading Apple Calendar events", activity: .syncing)
                            }
                        }
                        .padding(22)
                        .dashboardCard(cornerRadius: HomeyRadius.card)
                    }
                    if model.authorization == .authorized, model.calendars.isEmpty, !model.isDiscovering {
                        Text("No device calendars available. Add an account in iPadOS Calendar settings, then refresh calendars.")
                            .font(.subheadline).foregroundStyle(HomeyTheme.textSecondary)
                    }
                    Text("Private · Only you · This iPad. Events are read-only. If a Google calendar appears in both connections, select only one copy to avoid duplicates.")
                        .font(.footnote).foregroundStyle(HomeyTheme.textSecondary)
                }
                .padding(20)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
        }
        .background(HomeyTheme.backgroundPrimary.ignoresSafeArea())
        .foregroundStyle(HomeyTheme.textPrimary)
        .toolbar(.hidden, for: .navigationBar)
        .task { await model.discover() }
    }

    private var connectionCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text("Apple Calendar").font(.headline)
                    Spacer()
                    connectionBadge
                }
                VStack(alignment: .leading) { Text("Apple Calendar").font(.headline); connectionBadge }
            }
            switch model.authorization {
            case .notDetermined:
                Button("Connect Apple Calendar") { Task { await model.connect() } }
                    .buttonStyle(HomeyPrimaryButtonStyle())
                    .disabled(model.isConnecting)
            case .denied:
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .buttonStyle(HomeySecondaryButtonStyle())
            case .restricted:
                Text("Calendar access is restricted on this iPad.").font(.subheadline)
            case .unavailable:
                Text("Calendar access is unavailable. Try refreshing the connection status.").font(.subheadline)
            case .authorized:
                EmptyView()
            }
            if model.isConnecting { ProgressView("Requesting calendar access…") }
            if model.isDiscovering { ProgressView("Updating calendars…") }
            if let error = model.errorMessage {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.subheadline).foregroundStyle(HomeyTheme.danger)
            }
        }
        .padding(22)
        .dashboardCard(cornerRadius: HomeyRadius.card)
    }

    private var connectionBadge: some View {
        CalendarConnectionStatusBadge(text: model.authorization.label,
            connected: model.authorization == .authorized,
            intermediate: [.restricted, .unavailable].contains(model.authorization))
    }
}

struct AppleCalendarSourceRefreshRow: View {
    let source: AppleCalendarSource
    @ObservedObject var model: AppleCalendarLibrary
    @State private var showCompletion = false
    private var activity: AppleCalendarLibrary.Activity? { model.activities[source.id] }
    private var activityLabel: String {
        switch activity {
        case .loading: "Loading device events"
        case .failed: "Refresh failed"
        case .completed: "Events refreshed"
        case nil: model.canRefresh(source.id) ? "Device calendars" : "No calendars selected"
        }
    }
    private var iconActivity: ExternalCalendarActivity {
        switch activity {
        case .loading: .syncing
        case .failed: .failed
        case .completed: showCompletion ? .completed : .idle
        case nil: .idle
        }
    }

    var body: some View {
        HStack(spacing: 16) {
            Text(source.title).font(.headline).accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button { Task { await model.refresh(sourceID: source.id) } } label: {
                CalendarSyncIcon(activity: iconActivity).frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .disabled(!model.canRefresh(source.id))
            .accessibilityLabel("Refresh Apple calendars for \(source.title)")
            .accessibilityValue(activityLabel)
        }
        .task(id: activity) {
            showCompletion = activity == .completed
            guard showCompletion else { return }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            showCompletion = false
        }
    }
}
