#!/usr/bin/env python3
"""Actual iPad core with production ON readiness and inert SDK/Keychain; no hosted data or app run."""
import ast
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
hub = ROOT / 'Homey/Features/Chores/HouseholdHub'
models = ROOT / 'Homey/Features/HomeOnboarding/Models'
tree = ast.parse((ROOT/'Tests/run-restricted-household-hub-checks.py').read_text())
stubs = next(ast.literal_eval(n.value) for n in tree.body if isinstance(n, ast.Assign) and any(isinstance(t, ast.Name) and t.id == 'STUBS' for t in n.targets))
helpers = (ROOT/'Tests/RestrictedHouseholdHubChecks.swift').read_text().split('@main struct')[0]
with tempfile.TemporaryDirectory(prefix='homey-family-members-') as directory:
    temp = Path(directory)
    (temp/'SDK.swift').write_text(stubs)
    (temp/'Helpers.swift').write_text(helpers)
    activation = (models/'FamilyMembersActivation.swift').read_text()
    assert 'static let backendInstalled = true' in activation
    (temp/'Activation.swift').write_text(activation)
    photo = (ROOT/'Homey/Features/MainApp/Views/FamilyMemberEditorView.swift').read_text().split('enum FamilyMemberPhoto {')[1].split('struct FamilyMemberConnectionView:')[0]
    (temp/'Photo.swift').write_text('import Foundation\nimport ImageIO\nimport CoreGraphics\nimport UniformTypeIdentifiers\nstruct UIImage { let cgImage: CGImage }\nenum FamilyMemberPhoto {'+photo)
    files = [temp/'SDK.swift', temp/'Helpers.swift', temp/'Activation.swift', temp/'Photo.swift']
    carousel = (ROOT/'Homey/Features/Chores/ChoresHomeHubView.swift').read_text()
    start = carousel.index('nonisolated struct ChoresMemberCardLayout {')
    end = carousel.index('\nprivate struct MemberChoreRow:', start)
    (temp/'CarouselLayout.swift').write_text('import Foundation\n'+carousel[start:end])
    files.append(temp/'CarouselLayout.swift')
    for name in ['HouseholdHubContracts.swift','HouseholdHubController.swift','HouseholdHubTransport.swift','HouseholdHubCapabilityStore.swift','HouseholdHubFamilyMembers.swift']:
        original = hub/name
        target = temp/name
        target.write_text(original.read_text().replace('import Supabase\n','').replace('import Security\n','import CoreFoundation\n'))
        files.append(target)
    files += [models/'FamilyMemberContracts.swift', models/'HomeMemberDisplay.swift', models/'HomeRoles.swift']
    files += [ROOT/'Homey/Features/Chores/WeeklyTasks'/name for name in ['WeeklyTasksModels.swift','WeeklyTasksModel.swift']]
    files += [ROOT/'Homey/Features/Chores/Models/ChoreEnums.swift', ROOT/'Tests/FamilyMembersChecks.swift']
    # Fixture helper also declares parent PIN spies; compile their actual production contracts/controller.
    pin = ROOT/'Homey/Features/MainApp/Views'
    (temp/'PIN.swift').write_text((pin/'HomeAdminPINContracts.swift').read_text().replace('import Supabase\n',''))
    admin = (pin/'AdminAccessView.swift').read_text().split('struct AdminAccessView: View {')[0]
    (temp/'Admin.swift').write_text(admin.replace('import SwiftUI\n','import Foundation\n').replace('import Supabase\n',''))
    files += [temp/'PIN.swift', temp/'Admin.swift']
    for mode, flags in [('Debug',['-D','DEBUG']),('Release',['-O'])]:
        binary = temp/mode
        subprocess.run(['xcrun','swiftc','-parse-as-library','-swift-version','6','-module-cache-path',str(temp/'cache'),*flags,*map(str,files),'-o',str(binary)],check=True,timeout=180)
        subprocess.run([str(binary)],check=True,timeout=60)
        print(mode+': actual iPad Family Members core passed', flush=True)
    # Preserve a disabled-policy negative in an isolated test copy: deny before even the inert SDK.
    (temp/'Activation.swift').write_text(activation.replace('backendInstalled = true','backendInstalled = false'))
    (temp/'Off.swift').write_text('''import Foundation
@main struct Off {
 @MainActor static func main() async throws {
  let request = HouseholdHubRequest.familyMembers(capability: .init(value: "synthetic"))
  precondition(!request.enabled)
  let principal = HouseholdHubPrincipal(project: "czddjigvnliclcjyxqoc", userID: UUID(), sessionID: UUID(), authExpiresAt: Date().addingTimeInterval(3600))
  do { _ = try await SupabaseHouseholdHubTransport().send(request, principal: principal); preconditionFailure("unverified backend accepted") }
  catch HouseholdHubError.unavailable {}
  precondition(SDKProbe.accesses == 0)
  print("PASS: isolated OFF readiness denies roster before SDK access")
 }
}''')
    off_files = [f for f in files if f.name != 'FamilyMembersChecks.swift'] + [temp/'Off.swift']
    subprocess.run(['xcrun','swiftc','-parse-as-library','-swift-version','6','-module-cache-path',str(temp/'cache'),'-O',*map(str,off_files),'-o',str(temp/'Off')],check=True,timeout=180)
    subprocess.run([str(temp/'Off')],check=True,timeout=60)

source = (hub/'HouseholdHubController.swift').read_text()
assert 'readID == requestedRead' in source and 'try current(requestEpoch, activePrincipal)' in source
assert 'familyMembers = []; selectedFamilyMemberID = nil' in source
request = (hub/'HouseholdHubContracts.swift').read_text()
assert 'case .familyMembers: return FamilyMembersActivation.backendInstalled' in request
for path in [hub/'HouseholdHubFamilyMembers.swift', hub/'HouseholdHubTransport.swift']:
    text = path.read_text()
    assert '.from(' not in text and 'auth_user_id' not in text and 'email' not in text.replace('No email','')
home = (ROOT/'Homey/Features/HomeOnboarding/Services/HomeService.swift').read_text()
assert 'client.rpc("get_family_chore_members"' in home and 'response.authUserID == currentUser.id' in home
assert 'currentMembershipForSelectedHome' in home and '"get_home_members"' in home
pin = (ROOT/'Homey/Features/MainApp/Views/HomeAdminPINContracts.swift').read_text()
assert 'static var installed: Self { .v2 }' in pin and 'FamilyMembersActivation' not in pin
print('PASS: Family Members gate, narrow transport, Auth/beneficiary separation and stale-scope boundaries')
