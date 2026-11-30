import SwiftUI

// Integration grouping reference: UI by Made Good Designs
// https://madegooddesigns.com/inspiration/ui/integrations-web-minimal-83820edbc846
// All controls and surfaces use Homey's existing native Sky and Sand components.
struct CalendarSettingsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            CalendarSettingsPage {
                CalendarSettingsSection(title: "Calendar Integrations",
                    description: "") {
                    ForEach(CalendarIntegrationProvider.allCases) { provider in
                        NavigationLink(value: provider) {
                            CalendarIntegrationRow(provider: provider)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Manage calendar integration")
                    }
                }

                CalendarSettingsSection(title: "Share Homey Calendar",
                    description: "Follow your Homey events in Google Calendar or Apple Calendar with a read-only subscription.") {
                    NavigationLink(value: CalendarSharingDestination.details) {
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: "calendar.badge.clock")
                                .font(.title2)
                                .foregroundStyle(HomeyTheme.primary)
                                .frame(width: 44, height: 44)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Calendar Subscriptions")
                                    .font(.headline)
                                    .foregroundStyle(HomeyTheme.textPrimary)
                                CalendarAvailabilityBadge(text: "Coming Soon")
                                Text("Learn how read-only sharing will work.")
                                    .font(.subheadline)
                                    .foregroundStyle(HomeyTheme.textSecondary)
                            }
                            Spacer(minLength: 0)
                            CalendarDisclosureIndicator()
                        }
                        .calendarSettingsRow()
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Learn about upcoming Homey calendar subscriptions")
                }
            }
            .navigationTitle("Calendar")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: CalendarIntegrationProvider.self) { provider in
                if provider == .google { GoogleCalendarSettingsView() }
                else { CalendarIntegrationDetailView(provider: provider) }
            }
            .navigationDestination(for: CalendarSharingDestination.self) { _ in
                HomeyCalendarSharingDetailView()
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .task { await GoogleCalendarStore.shared.refreshConnectionStatus() }
        .tint(HomeyTheme.primary)
        .presentationDragIndicator(.visible)
    }
}

enum CalendarIntegrationProvider: String, CaseIterable, Identifiable {
    case google, apple
    var id: Self { self }
    var title: String { self == .google ? "Google Calendar" : "Apple Calendar" }
    var description: String {
        self == .google
            ? "View events from your Google calendars alongside your Homey plans."
            : "View events from your Apple calendars alongside your Homey plans."
    }
}

private enum CalendarSharingDestination: Hashable { case details }

private struct CalendarIntegrationRow: View {
    @EnvironmentObject private var store: GoogleCalendarStore
    let provider: CalendarIntegrationProvider

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            CalendarProviderIcon(provider: provider)
            VStack(alignment: .leading, spacing: 8) {
                Text(provider.title)
                    .font(.headline)
                    .foregroundStyle(HomeyTheme.textPrimary)
                if provider == .google {
                    let active = store.accounts.contains(where: \.connected)
                    let pending = !store.hasLoaded || store.isRefreshing || store.accounts.contains { !["active", "disconnected"].contains($0.status) }
                    let needsReconnect = store.accounts.contains { $0.status == "reauthorization_required" }
                    GoogleCalendarStatusBadge(text: active ? "Connected" : (needsReconnect ? "Reconnect Required" : (store.errorMessage != nil ? "Status Unavailable" : (pending ? "Checking Status" : "Not Connected"))), connected: active, intermediate: !active && (pending || store.errorMessage != nil))
                } else {
                    GoogleCalendarStatusBadge(text: "Not Set Up")
                }
            }
            Spacer(minLength: 0)
            CalendarDisclosureIndicator()
        }
        .calendarSettingsRow()
    }
}

struct CalendarIntegrationDetailView: View {
    let provider: CalendarIntegrationProvider
    var body: some View {
        CalendarSettingsPage {
            CalendarSettingsSection(title: provider.title, description: "") {
                CalendarProviderIcon(provider: provider)
                GoogleCalendarStatusBadge(text: "Not Set Up")
            }
        }
        .navigationTitle(provider.title).navigationBarTitleDisplayMode(.inline)
    }
}

