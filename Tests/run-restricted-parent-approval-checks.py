#!/usr/bin/env python3
"""Compile actual protected-queue/PIN core with inert SDK and synthetic server responses; no SQL or real PINs."""
from pathlib import Path
import subprocess
import tempfile
ROOT=Path(__file__).resolve().parents[1]
FEATURE=ROOT/'Homey/Features/Chores/HouseholdHub/Approvals'
def read(path):return (ROOT/path).read_text()
STUB=r'''
import Foundation
@MainActor enum SDKProbe { static var accesses=0 }
struct PostgrestError: Error { let code:String?;let message:String }
enum AuthError: Error { case sessionMissing }
struct SDKUser {let id=UUID()}
struct SDKSession {let user=SDKUser();let accessToken="inert";let isExpired=false}
@MainActor struct SDKAuth {
 var session:SDKSession { get async throws { SDKProbe.accesses+=1;throw AuthError.sessionMissing } }
 var currentSession:SDKSession? { SDKProbe.accesses+=1;return nil }
}
@MainActor struct SDKClient {
 let auth=SDKAuth()
 func rpc<T:Encodable>(_ name:String,params:T) -> SDKQuery {SDKProbe.accesses+=1;return SDKQuery()}
}
struct SDKQuery {func execute() async throws -> SDKResponse {throw RestrictedApprovalError.unavailable}}
struct SDKResponse {let data:Data;var value:UUID {preconditionFailure("No live RPC")}}
@MainActor final class SupabaseManager {
 static let shared=SupabaseManager()
 var client:SDKClient {SDKProbe.accesses+=1;return SDKClient()}
}
'''
checks=0
def check(value,label):
 global checks
 assert value,label
 checks+=1
contracts=(FEATURE/'RestrictedApprovalContracts.swift').read_text()
service=(FEATURE/'RestrictedApprovalService.swift').read_text()
model=(FEATURE/'RestrictedApprovalModel.swift').read_text()
view=(FEATURE/'RestrictedApprovalView.swift').read_text()
check(not (FEATURE/'RestrictedApprovalPreview.swift').exists(),'synthetic app approval service/PIN/view removed')
root=read('Homey/Features/Chores/HouseholdHub/HouseholdHubRootView.swift')
pin=read('Homey/Features/MainApp/Views/HomeAdminPINEntryView.swift')
for flag in ['readContractInstalled','queueReadsEnabled','reviewEnabled']:
 check(f'static let {flag} = true' in contracts,flag+' reviewed active')
check(service.index('guard RestrictedApprovalActivation.available')<service.index('SupabaseManager.shared.client'),'adapter activation check before SDK')
check('HomeAdminSessionService(contract: .v2)' in service and 'HomeAdminSessionService.isValidPIN' not in service,'existing V2 server service, no second PIN verifier')
check('guard RestrictedApprovalActivation.available, homeID == context.homeID' in service,'restricted PIN guarded before client')
for name in ['get_household_hub_parent_approvals','review_chore_submission_with_admin_session']:
 check(name in service,name+' exact RPC')
for forbidden in ['.from(', 'get_pending_chore_approvals','requested_capability','complete_household_hub_assignment','reward_redemption','chore_point_transactions']:
 check(forbidden not in service, 'no unrestricted API or capability/points authority: '+forbidden)
