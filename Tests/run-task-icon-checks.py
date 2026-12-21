#!/usr/bin/env python3
"""Canonical local assets plus actual production catalog/DTO/persistence. No app or hosted calls."""
from pathlib import Path
import hashlib,json,subprocess,tempfile,shutil
R=Path(__file__).resolve().parents[1]
PHONE=R.parent/'Homey-iPhone'
C=json.loads((R/'SharedTaskIcons/catalog.v1.json').read_text())
assert len(C['icons'])==81 and C['version']==1
assert (R/'SharedTaskIcons/catalog.v1.json').read_bytes()==(PHONE/'SharedTaskIcons/catalog.v1.json').read_bytes()
for icon in C['icons']:
    relative='Homey/Assets.xcassets/TaskIcons/'+icon['asset']+'.imageset'
    data=(R/relative/'icon.svg').read_bytes()
    assert hashlib.sha256(data).hexdigest()==icon['sha256']
    assert data==(PHONE/relative.replace('Homey/','Homey-iPhone/',1)/'icon.svg').read_bytes()
    assert (R/relative/'Contents.json').read_bytes()==(PHONE/relative.replace('Homey/','Homey-iPhone/',1)/'Contents.json').read_bytes()
    for banned in [b'<script',b'<image',b'<foreignObject',b'href=']:assert banned not in data
assert json.loads((R/'Homey/Resources/TaskIcons/catalog.v1.json').read_text())==C
assert (R/'Homey/Resources/TaskIcons/catalog.v1.json').read_bytes()==(PHONE/'Homey-iPhone/Resources/TaskIcons/catalog.v1.json').read_bytes()
assert (R/'Homey/Resources/TaskIcons/Tabler-LICENSE.txt').read_bytes()==(PHONE/'SharedTaskIcons/Tabler-LICENSE.txt').read_bytes()
# Activation is independently authorized per platform; all generated mappings remain identical.
assert (R/'Homey/Features/Chores/Icons/TaskIconCatalog.swift').read_text()==(PHONE/'Homey-iPhone/Features/Chores/Icons/TaskIconCatalog.swift').read_text().replace('hostedContractsVerified = false','hostedContractsVerified = true')
print('PASS: 81 exact iPhone SVG/catalog identities and asset hashes; full MIT license parity',flush=True)

def block(text,marker):
    a=text.index(marker);b=text.index('{',a);depth=1;i=b+1
    while depth:
        depth += (text[i]=='{')-(text[i]=='}');i+=1
    return text[a:i]

