#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
apple_calendar_check_dir=$(mktemp -d /tmp/homey-apple-calendar-checks.XXXXXX)
trap 'rm -rf "$apple_calendar_check_dir"' EXIT
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcrun swiftc -parse-as-library -module-cache-path "$apple_calendar_check_dir/cache" \
    Homey/Core/Calendar/AppleCalendarData.swift \
    Homey/Features/Calendar/Models/GoogleCalendarModels.swift \
    Homey/Features/Calendar/Models/GoogleCalendarOAuth.swift \
    Homey/Features/Calendar/Models/CalendarModels.swift \
    Homey/Features/Calendar/Models/CalendarEventDisplay.swift \
    Homey/Features/Calendar/Services/AppleCalendarEventKit.swift \
    Homey/Features/Calendar/Services/AppleCalendarProjection.swift \
    Tests/AppleCalendarChecks.swift \
    -o "$apple_calendar_check_dir/checks"
"$apple_calendar_check_dir/checks"
python3 Tests/check-apple-calendar-contracts.py
