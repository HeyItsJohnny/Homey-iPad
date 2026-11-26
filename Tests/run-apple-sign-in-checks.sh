#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
apple_check_dir=$(mktemp -d /tmp/homey-apple-checks.XXXXXX)
trap 'rm -rf "$apple_check_dir"' EXIT
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swiftc -module-cache-path "$apple_check_dir/cache" \
    Homey/Features/Authentication/Models/ProfileNameFormatter.swift \
    Homey/Features/Authentication/Models/PasswordRecovery.swift \
    Homey/Features/Authentication/Models/EmailVerification.swift \
    Homey/Features/Authentication/Models/AppleSignInSupport.swift \
    Tests/AppleSignInChecks.swift -o "$apple_check_dir/checks"
"$apple_check_dir/checks"
python3 Tests/check-apple-sign-in-contracts.py