STUB='''
import Foundation
@MainActor enum Probe {
 static var actor=UUID(),sid=UUID(),result=UUID(),role="authenticated",names:[String]=[],payloads:[[String:Any]]=[],authCalls=0,fail=false
 static var token:String {
  let d=try! JSONSerialization.data(withJSONObject:["sub":actor.uuidString,"session_id":sid.uuidString,"role":"authenticated","iss":"https://czddjigvnliclcjyxqoc.supabase.co/auth/v1","exp":Date().addingTimeInterval(3600).timeIntervalSince1970])
  return "synthetic."+d.base64EncodedString().replacingOccurrences(of:"=",with:"").replacingOccurrences(of:"+",with:"-").replacingOccurrences(of:"/",with:"_")+".unsigned"
 }
}
struct PostgrestError:Error {let code:String?;let message:String;let detail:String?}
struct SDKUser {let id:UUID;let role:String?;let isAnonymous=false;let emailConfirmedAt:Date?=Date()}
struct SDKSession {let user:SDKUser;let accessToken:String;let isExpired=false}
@MainActor struct SDKAuth {
 var currentSession:SDKSession? {SDKSession(user:.init(id:Probe.actor,role:Probe.role),accessToken:Probe.token)}
 var session:SDKSession {get async throws {Probe.authCalls+=1;return currentSession!}}
 func user(jwt:String) async throws -> SDKUser {Probe.authCalls+=1;return .init(id:Probe.actor,role:Probe.role)}
}
@MainActor struct SDKClient {
 let auth=SDKAuth()
 func rpc<T:Encodable>(_ name:String,params:T)->SDKQuery {
  Probe.names.append(name);Probe.payloads.append(try! JSONSerialization.jsonObject(with:JSONEncoder().encode(params)) as! [String:Any]);return SDKQuery()
 }
}
enum SDKError:Error {case failed}
@MainActor struct SDKQuery {func execute() async throws -> SDKResponse {if Probe.fail {throw SDKError.failed};return .init(value:Probe.result)}}
struct SDKResponse {let value:UUID}
@MainActor final class SupabaseManager {static let shared=SupabaseManager();let client=SDKClient()}
'''
with tempfile.TemporaryDirectory(prefix='homey-ipad-task-icons-') as directory:
    temp=Path(directory)
    generator=temp/'SharedTaskIcons';generator.mkdir()
    shutil.copyfile(R/'SharedTaskIcons/catalog.v1.json',generator/'catalog.v1.json')
    shutil.copyfile(R/'SharedTaskIcons/generate.py',generator/'generate.py')
    (temp/'Homey/Features/Chores/Icons').mkdir(parents=True);(temp/'Homey/Resources/TaskIcons').mkdir(parents=True)
    subprocess.run(['python3',str(generator/'generate.py')],check=True)
    assert (temp/'Homey/Features/Chores/Icons/TaskIconCatalog.swift').read_bytes()==(R/'Homey/Features/Chores/Icons/TaskIconCatalog.swift').read_bytes()
    print('PASS: canonical generator reproduces the identical catalog; no manual second list',flush=True)
    (temp/'SDK.swift').write_text(STUB)
    picker=(R/'Homey/Features/Chores/Icons/TaskIconPicker.swift').read_text()
    # Execute the production tap action with an inert parent draft and dismissal probe.
    (temp/'PickerAction.swift').write_text('''
@MainActor final class IconPickerProbe {
 var selection: String? = "broom"
 var dismissedSelections: [String?] = []
 func dismiss() { dismissedSelections.append(selection) }
''' + block(picker,'private func select(').replace('private func', 'func', 1) + '\n}')
    (temp/'Persistence.swift').write_text((R/'Homey/Features/Chores/Icons/TaskIconPersistence.swift').read_text().replace('import Supabase\n',''))
    repo=(R/'Homey/Features/Chores/Data/ChoresRepository.swift').read_text()
    (temp/'Parameters.swift').write_text('import Foundation\n'+block(repo,'struct SaveChoreTemplateRPCParameters:'))
    (temp/'Calendar.swift').write_text('import Foundation\n'+block((R/'Homey/Features/Calendar/Models/CalendarModels.swift').read_text(),'enum CalendarDateOnlyFormatter'))
    (temp/'Errors.swift').write_text((R/'Homey/Features/Chores/Support/ChoreRepositoryError.swift').read_text().replace('import PostgREST',''))
    files=[temp/'SDK.swift',temp/'PickerAction.swift',temp/'Persistence.swift',temp/'Parameters.swift',temp/'Calendar.swift',temp/'Errors.swift']
    files += [R/p for p in ['Homey/Features/Chores/Models/ChoreEnums.swift','Homey/Features/Chores/Models/ChoreModels.swift','Homey/Features/Chores/Support/ChoreDateFormatters.swift','Homey/Features/Chores/Drafts/ChoreTemplateDraft.swift','Homey/Features/Chores/DailyTaskModels.swift','Homey/Features/Chores/WeeklyTasks/WeeklyTasksModels.swift','Homey/Features/Chores/HouseholdHub/HouseholdHubContracts.swift','Homey/Features/HomeOnboarding/Models/FamilyMembersActivation.swift','Homey/Features/Authentication/Models/HomeyAuthBootstrap.swift','Tests/TaskIconChecks.swift']]
    catalog=(R/'Homey/Features/Chores/Icons/TaskIconCatalog.swift').read_text()
    files += [temp/'Catalog.swift']
    assert 'static let hostedContractsVerified = true' in catalog
    for label,flags,on in [('Debug',['-D','DEBUG'],True),('Release',['-O'],True),('IsolatedOFF',['-O'],False)]:
        (temp/'Catalog.swift').write_text(catalog if on else catalog.replace('hostedContractsVerified = true','hostedContractsVerified = false'))
        binary=temp/label
        subprocess.run(['xcrun','swiftc','-enable-bare-slash-regex','-parse-as-library','-module-cache-path',str(temp/'cache'),*flags,*map(str,files),'-o',str(binary)],check=True,timeout=180)
        subprocess.run([str(binary)],check=True,timeout=60)
        print(label+': production icon core passed',flush=True)
picker=(R/'Homey/Features/Chores/Icons/TaskIconPicker.swift').read_text()
assert 'Button { select(nil) }' in picker and 'Button { select(icon.id) }' in picker
select=block(picker,'private func select(')
assert 'selection = key' in select and select.index('selection = key') < select.index('dismiss()')
assert 'guard TaskIconActivation.hostedContractsVerified else { return }' in select
assert 'Button("Cancel") { dismiss() }' in picker and 'Button("Done")' not in picker
assert '@State private var draft' not in picker and picker.count('selection = ') == 1
assert all(s not in picker for s in ['TaskIconPersistence', 'Supabase', '.onDisappear', '.onChange', 'onDismiss:'])
assert 'typeSize.isAccessibilitySize' in picker and '.isSelected' in picker and '.fixedSize(horizontal: false, vertical: true)' in picker
assert '.disabled(!TaskIconActivation.hostedContractsVerified)' in picker and 'HomeyColors' not in picker
restricted=(R/'Homey/Features/Chores/HouseholdHub/HouseholdHubTransport.swift').read_text()
assert 'TaskIconPersistence' not in restricted and 'set_task_icon' not in restricted
meta=(R/'Homey/Features/Chores/Icons/TaskIconMetadataEditor.swift').read_text()
assert 'TaskIconPersistence.set(' in meta and all(s not in meta for s in ['generateOccurrences(', 'replaceFutureOccurrences(', 'refreshFutureOccurrenceAssignees('])
assert 'Button("Save")' in meta and '.interactiveDismissDisabled(saving)' in meta
assert meta.index('try await TaskIconPersistence.set(') < meta.index('NotificationCenter.default.post(')
assert 'catch { message = "Couldn\'t confirm the icon change.' in meta
print('PASS: one-tap draft selection/Default then dismiss; Cancel has no writes; search/accessibility/theme and metadata-only/restricted boundaries')
