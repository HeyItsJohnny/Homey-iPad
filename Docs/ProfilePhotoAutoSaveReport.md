# Profile photo auto-save and single Save action

Implemented in Homey-iPad only. The sibling repository was not modified. Existing workspace UI-state changes were preserved.

## iPad navigation adaptation

The inspected iPad implementation had one editable My Account page, one bottom `Save Changes` button, and no separate editor or top-right Save action. Its existing `onClose` navigates to Home, so it cannot be used to return from a photo edit to Profile.

My Account now remains the main Profile destination, with a read-only avatar/name/email summary and an Edit Profile action. The existing form opens in a native form sheet titled Edit Profile. Security controls and invitations remain on the main page. Closing only the editor sheet returns to that same Profile destination without changing the rail, creating another Profile screen, or invoking `onClose`.

## Resulting behavior

| Action | Behavior |
| --- | --- |
| Change photo with no unsaved text | Existing image preparation → existing authenticated avatar upload → profile URL update/readback → shared profile/member refresh → close editor |
| Remove photo | Existing removal/profile-unlink flow → verified profile readback → refresh → close editor |
| Storage/profile update failure | Stay in the editor, show the existing error presentation, retain prepared image data in memory, offer Retry Photo Update |
| Image loading failure | Retain the picker item for Retry Loading Photo or allow choosing another image |
| Cancel a new/replacement picker | No upload, profile write or dismissal; any previous retry photo remains available |
| Edit first/last/display name | One top-right Save action uses the existing validated profile update method; it remains disabled without valid unsaved text changes |
| Save text successfully | Preserve the iPad's existing text-save behavior: publish the saved fields and show Account updated in the editor; Done returns to Profile |
| Change photo while text is unsaved | Native Save Profile Changes First alert; preserve all fields and ask the user to use the top Save first; do not silently save names or discard them |
| Leave with unsaved fields/retry photo | Require explicit Discard Changes confirmation; interactive dismissal is disabled while those changes exist or an operation is busy |
| Account/session/editor changes during work | Reject stale results and clear prepared photo state; an old operation cannot dismiss a new editor |

The bottom Save Changes button is removed. No second manual Save action was added.

## Existing persistence reused

`AuthenticationService.uploadCurrentUserAvatar(imageData:)` still owns the existing `avatars` bucket upload, per-user `profile.jpg` path, JPEG options, upsert, avatar URL update/retry and profile fetch. `removeCurrentUserAvatar()` remains the removal implementation. No Storage bucket, schema, RLS, RPC or policy was changed.

The service now captures the original authenticated account/revision and uses an explicit user ID for avatar URL writes. It verifies the fetched profile URL before publishing success. Text and avatar writes cannot run concurrently through these methods. No photo workflow calls the text-update method.

`ProfilePhotoUpdate` only manages pending UI operation state and retained retry data; it does not access Storage, the database or disk. It waits for both persistence success and shared-profile refresh before returning a success outcome, rejects duplicate submissions, and invalidates old operation tokens on reset.

The existing published `currentUser` updates the main Profile avatar and other shared avatar views. A UUID cache version replaces the former second-based version, preventing two uploads within one second from reusing an image request. Profile publications after text saves, refresh and session restoration also receive a fresh image URL. Stored URLs remain canonical; no full-app reload or global image-cache purge is used.

## Files modified/added

- `Homey/Features/MainApp/Views/MyAccountView.swift`: Profile summary, editor sheet, top Save, guarded auto-dismiss, draft protection, picker/camera lifetime and retry UI.
- `Homey/Features/MainApp/Models/ProfilePhotoUpdate.swift`: UI operation state, retry retention and stale/duplicate completion handling.
- `Homey/Features/Authentication/Services/AuthenticationService.swift`: existing avatar flow safeguards, verified readback, explicit account scoping and fresh shared-avatar publications.
- `Homey/Features/Authentication/Models/ProfileAvatarCache.swift`: unique display URL cache versions, retaining the canonical storage object.
- `Tests/ProfilePhotoUpdateChecks.swift`, `Tests/check-profile-photo-contracts.py`, `Tests/run-profile-photo-checks.sh`: focused executable checks and actual UI/service wiring contracts.
- This report.

## Validation

- Homey Debug build for iPad Pro 13-inch (M5), iOS 26.5 Simulator, existing pinned packages, signing disabled: passed.
- Focused profile-photo suite: 23 mocked operation/cache checks passed, including success ordering, failure/retry, duplicate submissions, refresh pending state, stale account/editor responses, reset/new-operation races, cancellation, removal and consecutive cache versions.
- Profile-photo source contracts passed: single top Save, no bottom Save Changes, sheet-only navigation, unsaved-text protection, retained retries, replacement-picker cancellation, existing Storage method reuse and verified account-scoped readback.
- Existing display-name suite: 39 checks and profile input/persistence contracts passed.
- Existing Apple sign-in, Google sign-in, email-verification, password-recovery and account-passkey suites passed.
- Existing device-unlock suite: 84 checks and contracts passed.
- `git diff --check`: passed.

These are local mocked/model/source checks and compilation, not live Storage or physical photo verification. Existing project warnings about UIRequiresFullScreen, Google presentation-anchor deprecation and absent AppIntents metadata are outside this change.

## Remaining manual acceptance

1. Open My Account → Edit Profile and verify the form sheet, single top Save, and no bottom button at large text sizes and in supported iPad orientations/window sizes.
2. Pick a real photo or take a camera photo with no text edits. Confirm upload/readback succeeds, only the editor closes, and the main Profile/shared avatars show the new photo immediately.
3. Exercise Storage upload failure, profile URL update/readback failure, explicit retry and cancellation of a replacement picker. Confirm no premature close or false success.
4. Change first name, last name, both names and display name; verify validation, top Save, unchanged text-save behavior, save-before-photo warning and explicit discard handling.
5. Test account switching, logout/login and session restoration with a real profile/avatar. No live backend photo upload or physical camera/image-picker test was performed here.
