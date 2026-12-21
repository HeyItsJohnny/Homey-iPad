#!/usr/bin/env python3
"""Compile production hub/PIN core with inert Supabase and Security boundaries. No hosted RPCs or real Keychain access."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
HUB = ROOT / 'Homey/Features/Chores/HouseholdHub'
ADMIN = ROOT / 'Homey/Features/MainApp/Views'

def source(path): return (ROOT / path).read_text()

STUBS = r'''
import Foundation
import CoreFoundation
@MainActor enum SDKProbe { static var accesses = 0 }
enum AuthError: Error { case sessionMissing, jwtVerificationFailed, other }
struct PostgrestError: Error { let code: String?; let message: String }
@MainActor final class SupabaseManager {
    static let shared = SupabaseManager()
    var client: SDKClient { SDKProbe.accesses += 1; return SDKClient() }
}
struct SDKUser { let id = UUID() }
struct SDKSession { let user = SDKUser(); let accessToken = "inert"; let isExpired = false }
@MainActor struct SDKAuth {
    var session: SDKSession { get async throws { SDKProbe.accesses += 1; return SDKSession() } }
    var currentSession: SDKSession? { SDKProbe.accesses += 1; return SDKSession() }
}
@MainActor struct SDKClient {
    let auth = SDKAuth()
    func rpc<T: Encodable>(_ name: String, params: T) -> SDKQuery { SDKProbe.accesses += 1; return SDKQuery() }
}
struct SDKQuery { func execute() async throws -> SDKResponse { throw HouseholdHubError.unavailable } }
struct SDKResponse { let data: Data }

typealias OSStatus = Int32
let errSecSuccess: OSStatus = 0
let errSecItemNotFound: OSStatus = -25300
let errSecInteractionNotAllowed: OSStatus = -25308
let errSecNotAvailable: OSStatus = -25291
let kSecClass = "class", kSecClassGenericPassword = "generic-password", kSecAttrService = "service"
let kSecAttrSynchronizable = "synchronizable", kSecReturnData = "return-data", kSecMatchLimit = "match-limit"
let kSecMatchLimitAll = "all", kSecAttrAccount = "account", kSecAttrAccessible = "accessible"
let kSecAttrAccessibleWhenUnlockedThisDeviceOnly = "when-unlocked-this-device-only", kSecValueData = "data"
@MainActor enum KeychainProbe {
    static var status = errSecSuccess
    static var data: Data?
    static var lastAdded: [String:Any] = [:]
}
@MainActor func SecItemCopyMatching(_ query: CFDictionary, _ result: UnsafeMutablePointer<CFTypeRef?>) -> OSStatus {
    if KeychainProbe.status != errSecSuccess { return KeychainProbe.status }
    guard let data = KeychainProbe.data else { return errSecItemNotFound }
    result.pointee = [data] as NSArray
    return errSecSuccess
}
@MainActor func SecItemAdd(_ item: CFDictionary, _ result: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus {
    if KeychainProbe.status != errSecSuccess { return KeychainProbe.status }
    let fields = unsafeBitCast(item, to: NSDictionary.self) as! [String:Any]
    KeychainProbe.lastAdded = fields; KeychainProbe.data = fields[kSecValueData] as? Data
    return errSecSuccess
}
@MainActor func SecItemDelete(_ query: CFDictionary) -> OSStatus {
    if KeychainProbe.status != errSecSuccess { return KeychainProbe.status }
    KeychainProbe.data = nil; return errSecSuccess
}
'''
checks = 0
def check(value, label):
    global checks
    assert value, label
    checks += 1

contracts = (HUB/'HouseholdHubContracts.swift').read_text()
transport = (HUB/'HouseholdHubTransport.swift').read_text()
controller = (HUB/'HouseholdHubController.swift').read_text()
store = (HUB/'HouseholdHubCapabilityStore.swift').read_text()
pin = (ADMIN/'HomeAdminPINContracts.swift').read_text()
view = (HUB/'HouseholdHubRootView.swift').read_text()
auth = source('Homey/Features/Authentication/Services/AuthenticationService.swift')
root = source('Homey/Core/Routing/RootView.swift')
check(transport.index('guard request.enabled') < transport.index('SupabaseManager.shared.client'), 'gate before SDK access')
for flag in ['authHookVerified','enrollmentEnabled','boardReadsEnabled','completionEnabled','pinV2Authoritative']:
    check(f'static let {flag} = true' in contracts, f'{flag} reviewed active')
for text in [contracts, transport, controller, store]:
    for forbidden in ['.from(', 'service_role"\n', '.upload(', 'print(', 'UserDefaults', 'ChoresRepository(', 'DailyTaskService(']:
        check(forbidden not in text, 'no unrestricted tables/writes/logs/fallback storage')
check('kSecAttrAccessibleWhenUnlockedThisDeviceOnly' in store and 'kSecAttrSynchronizable as String: false' in store, 'device-only unsynced Keychain')
check('kSecAttrAccessGroup' not in store and 'UserDefaults' not in store, 'private capability store')
check('HouseholdHubActivation.authHookVerified && HouseholdHubActivation.enrollmentEnabled' in root, 'restricted Release root still independently gated')
check(auth.index('let restricted = try HomeyAuthBootstrap.restrictedPrincipal') < auth.index('if let restricted {') < auth.index('if HouseholdHubActivation.authHookVerified') < auth.index('let profile = try await initializeProfile'), 'unconditional verified classification before activation and personal initialization')
check('static var installed: Self { .v2 }' in pin and 'HouseholdHubActivation.pinV2Authoritative' not in pin, 'explicit ordinary PIN selector independent of restricted gates')
check('guard contract == HomeAdminPINContract.installed' in pin, 'only explicitly installed PIN contract can reach RPC')
check(pin.count('transport.unlock(') == 1, 'no legacy retry fallback')
check('extendSessionAfterAdminActivity' in source('Homey/Features/MainApp/Views/AdminAccessView.swift') and 'addingTimeInterval(295)' not in source('Homey/Features/MainApp/Views/AdminAccessView.swift'), 'server-confirmed parent expiration only')
check('get_pending_chore_approvals' not in transport and 'review_chore' not in transport and 'reward' not in transport, 'restricted capability has no normal review/reward authority')
check('get_pending_chore_approvals' not in view and 'AdminApprovalsView(' not in view, 'restricted shell does not assume ordinary approval reads')
check('weekly.invalidate()' in view and 'hub.background()' in view and 'code = ""' in view, 'scoped/background cleanup')
check('WeeklyTasksFixtureReader' not in controller+transport+view, 'no fabricated live fallback')
check('requested_pin' not in contracts and 'session_token' not in contracts, 'child capability has no parent PIN/session')
check('HomeAdminAccessController' not in controller, 'no PIN completion dependency')
check('review_chore_submission_with_admin_session' in source('Homey/Features/MainApp/Views/AdminApprovalsView.swift'), 'existing privileged review boundary')
check('HomeAdminAuthorizationFailure.requiresRelock(error)' in source('Homey/Features/MainApp/Views/AdminApprovalsView.swift'), 'review denial relocks parent')
check('HomeAdminAuthorizationFailure.requiresRelock(error)' in source('Homey/Features/MainApp/Views/AdminTripReviews.swift'), 'queue/Trip denial relocks parent')
check('scopeRequester(parentRequesterKey)' in source('Homey/Features/MainApp/Views/HomeDashboardView.swift'), 'active PIN requester scope')
# Compile all executable production logic unchanged except SDK/Security module imports.

def gate_variants(text):
 import re
 return re.sub(r'(?m)^(    static let \w+ = )true$', lambda m: '#if DISABLED_GATES\n'+m[1]+'false\n#else\n'+m[0]+'\n#endif', text)

with tempfile.TemporaryDirectory(prefix='homey-restricted-hub-') as directory:
    temp = Path(directory)
    (temp/'Boundaries.swift').write_text(STUBS)
    originals = [HUB/name for name in ['HouseholdHubContracts.swift','HouseholdHubController.swift','HouseholdHubTransport.swift','HouseholdHubCapabilityStore.swift']]
    originals += [ADMIN/'HomeAdminPINContracts.swift']
    copies = []
    for original in originals:
        target = temp/original.name
        target.write_text(gate_variants(original.read_text()).replace('import Supabase\n','').replace('import Security\n','import CoreFoundation\n'))
        copies.append(str(target))
    admin = (ADMIN/'AdminAccessView.swift').read_text().split('struct AdminAccessView: View {')[0]
    (temp/'AdminController.swift').write_text(admin.replace('import SwiftUI\n','import Foundation\n').replace('import Supabase\n',''))
    files = copies + [str(temp/'AdminController.swift'),str(temp/'Boundaries.swift')]
    files += [str(ROOT/path) for path in ['Homey/Features/HomeOnboarding/Models/FamilyMembersActivation.swift','Homey/Features/Chores/HouseholdHub/HouseholdHubFamilyMembers.swift','Homey/Features/Chores/WeeklyTasks/WeeklyTasksModels.swift','Homey/Features/Chores/WeeklyTasks/WeeklyTasksModel.swift','Homey/Features/Chores/Models/ChoreEnums.swift','Homey/Features/HomeOnboarding/Models/HomeRoles.swift','Tests/RestrictedHouseholdHubChecks.swift']]
    for configuration, flags in [('Debug',['-D','DEBUG']),('Release',['-O']),('ReleaseDisabled',['-O','-D','DISABLED_GATES'])]:
        binary = temp/configuration
        subprocess.run(['xcrun','swiftc','-parse-as-library','-swift-version','6','-module-cache-path',str(temp/'cache'),*flags,*files,'-o',str(binary)],check=True,timeout=120)
        subprocess.run([str(binary)],check=True,timeout=60)
        print(f'{configuration}: production restricted-hub/PIN core passed',flush=True)
print(f'Restricted hub / Parent PIN: {checks} source-boundary checks passed')
