#!/usr/bin/env python3
"""Offline QR contract, camera-event policy and one-use Auth orchestration checks. No real Auth or camera/Keychain access."""
from pathlib import Path
import subprocess
import tempfile

ROOT=Path(__file__).resolve().parents[1]
QR=ROOT/'Homey/Features/Chores/HouseholdHub/QR'
def read(path): return (ROOT/path).read_text()
checks=0
def check(value,label):
 global checks
 assert value,label
 checks+=1

contract=(QR/'FamilyHubQRContract.swift').read_text()
transport=(QR/'SupabaseFamilyHubQRAuth.swift').read_text()
operation=(QR/'FamilyHubQRRedemption.swift').read_text()
scanner=(QR/'FamilyHubQRScanner.swift').read_text()
view=(QR/'FamilyHubQRSetupView.swift').read_text()
auth=read('Homey/Features/Authentication/Services/AuthenticationService.swift')
route=read('Homey/Features/Authentication/Views/AuthenticationView.swift')
check('static let signInEnabled = true' in contract,'QR activation immutable true')
check(transport.index('guard FamilyHubQRActivation.liveEnabled')<transport.index('port: SupabaseFamilyHubQRSessionPort()'),'gate before SDK port creation')
check('verifyOTP(tokenHash: tokenHash, type: .email)' in transport,'exact pinned email OTP API')
check(transport.count('verifyOTP(')==1 and operation.count('port.verify(')==1,'no blind OTP replay')
check('localPreview' not in view and 'previewValidated' not in view,'no synthetic scanner UI')
check('#if DEBUG' not in route and 'guard FamilyHubQRActivation.liveEnabled' in route and 'if FamilyHubQRActivation.liveEnabled' in route,'same gated real setup route in all configurations')
check('authentication.session == nil' in route and 'Sign out of the current account' in view,'no personal-session reuse')
method=auth.split('    func redeemFamilyHubQR(')[1].split('    func handleEmailVerification')[0]
check(method.index('guard FamilyHubQRActivation.liveEnabled')<method.index('client.auth.currentSession'),'Auth service gated before session work')
check(method.index('handlingVerification = true')<method.index('SupabaseFamilyHubQRAuth(ledger:'),'suppress SDK events before verify')
check('session == nil, currentUser == nil, client.auth.currentSession == nil' in method,'SDK and published account must be absent')
check('guard householdHubPrincipal == nil, !isFamilyHubQRSigningIn else { throw HouseholdHubError.restrictedSessionRequired }' in auth,'QR mismatch cannot reach ordinary profile bootstrap')
check('if !isFamilyHubQRSigningIn { authenticationState = .loading }' in auth,'keep setup mounted until verified commit')
check('credential.clear()' in method and 'clearSession(state: .unauthenticated)' in method,'clear failure before releasing event suppression')
for api in ['AVCaptureSession','AVCaptureDeviceInput','AVCaptureMetadataOutput','metadataObjectTypes = [.qr]','AVCaptureVideoPreviewLayer','stopRunning()','requestAccess(for: .video)']:
 check(api in scanner,api)
check('finish(value)' in scanner and scanner.index('session.stopRunning() }\n        let completion')<scanner.index('completion?(value)'),'camera stopped before candidate callback')
for hook in ['viewWillDisappear','dismantleUIViewController','willResignActiveNotification','runtimeErrorNotification','wasInterruptedNotification']:
 check(hook in scanner,hook)
check('policy.permission(allowed: allowed)' in scanner and 'visible' in scanner,'late permission guarded')
check('DispatchQueue(label:' in scanner and 'session.startRunning()' in scanner,'serial capture execution')
check('.privacySensitive()' in view and '.onDisappear { stop() }' in view and 'phase != .active { stop() }' in view,'sensitive/lifecycle teardown')
check('NavigationStack' not in view and 'Button("Cancel")' in view,'immersive scanner without nav header')
for path in QR.glob('*.swift'):
 text=path.read_text()
 for forbidden in ['print(', 'UserDefaults','UIPasteboard','openURL','UIImageWriteToSavedPhotosAlbum','PHPhotoLibrary','SecItemAdd','Data.write','analytics']:
  check(forbidden not in text,path.name+': no '+forbidden)
