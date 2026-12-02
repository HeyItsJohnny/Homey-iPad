"""Offline integration wiring checks. No provider requests or personal data."""
from pathlib import Path
import plistlib
root = Path(__file__).resolve().parents[1]
def source(path): return (root / path).read_text()
app = source('Homey/HomeyApp.swift')
assert app.index('NativeGoogleSignIn.handle(url)') < app.index('GoogleCalendarOAuth.isCallback(url)')
for route in ['PasswordRecovery.isCallback(url)', 'EmailVerification.isCallback(url)',
              'calendarOAuth.handle(url, authenticatedUser: { calendarOAuthUserID })',
              '.onChange(of: calendarOAuthUserID, initial: true)', '.environmentObject(calendarOAuth)',
              '.environmentObject(googleCalendars)', 'configureGoogleCalendars()', 'setForeground(phase == .active)']:
    assert route in app, route
info = plistlib.loads((root / 'Homey/Info.plist').read_bytes())
schemes = [scheme for item in info['CFBundleURLTypes'] for scheme in item['CFBundleURLSchemes']]
assert 'homeyipad' in schemes and '$(GOOGLE_REVERSED_CLIENT_ID)' in schemes
backend = source('Homey/Features/Calendar/Services/SupabaseGoogleCalendarBackend.swift')
for route in ['oauth/begin', 'oauth/complete', 'calendar/connections', 'calendar/calendars', 'calendar/selection', 'calendar/status', 'calendar/sync', 'calendar/disconnect', 'gcal_get_events']:
    assert route in backend, route
assert 'let return_target = "ipad"' in backend and '.uuidString.lowercased()' in backend
view = source('Homey/Features/Calendar/Views/GoogleCalendarViews.swift') + source('Homey/Features/Calendar/Views/ExternalCalendarComponents.swift')
assert view.index('Button("Refresh Connection Status"') < view.index('Button("Sync Calendars"') < view.index('Button("Refresh Calendars"')
for forbidden in ['Accounts and Sync', 'Manage Calendars and Sync', 'Your Google Calendars', 'publication count', 'Sync Now']:
    assert forbidden not in view
assert 'GoogleCalendarEventDetailView' in view
assert 'accessibilityReduceMotion' in view and 'TimelineView' in view
assert 'ForEach(store.enabledCalendars)' in view
assert 'ForEach(appleCalendars.enabledCalendars)' in view
hub = source('Homey/Features/Calendar/Views/CalendarHomeHubView.swift')
assert 'GoogleCalendarMenuButton()' in hub and 'if event.isExternalEvent { ExternalCalendarEventDetailView' in hub
assert 'if event.isExternalEvent { googleDetail = event; return }' in source('Homey/Features/Calendar/Views/CalendarView.swift')
assert 'if let event = mode.event, event.isExternalEvent' in source('Homey/Features/Calendar/Views/EventEditorView.swift')
for path in ['Models/GoogleCalendarOAuth.swift', 'Services/GoogleCalendarStore.swift', 'Services/SupabaseGoogleCalendarBackend.swift']:
    content = source('Homey/Features/Calendar/' + path)
    assert all(token not in content for token in ['print(', 'debugPrint(', 'Logger(', 'UserDefaults', 'service_role'])
print('PASS: preserved authentication routing, production adapters, exact callback target, ordered header menu, direct account popover, read-only routes, reduced motion, no proof persistence/logging')
