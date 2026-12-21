#!/usr/bin/env python3
"""Offline production model/service tests. No network or database access."""
from pathlib import Path
import os, subprocess, tempfile, sys
root=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix='homey-ipad-v2-') as tmp:
    names=['RecipeAmountText','RecipeStep','MealRecipe','MealPayloads','MealType','MealDifficulty','MealModelDecoding','RecipeSourceMetadata','Meal','MealEditorModels','GlobalMealModels','RecipeImportModels','RecipeIngredient','RecipeV2Contracts']
    text='\n'.join((root/f'Homey/Features/Meals/Models/{name}.swift').read_text() for name in names)
    text += (root/'Homey/Features/Meals/Services/RecipeSaveCoordinator.swift').read_text()
    text += (root/'Homey/Features/Meals/Services/RecipeCommunityCopyCoordinator.swift').read_text()
    text+='''
@MainActor final class AuthenticationService {
    struct User { let id: UUID }
    struct Session { let user: User; var isExpired = false }
    enum State { case authenticated, unauthenticated }
    var currentUser: User?
    var session: Session?
    var authenticationState = State.authenticated
    var recipeSaveGeneration = UUID()
    init(userID: UUID) { currentUser = User(id: userID); session = Session(user: User(id: userID)) }
}
@MainActor final class HomeService {
    var selectedHomeID: UUID? {
        didSet { if oldValue != selectedHomeID { recipeSaveGeneration = UUID() } }
    }
    var recipeSaveGeneration = UUID()
    init(homeID: UUID) { selectedHomeID = homeID }
    func selectedHomeRole(currentUserID: UUID?) -> String? { currentUserID == nil ? nil : "member" }
}
@MainActor struct SupabaseManager {
    static let shared = SupabaseManager()
    let client = SupabaseClient()
}
@MainActor enum SDKProbe { static var calls = 0 }
struct PostgrestError: Error { let code: String? }
struct ProbeUser { let id = UUID() }
struct ProbeSession { let user = ProbeUser(); let accessToken = "synthetic"; let isExpired = false }
@MainActor struct ProbeAuth {
    var session: ProbeSession { get async throws { ProbeSession() } }
    var currentSession: ProbeSession? { nil }
    func user(jwt: String) async throws -> ProbeUser { ProbeUser() }
}
@MainActor struct SupabaseClient {
    let auth = ProbeAuth()
    func rpc<P: Encodable>(_ name: String, params: P) throws -> SDKCall {
        SDKProbe.calls += 1
        throw RecipeV2ClientError.invalidRecipe
    }
}
struct SDKCall {
    func execute<T: Decodable>() async throws -> SDKResponse<T> { throw RecipeV2ClientError.invalidRecipe }
}
struct SDKResponse<T> { let value: T }
'''
    text += (root/'Homey/Features/Meals/Services/RecipeSaveContext.swift').read_text().replace('import Auth','')
    text+=(root/'Homey/Features/Meals/Services/RecipeV2Supabase.swift').read_text().replace('import Supabase','')
    def declaration(source, marker):
        start=source.index(marker); opening=source.index('{',start); depth=1; end=opening+1
        while depth:
            if source[end]=='{': depth+=1
            elif source[end]=='}': depth-=1
            end+=1
        return source[start:end].replace('private ', '')
    meals=(root/'Homey/Features/Meals/Services/MealService.swift').read_text()
    text += '\n'+declaration(meals, 'enum MealServiceError:')
    text += '\nstruct MealService {\n'+'\n'.join(declaration(meals, m) for m in [
        'private func mealPhotoPath(', 'private func normalizedFileExtension('
    ])+'\n}\n'
    mapping=(root/'Homey/Features/Meals/Models/RecipeSaveDraftMapping.swift').read_text()
    text += '\n'+mapping
    if len(sys.argv)>1 and sys.argv[1] in ['RecipeSaveEditorChecks.swift','WebsiteRecipeSourceChecks.swift','ManualRecipeSourceChecks.swift','CookbookMealTypeChecks.swift','UnifiedRecipeEditorChecks.swift']:
        text += (root/'Tests/Support/RecipeSaveEditorHarness.swift').read_text()
        backend=(root/'Tests/RecipeSaveCoordinatorChecks.swift').read_text()
        text += '\n'+backend[:backend.index('@main struct')]
        vm=(root/'Homey/Features/Meals/Services/MealEditorViewModel.swift').read_text()
        header=vm[vm.index('    @Published var name'):vm.index('    init(mode:')]
        header=header.replace('@Published ', '').replace('private(set) ', '').replace('private ', '').replace('MealServicing', 'EditorMealProbe').replace('GlobalMealsServicing', 'EditorGlobalProbe')
        text += '\n@MainActor final class MealEditorViewModel {\n'+header
        initializer=declaration(vm, '    init(mode:')
        initializer=initializer.replace('mode: MealEditorMode,', 'mode: MealEditorMode = .create,').replace('MealServicing', 'EditorMealProbe').replace('GlobalMealsServicing', 'EditorGlobalProbe').replace('MealService()', 'EditorMealProbe()').replace('GlobalMealsService()', 'EditorGlobalProbe()')
        initializer=initializer.replace('modernOwner: HomeyRecipeSaveCoordinator?', 'owner: HomeyRecipeSaveCoordinator?').replace('self.modernOwner = modernOwner', 'self.modernOwner = owner')
        text += '\n'+initializer
        text += """
        func downloadImportedSourceImage(from: URL) async throws -> Data { Data([1]) }
        func logSaveDiagnostic(error: Error?, operation: String, homeId: UUID?, mealId: UUID?, isDraft: Bool?, draft: MealEditorDraft? = nil) {}
        """
        for marker in ['var hasUnsavedChanges:', 'var isCreatingNewMeal:', 'var showsDestinationControls:', 'var hasSelectedSaveDestination:', 'private var permissionDeniedMessage:',
            'func saveDraft(', 'func saveMeal(', 'func configureModernContext(', 'func invalidateModernSave(',
            'func acknowledgeModernContribution(', 'func reviewContributionIsAcknowledged(', 'func cancelModernAcknowledgment(', 'private func saveModern(',
            'func validateForDraft(', 'func validateForPublish(', 
            'private func baseValidationErrors(', 'private func communityValidationErrors(', 'private func validateNonNegativeInt(',
            'private func validateServings(', 'private func validateSourceURL(', 'private func validateIngredients(', 'private func validateSteps(',
            'func toggleMealType(', 'func addIngredient(', 'func duplicateIngredient(', 'func deleteIngredient(', 'func addStep(', 'func deleteStep(', 'private func renumberIngredients(', 'private func renumberSteps(', 'private var sourceForDraft:', 'private func buildDraft(', 'private func apply(draft:', 'private func apply(meal:',
            'private func applyImportedResponse(', 'private func captureInitialDraft(', 'private func optionalInt(']:
            text += '\n'+declaration(vm,marker)
        text += '\n}\n'+'\n'+declaration(vm,'private extension String')
        if sys.argv[1] == 'WebsiteRecipeSourceChecks.swift':
            service=(root/'Homey/Features/Meals/Services/RecipeImportService.swift').read_text()
            text += '\n'+service[service.index('enum RecipeImportServiceError:'):].replace('private ', '')
        if sys.argv[1] == 'CookbookMealTypeChecks.swift':
            for name in ['CookbookContracts','CookbookIngredientNormalizer','CookbookDraftMapping']:
                text += '\n'+(root/f'Homey/Features/Meals/Cookbook/{name}.swift').read_text()
    if len(sys.argv)>1 and sys.argv[1] in ['CookbookScannerChecks.swift','CookbookIngredientChecks.swift','CookbookVisionKitChecks.swift']:
        text += '\n'+(root/'Tests/RecipeSaveCoordinatorChecks.swift').read_text().split('@main struct')[0]
        text += """
@MainActor protocol CookbookBackend {
 func lookup(_ page:CommunityLookupPage) async throws -> CommunityLookupResult.Page
 func candidate(_ candidate:CommunityLookupResult.Candidate) async throws -> MealEditorDraft
 func extract(_ request:CookbookExtractionRequest) async throws -> MealEditorDraft
}
@MainActor struct SupabaseCookbookBackend: CookbookBackend {
 init(context: RecipeSaveContext? = nil) {}
 func lookup(_ page:CommunityLookupPage) async throws -> CommunityLookupResult.Page { preconditionFailure("Hosted request forbidden") }
 func candidate(_ candidate:CommunityLookupResult.Candidate) async throws -> MealEditorDraft { preconditionFailure("Hosted request forbidden") }
 func extract(_ request:CookbookExtractionRequest) async throws -> MealEditorDraft { preconditionFailure("Paid request forbidden") }
}
extension Notification.Name { static let homeyMealsDidChange = Notification.Name("synthetic-meals-change") }
"""
        for name in ['CookbookContracts','CookbookIngredientNormalizer','CookbookDraftMapping','CookbookOCR','CookbookCaptureStorage','CookbookScannerModel']:
            text += '\n'+(root/f'Homey/Features/Meals/Cookbook/{name}.swift').read_text()
        if sys.argv[1] == 'CookbookVisionKitChecks.swift':
            text += '\n'+(root/'Tests/CookbookScannerChecks.swift').read_text().split('@main struct')[0]
    source=Path(tmp)/'Production.swift';source.write_text(text)
    binary=Path(tmp)/'checks'
    subprocess.run(['xcrun','swiftc','-parse-as-library','-module-cache-path',tmp+'/cache',str(source),str(root/'Tests'/ (sys.argv[1] if len(sys.argv)>1 else 'RecipeV2ContractChecks.swift')),'-o',str(binary)],env=dict(os.environ,DEVELOPER_DIR='/Applications/Xcode.app/Contents/Developer'),check=True)
    subprocess.run([str(binary)],check=True)