claim=read('Homey/Features/Chores/HouseholdHub/HouseholdHubController.swift').split('    func claim(')[1].split('    func rotate()')[0]
check(claim.index('result.home_id != expectedHome')<claim.index('try store.save(record)'),'expected QR Home checked before Keychain')
root=read('Homey/Features/Chores/HouseholdHub/HouseholdHubRootView.swift')
check('expectedHome: authentication.householdHubExpectedHomeID' in root,'expected Home into separate claim/restoration')
check('Household Devices → Authorize Device' in root and 'separate household authorization code' in root,'separate credential semantics')
check('HouseholdHubKeychainStore' not in contract+operation+transport,'QR hash never capability storage')
network=(QR/'FamilyHubQROneAttemptNetwork.swift').read_text()
check('FamilyHubQROneAttemptNetwork.sharedClientSession()' in read('Homey/Core/Supabase/SupabaseManager.swift') and '.pkce' in read('Homey/Core/Supabase/SupabaseManager.swift'),'same shared Auth client and PKCE')
check('guard FamilyHubQRActivation.liveEnabled else { return .shared }' in network,'gates OFF network identity preserved')
check('FamilyHubQRHTTPAttemptGate.shared.begin()' in transport and 'FamilyHubQRHTTPAttemptGate.shared.end(attempt)' in transport,'SDK retry lease covers verify call')
check(operation.index('ledger.reserve(hash)')<operation.index('port.verify(tokenHash:'),'consumed credential ledger before Auth')
check('completionHandler(nil)' in network,'no bearer redirect')
check('.notAllowed' in network and 'URLSessionConfiguration.ephemeral' in network,'QR network no persistent response caching')
check('NSCameraUsageDescription' in read('Homey/Info.plist') and 'Family Hub setup QR' in read('Homey/Info.plist'),'camera purpose updated')

STUB=r'''
import Foundation
@MainActor enum SDKProbe { static var accesses=0 }
struct SDKUser { let id=UUID() }
struct SDKSession { let user=SDKUser();let accessToken="inert";let isExpired=false }
struct SDKResponse { let session:SDKSession? }
enum EmailOTPType { case email }
enum SignOutScope { case local }
@MainActor struct SDKAuth {
 var currentSession:SDKSession? { SDKProbe.accesses+=1;return nil }
 func verifyOTP(tokenHash:String,type:EmailOTPType) async throws -> SDKResponse { SDKProbe.accesses+=1;throw FamilyHubQRError.unavailable }
 func user(jwt:String) async throws -> SDKUser { SDKProbe.accesses+=1;throw FamilyHubQRError.unavailable }
 func signOut(scope:SignOutScope) async throws { SDKProbe.accesses+=1 }
}
@MainActor struct SDKClient { let auth=SDKAuth() }
@MainActor final class SupabaseManager {
 static let shared=SupabaseManager()
 var client:SDKClient { SDKProbe.accesses+=1;return SDKClient() }
}
'''

def gate_variants(text):
 import re
 return re.sub(r'(?m)^(    static let \w+ = )true$', lambda m: '#if DISABLED_GATES\n'+m[1]+'false\n#else\n'+m[0]+'\n#endif', text)

with tempfile.TemporaryDirectory(prefix='homey-family-hub-qr-') as directory:
 temp=Path(directory)
 (temp/'SDK.swift').write_text(STUB)
 (temp/'Auth.swift').write_text(transport.replace('import Supabase\n',''))
 files=[str(QR/name) for name in ['FamilyHubQRContract.swift','FamilyHubQRSetupModel.swift','FamilyHubQRRedemption.swift','FamilyHubQROneAttemptNetwork.swift']]
 files += [str(temp/'SDK.swift'),str(temp/'Auth.swift')]
 files += [str(ROOT/path) for path in ['Homey/Features/Chores/HouseholdHub/HouseholdHubContracts.swift','Homey/Features/HomeOnboarding/Models/FamilyMembersActivation.swift','Homey/Features/Chores/HouseholdHub/HouseholdHubFamilyMembers.swift','Homey/Features/Chores/WeeklyTasks/WeeklyTasksModels.swift','Homey/Features/Chores/Models/ChoreEnums.swift','Tests/FamilyHubQRChecks.swift']]
 phone=ROOT.parent/'Homey-iPhone/Homey-iPhone/Features/Settings/HouseholdDevices/HouseholdDeviceProvisioningContracts.swift'
 extra_flags=[]
 if phone.exists():
  (temp/'PhoneQRContracts.swift').write_text(phone.read_text())
  (temp/'PhoneSupport.swift').write_text('import Foundation\nnonisolated enum HouseholdDeviceScope { static let project = "czddjigvnliclcjyxqoc" }\nnonisolated enum HouseholdDeviceError: Error { case invalidResponse, expired }\n')
  files += [str(temp/'PhoneQRContracts.swift'),str(temp/'PhoneSupport.swift')]
  extra_flags=['-D','PHONE_QR_CONTRACTS']
  print('Read-only current iPhone QR contract included in cross-platform serialization check',flush=True)
 for i, filename in enumerate(files):
  if filename.endswith(('FamilyHubQRContract.swift','HouseholdHubContracts.swift')):
   copy=temp/Path(filename).name
   copy.write_text(gate_variants(Path(filename).read_text()))
   files[i]=str(copy)
 for config,flags in [('Debug',['-D','DEBUG']),('Release',['-O']),('ReleaseDisabled',['-O','-D','DISABLED_GATES'])]:
  binary=temp/config
  subprocess.run(['xcrun','swiftc','-parse-as-library','-swift-version','6','-module-cache-path',str(temp/'cache'),*flags,*extra_flags,*files,'-o',str(binary)],check=True,timeout=120)
  subprocess.run([str(binary)],check=True,timeout=60)
  print(config+': production QR validation/redemption core passed',flush=True)
print(f'Family Hub QR: {checks} source boundary checks passed')
