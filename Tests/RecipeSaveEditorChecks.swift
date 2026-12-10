import Foundation

@main struct EditorChecks {
    @MainActor static func main() async throws {
        var count = 0
        func ok(_ condition: @autoclosure () -> Bool, _ label: String) { precondition(condition(), label); count += 1 }
        let scope = RecipeSaveScope(userID: UUID(), homeID: UUID(), generation: "editor-generation")
        func owner(_ backend: SaveBackend, mealID: UUID? = nil, revision: Int64? = nil,
                   validate: @escaping () async throws -> Void = {}) -> HomeyRecipeSaveCoordinator {
            .init(scope: scope, mealID: mealID, revision: revision,
                service: .init(transport: backend, capability: .isolatedSynthetic, isContextCurrent: { true }), validateContext: validate)
        }
        func content() -> MealEditorDraft {
            var d = MealEditorDraft(name: "Book soup", mealTypes: [.dinner], sourceName: "Book", notes: "Private note",
                ingredients: [.init(name: "salt", quantityText: "½–¾", unit: "tsp")], steps: [.init(instruction: "Simmer")])
            d.source = .init(type: .cookbook, title: "Book title", author: "Author", pageNumber: 12)
            return d
        }
        func editor(_ backend: SaveBackend, probe: EditorMealProbe? = nil, existing: UUID? = nil,
                    revision: Int64? = nil, validate: @escaping () async throws -> Void = {}) -> MealEditorViewModel {
            let vm = MealEditorViewModel(mode: existing.map { .edit(mealID: $0) } ?? .create, mealService: probe,
                owner: owner(backend, mealID: existing, revision: revision, validate: validate))
            vm.apply(draft: content()); vm.shareWithCommunity = false
            return vm
        }
        let homeBackend = SaveBackend(), homeProbe = EditorMealProbe(), homeEditor = editor(homeBackend, probe: homeProbe)
        let homeResult = await homeEditor.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
        if case .saved = homeResult { count += 1 } else { preconditionFailure("Home save failed") }
        ok(homeBackend.calls.count == 1 && homeProbe.legacyWrites == 0 && homeEditor.modernOutcome?.home?.revision == 7, "Actual editor uses owner and preserves returned revision")
        ok(homeEditor.buildDraft().resolvedSource.title == "Book title" && homeEditor.buildDraft().resolvedSource.author == "Author", "Cookbook metadata survives editor apply/build/save")
        let existing = UUID(), editBackend = SaveBackend()
        editBackend.rows[existing.uuidString] = 21
        let editEditor = editor(editBackend, existing: existing, revision: 21)
        _ = await editEditor.saveDraft(homeId: scope.homeID, permissions: HomePermissions())
        let edited = editBackend.calls[0].1
        ok(edited["requested_expected_revision"] as? Int == 21 && (edited["requested_recipe"] as! [String:Any])["is_draft"] as? Bool == true, "Actual edit/draft uses loaded revision and draft flag")
        let bothBackend = SaveBackend(), bothProbe = EditorMealProbe(), both = editor(bothBackend, probe: bothProbe)
        both.reviewSaveDestination = .homeAndCommunity
        _ = await both.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
        ok(both.needsModernContributionAcknowledgment && bothBackend.calls.isEmpty, "Actual editor requires explicit acknowledgment")
        both.acknowledgeModernContribution(); bothBackend.loseGlobal = true
        _ = await both.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
        ok(both.modernOutcome?.home != nil && both.errorMessage?.contains("Home recipe is saved") == true, "Actual editor reports partial Home success")
        _ = await both.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
        ok(bothBackend.calls.count == 3 && bothBackend.calls[1].2 == bothBackend.calls[2].2 && bothProbe.legacyWrites == 0, "Actual editor retries Community independently without V1 fallback")
        ok(both.modernOutcome?.community?.outcome == "replayed", "Actual editor retains truthful typed contribution outcome")
        let publicBackend = SaveBackend(), publicEditor = editor(publicBackend)
        publicEditor.reviewSaveDestination = .community
        publicEditor.acknowledgeModernContribution()
        _ = await publicEditor.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
        ok(publicBackend.rows.isEmpty && publicBackend.calls.count == 1 && publicEditor.modernOutcome?.home == nil, "Actual Community-only editor never writes Home")
        let photoBackend = SaveBackend(), photoProbe = EditorMealProbe(), photoEditor = editor(photoBackend, probe: photoProbe)
        photoEditor.selectedPhotoData = Data([1]); photoProbe.failUpload = true
        _ = await photoEditor.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
        ok(photoEditor.modernOutcome?.home != nil && photoBackend.rows.count == 1, "Editor retains Home when upload fails")
        _ = await photoEditor.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
        ok(photoProbe.uploads == 2 && photoBackend.rows.count == 1 && photoProbe.legacyWrites == 0, "Editor upload retry and attachment preserve one Home recipe")
        let response = RecipeImportResponse(importId: UUID(), globalRecipeId: nil, alreadyExists: false, normalizedUrl: "https://example.invalid/Recipe",
            recipe: .init(title: "Website soup", description: nil, imageUrl: nil, prepTimeMinutes: nil, cookTimeMinutes: nil, totalTimeMinutes: nil,
                servings: nil, cuisine: nil, mealTypes: [.dinner], keywords: [],
                ingredients: [.init(sectionName: nil, ingredientName: "salt", quantity: "to taste", isOptional: false, sortOrder: 0)],
                steps: [.init(sectionName: nil, stepText: "Mix", sortOrder: 0)], nutrition: nil,
                source: .init(originalUrl: "https://example.invalid/Recipe", normalizedUrl: "https://example.invalid/Recipe", domain: "example.invalid", name: "Publisher")))
        let websiteBackend = SaveBackend(), website = MealEditorViewModel(mode: .imported(response: response), owner: owner(websiteBackend))
        website.shareWithCommunity = false
        _ = await website.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
        let websitePayload = websiteBackend.calls[0].1["requested_recipe"] as! [String:Any]
        ok((websitePayload["source"] as! [String:Any])["type"] as? String == "website" && (websitePayload["ingredients"] as! [[String:Any]])[0]["quantity_text"] as? String == "to taste", "Actual Website editor retains canonical source and amount evidence")
        let legacyProbe = EditorMealProbe(), legacy = MealEditorViewModel(mealService: legacyProbe)
        var manual = content(); manual.source = nil; manual.ingredients[0].quantityText = "0.5"
        legacy.apply(draft: manual); legacy.shareWithCommunity = false
        _ = await legacy.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
        ok(legacyProbe.legacyWrites == 0 && legacy.errorMessage != nil, "Default editor requires scoped V2 owner and never calls legacy orchestration")
        let failedBackend = SaveBackend(), failedProbe = EditorMealProbe(), failed = editor(failedBackend, probe: failedProbe)
        failedBackend.loseHome = true
        _ = await failed.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
        _ = await failed.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
        ok(failedBackend.calls[0].2 == failedBackend.calls[1].2 && failedProbe.legacyWrites == 0 && failedBackend.rows.count == 1, "Actual editor replays unknown Home save without duplicate or fallback")
        var current = true
        let scopedBackend = SaveBackend(), scoped = editor(scopedBackend, validate: { if !current { throw RecipeSaveOwnerError.scopeChanged } })
        scopedBackend.afterWrite = { current = false }
        _ = await scoped.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
        ok(scoped.modernOutcome == nil && scoped.errorMessage == nil, "Actual editor suppresses stale scoped result/error")
        let context = RecipeSaveContext(scope: scope, isCurrent: { true }, validate: {})
        ok(RecipeSaveOwnerFactory.hosted(context: context) != nil, "Hosted owner factory enables scoped production V2")
        let legacyCommunity = MealEditorViewModel()
        legacyCommunity.apply(draft: manual); legacyCommunity.addToHomeRecipes = false
        _ = await legacyCommunity.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
        ok(legacyCommunity.globalMealsService.legacyWrites == 0, "Community-only without scoped owner fails closed")
        let revokedBackend = SaveBackend(), revoked = editor(revokedBackend)
        _ = await revoked.saveMeal(homeId: scope.homeID, permissions: .restrictive)
        ok(revokedBackend.calls.isEmpty, "Home permission failure makes no modern write")
        let selectedOrigin = UUID(), linkedBackend = SaveBackend(), linkedProbe = EditorMealProbe()
        let linkedResponse = RecipeImportResponse(importId: response.importId, globalRecipeId: selectedOrigin, alreadyExists: false,
            normalizedUrl: response.normalizedUrl, recipe: response.recipe)
        let linked = MealEditorViewModel(mode: .imported(response: linkedResponse), mealService: linkedProbe, owner: owner(linkedBackend))
        let originJSON: [String:Any] = ["id": selectedOrigin.uuidString, "title": "Website soup", "meal_types": [], "keywords": [], "ingredients": [], "steps": [],
            "source_type": "website", "status": "active", "save_count": 0, "created_at": 0, "updated_at": 0, "revision": 35, "display_on_community": true]
        linked.globalMealsService.origin = try JSONDecoder().decode(GlobalRecipe.self, from: JSONSerialization.data(withJSONObject: originJSON))
        linked.shareWithCommunity = false
        _ = await linked.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
        let linkedPayload = linkedBackend.calls[0].1["requested_recipe"] as! [String:Any]
        ok(linkedPayload["origin_global_recipe_id"] as? String == selectedOrigin.uuidString && linkedPayload["origin_global_recipe_revision"] as? Int == 35, "New imported origin uses actual eligible Community revision")
        ok(linkedProbe.tracking == 1, "Modern import retains tracking without content metadata patch")
        let preservedBackend = SaveBackend(), preservedProbe = EditorMealProbe(), preservedID = UUID()
        preservedBackend.rows[preservedID.uuidString] = 14
        let preserved = editor(preservedBackend, probe: preservedProbe, existing: preservedID, revision: 14)
        preserved.existingPhotoPath = "existing-home/photo.jpg"
        preserved.existingPhotoURL = URL(string: "https://example.invalid/signed-existing-photo.jpg")
        _ = await preserved.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
        ok(preservedProbe.uploads == 0 && (preservedBackend.calls[0].1["requested_recipe"] as! [String:Any])["primary_photo_path"] as? String == "existing-home/photo.jpg", "Editing an existing signed Home photo preserves its path without reupload")
        let reviewBackend = SaveBackend(), reviewer = editor(reviewBackend)
        var cookbookReview = manual
        cookbookReview.source = .init(type: .cookbook, title: "Invented Book", author: "Original Author", pageNumber: 3, url: nil)
        cookbookReview.sourceName = "Invented Book"; cookbookReview.sourceURL = ""
        cookbookReview.ingredients[0].quantityText = "½–¾"
        cookbookReview.ingredients[0].sourceLine = "½–¾ cups flour"
        reviewer.apply(draft: cookbookReview)
        reviewer.cookbookAuthor = "Corrected Author"; reviewer.cookbookPage = "42"
        let reviewed = try reviewer.reviewedDraft()
        ok(reviewBackend.calls.isEmpty && reviewed.ingredients[0].quantityText == "½–¾", "Actual draft-only review preserves original amount and performs no write")
        ok(reviewed.source?.author == "Corrected Author" && reviewed.source?.pageNumber == 42, "Draft review returns corrected cookbook attribution")
        reviewer.cookbookTitle = ""
        ok(reviewer.isCookbookSource, "Clearing a book title keeps attribution controls available")
        do { _ = try reviewer.reviewedDraft(); preconditionFailure("Empty book attribution accepted") }
        catch RecipeV2ClientError.invalidSource { count += 1 }
        let loadedMealID = UUID(), loadedRowID = UUID()
        let header: [String: Any] = ["id": loadedMealID.uuidString, "home_id": scope.homeID.uuidString, "name": "Loaded recipe", "meal_types": ["dinner"], "source_type": "user", "is_archived": false, "tags": [], "revision": 7, "created_by": scope.userID.uuidString, "created_at": 0, "updated_at": 0]
        let loadedHeader = try JSONDecoder().decode(Meal.self, from: JSONSerialization.data(withJSONObject: header))
        let record: [String: Any] = ["id": loadedRowID.uuidString, "recipe_id": UUID().uuidString, "ingredient_name": "Explicit parsley", "quantity_text": "½–¾", "quantity_kind": "range", "quantity": 0.5, "quantity_max": 0.75, "unit": "handfuls", "preparation": "torn", "section_name": "Finish", "source_line": "¼ cup (12g) chives", "sort_order": 1, "created_at": 0, "updated_at": 0]
        let loadedRow = try JSONDecoder().decode(RecipeIngredient.self, from: JSONSerialization.data(withJSONObject: record))
        let reloadBackend = SaveBackend(), reloadEditor = editor(reloadBackend)
        reloadEditor.apply(meal: loadedHeader, recipeDetails: .init(recipe: nil, ingredients: [loadedRow], steps: []))
        ok(reloadEditor.ingredients[0].id == loadedRowID && reloadEditor.ingredients[0].quantityText == "1/2-3/4", "Actual editor load preserves identity and shows plain fractions")
        ok(reloadEditor.ingredients[0].name == "Explicit parsley" && reloadEditor.ingredients[0].preparation == "torn", "Confirmed edits win over different private source evidence on actual editor load")
        let loadedDraft = try reloadEditor.reviewedDraft()
        let loadedPayload = try RecipeV2Payload(draft: loadedDraft)
        ok(loadedPayload.ingredients[0].quantityText == "½–¾", "Unchanged actual editor save retains original quantity text")
        reloadEditor.duplicateIngredient(reloadEditor.ingredients[0])
        ok(reloadEditor.ingredients[1].id != loadedRowID && reloadEditor.ingredients[1].authoritativeQuantityText == "½–¾", "Duplicate gets a new identity while retaining unchanged amount metadata")
        reloadEditor.ingredients[0].edit(\.quantityText, value: "to taste")
        let manuallyCorrected = try reloadEditor.reviewedDraft()
        let correctedPayload = try RecipeV2Payload(draft: manuallyCorrected)
        ok(correctedPayload.ingredients[0].quantityText == "to taste", "Actual editor manual amount overrides original metadata without OCR reparse")
        let reviewAck = editor(SaveBackend())
        ok(!reviewAck.reviewContributionIsAcknowledged() && reviewAck.needsModernContributionAcknowledgment, "Continuous editor requests explicit contribution consent")
        reviewAck.acknowledgeModernContribution()
        ok(reviewAck.reviewContributionIsAcknowledged(), "Reviewed snapshot acknowledgment is reused only for the same draft")
        reviewAck.ingredients[0].edit(\.quantityText, value: "new intended amount")
        ok(!reviewAck.reviewContributionIsAcknowledged(), "Editing the review invalidates prior publication acknowledgment")

        // Compact scanner controls edit this same draft; omitted fields must survive apply/build/V2 saving.
        var compactDraft = content()
        compactDraft.description = "Original description"; compactDraft.cuisine = "Invented cuisine"; compactDraft.difficulty = .medium
        compactDraft.prepTimeMinutes = 12; compactDraft.cookTimeMinutes = 30; compactDraft.servings = 4
        compactDraft.servingsText = "Serves four generously"; compactDraft.preparationTimeText = "about twelve minutes"
        compactDraft.cookingTimeText = "half an hour"; compactDraft.tags = ["Book tag"]
        compactDraft.primaryPhotoPath = "private-home/existing.jpg"
        compactDraft.revision = 17; compactDraft.originGlobalRecipeID = UUID(); compactDraft.originGlobalRecipeRevision = 9
        compactDraft.ingredients = [.init(sectionName: "Sauce", name: "flour", quantityText: "1/2", unit: "cup", preparation: "sifted", notes: "Private ingredient note", isOptional: true, sortOrder: 1,
            sourceLine: "½ cup (60g) flour, sifted", importedQuantityText: "½", importedQuantityDisplay: "1/2")]
        compactDraft.steps = [.init(instruction: "Whisk gently.", timerMinutesText: "5", photoPath: "private-home/step.jpg", stepNumber: 1, sectionName: "Sauce"),
                              .init(instruction: "Serve.", stepNumber: 2, sectionName: "Finish")]
        let compactID = UUID(), compactBackend = SaveBackend()
        compactBackend.rows[compactID.uuidString] = 17
        let compactEditor = editor(compactBackend, existing: compactID, revision: 17)
        compactEditor.apply(draft: compactDraft)
        let untouchedCompact = try compactEditor.reviewedDraft()
        ok(compactBackend.calls.isEmpty, "Opening compact review performs no writes")
        ok(untouchedCompact.ingredients == compactDraft.ingredients && untouchedCompact.steps == compactDraft.steps, "Hidden ingredient/step metadata and identities survive review without change")
        ok(untouchedCompact.cuisine == compactDraft.cuisine && untouchedCompact.tags == compactDraft.tags && untouchedCompact.mealTypes == compactDraft.mealTypes, "Hidden cuisine/tags/meal types are retained")
        ok(untouchedCompact.prepTimeMinutes == 12 && untouchedCompact.cookTimeMinutes == 30 && untouchedCompact.servings == 4, "Hidden numeric metadata is retained")
        ok(untouchedCompact.servingsText == compactDraft.servingsText && untouchedCompact.preparationTimeText == compactDraft.preparationTimeText && untouchedCompact.cookingTimeText == compactDraft.cookingTimeText, "Hidden original descriptive amounts/times are retained")
        ok(untouchedCompact.notes == compactDraft.notes && untouchedCompact.primaryPhotoPath == compactDraft.primaryPhotoPath, "Hidden Home notes/photo are retained")
        ok(untouchedCompact.source == compactDraft.source && untouchedCompact.revision == 17 && untouchedCompact.originGlobalRecipeID == compactDraft.originGlobalRecipeID && untouchedCompact.originGlobalRecipeRevision == 9, "Cookbook source, lineage and revision survive compact review")
        let untouchedCompactPayload = try RecipeV2Payload(draft: untouchedCompact)
        ok(untouchedCompactPayload.ingredients[0].quantityText == "½", "Untouched plain displayed quantity preserves original amount in V2")
        compactEditor.name = "Corrected recipe title"; compactEditor.description = "My revised description"; compactEditor.difficulty = .easy
        compactEditor.ingredients[0].edit(\.name, value: "00 flour")
        compactEditor.ingredients[0].edit(\.quantityText, value: "3/4-1")
        compactEditor.ingredients[0].edit(\.unit, value: "handfuls")
        compactEditor.steps[0].instruction = "Heat to 350°F for 1.5 minutes."
        let editedCompact = try compactEditor.reviewedDraft()
        ok(editedCompact.name == "Corrected recipe title" && editedCompact.description == "My revised description" && editedCompact.difficulty == .easy, "Visible title/description/difficulty edits are authoritative")
        ok(editedCompact.ingredients[0].name == "00 flour" && editedCompact.ingredients[0].authoritativeQuantityText == "3/4-1" && editedCompact.ingredients[0].unit == "handfuls", "Visible ingredient edits do not reparse original OCR")
        ok(editedCompact.ingredients[0].preparation == "sifted" && editedCompact.ingredients[0].sectionName == "Sauce" && editedCompact.ingredients[0].sourceLine == compactDraft.ingredients[0].sourceLine && editedCompact.ingredients[0].isOptional, "Editing visible fields preserves hidden preparation/section/evidence/optional state")
        ok(editedCompact.steps[0].instruction == "Heat to 350°F for 1.5 minutes." && editedCompact.steps[0].sectionName == "Sauce" && editedCompact.steps[0].timerMinutesText == "5", "Direction text stays literal while hidden section/timer metadata survives")
        _ = await compactEditor.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
        let compactRequest = compactBackend.calls[0].1, compactHome = compactRequest["requested_recipe"] as! [String:Any]
        let compactIngredient = (compactHome["ingredients"] as! [[String:Any]])[0], compactStep = (compactHome["steps"] as! [[String:Any]])[0]
        ok(compactRequest["requested_meal_id"] as? String == compactID.uuidString && compactRequest["requested_expected_revision"] as? Int == 17 && compactEditor.modernOutcome?.home?.revision == 24, "Compact content uses existing V2 identity/expected/returned revision semantics")
        ok(compactIngredient["preparation"] as? String == "sifted" && compactIngredient["section_name"] as? String == "Sauce" && compactIngredient["quantity_text"] as? String == "3/4-1", "Home save preserves hidden ingredient data alongside user edits")
        ok(compactIngredient["source_line"] as? String == compactDraft.ingredients[0].sourceLine && compactStep["section_name"] as? String == "Sauce", "Private evidence and direction sections survive Home save")
        ok(compactStep["instruction"] as? String == "Heat to 350°F for 1.5 minutes.", "UI numbering is not stored in instruction text")
        let compactPublicBackend = SaveBackend(), compactPublicEditor = editor(compactPublicBackend)
        compactPublicEditor.apply(draft: editedCompact); compactPublicEditor.addToHomeRecipes = false; compactPublicEditor.shareWithCommunity = true
        _ = await compactPublicEditor.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
        ok(compactPublicBackend.calls.isEmpty && compactPublicEditor.needsModernContributionAcknowledgment, "Simplified review cannot publish without explicit acknowledgment")
        compactPublicEditor.acknowledgeModernContribution()
        _ = await compactPublicEditor.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
        let compactPublic = compactPublicBackend.calls[0].1["requested_recipe"] as! [String:Any]
        let compactPublicText = String(decoding: compactPublicBackend.calls[0].2, as: UTF8.self)
        ok(compactPublicBackend.rows.isEmpty && compactPublicEditor.modernOutcome?.community != nil, "Community-only compact content does not create a Home recipe")
        ok(!compactPublicText.contains("source_line") && !compactPublicText.contains("Private ingredient note") && !compactPublicText.contains("private-home"), "Community payload excludes private OCR/notes/photo evidence")
        ok((compactPublic["ingredients"] as! [[String:Any]])[0]["section_name"] as? String == "Sauce" && (compactPublic["steps"] as! [[String:Any]])[0]["section_name"] as? String == "Sauce", "Public ingredient/step sections are retained without exposing private evidence")
        let keptIngredientID = compactEditor.ingredients[0].id, keptStepID = compactEditor.steps[0].id
        compactEditor.addIngredient(); compactEditor.addStep()
        let removedIngredient = compactEditor.ingredients.last!, removedStep = compactEditor.steps[1]
        compactEditor.deleteIngredient(removedIngredient); compactEditor.deleteStep(removedStep)
        ok(compactEditor.ingredients.count == 1 && compactEditor.ingredients[0].id == keptIngredientID && compactEditor.ingredients[0].sortOrder == 1, "Add/remove ingredient retains existing values/identity and order")
        ok(compactEditor.steps.map(\.stepNumber) == [1,2] && compactEditor.steps[0].id == keptStepID && compactEditor.steps[0].sectionName == "Sauce", "Add/remove step renumbers sequentially without resetting hidden section/identity")
        let layoutBackend = SaveBackend(), layoutEditor = editor(layoutBackend)
        ok(layoutEditor.reviewSaveDestination == .home, "Dropdown preserves the existing Home default")
        for destination in [RecipeSaveDestination.home, .community, .homeAndCommunity] {
            layoutEditor.reviewSaveDestination = destination
            ok(layoutEditor.reviewSaveDestination == destination && layoutEditor.hasSelectedSaveDestination, "All dropdown selections round-trip through existing flags")
            ok(layoutEditor.addToHomeRecipes == (destination != .community) && layoutEditor.shareWithCommunity == (destination != .home), "Dropdown flags route to the original V2 destinations")
        }
        var layoutDraft = content(); layoutDraft.mealTypes = [.breakfast, .dinner]
        layoutEditor.apply(draft: layoutDraft)
        ok(layoutEditor.selectedMealTypes == [.breakfast, .dinner], "Supplied meal types are preselected")
        layoutEditor.toggleMealType(.lunch)
        ok(Set(layoutEditor.selectedMealTypes) == Set([.breakfast, .lunch, .dinner]), "Bubbles allow all three meal types together")
        layoutEditor.toggleMealType(.breakfast)
        ok(Set(layoutEditor.selectedMealTypes) == Set([.lunch, .dinner]), "Selected bubble toggles off without clearing other types")
        layoutEditor.toggleMealType(.breakfast)
        let multiTypeDraft = try layoutEditor.reviewedDraft()
        let multiTypePayload = try RecipeV2Payload(draft: multiTypeDraft)
        ok(multiTypePayload.mealTypes == ["breakfast", "dinner", "lunch"], "Multiple meal types survive draft/V2 mapping without single-choice conversion")
        layoutEditor.acknowledgeModernContribution(); layoutEditor.toggleMealType(.lunch)
        ok(!layoutEditor.reviewContributionIsAcknowledged(), "Changing meal types invalidates publication acknowledgment")
        layoutEditor.toggleMealType(.lunch)
        layoutEditor.selectedMealTypes = []
        let emptyTypes = try layoutEditor.reviewedDraft()
        ok(emptyTypes.mealTypes.isEmpty, "V2-valid empty selection is retained rather than inventing a default type")
        layoutEditor.selectedMealTypes = multiTypeDraft.mealTypes
        ok(layoutEditor.cookbookReviewSourceValidationMessage == nil, "Required scanned cookbook metadata starts valid")
        for page in ["0", "-1", "2.5", "abc", "2147483648"] {
            layoutEditor.cookbookPage = page
            ok(layoutEditor.cookbookReviewSourceValidationMessage != nil, "Invalid page is rejected in the review UI")
            do { _ = try layoutEditor.reviewedDraft(); preconditionFailure("Invalid page accepted") }
            catch RecipeV2ClientError.invalidSource { count += 1 }
        }
        layoutEditor.cookbookPage = ""
        let noPage = try layoutEditor.reviewedDraft()
        ok(layoutEditor.cookbookReviewSourceValidationMessage == nil && noPage.source?.pageNumber == nil, "Page is optional")
        layoutEditor.cookbookPage = "42"
        let positivePage = try layoutEditor.reviewedDraft()
        ok(layoutEditor.cookbookReviewSourceValidationMessage == nil && positivePage.source?.pageNumber == 42 && positivePage.source?.type == .cookbook, "Positive page persists in canonical cookbook metadata")
        let bookName = layoutEditor.cookbookTitle, bookAuthor = layoutEditor.cookbookAuthor
        layoutEditor.cookbookTitle = "  "
        ok(layoutEditor.cookbookReviewSourceValidationMessage != nil, "Cookbook name remains required")
        layoutEditor.cookbookTitle = bookName; layoutEditor.cookbookAuthor = ""
        ok(layoutEditor.cookbookReviewSourceValidationMessage != nil, "Author remains required")
        layoutEditor.cookbookAuthor = bookAuthor; layoutEditor.reviewSaveDestination = .home
        _ = await layoutEditor.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
        let layoutSaved = layoutBackend.calls[0].1["requested_recipe"] as! [String:Any]
        ok(layoutSaved["meal_types"] as? [String] == ["breakfast", "dinner", "lunch"] && (layoutSaved["source"] as! [String:Any])["page_number"] as? Int == 42, "Home save retains multiple types and optional page metadata")
        let typeHeader: [String:Any] = ["id": UUID().uuidString,"home_id":scope.homeID.uuidString,"name":"Reloaded review","meal_types":layoutSaved["meal_types"]!,"source_type":"cookbook","source_title":bookName,"source_author":bookAuthor,"source_page_number":42,"is_archived":false,"tags":[],"revision":7,"created_by":scope.userID.uuidString,"created_at":0,"updated_at":0]
        let reloadedTypes = try JSONDecoder().decode(Meal.self, from: JSONSerialization.data(withJSONObject: typeHeader))
        let typeReloadEditor = editor(SaveBackend())
        typeReloadEditor.apply(meal: reloadedTypes, recipeDetails: .init(recipe:nil, ingredients:[], steps:[]))
        ok(Set(typeReloadEditor.selectedMealTypes) == Set([.breakfast,.lunch,.dinner]), "Saved meal-type selections reload as multiple selections")
        print("PASS: \(count) actual editor routing and partial-save assertions")
    }
}
