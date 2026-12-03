"""Offline editor/navigation, draft safety and existing-avatar-service contracts."""
from pathlib import Path
root = Path(__file__).resolve().parents[1]
def read(path): return (root/path).read_text()
view = read('Homey/Features/MainApp/Views/MyAccountView.swift')
auth = read('Homey/Features/Authentication/Services/AuthenticationService.swift')
model = read('Homey/Features/MainApp/Models/ProfilePhotoUpdate.swift')
assert 'Save Changes' not in view
assert view.count('Text("Save")') == 1 and view.count('await saveAccount()') == 1
editor = view.split('private var editorContent:')[1].split('private func closeEditor()')[0]
assert 'ToolbarItem(placement: .confirmationAction)' in editor
assert '.disabled(!canSave)' in editor and '.accessibilityLabel("Save Profile")' in editor
assert '.sheet(item: $profileEditor, onDismiss: clearEditorState)' in view
assert 'profileSummaryCard' in view and 'Button("Edit Profile")' in view
assert 'AvatarView(imageURL: authenticationService.currentUser?.avatarURL' in view
profile = view.split('private var profileCard:')[1].split('private var profileAvatarHeader:')[0]
assert 'saveAccount()' not in profile
assert 'SignInSecuritySettingsView()' in view and 'invitationsCard' in view
can_save = view.split('private var canSave:')[1].split('var body:')[0]
for text in ['hasUnsavedChanges', '!currentValues.firstName.isEmpty', '!currentValues.lastName.isEmpty',
             'ProfileNameFormatter.displayNameError(displayName) == nil', '!isProfileBusy']:
    assert text in can_save, text
assert '.disabled(isProfileBusy)' in editor
assert 'Save Profile Changes First' in editor and 'Your edits are still here.' in editor
assert 'guard !hasUnsavedChanges else { isShowingSaveTextFirst = true; return false }' in view
assert 'isProfileBusy || hasUnsavedChanges || photoUpdate.pendingAction != nil' in editor
assert 'Discard Changes' in editor and 'Keep Editing' in editor
photo = view.split('private func savePhotoChange(')[1].split('private func refreshSelectedHomeMembers')[0]
for text in ['canChangePhoto()', 'photoUpdate.perform(action', 'isCurrentEditor(editor)',
             'uploadCurrentUserAvatar(imageData: data)', 'removeCurrentUserAvatar()',
             'refreshSelectedHomeMembers()', 'case .succeeded:', 'closeEditor()', 'case .failed:', 'presentError(']:
    assert text in photo, text
assert photo.index('case .succeeded:') < photo.index('closeEditor()') < photo.index('case .failed:')
for forbidden in ['updateCurrentUserProfile(', 'populateProfileFields()', 'onClose()', 'selectedDestination', 'signOut(']:
    assert forbidden not in photo, forbidden
close = view.split('private func closeEditor()')[1].split('private func clearEditorState')[0]
assert 'guard profileEditor != nil else { return }' in close
assert 'profileEditor = nil' in close and 'onClose()' not in close
assert 'photoUpdate.reset()' in view and 'selectedPhotoItem = nil; retryPhotoItem = nil; cameraImage = nil' in view
load = view.split('private func loadSelectedPhoto(')[1].split('private func uploadAvatar(')[0]
assert 'isCurrentEditor(editor)' in load and '!Task.isCancelled' in load and 'selectedPhotoItem == item' in load
assert 'selectedPhotoItem = nil' not in load
assert 'Retry Photo Update' in view and 'Retry Loading Photo' in view
assert 'guard !isShowingPhotoPicker' in view and '.sheet(isPresented: $isShowingCamera, onDismiss:' in editor
for forbidden in ['Supabase', 'client.', '.storage', 'UserDefaults', 'write(to:']:
    assert forbidden not in model, forbidden
upload = auth.split('func uploadCurrentUserAvatar(')[1].split('func removeCurrentUserAvatar(')[0]
for text in ['avatarObjectPath(for: currentUser.id)', '.from("avatars")', 'upsert: true',
             'updateAvatarURL(publicURL, userID: currentUser.id)', 'authRevision == revision',
             'self.currentUser?.id == currentUser.id', 'self.session?.user.id == currentUser.id',
             'guard refreshedProfile.avatarURL == publicURL', 'refreshedProfile.withAvatarURL(cacheBustedURL(publicURL))']:
    assert text in upload, text
assert upload.index('guard refreshedProfile.avatarURL == publicURL') < upload.index('self.currentUser = refreshedProfile') < upload.rindex('return true')
helper = auth.split('private func updateAvatarURL(')[1].split('private func authErrorMessage')[0]
assert 'currentUser?.id == userID' in helper and '.eq("id", value: userID.uuidString)' in helper
assert 'UpdateAvatarURLPayload(avatarURL: avatarURL)' in helper
assert 'firstName' not in helper and 'lastName' not in helper and 'displayName' not in helper
assert 'ProfileAvatarCache.freshURL(url)' in auth
assert 'currentUser = profile.withAvatarURL(profile.avatarURL.map(cacheBustedURL))' in auth
print('Passed single top Save, sheet-only photo dismissal, retained retry, picker cancellation and unsaved-text protection contracts')
print('Passed existing avatar storage/profile-update reuse, verified readback, account/session guards and shared-avatar cache refresh contracts')

choose = editor.split('Button("Choose from Photo Library")')[1].split('if authenticationService.currentUser')[0]
assert choose.index('selectedPhotoItem = nil') < choose.index('isShowingPhotoPicker = true')
assert 'retryPhotoItem = item' in load
assert 'photoUpdate.reset()' not in choose  # cancelling a new picker retains the previous retry photo
print('Passed cancelled-replacement picker protection and retained image-loading retry contracts')
