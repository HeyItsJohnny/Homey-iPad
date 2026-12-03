#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
profile_photo_check_dir=$(mktemp -d /tmp/homey-profile-photo-checks.XXXXXX)
trap 'rm -rf "$profile_photo_check_dir"' EXIT
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcrun swiftc -module-cache-path "$profile_photo_check_dir/cache" \
    Homey/Features/Authentication/Models/ProfileAvatarCache.swift \
    Homey/Features/MainApp/Models/ProfilePhotoUpdate.swift \
    Tests/ProfilePhotoUpdateChecks.swift -o "$profile_photo_check_dir/checks"
"$profile_photo_check_dir/checks"
python3 Tests/check-profile-photo-contracts.py