struct HomeyCalendarSharingDetailView: View {
    var body: some View {
        CalendarSettingsPage {
            CalendarSettingsSection(title: "Share Homey Calendar",
                description: "Keep your Homey plans in view in the calendar app you already use.") {
                CalendarComingSoonNotice(message: "Read-only subscriptions for Google Calendar and Apple Calendar are coming soon. No subscription link is available yet.")
            }
            CalendarSettingsSection(title: "Read-Only Subscriptions",
                description: "When calendar subscriptions become available:") {
                CalendarExplanationRow(symbol: "calendar", title: "Follow Homey Events",
                    message: "You'll be able to subscribe to your Homey calendar in Google Calendar or Apple Calendar.")
                CalendarExplanationRow(symbol: "pencil", title: "Edit in Homey",
                    message: "Subscribed Homey events will be read-only in other apps. Make changes to those events in Homey.")
                CalendarExplanationRow(symbol: "lock", title: "Keep External Events Private",
                    message: "External calendar sharing will default to private. Connecting an external calendar and sharing Homey events will be separate choices.")
            }
        }
        .navigationTitle("Share Homey Calendar")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct CalendarProviderIcon: View {
    // Unmodified Google Calendar artwork linked from workspace.google.com/products/calendar/:
    // https://www.gstatic.com/images/branding/productlogos/calendar_2026/v2/web/192px.svg
    let provider: CalendarIntegrationProvider

    var body: some View {
        Group {
            if provider == .google {
                Image("GoogleCalendarIcon")
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .padding(4)
            } else {
                Image(systemName: "calendar")
                    .font(.title2)
                    .foregroundStyle(HomeyTheme.primary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(HomeyTheme.primarySoft, in: RoundedRectangle(cornerRadius: HomeyRadius.control))
            }
        }
        .frame(width: 44, height: 44)
        .accessibilityHidden(true)
    }
}

private struct CalendarAvailabilityBadge: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(HomeyTheme.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(HomeyTheme.backgroundSecondary, in: RoundedRectangle(cornerRadius: HomeyRadius.control))
    }
}

private struct CalendarComingSoonNotice: View {
    let message: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Coming Soon", systemImage: "clock")
                .font(.headline)
                .foregroundStyle(HomeyTheme.textPrimary)
            Text(message)
                .font(.body)
                .foregroundStyle(HomeyTheme.textSecondary)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HomeyTheme.sand, in: RoundedRectangle(cornerRadius: HomeyRadius.control))
    }
}

private struct CalendarExplanationRow: View {
    let symbol: String
    let title: String
    let message: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: symbol)
                .font(.headline)
                .foregroundStyle(HomeyTheme.textPrimary)
            Text(message)
                .font(.body)
                .foregroundStyle(HomeyTheme.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct CalendarSettingsSection<Content: View>: View {
    let title: String
    let description: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.title3.bold())
                    .foregroundStyle(HomeyTheme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                if !description.isEmpty {
                    Text(description).font(.body).foregroundStyle(HomeyTheme.textSecondary)
                }
            }
            content
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dashboardCard(cornerRadius: HomeyRadius.card)
    }
}

private struct CalendarSettingsPage<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) { content }
                .padding(20)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
        }
        .background(HomeyTheme.backgroundPrimary.ignoresSafeArea())
    }
}

private struct CalendarDisclosureIndicator: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.caption.weight(.bold))
            .foregroundStyle(HomeyTheme.textSecondary)
            .padding(.top, 8)
            .accessibilityHidden(true)
    }
}

private extension View {
    func calendarSettingsRow() -> some View {
        self.padding(16)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(HomeyTheme.backgroundPrimary, in: RoundedRectangle(cornerRadius: HomeyRadius.button))
            .overlay {
                RoundedRectangle(cornerRadius: HomeyRadius.button)
                    .strokeBorder(HomeyTheme.borderSubtle, lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: HomeyRadius.button))
            .accessibilityElement(children: .combine)
    }
}