# Final persistence paths have no V1 content writer or direct Community DELETE.
meals=(root/'Homey/Features/Meals/Services/MealService.swift').read_text()
global_service=(root/'Homey/Features/Meals/Services/GlobalMealsService.swift').read_text()
editor=(root/'Homey/Features/Meals/Services/MealEditorViewModel.swift').read_text()
assert '.rpc("save_meal_recipe",' not in meals
assert '.rpc("save_global_recipe",' not in global_service
assert '.delete(' not in global_service
assert '"add_global_meal_to_home"' in global_service
assert '"import-recipe-url"' in (root/'Homey/Features/Meals/Services/RecipeImportService.swift').read_text()
assert 'RecipeSaveRouting' not in (root/'Homey/Features/Meals/Services/RecipeSaveCoordinator.swift').read_text()
assert 'static let hosted: Self = .available' in (root/'Homey/Features/Meals/Models/RecipeV2Contracts.swift').read_text()
assert 'await saveModern' in editor and 'acknowledgedModernDraft == reviewed' in editor
print('PASS: V2-only writer, retained copy/import APIs, explicit contribution acknowledgment')

auth=(root/'Homey/Features/Authentication/Services/AuthenticationService.swift').read_text()
homes=(root/'Homey/Features/HomeOnboarding/Services/HomeService.swift').read_text()
assert 'if oldValue != selectedHomeID { recipeSaveGeneration = UUID(); assignmentMembers = []; assignmentHomeID = nil; assignmentRequest = UUID() }' in homes
assert 'recipeSaveGeneration = UUID()' in auth.split('private func clearSession(')[1].split('private func isVerified')[0]
assert 'if !alreadyReady || kind != .personal {\n            recipeSaveGeneration = UUID()' in auth
