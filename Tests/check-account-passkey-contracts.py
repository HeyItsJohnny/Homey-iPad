"""Offline Profile controls and account-scoped credential-management contracts."""
from pathlib import Path
root = Path(__file__).resolve().parents[1]
def read(path): return (root / path).read_text()
source = read('Homey/Features/Authentication/Views/PasskeySecurityViews.swift')
view = source.split('struct AccountPasskeySettingsView:')[1].split('private struct AccountPasskeyManagementView:')[0]
management = source.split('private struct AccountPasskeyManagementView:')[1]
biometric = read('Homey/Core/Security/DeviceUnlockView.swift').split('struct DeviceUnlockSettingsView:')[1]
auth = read('Homey/Features/Authentication/Services/AuthenticationService.swift')
account = read('Homey/Features/MainApp/Views/MyAccountView.swift')
card = source.split('struct SignInSecuritySettingsView:')[1].split('private struct PasskeyManagementAccount:')[0]
assert account.count('SignInSecuritySettingsView()') == 1
assert 'DeviceUnlockSettingsView()' not in account and 'AccountPasskeySettingsView()' not in account
assert card.count('DeviceUnlockSettingsView()') == 1 and card.count('AccountPasskeySettingsView()') == 1
assert card.index('DeviceUnlockSettingsView()') < card.index('AccountPasskeySettingsView()')
for text in ['Text("Sign-In & Security")', '.toggleStyle(.switch)', '.tint(HomeyTheme.primary)', '.dashboardCard(']:
    assert text in card, text
assert '.dashboardCard' not in biometric and '.dashboardCard' not in view
assert 'Toggle(title, isOn: Binding(' in biometric
assert 'return "Use \\(kind.rawValue)"' in biometric
assert 'deviceUnlock.isEnabled' in biometric and 'await deviceUnlock.setEnabled(enabled)' in biometric
assert 'registerPasskey' not in biometric and 'removeAccountPasskeys' not in biometric
assert 'Toggle("Passkey", isOn: Binding(' in view
assert 'get: { authentication.hasRegisteredAccountPasskey }' in view
for text in ['authentication.hasLoadedPasskeys', 'authentication.canSetUpAccountPasskey',
             'isSubmitting = true', 'guard authentication.session?.user.id == accountID',
             'registerPasskey(presentationAnchor: anchor.window)', '.accessibilityValue(accessibilityStatus)',
             'Check Passkey Status', '.task(id: authentication.passkeyStatusRevision)',
             'managementAccount = PasskeyManagementAccount(id: accountID)']:
    assert text in view, text
assert 'setEnabled' not in source and 'UserDefaults' not in source
for removed in ['Setup Face ID/Touch ID', 'Set Up Face ID', 'Passkey Face ID', 'Set(authentication.accountPasskeys.map']:
    assert removed not in source, removed
for text in ['ForEach(authentication.accountPasskeys)', 'Text(passkey.name)', 'passkey.createdAt.formatted',
             'Credential ID:', 'Remove Passkey?', 'Button("Remove Passkey", role: .destructive)',
             'Button("Cancel", role: .cancel)', 'let confirmedIDs: Set<String> = [passkey.id]',
             'removeAccountPasskeys(confirmedIDs: confirmedIDs, accountID: accountID)',
             'guard isCurrentAccount else { return }', 'isRemoving = true',
             'This is your last registered passkey.', 'another working sign-in method or can recover your account',
             'does not delete its saved copy', 'iCloud Keychain', 'Password',
             'Homey cannot identify which registered passkey belongs to this iPad.',
             '.interactiveDismissDisabled(isRemoving)']:
    assert text in management, text
for scoped in [view, management]:
    for text in ['onChange(of: authentication.session?.user.id)',
                 'onChange(of: authentication.authenticationState)',
                 'onChange(of: authentication.passkeyStatusRevision)']:
        assert text in scoped, text
register = auth.split('    func registerPasskey(')[1].split('    func loadAccountPasskeys')[0]
assert 'client.auth.registerPasskey' in register and 'fetchAccountPasskeys(expectedID: expectedID)' in register
assert register.index('if await fetchAccountPasskeys(expectedID: expectedID), hasRegisteredAccountPasskey') < register.index('dismissPasskeySetupOffer()')
assert 'passkey setup could not be completed' in register.lower()
remove = auth.split('    func removeAccountPasskeys(')[1].split('    private func isPasskeyCancellation')[0]
for token in ['client.auth.listPasskeys()', 'client.auth.deletePasskey(id: id)', 'beginPasskeyOperation()',
              'endPasskeyOperation()', 'client.auth.currentSession?.user.id == accountID',
              'self.passkeyStatusRevision == revision', 'self.authRevision == authenticationRevision',
              'accountPasskeys = remaining', 'remaining.isEmpty', 'isSubset(of:',
              'remaining.contains(where: { confirmedIDs.contains($0.id) })',
              'Other registered passkeys remain available.']:
    assert token in remove, token
for forbidden in ['signOut(', 'clearSession(', 'deviceUnlock.reset(', 'selectedHome', 'applySession(']:
    assert forbidden not in remove, forbidden
assert 'await applySession(signedInSession' in auth.split('func signInWithPasskey(')[1]
onboarding = read('Homey/Core/Security/SecuritySetupOfferView.swift')
assert 'enableAutomaticBiometricOffer(for: offer.accountID)' in onboarding
assert 'registerPasskey(presentationAnchor: anchor.window)' in onboarding
assert 'authentication.hasLoadedPasskeys && authentication.hasRegisteredAccountPasskey' in onboarding
print('Passed grouped Profile switches, verified state/pending behavior, independent enrollment and onboarding synchronization contracts')
print('Passed credential selection, single-target confirmation, recovery warning, Apple credential caveat and stale-account removal contracts')
