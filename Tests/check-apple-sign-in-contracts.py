"""Source wiring checks supplement executable policies; these aren't live Auth tests."""
from pathlib import Path
root = Path(__file__).resolve().parents[1]
def read(p): return (root / p).read_text()
base = 'Homey/Features/Authentication/'
service = read(base + 'Services/AuthenticationService.swift')
flow = service.split('func prepareAppleSignIn(')[1].split('func signIn(email:')[0]
for required in ['deviceUnlock.beginAccountAuthentication()', 'request.requestedScopes = [.email, .fullName]',
                 'request.nonce = AppleSignInSupport.hash(nonce)', 'request.state = id',
                 'credential.state == attempt.id', 'AppleSignInSupport.identityToken(credential.identityToken)',
                 'signInWithIdToken(', 'provider: .apple, idToken: token, nonce: attempt.nonce',
                 'attempt.revision == authRevision', 'await applySession(candidate, revision: attempt.revision)',
                 'deviceUnlock.endAccountAuthentication()', 'AppleSignInSupport.message(for: error)']:
    assert required in flow, required
assert flow.index('AppleSignInSupport.names(credential.fullName)') < flow.index('await client.auth.signInWithIdToken')
assert 'print(' not in flow and '.from(' not in flow
apply = service.split('private func applySession(')[1].split('func retryAccountInitialization')[0]
assert apply.index('client.auth.user(jwt: candidate.accessToken)') < apply.index('EmailVerification.permitsHomeAccess(') < apply.index('initializeProfile(')
assert 'user.id == candidate.user.id' in apply and 'deviceUnlock.bindAccount(user.id)' in apply
profile = service.split('private func initializeProfile(')[1].split('private func clearSession(')[0]
for required in ['ignoreDuplicates: true', 'AppleSignInSupport.profileRepairs(', '.eq("id", value: user.id.uuidString)',
                 'query.eq(repair.column, value: previous)', 'query.is(repair.column, value: nil)', 'revision == authRevision']:
    assert required in profile, required
assert 'signOut' not in flow and 'deviceUnlock.reset' not in flow
signout = service.split('func signOut(')[1].split('func clearError')[0]
assert 'appleAttempt?.isExchanging != true' in signout and 'cancelAppleAuthorization' in signout
for view in ['LoginView.swift', 'SignUpView.swift']:
    assert 'AppleAuthenticationButton()' in read(base + 'Views/' + view)
button = read(base + 'Views/AppleAuthenticationButton.swift')
assert 'SignInWithAppleButton(.continue)' in button and '.onDisappear' in button
route = read('Homey/Core/Routing/RootView.swift')
assert route.index('passwordRecovery.state.isPresented') < route.index('normalContent\n')
assert route.index('deviceUnlock.isEnabled && deviceUnlock.isLocked') < route.index('CompleteProfileView()') < route.index('private var authenticatedContent')
assert 'authenticationService.currentUser?.isComplete == true' in route
assert 'await homeService.loadHomes(for: userID)' in route and 'await homeService.loadMyPendingInvitations(for: userID)' in route
completion = read(base + 'Views/CompleteProfileView.swift')
assert 'updateCurrentUserProfile(' in completion and 'text: $displayName' in completion
print('Passed native Apple wiring, authoritative verification, profile preservation, serialization, routing and existing Home/invitation contracts')
