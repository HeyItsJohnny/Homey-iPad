#!/usr/bin/env python3
"""Shared creation UI wiring; native rendering/accessibility remain physical-device checks."""
from pathlib import Path
base=Path(__file__).resolve().parents[1]/'Homey/Features/Meals'
editor=(base/'Views/MealEditorView.swift').read_text()
def scope(marker):
    start=editor.index(marker); opening=editor.index('{',start); depth=1; end=opening+1
    while depth:
        if editor[end]=='{':depth+=1
        elif editor[end]=='}':depth-=1
        end+=1
    return editor[start:end]
assert 'usesUnifiedCreationEditor: Bool { isCookbookReview || viewModel.mode.mealID == nil }' in editor
assert 'usesUnifiedCreationEditor ? "New Recipe" : viewModel.title' in editor
content=scope('private var editorContent:')
assert content.index('usesUnifiedCreationEditor') < content.index('singleColumnEditor')
shared=scope('private var unifiedCreationEditor:')
assert 'if isCookbookReview { cookbookReviewTitle }' in shared and 'else { creationRecipeTitle }' in shared
sections=['creationMealTypes','RecipeDestinationSelector','creationIngredients','creationDirections','creationOtherDetails','creationSaveControls']
assert [shared.index(s) for s in sections]==sorted(shared.index(s) for s in sections)
assert shared.count('RecipeDestinationSelector')==1 and 'spacing: 22' in shared
for old in ['photoCard','mealDetailsCard','sourceCard','notesCard','destinationControls','sectionJumpBar']:assert old not in shared
basic=scope('private var creationRecipeTitle:')
assert 'creationTitleField' in basic and 'creationSourceValue(viewModel.sourceTypeDisplayName)' in basic
assert 'if viewModel.mode.importedResponse != nil' in basic
assert 'creationSourceField("Source Name", text: $viewModel.sourceName)' in basic
assert 'creationSourceField("Source URL", text: $viewModel.sourceURLText, keyboard: .URL)' in basic
for field in ['cookbookTitle','cookbookAuthor','cookbookPage']:assert field not in basic
assert 'MealType.cookbookReviewOptions' in scope('private var creationMealTypes:')
assert 'RecipeIngredientEditorFields' in scope('private var creationIngredients:')
assert 'isCompactReview: true' in scope('private var creationIngredients:')
assert 'text: $step.instruction' in scope('private var creationDirections:')
assert 'difficultyPicker' in scope('private var creationOtherDetails:')
assert 'Save Recipe' in scope('private var primarySaveTitle:') and 'Save Recipe' in scope('private var primarySaveCompactTitle:')
assert 'usesUnifiedCreationEditor ? .largeTitle.bold()' in scope('private var header:')
assert 'if !usesUnifiedCreationEditor && horizontalSizeClass != .compact' in scope('private var header:')
assert 'canSaveDraft && !usesUnifiedCreationEditor' in scope('private var compactBottomControls:')
assert 'usesUnifiedCreationEditor && !isCookbookReview && draftOnlyCompletion == nil' in editor
assert 'Button("Photo", systemImage: "photo")' in editor and 'Button("Save Draft", systemImage:' in editor
assert 'ScrollView { photoCard.padding(20) }' in editor
assert '.frame(maxWidth: 1180' in editor and '.safeAreaInset(edge: .bottom)' in editor
assert 'if !usesUnifiedCreationEditor { sectionJumpBar' in editor
assert 'if !usesUnifiedCreationEditor {' in editor and 'Button("Done") { focusedField = nil; reviewFieldFocused = false }' in editor
vm=(base/'Services/MealEditorViewModel.swift').read_text()
initializer=vm.split('    init(mode:')[1].split('    var title:')[0]
assert 'if mode.mealID == nil' in initializer and 'prepareCreationPresentation()' in initializer
assert initializer.index('if let reviewDraft') < initializer.index('prepareCreationPresentation()') < initializer.index('captureInitialDraft()')
for file in ['RecipeIngredientEditorFields.swift','MealEditorView.swift']:
    source=(base/'Views'/file).read_text()
    assert 'sourceLine' not in source and 'source_line' not in source and 'Original Source' not in source
print('PASS: one cookbook-based creation form, source-specific metadata, identical sections/controls, preserved photo/draft actions, responsive and privacy wiring')
