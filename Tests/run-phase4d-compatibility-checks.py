#!/usr/bin/env python3
"""Offline production compatibility core and actual editor; no live SDK/Auth/SQL."""
from pathlib import Path
import subprocess,tempfile,json,re
ROOT=Path(__file__).resolve().parents[1]
def read(p):return (ROOT/p).read_text()
def block(source,start):
 a=source.index(start);b=source.index('{',a);depth=1;i=b+1
 while depth:
  if source[i]=='{':depth+=1
  elif source[i]=='}':depth-=1
  i+=1
 return source[a:i]
repo=read('Homey/Features/Chores/Data/ChoresRepository.swift')
editor=read('Homey/Features/Chores/ChoreEditorView.swift')
checks=[]
def check(ok,label):
 assert ok,label
 checks.append(label)
for marker in ['func fetchTemplates(', 'func fetchTemplate(']:
 b=block(repo,marker);check('.eq("item_type", value: HouseChoreCompatibility.itemType)' in b,marker+' explicit chore predicate')
for marker in ['func fetchOccurrences(homeId: UUID, from', 'func fetchOccurrence(id:', 'func fetchOccurrences(homeId: UUID, status:', 'func fetchCompletedOccurrences(']:
 b=block(repo,marker);check('chore_templates!inner(item_type)' in b and '.eq("chore_templates.item_type"' in b,marker+' inner chore-only filter')
check('fetchTemplate(id: id)' in block(repo,'func saveTemplate('),'legacy edit preflight blocks task IDs')
check(block(repo,'func generateOccurrences(').index('fetchTemplate(id: templateId)') < block(repo,'func generateOccurrences(').index('.rpc('),'single-template generation rejects task IDs before RPC')
for marker in ['func fetchTemplateAssignees(', 'func fetchRecurrenceRule(', 'func fetchRecurrenceRules(']:
 check('chore_templates!inner(item_type)' in block(repo,marker),marker+' auxiliary read isolation')
for marker in ['func submitChore(', 'func submitChoreAsAdmin(', 'func submitChoreFromHomeBoard(']:
 b=block(repo,marker);check(b.index('requiredPhotoMissing')<b.index('.rpc('),marker+' nil photo denied before write')
check('generate_home_chore_occurrences' not in block(repo,'func generateHomeOccurrences(') and 'fetchTemplates(homeId:' in block(repo,'func generateHomeOccurrences('),'House refresh never invokes unclassified Home-wide generation')
check('static let futureScheduleEditsAvailable = false' in read('Homey/Features/Chores/Support/HouseChoreCompatibility.swift'),'future edits still disabled')
check('HouseChoreCompatibility.historyPage' in block(repo,'func fetchChoreHistoryActivities('),'shared RPC history filtered before publication')
history=read('Homey/Features/Chores/ChoreHistoryView.swift')
check('nextOffset += nextPage.scannedCount' in history and 'hasMoreActivities = firstPage.scannedCount == pageSize' in history,'history pagination uses raw count, not filtered count')

for marker in ['func fetchOccurrence(calendarEventId:', 'func fetchOccurrences(calendarEventIds:', 'func linkCalendarEvent(', 'func updateOccurrenceSchedule(']:
 b=block(repo,marker);check('.from(' not in b and '.rpc(' not in b,marker+' no obsolete transport')
check('.eq("calendar_event_id"' not in repo and '.in("calendar_event_id"' not in repo and 'LinkCalendarEventPayload' not in repo,'no nonexistent-column queries/payload')
for marker in ['func retireChore(', 'func replaceFutureOccurrences(', 'func refreshFutureOccurrenceAssignees(']:
 b=block(repo,marker);check(b.index('guard HouseChoreCompatibility.futureScheduleEditsAvailable')<b.index('.rpc('),marker+' gated before backend')
for marker in ['func submitChore(', 'func submitChoreAsAdmin(', 'func skipChore(', 'func submitChoreFromHomeBoard(']:
 b=block(repo,marker);check(b.index('fetchOccurrence(id:')<b.index('.rpc('),marker+' task/deep-link rejection first')
for marker in ['func fetchPausedTemplates(', 'func fetchArchivedTemplates(']:check('fetchTemplates(' in block(repo,marker),marker+' uses shared predicate')
check('replaceFutureOccurrences' not in block(editor,'func save(currentRole:') and 'syncMissingCalendarEvents' not in block(editor,'func save(currentRole:'),'editor never implicitly replaces future work or mirrors Calendar')
check('.eq("item_type", value: "task")' in read('Homey/Features/Chores/WeeklyTasks/WeeklyTasksReader.swift') or 'ChoreItemType.task.rawValue' in read('Homey/Features/Chores/WeeklyTasks/WeeklyTasksReader.swift'),'separate gated task reader')
for path,flags in [('Homey/Features/Chores/WeeklyTasks/WeeklyTasksModels.swift',['classificationInstalled','hostedReadsEnabled','completionEnabled','approvalsEnabled','photoCompletionReady']),('Homey/Features/Chores/HouseholdHub/HouseholdHubContracts.swift',['authHookVerified','enrollmentEnabled','boardReadsEnabled','completionEnabled','pinV2Authoritative']),('Homey/Features/Chores/HouseholdHub/QR/FamilyHubQRContract.swift',['signInEnabled']),('Homey/Features/Chores/HouseholdHub/Approvals/RestrictedApprovalContracts.swift',['readContractInstalled','queueReadsEnabled','reviewEnabled'])]:
 for flag in flags:
  value = 'true' if '/HouseholdHub/' in path else 'false'
  check(f'static let {flag} = {value}' in read(path),flag+' reviewed Release value')
