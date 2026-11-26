"""Offline source wiring checks; these do not prove live Google/Supabase behavior."""
import json
import plistlib
from pathlib import Path

root = Path(__file__).resolve().parents[1]
base = root / 'Homey/Features/Authentication'
service = (base / 'Services/AuthenticationService.swift').read_text()
flow = service.split('func signInWithGoogle(')[1].split('func signIn(email:')[0]
for required in ['!isLoading', '!isPasskeyOperationInProgress', '!handlingVerification', '!verification.isBusy',
                 'authenticationState == .unauthenticated', 'window.windowScene?.activationState == .foregroundActive',
                 'deviceUnlock.beginAccountAuthentication()', 'isSigningInWithGoogle = true',
                 'nonceHash: AppleSignInSupport.hash(nonce)', 'try Task.checkCancellation()',
                 'provider: .google, idToken: google.idToken, accessToken: google.accessToken, nonce: nonce',
                 'revision == authRevision', 'client.auth.currentSession?.user.id == candidate.user.id',
                 'await applySession(candidate, revision: revision)', 'deviceUnlock.endAccountAuthentication()',
                 'finishAuthenticationOperation()']:
    assert required in flow, required
assert 'print(' not in flow and '.from(' not in flow
signout = service.split('func signOut(')[1].split('func clearError')[0]
assert '!isSigningInWithGoogle' in signout
assert 'guard !isLoading' in service.split('private func handleAuthStateChange')[1]
native = (base / 'Services/NativeGoogleSignIn.swift').read_text()
assert 'additionalScopes: nil, nonce: nonceHash' in native
assert 'restorePreviousSignIn' not in native and 'disconnect(' not in native
assert 'GIDSignInError.canceled.rawValue' in native and 'return nil' in native
assert 'defer { sdk.signOut() }' in native
assert 'url.scheme?.lowercased() == configuration.callbackScheme.lowercased()' in native
app = (root / 'Homey/HomeyApp.swift').read_text()
for required in ['NativeGoogleSignIn.handle(url)', 'PasswordRecovery.isCallback(url)', 'EmailVerification.isCallback(url)']:
    assert required in app
for view in ['LoginView.swift', 'SignUpView.swift']:
    text = (base / 'Views' / view).read_text()
    assert 'GoogleAuthenticationButton()' in text and 'AppleAuthenticationButton()' in text
info = plistlib.loads((root / 'Homey/Info.plist').read_bytes())
assert any('homeyipad' in entry['CFBundleURLSchemes'] for entry in info['CFBundleURLTypes'])
pins = json.loads((root / 'Homey.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved').read_text())['pins']
assert next(p for p in pins if p['identity'] == 'supabase-swift')['state']['version'] == '2.53.0'
assert next(p for p in pins if p['identity'] == 'googlesignin-ios')['state']['version'] == '10.1.0'
print('Passed Google nonce/token exchange, serialization, cancellation, URL routing, auth buttons and pinned SDK contracts')