check('encodeNil(forKey: .points)' in contracts and 'encodeNil(forKey: .note)' in contracts,'null points/note')
check('rows.count + page.items.count <= 200' in model and 'items.count <= 25' in contracts,'bounded client/response pagination')
check('parent.hasSession(session, homeID: context.homeID, generation: generation)' in model,'actual PIN controller scope required')
check('parent.authorizationGeneration' in view and 'case .unlocked(let session)' in view,'server-confirmed session state into queue')
check('HomeAdminPINEntryView(' in view and 'forceVertical: true' in view,'same adaptive keypad')
check('HomeAdminPINEntryView(' in read('Homey/Features/MainApp/Views/AdminAccessView.swift'),'normal PIN UI reuses extracted keypad')
check('enteredPIN = ""' in pin and '.onDisappear' in pin,'transient PIN clearing')
check('await model.review(row.id, decision: .approved)' in view and '.needsRedo)' in view,'selected submission actions')
check('row.requires_photo' in view and 'Photo review is not available' in contracts,'photo review fails closed')
check('.privacySensitive()' in view and 'phase != .active { close() }' in view,'background privacy/relock')
check('await refreshBoard(context)' in model and 'await refresh()' in model,'authoritative queue and board reloads')
check('Pending Approvals' in root and '.disabled(!RestrictedApprovalActivation.available)' in root,'gated family indicator')
check('weekly.rows.filter { $0.status == .awaitingApproval }' in root,'indicator only already visible week statuses')
check('RestrictedApprovalPreviewView' not in root and 'HouseholdHubEnrollmentUnavailableView' not in root,'developer preview entry and placeholder removed')
check('isPreview' not in service+model+view and 'Sample data' not in view,'no preview authority/UI bypass')
check('if !RestrictedApprovalActivation.available' in view and '!RestrictedApprovalActivation.reviewEnabled' in view,'all presentation/actions enforce real activation gates')
check('HomeAdminAccessController(service: RestrictedHubParentPINService(context: context))' in view,'view constructs genuine scoped PIN service')
for file in FEATURE.glob('*.swift'):
 text=file.read_text()
 for forbidden in ['print(', 'UserDefaults','SecItemAdd','AsyncImage','UIImageWrite','upload(', 'URLSession.shared.data']:
  check(forbidden not in text,file.name+': no '+forbidden)
import json
installed=json.loads(read('Docs/HomeyPhase5BEvidence/InstalledContracts.json'))
s7=next(row for row in installed['routines'] if row['name']=='get_household_hub_parent_approvals')
check(s7['result']=='jsonb' and 'requested_session_token text' in s7['arguments'],'installed S7 protected reader contract verified')
check('homey_household_hub=X/' in s7['acl'] and 'authenticated=X/' not in s7['acl'],'S7 restricted-only client grant verified')
check('Homey-iPhone' in read('Docs/WeeklyTasksPhase3IParentApprovalReadContract.md'),'single backend owner')

def gate_variants(text):
 import re
 return re.sub(r'(?m)^(    static let \w+ = )true$', lambda m: '#if DISABLED_GATES\n'+m[1]+'false\n#else\n'+m[0]+'\n#endif', text)

with tempfile.TemporaryDirectory(prefix='homey-parent-approvals-') as directory:
 temp=Path(directory)
 (temp/'SDK.swift').write_text(STUB)
 copied=[]
 for original in [FEATURE/'RestrictedApprovalContracts.swift',FEATURE/'RestrictedApprovalService.swift',FEATURE/'RestrictedApprovalModel.swift',ROOT/'Homey/Features/MainApp/Views/HomeAdminPINContracts.swift']:
  target=temp/original.name;target.write_text(gate_variants(original.read_text()).replace('import Supabase\n',''));copied.append(str(target))
 admin=read('Homey/Features/MainApp/Views/AdminAccessView.swift').split('struct AdminAccessView: View {')[0]
 (temp/'AdminController.swift').write_text(admin.replace('import SwiftUI\n','import Foundation\n').replace('import Supabase\n',''))
 files=copied+[str(temp/'SDK.swift'),str(temp/'AdminController.swift')]
 files += [str(ROOT/p) for p in ['Homey/Features/Chores/HouseholdHub/HouseholdHubContracts.swift','Homey/Features/HomeOnboarding/Models/FamilyMembersActivation.swift','Homey/Features/Chores/HouseholdHub/HouseholdHubFamilyMembers.swift','Homey/Features/Chores/WeeklyTasks/WeeklyTasksModels.swift','Homey/Features/Chores/Models/ChoreEnums.swift','Homey/Features/HomeOnboarding/Models/HomeRoles.swift','Tests/RestrictedParentApprovalChecks.swift']]
 for config,flags in [('Debug',['-D','DEBUG']),('Release',['-O']),('ReleaseDisabled',['-O','-D','DISABLED_GATES'])]:
  binary=temp/config
  subprocess.run(['xcrun','swiftc','-parse-as-library','-swift-version','6','-module-cache-path',str(temp/'cache'),*flags,*files,'-o',str(binary)],check=True,timeout=120)
  subprocess.run([str(binary)],check=True,timeout=60)
  print(config+': production restricted queue/PIN core passed',flush=True)
print(f'Restricted parent approvals: {checks} source boundary checks passed')
