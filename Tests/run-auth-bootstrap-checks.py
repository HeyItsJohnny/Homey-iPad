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
enum SignOutScope { case local }
@MainActor final class BootstrapAuth {
 var currentSession:Session?;var serverUser:User;var lookups=0
 var response:(() async throws -> User)?
 init(_ session:Session){currentSession=session;serverUser=session.user}
 func signOut(scope:SignOutScope) async throws { currentSession=nil }
 func user(jwt:String) async throws -> User {lookups+=1;if let response{return try await response()};return serverUser}
}
@MainActor struct BootstrapClient {let auth:BootstrapAuth}
@MainActor final class BootstrapUnlock {var bound:[UUID]=[];func bindAccount(_ id:UUID){bound.append(id)}}
@MainActor final class BootstrapVerification {var emails:[String]=[];func begin(email:String){emails.append(email)};func clear(){}}
// Independent test readiness inputs, never the production rollout constants or a hosted authorization grant.
@MainActor final class AuthenticationService {
 var authRevision:UInt64=1;var authenticationState:AuthenticationState = .loading
 var session:Session?;var currentUser:UserProfile?;var recipeSaveGeneration=UUID();var errorMessage:String?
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
 func clearSession(state:AuthenticationState){session=nil;currentUser=nil;authenticationState=state;recipeSaveGeneration=UUID()}
 func apply(_ candidate:Session,revision:UInt64=1) async {await applySession(candidate,revision:revision)}
'''
source=(ROOT/'Homey/Features/Authentication/Services/AuthenticationService.swift').read_text()
combined=STUB+block(source,'    private func applySession(')+'\n}\n'
with tempfile.TemporaryDirectory(prefix='homey-auth-bootstrap-') as directory:
 p=Path(directory);(p/'Bootstrap.swift').write_text(combined)
 files=[str(p/'Bootstrap.swift')]+[str(ROOT/f) for f in ['Homey/Features/Authentication/Models/HomeyAuthBootstrap.swift','Homey/Features/Authentication/Models/AccountSessionSupport.swift','Homey/Features/Authentication/Models/AuthenticationState.swift','Homey/Features/Authentication/Models/EmailVerification.swift','Homey/Features/Authentication/Models/PasswordRecovery.swift','Homey/Features/Authentication/Models/ProfileNameFormatter.swift','Tests/AuthBootstrapChecks.swift']]
 for mode,flags in [('Debug',['-D','DEBUG']),('Release',['-O'])]:
  binary=p/mode
  subprocess.run(['xcrun','swiftc','-parse-as-library','-swift-version','6','-module-cache-path',str(p/'cache'),*flags,*files,'-o',str(binary)],check=True,timeout=120)
  subprocess.run([str(binary)],check=True,timeout=60)
  print(mode+': actual Auth bootstrap implementation passed',flush=True)
