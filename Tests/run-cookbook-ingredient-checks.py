#!/usr/bin/env python3
"""Production ingredient/step/import/save/reload checks, with no network or UI runtime."""
from pathlib import Path
import subprocess
root = Path(__file__).resolve().parents[1]
subprocess.run(['python3', str(root/'Tests/run-recipe-v2-checks.py'), 'CookbookIngredientChecks.swift'], check=True)
fields = (root/'Homey/Features/Meals/Views/RecipeIngredientEditorFields.swift').read_text()
for label in ['Ingredient Name', 'Quantity', 'Unit', 'Preparation', 'Section']:
    assert f'field("{label}")' in fields, label
assert '.font(.body.weight(.regular))' in fields
assert '.isAccessibilitySize' in fields and 'sizeClass == .compact' in fields
assert 'axis: .vertical' in fields and '.keyboardType(.default)' in fields
assert 'ingredient.edit(key, value: $0)' in fields
assert 'Normalizer' not in fields and '.onChange' not in fields
assert 'Check this ingredient' in fields and 'reviewReasons.joined' not in fields
views = [root/'Homey/Features/Meals/Views/MealEditorView.swift', root/'Homey/Features/Meals/Views/RecipeIngredientEditorFields.swift', root/'Homey/Features/Meals/Views/GlobalMealsExploreView.swift', root/'Homey/Features/Meals/Cookbook/CookbookScannerView.swift']
for path in views:
    text = path.read_text()
    assert 'sourceLine' not in text and 'source_line' not in text, path
    assert 'Original source' not in text and 'Original Source' not in text, path
    assert 'page.ocr' not in text and 'Check recognized text' not in text, path
scanner = (root/'Homey/Features/Meals/Cookbook/CookbookScannerModel.swift').read_text()
assert 'phase == .review' in scanner and '$0.reviewReasons.isEmpty' in scanner and 'let draft = try await backend.extract' in scanner
for name in ['RecipeSaveCoordinator.swift','MealEditorViewModel.swift']:
    assert 'CookbookIngredientNormalizer' not in (root/'Homey/Features/Meals/Services'/name).read_text()
assert 'CookbookIngredientNormalizer' not in (root/'Homey/Features/Meals/Models/RecipeV2Contracts.swift').read_text()
print('PASS: persistent labels, wrapping/default keyboard, adaptive body typography, internal evidence only, no parser on typing/render/save, protected edited drafts')
