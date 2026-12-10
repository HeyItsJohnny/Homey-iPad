#!/usr/bin/env python3
"""Offline route/UI integration checks; executable save checks live in WebsiteRecipeSourceChecks.swift."""
from pathlib import Path
root = Path(__file__).resolve().parents[1]
base = root / 'Homey/Features/Meals'
def read(path): return (base / path).read_text()
routes = read('Views/MealsView.swift')
assert 'case .importRecipeURL:' in routes and 'path.append(MealsRoute.importedRecipePreview(response))' in routes
assert 'MealEditorView(mode: .imported(response: response)' in read('Views/ImportedRecipePreviewView.swift')
assert 'service.importRecipe(homeId: homeId, url: trimmedURL)' in read('Views/ImportRecipeURLView.swift')
assert '"import-recipe-url"' in read('Services/RecipeImportService.swift')
mapping = read('Models/RecipeSaveDraftMapping.swift').split('init(importedResponse response:')[1]
assert 'source = .init(type: .website, title: sourceName, url: sourceURL)' in mapping
assert 'sourceURL = recipe.source.originalUrl' in mapping and 'importedImageURL = recipe.imageUrl' in mapping
assert 'normalizedURL: recipe.source.normalizedUrl' in mapping and 'globalRecipeId: response.globalRecipeId' in mapping
card = read('Views/MealEditorView.swift').split('private var sourceCard:')[1].split('private var notesCard:')[0]
assert 'Text(viewModel.sourceTypeDisplayName)' in card
assert 'case .website: "Website"' in read('Models/RecipeSourceMetadata.swift')
assert '$viewModel.sourceName' in card and '$viewModel.sourceURLText' in card and 'Picker' not in card
assert '.foregroundStyle(HomeyTheme.textSecondary)' in card and '.accessibilityLabel("Source type, \\(viewModel.sourceTypeDisplayName)")' in card
assert 'source ?? .init(type: .user' in read('Models/MealEditorModels.swift')
adapter = read('Models/RecipeSourceMetadata.swift').split('static func legacy(')[1].split('nonisolated struct')[0]
assert 'url _: String?' in adapter and 'Self(rawValue: stored) ?? .user' in adapter and '.host' not in adapter
assert 'MealEditorDraft(meal:' in read('Services/GlobalMealsService.swift')
assert '"add_global_meal_to_home"' in read('Services/GlobalMealsService.swift')
print('PASS: active Website route, trusted classification, original attribution, existing accessible source presentation, manual default and retained copy path')
