"""Production adapter/UI/privacy wiring. No EventKit access or provider requests."""
from pathlib import Path
import plistlib
root = Path(__file__).resolve().parents[1]
def read(path): return (root/path).read_text()
core = read('Homey/Core/Calendar/AppleCalendarData.swift')
adapter = read('Homey/Features/Calendar/Services/AppleCalendarEventKit.swift')
projection = read('Homey/Features/Calendar/Services/AppleCalendarProjection.swift')
settings = read('Homey/Features/Calendar/Views/AppleCalendarSettingsView.swift')
menu = read('Homey/Features/Calendar/Views/GoogleCalendarViews.swift')
components = read('Homey/Features/Calendar/Views/ExternalCalendarComponents.swift')
app = read('Homey/HomeyApp.swift')
info = plistlib.loads((root/'Homey/Info.plist').read_bytes())
assert info['NSCalendarsFullAccessUsageDescription']
assert 'NSRemindersUsageDescription' not in info
for token in ['actor AppleCalendarEventKit', 'requestFullAccessToEvents()', 'case .fullAccess:',
              'case .denied, .writeOnly:', 'case .restricted:', 'case .notDetermined:',
              'calendars(for: .event)', 'source.sourceIdentifier', 'calendarItemIdentifier',
              'event.occurrenceDate ?? begin', '.canceled', 'startDay:', 'endDay:', '400 * 86400']:
    assert token in adapter, token
for forbidden in ['.save(', '.remove(', '.commit(', '.reminder', 'Supabase', 'CalDAV', 'UserDefaults', 'print(']:
    assert forbidden not in adapter, forbidden
assert core.count('reader.requestAccess()') == 1
assert settings.count('model.connect()') == 1 and 'Button("Connect Apple Calendar")' in settings
for token in ['.EKEventStoreChanged', 'UIApplication.willEnterForegroundNotification',
              'UIApplication.didEnterBackgroundNotification', '.environmentObject(appleCalendars)',
              '.onChange(of: deviceUnlock.isLocked)', 'configureAppleCalendars()',
              'home: homeService.selectedHomeID']:
    assert token in app, token
assert 'Timer.publish(every: 60' in core and '>= 300' in core
assert 'scope == generation' in core and 'requests[id] == token' in core
assert 'homey.appleCalendar.selection.v1.' in core
assert core.count('defaults.set(') == 1 and 'defaults.set(selected.sorted()' in core
assert 'selected.formIntersection' in core and 'occurrences.removeAll { !selected.contains' in core
assert 'combined.duration <= 400 * 86400' in core and 'requests[id] == nil' in core
assert '$0.source.id == sourceID' in core and 'seen.insert($0.id).inserted' in core
assert 'reader.events(calendarIDs: [id]' in core
assert 'occurrences.filter { $0.calendarID != id }' in core
assert 'calendarActivities[id] = .loading' in core
assert 'var enabledCalendars:' in core and 'currentUserID() == userID' in core
assert 'return calendars.filter { selected.contains($0.id) }' in core
assert 'AppleCalendarSettingsView()' in read('Homey/Features/Calendar/Views/CalendarSettingsView.swift')
assert settings.index('Button("Refresh Connection Status"') < settings.index('Button("Sync Calendars"') < settings.index('Button("Refresh Calendars"')
assert settings.index('Menu {') < settings.index('ScrollView {')
for token in ['CalendarConnectionStatusBadge', 'CalendarSyncProgress', 'AppleCalendarSourceRefreshRow',
              'Open Settings', 'UIApplication.openSettingsURLString', '.menuOrder(.fixed)',
              '.toolbar(.hidden, for: .navigationBar)', 'model.activities[source.id] == .loading',
              'model.canRefresh(source.id)', 'Task.sleep(for: .seconds(2))']:
    assert token in settings, token
for token in ['accessibilityReduceMotion', 'paused: reduceMotion', 'TimelineView', 'Capsule().fill(HomeyTheme.success']:
    assert token in components, token
assert menu.index('Text("Google Calendar")') < menu.index('ForEach(store.enabledCalendars)') < menu.index('Text("Apple Calendar")') < menu.index('ForEach(appleCalendars.enabledCalendars)')
for forbidden in ['Accounts and Sync', 'Manage Calendars and Sync']:
    assert forbidden not in menu
for path in ['Services/CalendarViewModel.swift', 'Views/CalendarHomeHubView.swift',
             'Services/HomeCalendarAllViewModel.swift', 'Services/DashboardCalendarViewModel.swift']:
    text = read('Homey/Features/Calendar/'+path)
    assert '.appleCalendarProjectionChanged' in text and 'replacingAppleEvents' in text, path
for path in ['Views/CalendarHomeHubView.swift', 'Views/CalendarView.swift', 'Views/HomeCalendarAllView.swift', 'Views/EventEditorView.swift']:
    assert 'isExternalEvent' in read('Homey/Features/Calendar/'+path), path
assert 'ExternalCalendarEventDetailView' in read('Homey/Features/MainApp/Views/HomeDashboardView.swift')
assert '!$0.isExternalEvent' in read('Homey/Features/Calendar/Services/CalendarLinkedEventEnrichmentService.swift')
assert 'event.isExternalEvent ||' in read('Homey/Features/Calendar/Services/HomeCalendarAllViewModel.swift')
assert 'Set(today.filter' in read('Homey/Features/Calendar/Services/DashboardCalendarViewModel.swift')
assert 'isConfigured(for: homeID)' in projection
assert 'events.filter { !$0.isAppleEvent }' in projection
assert 'loadForDisplay(homeID:' in read('Homey/Features/Calendar/Services/CalendarService.swift')
model = read('Homey/Features/Calendar/Models/CalendarModels.swift')
coding = model.split('enum CodingKeys:')[1].split('init(from decoder:')[0]
assert 'appleOccurrence' not in coding
assert 'occurrenceId = occurrence.id' in model and 'categoryName = "Apple Calendar"' in model
view = read('Homey/Features/Calendar/Views/ExternalCalendarEventDetailView.swift')
for token in ['Apple Calendar · Read Only', 'model.isConfigured(for: event.homeId)',
              'model.occurrences.contains(occurrence)', 'model.selected.contains',
              'if !isVisible { dismiss() }', 'event.endsAt.addingTimeInterval(-1)']:
    assert token in view, token
for forbidden in ['EventEditorView', 'onDelete', 'onEdit', 'calendarService.', 'client.', 'UserDefaults']:
    assert forbidden not in view, forbidden
print('PASS: iPad permission-on-connect, actor isolation, source/default-off selection, bounded/coalesced reads and local-only persistence contracts')
print('PASS: ordered Settings header, shared progress/icons, direct source popover, all-surface read-only routing, enrichment isolation and privacy lifecycle contracts')

rows = read('Homey/Features/Calendar/Views/CalendarMenuRows.swift')
assert 'store.sync(source: calendar.source.id, connection: calendar.connectionID)' in rows
assert 'model.refresh(calendarID: calendar.id)' in rows
assert 'model.calendarActivities[calendar.id]' in rows
assert 'store.sourceActivity(calendar.source.id)' in rows
assert 'model.calendarCompletedAt[calendar.id]' in rows
assert 'store.completionDate(for: calendar.source.id)' in rows
assert 'sourceID:' not in rows and 'sync(connection:' not in rows
assert 'discover(refreshEvents: false)' in menu
assert 'AppleCalendarSourceRefreshRow' not in menu
assert 'ForEach(store.accounts.filter' not in menu
print('PASS: selected-only calendar rows, exact-calendar actions, independent completion/activity and metadata-only menu refresh contracts')
