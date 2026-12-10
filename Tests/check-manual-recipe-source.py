#!/usr/bin/env python3
"""Offline wiring/display checks complement actual production editor/payload tests."""
from pathlib import Path
root = Path(__file__).resolve().parents[1] / 'Homey/Features/Meals'
def read(path): return (root/path).read_text()
routes = read('Views/MealsView.swift')
assert 'Button("Create Manually")' in routes and 'openAddRecipeRoute(.addMeal)' in routes
assert 'case .addMeal:' in routes and 'AddMealView {' in routes
assert 'MealEditorView(mode: .create' in read('Views/AddMealView.swift')
assert 'MealsView(startInCommunity:' in read('Views/MealsHomeHubView.swift')
model = read('Models/MealEditorModels.swift')
assert 'static var manualRecipe: Self { .init(isDraft: true, source: .init(type: .user)) }' in model
vm = read('Services/MealEditorViewModel.swift')
init = vm.split('init(mode: MealEditorMode,')[1].split('var title:')[0]
assert 'if case .create = mode { initialDraft = .manualRecipe }' in init
assert init.index('initialDraft = .manualRecipe') < init.index('applyImportedResponse') < init.index('if let reviewDraft { apply(draft: reviewDraft) }')
assert 'initialDraft.resolvedSource.type.displayName' in vm
card = read('Views/MealEditorView.swift').split('private var sourceCard:')[1].split('private var notesCard:')[0]
assert 'Text(viewModel.sourceTypeDisplayName)' in card and 'Picker' not in card
assert '$viewModel.sourceName' in card and '$viewModel.sourceURLText' in card
assert 'Source type, \\(viewModel.sourceTypeDisplayName)' in card
for source, label in [('user','User'),('website','Website'),('cookbook','Cookbook'),('instagram','Instagram')]:
    assert f'case .{source}: "{label}"' in read('Models/RecipeSourceMetadata.swift')
    assert source.capitalize() == label
assert 'sourceType.displaySourceName' in read('Models/GlobalMealModels.swift')
detail = read('Views/GlobalMealsExploreView.swift')
assert 'GlobalMealDetailSection(title: "Source")' in detail and 'Text(sourceName)' in detail
assert 'MealEditorView(mode: .edit(mealID:' in routes
assert 'source = .init(type: .website' in read('Models/RecipeSaveDraftMapping.swift')
assert 'draft.source = .init(type: .cookbook' in read('Cookbook/CookbookContracts.swift')
assert 'draft.source = .init(type: .cookbook' in read('Cookbook/CookbookOCR.swift')
assert '"add_global_meal_to_home"' in read('Services/GlobalMealsService.swift')
print('PASS: manual entry points, explicit user seed, import/review override order, canonical source display, existing attribution fields and retained copy route')