check('static var installed: Self { .v2 }' in read('Homey/Features/MainApp/Views/HomeAdminPINContracts.swift') and 'HOMEY_PARENT_PIN_V2_COMPILE_CHECK' not in read('Homey.xcodeproj/project.pbxproj'),'official PIN V2 selector is unconditional; obsolete flag absent from project')
STUB=r"""
import Foundation
import Combine
struct PostgrestError:Error {let code:String?;let message:String;let detail:String?}
struct HomeMemberDisplay {let userId:UUID;let displayName:String
 static func sorted(_ members:[Self])->[Self]{members}}
enum HomeMemberRole {case owner,admin,member}
struct ChoreEditorView {enum Mode {case add,edit(UUID);var isEdit:Bool {if case .edit=self{return true};return false}}}
enum HomeyCalendarRefreshReason {static let userInfoKey="reason";static let choreEditSaved="chore"}
extension Notification.Name {static let homeyChoresDidChange=Self("fixtureChore");static let homeyCalendarEventsDidChange=Self("fixtureCalendar")}
@MainActor final class CalendarService {
 static var deletes=0
 func deleteEvent(eventId:UUID) async throws {Self.deletes+=1}
}
@MainActor final class ChoresRepository {
 static let defaultGenerationWindowDays=90
 var template:ChoreTemplate?;var recurrence:ChoreRecurrenceRule?;var people:[ChoreTemplateAssignee]=[];var rooms:[ChoreRoom]=[]
 var saved:[ChoreTemplateDraft]=[];var generations=0;var retires=0
 func fetchRoomsEnsuringOther(homeId:UUID) async throws->[ChoreRoom]{rooms.filter{$0.homeId == homeId}}
 func fetchTemplate(id:UUID) async throws->ChoreTemplate?{template}
 func fetchRecurrenceRule(templateId:UUID) async throws->ChoreRecurrenceRule?{recurrence}
 func fetchTemplateAssignees(templateId:UUID) async throws->[ChoreTemplateAssignee]{people}
 func saveTemplate(draft:ChoreTemplateDraft) async throws->UUID{saved.append(draft);return draft.id ?? UUID()}
 func generateOccurrences(templateId:UUID,through:Date,timezone:String) async throws->[ChoreOccurrence]{generations+=1;return []}
 func retireChore(templateId:UUID,effectiveFrom:Date) async throws->RetiredChoreResult{retires+=1;throw ChoreRepositoryError.futureEditingUnavailable}
}
"""
STUB += '\n@MainActor enum TaskIconPersistence { static func set(homeID: UUID, recordID: UUID, engine: TaskIconEngine, key: String?) async throws { preconditionFailure("OFF icon route must not execute") } }\n'
STUB += '\n'+read('Homey/Features/Chores/Icons/TaskIconCatalog.swift')+'\n'+block(read('Homey/Features/Chores/Icons/TaskIconPersistence.swift'),'nonisolated enum TaskIconError')+'\n'+block(read('Homey/Features/Chores/Icons/TaskIconPersistence.swift'),'nonisolated enum TaskIconEngine')
sources=STUB+'\n' +block(read('Homey/Features/Calendar/Models/CalendarModels.swift'),'enum CalendarDateOnlyFormatter')
for file in ['Homey/Features/Chores/Models/ChoreEnums.swift','Homey/Features/Chores/Models/ChoreModels.swift','Homey/Features/Chores/Support/ChoreDateFormatters.swift','Homey/Features/Chores/Drafts/ChoreTemplateDraft.swift','Homey/Features/Chores/Support/ChoreRepositoryError.swift','Homey/Features/Chores/Support/HouseChoreCompatibility.swift','Homey/Features/Chores/Data/ChoreCalendarSyncService.swift']:
 sources+='\n'+read(file).replace('import PostgREST','')
sources+='\n'+block(read('Homey/Features/Chores/WeeklyTasks/WeeklyTasksModels.swift'),'nonisolated enum ChoreItemType')
for marker in ['struct RetiredChoreResult:', 'struct ChoreOccurrenceReplacementResult:', 'struct SaveChoreTemplateRPCParameters:']:
 sources+='\n'+block(repo,marker)
sources+='\n@MainActor\n'+block(editor,'final class ChoreEditorViewModel:')
for marker in ['enum ChoreRecurrenceOption:', 'private struct ChoreWeekday:', 'private enum ChoreEditorSaveError:']:
 sources+='\n'+block(editor,marker)
with tempfile.TemporaryDirectory(prefix='homey-phase4d-') as tmp:
 p=Path(tmp);(p/'Production.swift').write_text(sources)
 for config in ['Debug','Release']:
  cmd=['xcrun','swiftc','-enable-bare-slash-regex','-parse-as-library','-module-cache-path',str(p/'cache')]
  if config=='Debug':cmd+=['-D','DEBUG']
  subprocess.run(cmd+[str(p/'Production.swift'),str(ROOT/'Tests/Phase4DCompatibilityChecks.swift'),'-o',str(p/'checks')],check=True)
  subprocess.run([str(p/'checks'),config],check=True)
print('PASS:',len(checks),'source boundaries: classification, 26-argument save, Calendar isolation, future-edit gates, separate tasks OFF, restricted QR/approval ON, V2 routing')
