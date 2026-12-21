#!/usr/bin/env python3
"""Offline checks: compile production Weekly Tasks core and generation method with inert SDK doubles."""
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
os.chdir(ROOT)
FEATURE = ROOT / 'Homey/Features/Chores/WeeklyTasks'
def block(text, token):
    start = text.index(token)
    opening = text.index('{', start)
    depth = 1
    end = opening + 1
    while depth:
        if text[end] == '{': depth += 1
        if text[end] == '}': depth -= 1
        end += 1
    return text[start:end]

repo = (ROOT / 'Homey/Features/Chores/Data/ChoresRepository.swift').read_text()
models = (ROOT / 'Homey/Features/Chores/Models/ChoreModels.swift').read_text()
reader = (FEATURE / 'WeeklyTasksReader.swift').read_text()
view = (ROOT / 'Homey/Features/Chores/HouseholdHub/HouseholdHubRootView.swift').read_text()
hub = (ROOT / 'Homey/Features/Chores/ChoresHomeHubView.swift').read_text()
activation = (FEATURE / 'WeeklyTasksModels.swift').read_text()
checks = 0
def check(value, message):
    global checks
    assert value, message
    checks += 1

check(reader.index('guard WeeklyTasksActivation.classificationInstalled') < reader.index('SupabaseManager.shared.client'), 'gate before client/query')
check('session.user.id == scope.userID' in reader, 'auth identity checked')
for flag in ['classificationInstalled', 'hostedReadsEnabled', 'completionEnabled', 'approvalsEnabled', 'photoCompletionReady']:
    check(f'static let {flag} = false' in activation, f'{flag} remains disabled')
check('previewRouteEnabled' not in activation, 'no developer route activation switch')
check('showsWeeklyTasksPreview' not in hub and 'Developer Preview' not in hub, 'no developer menu/state')
check(not (FEATURE / 'WeeklyTasksPreviewView.swift').exists(), 'fixture UI removed from app')
check(not (FEATURE / 'WeeklyTasksFixtures.swift').exists(), 'fixture provider isolated to Tests')
check('WeeklyTasksFixtureReader' not in view and 'WeeklyTasksModel(reader: hub)' in view, 'real board uses authoritative hub')
check('await weekly.moveWeek(-1)' in view and 'await weekly.showToday()' in view and 'week.days' in view, 'production weekly navigation retained')
check('!HouseholdHubActivation.completionEnabled' in view and 'row.occurrence.requiresPhoto' in view, 'production actions gated and photo denied')
check('HouseholdHubEnrollmentUnavailableView' not in view, 'no placeholder setup screen')
for filename in FEATURE.glob('*.swift'):
    text = filename.read_text()
    for forbidden in ['.rpc(', 'client.insert(', 'client.update(', 'client.delete(', '.upload(', 'DailyTaskService', 'calendar_event_id', 'createCalendarEvent', 'ChoresCalendarSyncService']:
        check(forbidden not in text, f'{filename.name}: no {forbidden}')
check('.gte("due_at"' in reader and '.lt("due_at"' in reader, 'half-open range')
check(reader.count('.eq("home_id"') == 2, 'Home-scoped tables')
check(reader.count('.range(from:') == 3 and 'page.count < 200' in reader, 'bounded pagination')
check('throw WeeklyTasksError.incompleteRead' in reader, 'no partial success at cap')
check('[UUID]' in block(repo, 'func generateOccurrences('), 'single template decoding preserved')
check('private let dailyTaskService = DailyTaskService()' in hub and 'dailyTaskService.complete(' in hub, 'active Daily Tasks preserved')
check('choresRepository.submitChoreFromHomeBoard(' in hub, 'active Chores completion still wired')
check('review_chore_submission_with_admin_session' in (ROOT / 'Homey/Features/MainApp/Views/AdminApprovalsView.swift').read_text(), 'existing server-authorized review path retained')
check('requested_session_token' in (ROOT / 'Homey/Features/MainApp/Views/AdminAccessView.swift').read_text(), 'existing admin-session contract retained')
check('LazyVGrid' in view and '.adaptive(minimum: 140)' in view and '.accessibilityLabel' in view, 'retained production adaptive day controls and spoken labels')
check('.task(id:' in view and 'accountGeneration' in view and '.onDisappear { code = ""; showsParentApprovals = false; hub.forget(); weekly.invalidate() }' in view, 'production scope-bound lifecycle clears capability and weekly rows')
check('calendar_event_id' not in reader and 'generateHomeOccurrences' not in reader, 'no Calendar linking or generation during weekly reads')

