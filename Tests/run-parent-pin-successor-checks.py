#!/usr/bin/env python3
"""Compile actual official PIN V2 service, transport and controller in standalone Debug/Release modes; inert SDK only."""
from pathlib import Path
import subprocess, tempfile
ROOT = Path(__file__).resolve().parents[1]
ADMIN = ROOT/'Homey/Features/MainApp/Views'
STUB = r'''
import Foundation
struct PostgrestError: Error { let code: String?; let message: String }
struct SDKUser { var id: UUID }
struct SDKSession {
 var user = SDKUser(id: UUID()); var sid = UUID(); var isExpired = false
 var accessToken: String { "header." + (try! JSONSerialization.data(withJSONObject:["session_id":sid.uuidString])).base64EncodedString() + ".signature" }
}
@MainActor enum SDKProbe {
 static var session: SDKSession? = SDKSession()
 static var names: [String] = []; static var payloads: [Data] = []
 static var response: () async throws -> Data = { Data() }
}
@MainActor struct SDKAuth {
 var session: SDKSession { get async throws { guard let s = SDKProbe.session else { throw URLError(.userAuthenticationRequired) }; return s } }
 var currentSession: SDKSession? { SDKProbe.session }
}
@MainActor struct SDKClient {
 let auth = SDKAuth()
 func rpc<T: Encodable>(_ name: String, params: T) throws -> SDKQuery {
  SDKProbe.names.append(name); SDKProbe.payloads.append(try JSONEncoder().encode(params)); return SDKQuery()
 }
}
@MainActor struct SDKQuery { func execute() async throws -> SDKResponse { SDKResponse(data:try await SDKProbe.response()) } }
struct SDKResponse { let data: Data }
@MainActor final class SupabaseManager { static let shared = SupabaseManager(); let client = SDKClient() }
'''
# Production source extraction: only unavailable SDK/UI imports and the View are excluded.
with tempfile.TemporaryDirectory(prefix='homey-pin-successor-') as directory:
 p = Path(directory)
 (p/'SDK.swift').write_text(STUB)
 (p/'PIN.swift').write_text((ADMIN/'HomeAdminPINContracts.swift').read_text().replace('import Supabase\n',''))
 (p/'Controller.swift').write_text((ADMIN/'AdminAccessView.swift').read_text().split('struct AdminAccessView: View {')[0].replace('import SwiftUI\n','import Foundation\n').replace('import Supabase\n',''))
 files = [str(p/f) for f in ['SDK.swift','PIN.swift','Controller.swift']]
 files += [str(ROOT/f) for f in ['Homey/Features/Chores/HouseholdHub/HouseholdHubContracts.swift','Homey/Features/HomeOnboarding/Models/FamilyMembersActivation.swift','Homey/Features/Chores/HouseholdHub/HouseholdHubFamilyMembers.swift','Homey/Features/Chores/WeeklyTasks/WeeklyTasksModels.swift','Homey/Features/Chores/Models/ChoreEnums.swift','Homey/Features/HomeOnboarding/Models/HomeRoles.swift','Tests/ParentPINSuccessorChecks.swift']]
 base = ['xcrun','swiftc','-parse-as-library','-swift-version','6','-module-cache-path',str(p/'cache')]
 for mode, flags in [('Debug',['-D','DEBUG']),('Release',['-O'])]:
  binary=p/mode
  subprocess.run(base+flags+files+['-o',str(binary)],check=True,timeout=120)
  subprocess.run([str(binary),mode],check=True,timeout=60)
print('PASS: official Debug/Release core always selects V2, including stale-contract rejection before SDK access')
