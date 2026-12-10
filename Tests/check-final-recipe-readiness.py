#!/usr/bin/env python3
"""Offline source/configuration security checks; never invokes a backend or app runtime."""
from pathlib import Path
import json, plistlib, re
root = Path(__file__).resolve().parents[1]
meals = root / 'Homey/Features/Meals'
def read(path): return path.read_text()
all_source = '\n'.join(read(p) for p in (root / 'Homey').rglob('*.swift'))
checks = 0
def check(condition, label):
    global checks
    assert condition, label
    checks += 1
for removed in ['SaveMealRecipeParameters', 'SaveGlobalRecipeParameters', 'CreateMealPayload', 'UpdateMealPayload', 'decimalFromQuantityText', 'RecipeSaveRouting', 'deleteCommunityRecipe', 'ImportedRecipeDraft']:
    check(removed not in all_source, f'obsolete content writer/DTO removed: {removed}')
for old_rpc in ['save_meal_recipe', 'save_global_recipe']:
    check(f'.rpc("{old_rpc}"' not in all_source, f'no V1 RPC {old_rpc}')
service = read(meals / 'Services/GlobalMealsService.swift')
check('.delete(' not in service, 'no Community DELETE or fallback')
check('"add_global_meal_to_home"' in service, 'retained canonical Home copy API')
check('eq("status", value: "active")' in service and 'eq("display_on_community", value: true)' in service, 'public read predicates')
contracts = read(meals / 'Models/RecipeV2Contracts.swift')
check('static let hosted: Self = .available' in contracts, 'production V2 enabled')
check('let schemaVersion = 1' in contracts, 'schema_version stays 1')
check('encode(quantityText, forKey: .quantityText)' in contracts, 'explicit missing-quantity null')
view = read(meals / 'Views/MealEditorView.swift')
review = view[view.index('    private func saveMeal()'):view.index('    private func deleteMeal()')]
check(review.index('if let draftOnlyCompletion') < review.index('await viewModel.saveMeal'), 'review returns before persistence')
check('draftOnlyCompletion(draft); dismiss()' in review and '\n            return\n' in review, 'draft-only callback terminates save action')
model = read(meals / 'Cookbook/CookbookScannerModel.swift')
check('completed.contains(.database)' in model and 'found.status == "no_candidates"' in model, 'verified database completion before extraction')
check('scan.extractionAttempted || explicitRetry' in model and 'owner.save(content' in model, 'explicit paid retries and retained V2 owner')
check('scan?.ocr = ""' in model and 'scan = nil' in model, 'private scan evidence released on save/finish')
check('2_400_000' in model and '15 -' not in model and 'var pages:' not in model, 'bounded one-recipe memory without session count cap')
backend = read(meals / 'Cookbook/CookbookBackend.swift')
check('"homey-cookbook-extractor"' in backend and '96_000' in backend and '256_000' in backend, 'shared endpoint and request/response limits')
check('extractionUnavailable' in backend and 'rateLimited' in backend and 'authenticationRequired' in backend, 'accurate unavailable/Auth/rate messaging')
check('recipe.displayOnCommunity == true' in backend and 'recipe.revision == candidate.revision' in backend, 'candidate visibility and revision revalidated')
capture = read(meals / 'Cookbook/CookbookCapture.swift')
check('FileProtectionType.complete' in capture and 'removeItem(at: url)' in capture, 'protected temporary provider files with cleanup')
ocr = read(meals / 'Cookbook/CookbookOCR.swift')
check('kCGImageSourceCreateThumbnailWithTransform: true' in ocr and '[.up, .right, .down, .left]' in ocr, 'EXIF and physical text rotations')
check('usesLanguageCorrection = false' in ocr and 'Task.checkCancellation()' in ocr, 'original quantities and OCR cancellation')
photo = read(meals / 'Services/RecipePhotoDownload.swift')
check('URLSessionConfiguration.ephemeral' in photo and 'maximumBytes' in photo and 'session.bytes(for: request)' in photo, 'bounded ephemeral image transport')
check('parts.scheme?.lowercased() == "https"' in photo and 'RedirectGuard' in photo and 'httpShouldSetCookies = false' in photo, 'HTTPS redirect and cookie safeguards')
for directory in ['Cookbook']:
    check(not re.search(r'\bprint\(', '\n'.join(read(p) for p in (meals/directory).glob('*.swift'))), 'no scanner content logging')
info = plistlib.loads((root/'Homey/Info.plist').read_bytes())
check('cookbook' in info.get('NSCameraUsageDescription','') and 'profile' in info.get('NSCameraUsageDescription',''), 'combined camera purpose')
check(any('homeyipad' in row.get('CFBundleURLSchemes',[]) for row in info['CFBundleURLTypes']), 'existing recovery/auth scheme')
check('GIDClientID' in info and 'GIDServerClientID' in info, 'Google sign-in configuration')
entitlements = plistlib.loads((root/'Homey/Homey.entitlements').read_bytes())
check(entitlements.get('com.apple.developer.applesignin') == ['Default'], 'Apple sign-in entitlement')
check('webcredentials:homeyfamilyapp.com' in entitlements.get('com.apple.developer.associated-domains',[]), 'associated domain')
project = read(root/'Homey.xcodeproj/project.pbxproj')
check(project.count('PRODUCT_BUNDLE_IDENTIFIER = JohnnyLaroco.HomeyiPad;') == 2, 'bundle identifier in both configurations')
check(project.count('CODE_SIGN_STYLE = Automatic;') == 2 and 'DEVELOPMENT_TEAM = JA38J3EZWJ;' in project, 'existing automatic signing/team')
check(project.count('INFOPLIST_KEY_NSCameraUsageDescription = "'+info['NSCameraUsageDescription']+'";') == 2, 'generated camera purpose agrees with source plist')
check(project.count('TARGETED_DEVICE_FAMILY = 2;') == 2, 'native iPad target')
pins = json.loads(read(root/'Homey.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved'))['pins']
versions = {p['identity']: p['state']['version'] for p in pins}
check(versions['supabase-swift']=='2.53.0' and versions['googlesignin-ios']=='10.1.0', 'unchanged pinned SDKs')
check(all(re.fullmatch('[a-f0-9]{40}',p['state']['revision']) for p in pins), 'resolved package revisions')
check(not re.search(r'sb_secret_[A-Za-z0-9]{12,}|service_role\s*[=:]\s*[\"\'][^\"\']+', all_source, re.I), 'no embedded secret/service credentials')
print(f'PASS: {checks} final V2/scanner/privacy/configuration source assertions; no hosted runtime claimed')