STUBS = r'''
import Foundation
@MainActor enum SDKProbe { static var accesses = 0 }
@MainActor final class SupabaseManager {
    static let shared = SupabaseManager()
    var client: QueryClient { SDKProbe.accesses += 1; return QueryClient() }
}
struct MockUser { let id: UUID }
struct MockSession { let user = MockUser(id: UUID()) }
@MainActor struct MockAuth { var session: MockSession { get async throws { SDKProbe.accesses += 1; return MockSession() } } }
@MainActor final class QueryClient {
    var auth: MockAuth { SDKProbe.accesses += 1; return MockAuth() }
    func from(_ table: String) -> Query { SDKProbe.accesses += 1; return Query() }
}
@MainActor final class Query {
    func select(_ value: String) -> Self { self }
    func eq(_ key: String, value: String) -> Self { self }
    func gte(_ key: String, value: String) -> Self { self }
    func lt(_ key: String, value: String) -> Self { self }
    func order(_ key: String, ascending: Bool) -> Self { self }
    func range(from: Int, to: Int) -> Self { self }
    func `in`(_ key: String, values: [String]) -> Self { self }
    func execute<T: Decodable>() async throws -> MockResponse<T> { preconditionFailure("Hosted reads must stay gated") }
}
struct MockResponse<T> { let value: T }
enum ChoreTimestampFormatter {
    static func string(from: Date) -> String { ISO8601DateFormatter().string(from: from) }
}
enum ChoreDateOnlyFormatter {
    static func string(from: Date, timezone: String) -> String {
        let f = DateFormatter(); f.timeZone = TimeZone(identifier: timezone); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: from)
    }
}
struct ChoreOccurrence: Decodable { let id: UUID }
enum ChoreRepositoryError {
    static func map(_ error: Error) -> Error { error }
}
@MainActor final class GenerationClient {
    var response = Data("[]".utf8)
    var name = ""
    var parameters: [String: String] = [:]
    func rpc<T: Encodable>(_ name: String, params: T) throws -> GenerationQuery {
        self.name = name
        parameters = try JSONDecoder().decode([String:String].self, from: JSONEncoder().encode(params))
        return GenerationQuery(data: response)
    }
}
struct GenerationQuery {
    let data: Data
    func execute<T: Decodable>() async throws -> MockResponse<T> { .init(value: try JSONDecoder().decode(T.self, from: data)) }
}
struct GenerationTemplate { let id: UUID; let isActive: Bool; let isArchivedRecord: Bool }
@MainActor final class GenerationHarness {
    let client = GenerationClient()
    var fetched: [UUID] = []
    var authenticated = 0
    func requireAuthenticatedSession() async throws { authenticated += 1 }
    func fetchOccurrences(ids: [UUID]) async throws -> [ChoreOccurrence] {
        fetched = ids; return ids.map { .init(id: $0) }
    }
    func logChoreError(_ error: Error, operation: String, homeId: UUID) {}
    var templates: [GenerationTemplate] = []
    var generated: [UUID] = []
    func fetchTemplates(homeId: UUID) async throws -> [GenerationTemplate] { authenticated += 1; return templates }
    func generateOccurrences(templateId: UUID, through: Date, timezone: String) async throws -> [ChoreOccurrence] {
        generated.append(templateId); return [.init(id: templateId)]
    }
    __GENERATION_METHOD__
}
__GENERATION_PARAMETERS__
__GENERATION_ROW__
@MainActor func checkGeneration(_ count: inout Int) async throws {
    let h = GenerationHarness(), home = UUID(), a = UUID(), b = UUID()
    h.templates = [.init(id:a,isActive:true,isArchivedRecord:false),.init(id:b,isActive:false,isArchivedRecord:false)]
    let date = ISO8601DateFormatter().date(from:"2026-03-03T02:00:00Z")!
    let result = try await h.generateHomeOccurrences(homeId:home,through:date,timezone:"America/Los_Angeles")
    precondition(result.map(\.id)==[a] && h.generated==[a]);count+=1
    precondition(h.client.name.isEmpty && h.authenticated==1);count+=1
    h.templates=[];h.generated=[]
    let empty=try await h.generateHomeOccurrences(homeId:home,through:date);precondition(empty.isEmpty);count+=1
    // Retain coverage of the still-installed home-generator wire shape, without invoking it from House Chores.
    let rows=try JSONDecoder().decode([GeneratedHomeChoreOccurrenceRow].self,from:Data("[{\"template_id\":\"\(a)\",\"occurrence_id\":\"\(b)\"}]".utf8))
    precondition(rows.count==1 && rows[0].templateID==a && rows[0].occurrenceID==b);count+=1
    do { _=try JSONDecoder().decode([GeneratedHomeChoreOccurrenceRow].self,from:Data("[\"\(a)\"]".utf8));preconditionFailure("stale UUID shape") } catch {count+=1}
}
'''
STUBS = STUBS.replace('__GENERATION_METHOD__', block(repo, 'func generateHomeOccurrences('))
STUBS = STUBS.replace('__GENERATION_PARAMETERS__', block(repo, 'private struct GenerateHomeChoreOccurrencesRPCParameters:'))
STUBS = STUBS.replace('__GENERATION_ROW__', block(models, 'nonisolated struct GeneratedHomeChoreOccurrenceRow:'))
with tempfile.TemporaryDirectory(prefix='homey-weekly-tasks-') as directory:
    temp = Path(directory)
    (temp / 'SDK.swift').write_text(STUBS)
    # Only the SDK import is replaced; all executable reader logic is compiled unchanged.
    (temp / 'Reader.swift').write_text(reader.replace('import Supabase\n', ''))
    sources = [str(ROOT/'Homey/Features/Chores/Icons/TaskIconCatalog.swift'), str(ROOT/'Homey/Features/HomeOnboarding/Models/FamilyMembersActivation.swift')] + [str(FEATURE / name) for name in ['WeeklyTasksModels.swift', 'WeeklyTasksModel.swift']]
    sources.append(str(ROOT / 'Tests/Fixtures/WeeklyTasksFixtures.swift'))
    sources += ['Homey/Features/Chores/Models/ChoreEnums.swift', str(temp/'Reader.swift'), str(temp/'SDK.swift'), 'Tests/WeeklyTasksChecks.swift']
    for configuration, flags in [('Debug', ['-D', 'DEBUG']), ('Release', ['-O'])]:
        binary = temp / configuration
        subprocess.run(['xcrun','swiftc','-parse-as-library','-swift-version','6','-module-cache-path',str(temp/'cache'), *flags, *sources, '-o', str(binary)], check=True, timeout=120)
        subprocess.run([str(binary)], check=True, timeout=60)
        print(f'{configuration}: production core / inert SDK checks passed', flush=True)
print(f'Weekly Tasks: {checks} source boundary checks passed')
