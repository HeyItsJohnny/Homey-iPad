#!/usr/bin/env python3
"""Scanner-only UI integration checks; rendered layout/accessibility still need a physical iPad."""
from pathlib import Path
root=Path(__file__).resolve().parents[1]
base=root/'Homey/Features/Meals'
editor=(base/'Views/MealEditorView.swift').read_text()
fields=(base/'Views/RecipeIngredientEditorFields.swift').read_text()
scanner=(base/'Cookbook/CookbookScannerView.swift').read_text()
def scope(text,marker):
 start=text.index(marker);opening=text.index('{',start);depth=1;end=opening+1
 while depth:
  if text[end]=='{':depth+=1
  elif text[end]=='}':depth-=1
  end+=1
 return text[start:end]
assert 'private var isCookbookReview: Bool { draftReviewSave != nil }' in editor
assert 'draftReviewSave:' in scanner and 'isCookbookReview ? "Review Recipe"' in editor
content=scope(editor,'private var editorContent:')
assert content.index('usesUnifiedCreationEditor') < content.index('singleColumnEditor')
review=scope(editor,'private var unifiedCreationEditor:')
assert review.index('cookbookReviewTitle') < review.index('creationMealTypes') < review.index('RecipeDestinationSelector') < review.index('creationIngredients') < review.index('creationDirections') < review.index('creationOtherDetails') < review.index('creationSaveControls')
assert 'HStack' not in review, 'Ingredients and Directions stay in the approved vertical order'
for old in ['mealDetailsCard','notesCard','photoCard','sectionJumpBar','deleteMealSection']:
 assert old not in review,old
assert 'if !usesUnifiedCreationEditor { sectionJumpBar' in editor
rows=scope(editor,'private var creationIngredients:')
assert 'ForEach($viewModel.ingredients)' in rows and 'isCompactReview: true' in rows and 'reviewFocus: $reviewFieldFocused' in rows
assert 'viewModel.addIngredient()' in rows and 'viewModel.deleteIngredient(ingredient)' in rows and 'Remove ingredient' in rows
for hidden in ['Add Section','groupedIngredients','IngredientRow(','editingIngredient','sectionName','preparation','Duplicate']:
 assert hidden not in rows,hidden
assert 'var isCompactReview = false' in fields
advanced=scope(fields,'if !isCompactReview {')
assert 'DisclosureGroup("Details")' in advanced and 'field("Preparation")' in advanced and 'field("Section")' in advanced
for label in ['Ingredient Name','Quantity','Unit']:assert 'field("'+label+'")' in fields
assert 'ingredient.edit(key, value: $0)' in fields and 'Normalizer' not in fields
assert 'typeSize.isAccessibilitySize' in fields and 'axis: .vertical' in fields and '.keyboardType(.default)' in fields
steps=scope(editor,'private var creationDirections:')
assert 'ForEach($viewModel.steps)' in steps and 'firstIndex { $0.id == step.id } ?? 0) + 1' in steps
assert 'text: $step.instruction' in steps and 'Step \\(number) instruction' in steps
assert 'viewModel.addStep()' in steps and 'viewModel.deleteStep(step)' in steps
for hidden in ['Section','sectionName','timer','photo','StepRow(','editingStep','Duplicate','Normalizer','replacingOccurrences']:
 assert hidden not in steps,hidden
other=scope(editor,'private var creationOtherDetails:')
assert '"Description"' in other and '$viewModel.description' in other and 'difficultyPicker' in other
for hidden in ['Cuisine','cuisine','prepTime','cookTime','servings','tags','notes','photo','mealTypes']:
 assert hidden not in other,hidden
