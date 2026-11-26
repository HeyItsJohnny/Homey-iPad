#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
google_check_dir=$(mktemp -d /tmp/homey-google-checks.XXXXXX)
trap 'rm -rf "$google_check_dir"' EXIT
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swiftc -module-cache-path "$google_check_dir/cache" \
    Homey/Features/Authentication/Models/ProfileNameFormatter.swift \
    Homey/Features/Authentication/Models/PasswordRecovery.swift \
    Homey/Features/Authentication/Models/EmailVerification.swift \
    Homey/Features/Authentication/Models/GoogleSignInSupport.swift \
    Tests/GoogleSignInChecks.swift -o "$google_check_dir/checks"
"$google_check_dir/checks"
python3 Tests/check-google-sign-in-contracts.py
