import SwiftUI

struct GoogleCalendarMenuRow: View {
    let calendar: GoogleCalendarMenuCalendar
    @ObservedObject var store: GoogleCalendarStore
    @State private var showCompletion = false
    private var activity: ExternalCalendarActivity { store.sourceActivity(calendar.source.id) }
    private var iconActivity: ExternalCalendarActivity {
        activity == .completed && !showCompletion ? .idle : activity
    }

    var body: some View {
        Button { store.sync(source: calendar.source.id, connection: calendar.connectionID) } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(calendar.source.title).foregroundStyle(HomeyTheme.textPrimary)
                    if let subtitle = store.menuSubtitle(for: calendar) {
                        Text(subtitle).font(.caption).foregroundStyle(HomeyTheme.textSecondary)
                    }
                    if activity.pending || [.failed, .cooldown, .unknown].contains(activity) {
                        Text(activity.rawValue).font(.caption).foregroundStyle(HomeyTheme.textSecondary)
                    }
                }
                Spacer(minLength: 8)
                CalendarSyncIcon(activity: iconActivity)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!store.canSync(source: calendar.source.id, connection: calendar.connectionID))
        .accessibilityLabel("Sync Google calendar \(calendar.source.title)" + (store.menuSubtitle(for: calendar).map { ", " + $0 } ?? ""))
        .accessibilityValue(activity.rawValue)
        .task(id: activity == .completed ? store.completionDate(for: calendar.source.id) : nil) {
            showCompletion = false
            guard activity == .completed, let date = store.completionDate(for: calendar.source.id) else { return }
            let remaining = 2 - Date.now.timeIntervalSince(date)
            guard remaining > 0 else { return }
            showCompletion = true
            do { try await Task.sleep(for: .seconds(remaining)) } catch { return }
            showCompletion = false
        }
    }
}

struct AppleCalendarMenuRow: View {
    let calendar: AppleDeviceCalendar
    @ObservedObject var model: AppleCalendarLibrary
    @State private var showCompletion = false
    private var activity: AppleCalendarLibrary.Activity? { model.calendarActivities[calendar.id] }
    private var activityLabel: String {
        switch activity {
        case .loading: "Loading device events"
        case .failed: "Refresh failed"
        case .completed: "Events refreshed"
        case nil: "Device calendar"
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
        Button { Task { await model.refresh(calendarID: calendar.id) } } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(calendar.title).foregroundStyle(HomeyTheme.textPrimary)
                    if let subtitle = model.menuSubtitle(for: calendar) {
                        Text(subtitle).font(.caption).foregroundStyle(HomeyTheme.textSecondary)
                    }
                    if activity == .loading || activity == .failed {
                        Text(activityLabel).font(.caption).foregroundStyle(HomeyTheme.textSecondary)
                    }
                }
                Spacer(minLength: 8)
                CalendarSyncIcon(activity: iconActivity)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!model.canRefresh(calendarID: calendar.id))
        .accessibilityLabel("Refresh Apple calendar \(calendar.title)" + (model.menuSubtitle(for: calendar).map { ", " + $0 } ?? ""))
        .accessibilityValue(activityLabel)
        .task(id: activity == .completed ? model.calendarCompletedAt[calendar.id] : nil) {
            showCompletion = false
            guard activity == .completed, let date = model.calendarCompletedAt[calendar.id] else { return }
            let remaining = 2 - Date.now.timeIntervalSince(date)
            guard remaining > 0 else { return }
            showCompletion = true
            do { try await Task.sleep(for: .seconds(remaining)) } catch { return }
            showCompletion = false
        }
    }
}