source=scope(editor,'private var cookbookReviewTitle:')
for field in ['cookbookTitle','cookbookAuthor','cookbookPage']:assert '$viewModel.'+field in source
save=scope(editor,'private var creationSaveControls:')
assert 'saveMealButton' in save and 'destinationControls' not in save
assert review.count('RecipeDestinationSelector') == 1
assert source.index('Cookbook Name') < source.index('Author') < source.index('HStack') < source.index('Page #') < source.index('creationSourceValue("Cookbook")')
assert 'DisclosureGroup' not in source and 'creationSourceValue("Cookbook")' in source and 'read only' in scope(editor,'private func creationSourceValue(')
assert 'cookbookReviewSourceValidationMessage' in source
source_field=scope(editor,'private func creationSourceField(')
assert 'axis: .vertical' in source_field and 'maxWidth: .infinity' in source_field and 'lineLimit' not in source_field
meal_types=scope(editor,'private var creationMealTypes:')
assert 'mealTypeBubbles(MealType.cookbookReviewOptions)' in meal_types
type_model=(base/'Models/MealType.swift').read_text()
assert 'static let cookbookReviewOptions: [Self] = [.breakfast, .lunch, .dinner, .dessert, .drink, .snack]' in type_model
assert 'self == .drink ? "Beverage" : displayName' in type_model
assert 'usesUnifiedCreationEditor ? mealType.cookbookReviewDisplayName : mealType.displayName' in editor
assert 'mealTypeBubbles(MealType.allCases)' in editor
assert 'Label(title, systemImage: mealType.systemImageName)' in editor and '\\(title) meal type' in editor
assert '.lineLimit(usesUnifiedCreationEditor ? nil : 1)' in editor and 'minHeight: usesUnifiedCreationEditor ? 44 : nil' in editor
assert '.adaptive(minimum: minimumItemWidth)' in editor and 'dynamicTypeSize.isAccessibilitySize' in editor
assert 'viewModel.toggleMealType(mealType)' in editor and '.isSelected : []' in editor
selector=(base/'Views/RecipeDestinationSelector.swift').read_text()
for option in ['Home Recipes','Community Recipes','Home & Community']:assert option in selector
assert 'Picker("Save to"' in selector and '.pickerStyle(.inline)' in selector and 'Menu {' in selector
assert selector.count('Picker("Save to"') == 1
assert 'selection: $destination' in selector and 'Text(selectedDestinationTitle)' in selector
assert selector.count('.frame(maxWidth: .infinity') == 2
assert selector.index('Spacer(minLength: 8)') < selector.index('Image(systemName: "chevron.down")')
assert selector.index('.padding(16)') < selector.index('.frame(maxWidth: .infinity, alignment: .leading)') < selector.index('.background(HomeyTheme.peach.opacity(0.055)') < selector.index('.contentShape(Rectangle())')
assert 'RoundedRectangle(cornerRadius: 22).stroke(HomeyTheme.peach.opacity(0.18))' in selector
assert '.fixedSize(horizontal: false, vertical: true)' in selector
assert '.accessibilityValue(selectedDestinationTitle)' in selector and '.accessibilityIdentifier("recipeDestination")' in selector
for invalid in ['UIScreen', 'GeometryReader', '.onTapGesture', '.pickerStyle(.segmented)', '.lineLimit(1)']:assert invalid not in selector
for removed in ['Community sharing requires','authorized to publish','RadioButton','Toggle(']:assert removed not in selector
assert 'confirmationDialog("Share this recipe with Community?' in editor
assert 'reviewContributionIsAcknowledged()' in editor and 'try await draftReviewSave' in editor and 'draftReviewBlocked()' in editor
assert 'if usesUnifiedCreationEditor && draftOnlyCompletion == nil { return "Save Recipe" }' in editor
# The ordinary routes still own the full form and advanced edit sheets.
for marker in ['private var twoColumnEditor:', 'private var singleColumnEditor:']:
 normal=scope(editor,marker)
 for card in ['mealDetailsCard','ingredientsCard','directionsCard','sourceCard','notesCard']:assert card in normal
assert 'Button("Add Section")' in scope(editor,'private var ingredientsCard:')
assert 'Instruction section (optional)' in scope(editor,'private struct StepEditorSheet:')
assert 'RecipeIngredientEditorFields(ingredient: $draft, sections: sections)' in editor
for view in [editor,fields,scanner]:
 for raw in ['sourceLine','source_line','Original Source','Original source','page.ocr']:assert raw not in view,raw
print('PASS: scanner-only title/compact ingredient/numbered direction/Other Details/source/save UI, unchanged ordinary controls, private evidence and adaptive keyboard/accessibility wiring')
