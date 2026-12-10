#!/usr/bin/env python3
"""Offline production visibility/feed/read/Delete methods with recording SDK boundaries."""
from pathlib import Path
import os, subprocess, tempfile
root=Path(__file__).resolve().parents[1]
def read(path): return (root/path).read_text()
def declaration(source, marker):
    start=source.index(marker); opening=source.index('{',start); depth=1; end=opening+1
    while depth:
        if source[end]=='{': depth+=1
        elif source[end]=='}': depth-=1
        end+=1
    return source[start:end].replace('private ', '')
models=['RecipeAmountText','MealType','MealDifficulty','MealModelDecoding','RecipeSourceMetadata','Meal','MealEditorModels','GlobalMealModels','RecipeImportModels','RecipeIngredient','RecipeV2Contracts']
text='\n'.join(read(f'Homey/Features/Meals/Models/{x}.swift') for x in models)
text+='\n'+read('Homey/Features/Meals/Services/RecipeSaveCoordinator.swift')
# Only this temporary translation unit may simulate backend capability loss.
assert 'static let hosted: Self = .available' in text
text=text.replace('static let hosted: Self = .available','static var hosted: Self = .available')
text+='\n'+read('Tests/Support/CommunityVisibilitySDK.swift')
text+='\n'+read('Homey/Features/Meals/Services/RecipeSaveContext.swift').replace('import Auth','')
text+='\n'+read('Homey/Features/Meals/Services/RecipeV2Supabase.swift').replace('import Supabase','')
text+='\n'+read('Homey/Features/Meals/Services/CommunityRecipeVisibility.swift')
text+='\n'+read('Homey/Features/Meals/Services/CommunityRecipeVisibilitySupport.swift')
meal_service=read('Homey/Features/Meals/Services/MealService.swift')
text+='\n'+declaration(meal_service,'enum MealServiceError:')
global_service=read('Homey/Features/Meals/Services/GlobalMealsService.swift')
text+='\n'+global_service[global_service.index('protocol GlobalMealsServicing:'):global_service.index('@MainActor')]
text+='''
@MainActor final class GlobalMealsService: GlobalMealsServicing {
    let client = SupabaseClient()
    func requireAuthenticatedSession() async throws { QueryProbe.authCalls += 1 }
    func logGlobalMealError(_ error: Error, operation: String, homeId: UUID? = nil, globalMealId: UUID? = nil, tableOrRPC: String? = nil) {}
    func fetchExistingHomeMeals(homeId: UUID) async throws -> [Meal] { [] }
    func fetchExistingHomeMeal(homeId: UUID, globalMealId: UUID) async throws -> Meal? { nil }
    func addGlobalMealToHome(globalMeal: GlobalMeal, homeId: UUID) async throws -> GlobalMealAddResult { throw RecipeSaveOwnerError.ownerRequired }
    func addGlobalMealToHome(globalMeal: GlobalMeal, homeId: UUID, context: RecipeSaveContext?) async throws -> GlobalMealAddResult { throw RecipeSaveOwnerError.ownerRequired }
    func saveCommunityRecipe(draft: MealEditorDraft) async throws -> UUID { throw RecipeSaveOwnerError.ownerRequired }
'''
for marker in ['func fetchTrending(', 'func fetchMeals(', 'func fetchGlobalMeal(', 'func fetchDetail(', 'private func publicRecipesQuery(', 'private func isEligibleForDiscovery(']:
    # Skip protocol declarations: concrete implementation starts at the class.
    text+='\n'+declaration(global_service[global_service.index('final class GlobalMealsService'):],marker)
text+='\n}\n'
text+='\n'+global_service[global_service.index('private extension String {'):]
text+='\n'+read('Homey/Features/Meals/Services/GlobalMealsExploreViewModel.swift')
with tempfile.TemporaryDirectory(prefix='homey-ipad-visibility-') as tmp:
    source=Path(tmp)/'Production.swift'; source.write_text(text)
    binary=Path(tmp)/'checks'
    subprocess.run(['xcrun','swiftc','-parse-as-library','-module-cache-path',tmp+'/cache',str(source),str(root/'Tests/CommunityVisibilityChecks.swift'),'-o',str(binary)],env=dict(os.environ,DEVELOPER_DIR='/Applications/Xcode.app/Contents/Developer'),check=True)
    subprocess.run([str(binary)],check=True)
# Source/compile wiring checks complement state-machine tests; no UI automation is claimed.
ui=read('Homey/Features/Meals/Views/GlobalMealsExploreView.swift')
management=read('Homey/Features/Meals/Views/CommunityRecipeManagementView.swift')
visibility=read('Homey/Features/Meals/Services/CommunityRecipeVisibility.swift')
assert 'deleteCommunityRecipe' not in global_service and '.delete(' not in global_service
assert 'Hide from Community' in ui and 'Delete Community Recipe?' not in ui and 'presenting: visibility.pendingHide' in ui
assert 'if let detail = access.detail, modernContextCurrent' in ui
assert 'viewModel.addStates[meal.id] == .added(homeMealId: homeMealId)' in ui
assert '.disabled(!viewModel.isVisibilityScopeCurrent)' in ui
assert '.seconds(15)' in ui and 'scenePhase == .active' in ui and 'Timer.publish' not in ui
assert ui.count('CommunityRecipeManagementView()')==2 and ui.count('CommunityDiscoveryLifecycle(')==2
for marker in ['My Community recipes','Show on Community','Up to 100','may not include all','model.matches(context)','model.canShow(item)']:
    assert marker in management, marker
assert 'fetchDetail' not in management and 'fetchGlobalMeal' not in management
assert '.delete(' not in visibility and '.from(' not in visibility
assert 'RecipeSaveRouting' not in read('Homey/Features/Meals/Services/RecipeSaveCoordinator.swift')
assert 'static let hosted: Self = .available' in read('Homey/Features/Meals/Models/RecipeV2Contracts.swift')
print('PASS: creator confirmation, management, detail/lifecycle gating, V2 enabled and no Community DELETE')
