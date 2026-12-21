#!/usr/bin/env python3
"""Execute the actual applySession implementation with inert SDK/profile dependencies. No app or hosted Auth."""
from pathlib import Path
import subprocess,tempfile
ROOT=Path(__file__).resolve().parents[1]
def block(text,marker):
 start=text.index(marker);pos=text.index('{',start)+1;depth=1
 while depth:
  if text[pos]=='{':depth+=1
  elif text[pos]=='}':depth-=1
  pos+=1
 return text[start:pos]
STUB=r'''
import Foundation
struct User { var id:UUID; var role:String?;var email:String?="synthetic@example.invalid";var emailConfirmedAt:Date?=Date();var isAnonymous=false }
struct Session {var user:User;var accessToken:String;var isExpired=false}
struct UserProfile {var id:UUID;var avatarURL:URL?=nil;func withAvatarURL(_ url:URL?)->Self {self}}
enum FamilyHubQRError:Error {case identity}
@MainActor final class BootstrapAuth {
 var currentSession:Session?;var serverUser:User;var lookups=0
 var response:(() async throws -> User)?
 init(_ session:Session){currentSession=session;serverUser=session.user}
 func user(jwt:String) async throws -> User {lookups+=1;if let response{return try await response()};return serverUser}
}
@MainActor struct BootstrapClient {let auth:BootstrapAuth}
@MainActor final class BootstrapUnlock {var bound:[UUID]=[];func bindAccount(_ id:UUID){bound.append(id)}}
@MainActor final class BootstrapVerification {var emails:[String]=[];func begin(email:String){emails.append(email)};func clear(){}}
// Independent test readiness inputs, never the production rollout constants or a hosted authorization grant.
@MainActor enum HouseholdHubActivation {static var authHookVerified=false;static var enrollmentEnabled=false}
@MainActor final class AuthenticationService {
 var authRevision:UInt64=1;var authenticationState:AuthenticationState = .loading
 var session:Session?;var currentUser:UserProfile?;var householdHubPrincipal:HouseholdHubPrincipal?
 var householdHubExpectedHomeID:UUID?;var householdHubExpectedSessionID:UUID?
 var isFamilyHubQRSigningIn=false;var recipeSaveGeneration=UUID();var errorMessage:String?
 var hasLoadedPasskeys=false;var passkeyStatusRevision=0;var profileCalls=0;var passkeyClears=0
 var profileFailure=false;var profileResponse:(() async throws -> Void)?
 let client:BootstrapClient;let deviceUnlock=BootstrapUnlock();let verification=BootstrapVerification()
 init(_ session:Session){client=BootstrapClient(auth:BootstrapAuth(session))}
 func clearPasskeyPresentationState(){passkeyClears+=1}
 func initializeProfile(user:User,revision:UInt64) async throws -> UserProfile {
  profileCalls+=1;if let profileResponse {try await profileResponse()};if profileFailure{throw URLError(.timedOut)};return UserProfile(id:user.id)
 }
 func cacheBustedURL(_ url:URL)->URL {url}
 func offerPasskeySetupIfNeeded(){}
 func clearSession(state:AuthenticationState){session=nil;currentUser=nil;householdHubPrincipal=nil;authenticationState=state;recipeSaveGeneration=UUID()}
 func apply(_ candidate:Session,revision:UInt64=1) async {await applySession(candidate,revision:revision)}
'''
source=(ROOT/'Homey/Features/Authentication/Services/AuthenticationService.swift').read_text()
contracts=(ROOT/'Homey/Features/Chores/HouseholdHub/HouseholdHubContracts.swift').read_text()
# Compile actual principal/error definitions; replace only immutable rollout constants with isolated readiness inputs.
contracts=block(contracts,'nonisolated enum HouseholdHubError')+'\n'+block(contracts,'nonisolated struct HouseholdHubPrincipal')
combined=STUB+block(source,'    private func applySession(')+'\n}\n'+contracts
with tempfile.TemporaryDirectory(prefix='homey-auth-bootstrap-') as directory:
 p=Path(directory);(p/'Bootstrap.swift').write_text(combined)
 files=[str(p/'Bootstrap.swift')]+[str(ROOT/f) for f in ['Homey/Features/Authentication/Models/HomeyAuthBootstrap.swift','Homey/Features/Authentication/Models/AuthenticationState.swift','Homey/Features/Authentication/Models/EmailVerification.swift','Homey/Features/Authentication/Models/PasswordRecovery.swift','Homey/Features/Authentication/Models/ProfileNameFormatter.swift','Tests/AuthBootstrapChecks.swift']]
 for mode,flags in [('Debug',['-D','DEBUG']),('Release',['-O'])]:
  binary=p/mode
  subprocess.run(['xcrun','swiftc','-parse-as-library','-swift-version','6','-module-cache-path',str(p/'cache'),*flags,*files,'-o',str(binary)],check=True,timeout=120)
  subprocess.run([str(binary)],check=True,timeout=60)
  print(mode+': actual Auth bootstrap implementation passed',flush=True)
apply=block(source,'    private func applySession(')
root=(ROOT/'Homey/Core/Routing/RootView.swift').read_text()
app=(ROOT/'Homey/HomeyApp.swift').read_text()
helper=(ROOT/'Homey/Features/Authentication/Models/HomeyAuthBootstrap.swift').read_text()
assert apply.index('client.auth.user(jwt:') < apply.index('HomeyAuthBootstrap.restrictedPrincipal(') < apply.index('if let restricted {') < apply.index('if HouseholdHubActivation.authHookVerified') < apply.index('let profile = try await initializeProfile')
assert 'verifiedRole: user.role' in apply and 'verifiedRole: candidate.user.role' not in apply
assert 'try? HouseholdHubPrincipal.parse' not in apply
assert 'case .restrictedUnavailable:' in root
route=root.split('        case .authenticated:')[1].split('    private var restrictedUnavailableContent:')[0]
assert route.index('if let principal = authenticationService.householdHubPrincipal') < route.index('CompleteProfileView()')
unavailable=root.split('    private var restrictedUnavailableContent:')[1].split('    private var authenticatedContent:')[0]
assert 'Try Again' in unavailable and 'Sign Out' in unavailable
assert all(name not in unavailable for name in ['HomeOnboardingView','CompleteProfileView','authenticatedContent','loadHomes'])
assert 'state == .restrictedUnavailable' in root and 'homeService.clearAuthenticatedState()' in root
assert 'householdHubPrincipal == nil' in app and '.userMetadata' not in helper and '["user_metadata"]' not in helper
assert 'wasRestricted ? .restrictedUnavailable' in source
assert 'householdHubPrincipal != nil || authenticationState == .restrictedUnavailable' in block(source,'    func refreshSession(')
print('PASS: unconditional verified classification, real unavailable route, personal-data isolation and restore/refresh wiring')
