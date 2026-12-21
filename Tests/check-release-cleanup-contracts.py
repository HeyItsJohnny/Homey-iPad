#!/usr/bin/env python3
"""Offline app-boundary checks: no development routes, synthetic credentials, or private diagnostics."""
from pathlib import Path
import re,json,subprocess
ROOT=Path(__file__).resolve().parents[1]
app=ROOT/'Homey'
checks=0
def check(ok,label):
 global checks
 assert ok,label
 checks+=1
removed=['WeeklyTasksPreviewView','WeeklyTasksFixtureReader','RestrictedApprovalPreviewView','RestrictedApprovalPreviewService','RestrictedApprovalPreviewPIN','HouseholdHubEnrollmentUnavailableView','previewRouteEnabled','previewValidated','localPreview']
for p in app.rglob('*.swift'):
 text=p.read_text()
 for name in removed: check(name not in text,p.name+': no '+name)
 # Keep legitimate SwiftUI #Preview and operational diagnostics; all runtime prints remain private.
 stack=[]
 for line in text.splitlines():
  directive=line.strip()
  if directive.startswith('#if '):stack.append(directive)
  elif directive.startswith(('#else','#elseif')):
   if stack:stack[-1]=directive
  elif directive=='#endif':
   if stack:stack.pop()
  if re.search(r'\bprint\(',line):
   check('#if DEBUG' in stack,p.name+': logging compiled only in Debug')
   check(re.fullmatch(r'\s*print\("(?:[^"\\]|\\\((?:[\w.]+\.count|[\w.]*[Cc]ount)\))*"\)\s*',line) is not None,p.name+': static/count-only diagnostic; no names/IDs/bodies/secrets')
 for forbidden in ['debugPrint(', 'dump(']:check(forbidden not in text,p.name+': no unstructured logging')
hub=(app/'Features/Chores/ChoresHomeHubView.swift').read_text()
check('Developer Preview' not in hub and 'showsWeeklyTasksPreview' not in hub,'no Chores developer state/menu')
check('fetchPendingSubmission' not in hub,'no diagnostic-only unsubmit read')
check('logApprovalQueueMismatchIfNeeded' not in (app/'Features/Chores/HouseChoresView.swift').read_text(),'no diagnostic-only queue fetch/task')
qr=(app/'Features/Chores/HouseholdHub/QR/FamilyHubQRSetupModel.swift').read_text()
check(qr.index('guard FamilyHubQRActivation.liveEnabled')<qr.index('auth.redeemFamilyHubQR'),'real QR gate before Auth')
check('credential.clear(); throw FamilyHubQRError.unavailable' in qr,'disabled QR clears bearer and cannot report fake validation/success')
view=(app/'Features/Chores/HouseholdHub/Approvals/RestrictedApprovalView.swift').read_text()
check('isPreview' not in view and 'pinService:' not in view,'no preview gate bypass or synthetic UI service injection')
check('if !RestrictedApprovalActivation.available' in view and '!RestrictedApprovalActivation.reviewEnabled' in view,'real read and review gates remain enforced')
check((ROOT/'Tests/Fixtures/WeeklyTasksFixtures.swift').exists(),'deterministic fixtures retained under Tests')
data=json.loads(subprocess.check_output(['plutil','-convert','json','-o','-',str(ROOT/'Homey.xcodeproj/project.pbxproj')]))
check(all(obj.get('path')!='Tests' for obj in data['objects'].values() if obj.get('isa')=='PBXFileSystemSynchronizedRootGroup'),'Tests fixtures outside app target synchronized groups')
for obj in data['objects'].values():
 if obj.get('isa')=='XCBuildConfiguration':
  check(obj['name']!='Debug-PINV2Beta','obsolete Debug beta configuration removed')
  if obj['name']=='Release':
   settings=obj['buildSettings']
   check('DEBUG' not in str(settings.get('SWIFT_ACTIVE_COMPILATION_CONDITIONS',''))+' '+str(settings.get('OTHER_SWIFT_FLAGS','')),'no Debug condition in either Release configuration')
check(not (ROOT/'Scripts/build-parent-pin-v2-compile-check.sh').exists(),'obsolete script removed')
check(not (ROOT/'Homey.xcodeproj/xcshareddata/xcschemes/Homey PIN V2 Beta.xcscheme').exists(),'obsolete scheme removed')
print(f'PASS: {checks} app cleanup/privacy/source-boundary checks; no app launch or hosted calls')
