#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
calendar_check_dir=$(mktemp -d /tmp/homey-calendar-oauth-checks.XXXXXX)
trap 'rm -rf "$calendar_check_dir"' EXIT
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcrun swiftc -module-cache-path "$calendar_check_dir/cache" \
    Homey/Features/Calendar/Models/GoogleCalendarModels.swift \
    Homey/Features/Calendar/Models/GoogleCalendarOAuth.swift \
    Homey/Core/Calendar/AppleCalendarData.swift \
    Homey/Features/Calendar/Models/CalendarModels.swift \
    Homey/Features/Calendar/Services/GoogleCalendarStore.swift \
    Tests/Support/GoogleCalendarNotifications.swift \
    Tests/GoogleCalendarOAuthChecks.swift -o "$calendar_check_dir/checks"
"$calendar_check_dir/checks"
python3 Tests/check-google-calendar-oauth-contracts.py
