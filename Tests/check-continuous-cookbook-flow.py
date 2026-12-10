#!/usr/bin/env python3
"""Offline UI/state-boundary checks complement executable production-model tests."""
from pathlib import Path
root = Path(__file__).resolve().parents[1]
base = root/'Homey/Features/Meals'
view = (base/'Cookbook/CookbookScannerView.swift').read_text()
model = (base/'Cookbook/CookbookScannerModel.swift').read_text()
editor = (base/'Views/MealEditorView.swift').read_text()
capture = (base/'Cookbook/CookbookCapture.swift').read_text()
storage = (base/'Cookbook/CookbookCaptureStorage.swift').read_text()
for old in ['LazyVGrid','checkAll','pageCard','batchRunning','maxSelectionCount','Extract recipe from text','Review manually','manual entry']:
    assert old not in view, old
assert 'var pages:' not in model and '15 -' not in model and 'owners: [' not in model
for stage in ['Scanning text','Checking database','Creating Recipe']:
    assert stage in model, stage
assert 'armDeadline()' in model and 'found.candidates.count == 1' in model
assert 'ProgressView()' in view and 'accessibilityLabel' in view and 'reduceMotion' in view
saved = view[view.index('        case .saved:'):view.index('        case .failure:')]
assert 'Text("Recipe Saved")' in saved and 'scanButton' in saved and 'Button("Finish"' in saved
assert 'Button("Cancel"' not in saved
assert 'await AVCaptureDevice.requestAccess' in view and 'model.beginCapture()' in view
assert 'onDismiss: captureDismissed' in view and 'model.captured(captured.scan)' in view
assert 'CookbookDocumentCamera' in view and 'VNDocumentCameraViewController' in capture and 'import VisionKit' in view
assert 'onDismiss: { model.reviewDidDismiss() }' in view
assert 'pendingPages: [CookbookStoredPage]' in model and 'hasUnprocessedPages' in model
assert 'discardPending' in model and 'Skip Page' in view
assert '.sheet(item:' in view and 'draftReviewSave:' in view and 'model.saveReviewed' in view
assert 'draftReviewBlocked: { model.hasUnresolvedSave }' in view
assert 'try await draftReviewSave(draft, destination' in editor
assert 'reviewContributionIsAcknowledged()' in editor and 'isSavingReview' in editor
assert 'draftReviewBlocked()' in editor and '.interactiveDismissDisabled' in editor
assert 'else if model.phase == .finished { dismiss() }' in view
assert 'case .extraction: "Retry Extraction"' in view
assert 'scan.extractionAttempted || explicitRetry' in model
assert 'generation == token' in model and 'operationID == operation' in model
for source in [view,editor,(base/'Views/RecipeIngredientEditorFields.swift').read_text(),(base/'Views/GlobalMealsExploreView.swift').read_text()]:
    assert 'sourceLine' not in source and 'source_line' not in source and 'page.ocr' not in source
meals = (base/'Views/MealsView.swift').read_text()
hub = (base/'Views/MealsHomeHubView.swift').read_text()
assert 'context.scope == changes.scope' in meals and 'if changes.homeChanged' in meals and 'if changes.communityChanged' in meals
assert 'viewModel.reload()' in meals and 'globalExploreViewModel.reload()' in meals
assert 'changes.communityChanged && !changes.homeChanged' in hub and 'startInCommunity: recipesStartInCommunity' in hub
assert 'openRecipesAfterScan' in hub and 'onDismiss:' in hub and 'recipes = true' in hub
assert 'Review manually' not in view and 'draftForReview' not in model
print('PASS: continuous setup/capture/stages/automatic review/save/success/Finish refresh, no batch/manual controls, private evidence and lifecycle wiring')
