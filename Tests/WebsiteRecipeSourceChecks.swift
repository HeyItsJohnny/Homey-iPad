import Foundation

@main struct WebsiteRecipeSourceChecks {
    @MainActor static func main() async throws {
        var count = 0
        func ok(_ value: @autoclosure () -> Bool, _ label: String) { precondition(value(), label); count += 1 }
        let scope = RecipeSaveScope(userID: UUID(), homeID: UUID(), generation: "website-test")
        let original = "https://publisher.invalid/Recipes/Soup?ref=Book#Ingredients"
        let normalized = "https://publisher.invalid/Recipes/Soup"
        func response(_ url: String = "https://publisher.invalid/Recipes/Soup?ref=Book#Ingredients", image: Bool = false) -> RecipeImportResponse {
            .init(importId: UUID(), globalRecipeId: nil, alreadyExists: false, normalizedUrl: normalized,
                recipe: .init(title: "Instagram cookbook soup", description: "Imported description", imageUrl: image ? "https://images.invalid/soup.jpg" : nil,
                    prepTimeMinutes: 5, cookTimeMinutes: 10, totalTimeMinutes: 15, servings: "2", cuisine: "Test", mealTypes: [.dinner], keywords: ["soup"],
                    ingredients: [.init(sectionName: "Soup", ingredientName: "salt", quantity: "½", isOptional: false, sortOrder: 0)],
                    steps: [.init(sectionName: "Soup", stepText: "Stir.", sortOrder: 0)], nutrition: nil,
                    source: .init(originalUrl: url, normalizedUrl: normalized, domain: "publisher.invalid", name: "Cookbook Publisher")))
        }
        func owner(_ backend: SaveBackend, mealID: UUID? = nil, revision: Int64? = nil) -> HomeyRecipeSaveCoordinator {
            .init(scope: scope, mealID: mealID, revision: revision,
                service: .init(transport: backend, capability: .isolatedSynthetic, isContextCurrent: { true }), validateContext: {})
        }
        let imported = response(image: true), draft = MealEditorDraft(importedResponse: imported)
        ok(draft.resolvedSource.type == .website, "Trusted entry point owns classification, irrespective of generated words")
        ok(draft.sourceURL == original && draft.resolvedSource.url == original, "Exact original URL, not normalized or function endpoint")
        ok(draft.sourceName == "Cookbook Publisher" && draft.resolvedSource.title == "Cookbook Publisher", "Publisher retained independently of type")
        ok(draft.importedMetadata?.importId == imported.importId && draft.importedMetadata?.normalizedURL == normalized && draft.importedMetadata?.originalURL == original, "Import tracking and both URL forms retained")
        ok(draft.importedImageURL?.absoluteString == imported.recipe.imageUrl && draft.ingredients[0].authoritativeQuantityText == "½", "Image attribution and extraction evidence retained")
        let imageEditor = MealEditorViewModel(mode: .imported(response: imported))
        ok(imageEditor.buildDraft().importedImageURL == draft.importedImageURL && imageEditor.buildDraft().importedMetadata == draft.importedMetadata, "Editor preserves image and import lineage metadata")
        for url in [original, "https://instagram.com/p/Test/", "", "not a URL"] {
            ok(MealEditorDraft(importedResponse: response(url)).resolvedSource.type == .website, "Neither host nor absent/malformed URL reclassifies import")
        }
        for type in RecipeSourceType.allCases {
            for url: String? in [nil, original, "https://instagram.com/p/Test/"] {
                ok(RecipeSourceType.legacy(" \(type.rawValue.uppercased()) ", url: url) == type, "Stored canonical attribution wins regardless of URL")
            }
        }
        var manual = MealEditorDraft(name: "Manual"); manual.sourceURL = original
        ok(manual.resolvedSource.type == .user && RecipeSourceType.legacy(nil, url: original) == .user, "URL alone does not classify a manual recipe")
        var book = manual; book.source = .init(type: .cookbook, title: "Book", author: "Author")
        ok(book.resolvedSource.type == .cookbook, "Explicit Cookbook classification preserved")
        for destination in [RecipeSaveDestination.home, .community, .homeAndCommunity] {
            let backend = SaveBackend(), probe = EditorMealProbe()
            let vm = MealEditorViewModel(mode: .imported(response: response()), mealService: probe, owner: owner(backend))
            ok(backend.calls.isEmpty && vm.buildDraft().resolvedSource.type == .website, "Opening import does not save or reset type")
            vm.name = "Edited soup"; vm.ingredients[0].edit(\.quantityText, value: "3/4"); vm.ingredients[0].unit = "tsp"
            vm.steps[0].instruction = "Stir gently."; vm.sourceName = "Edited publisher"
            let edited = vm.buildDraft()
            ok(edited.resolvedSource.type == .website && edited.sourceURL == original && edited.resolvedSource.title == "Edited publisher", "Field edits retain classification and original URL")
            ok(edited.ingredients[0].authoritativeQuantityText == "3/4" && edited.steps[0].instruction == "Stir gently.", "Editable recipe content preserved")
            vm.reviewSaveDestination = destination
            if destination != .home {
                _ = await vm.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
                ok(backend.calls.isEmpty && vm.needsModernContributionAcknowledgment, "Publication requires explicit reviewed-draft consent")
                vm.acknowledgeModernContribution(); vm.name += " revised"
                ok(!vm.reviewContributionIsAcknowledged(), "Edits invalidate consent")
                vm.acknowledgeModernContribution()
            }
            if destination == .homeAndCommunity { backend.loseGlobal = true }
            _ = await vm.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
            if destination == .homeAndCommunity {
                ok(vm.modernOutcome?.home?.revision == 7 && backend.rows.count == 1, "Partial combined save retains Home identity/revision")
                _ = await vm.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
                ok(backend.calls.count == 3 && backend.calls[1].2 == backend.calls[2].2, "Partial retry replays exact Community request bytes")
                ok(vm.modernOutcome?.community?.outcome == "replayed", "Community retry reconciles committed result")
            }
            ok(backend.calls.count == (destination == .homeAndCommunity ? 3 : 1), "Destination routing unchanged")
            ok(backend.rows.count == (destination == .community ? 0 : 1) && probe.legacyWrites == 0, "No extra Home row or legacy fallback")
            for call in backend.calls {
                let payload = call.1["requested_recipe"] as! [String: Any], source = payload["source"] as! [String: Any]
                ok(source["type"] as? String == "website" && source["url"] as? String == original && source["title"] as? String == "Edited publisher", "Actual Home/Community RPC serializes canonical Website attribution")
            }
        }
        let invalid = MealEditorViewModel(mode: .imported(response: response()))
        invalid.sourceURLText = ""
        ok(invalid.buildDraft().resolvedSource.type == .website, "Clearing URL does not silently downgrade to user")
        do { _ = try RecipeV2Payload(draft: invalid.buildDraft()); preconditionFailure("Missing website URL accepted") }
        catch RecipeV2ClientError.invalidSource { count += 1 }
        let unknownBackend = SaveBackend(), unknown = MealEditorViewModel(mode: .imported(response: response()), owner: owner(unknownBackend))
        unknown.reviewSaveDestination = .home; unknownBackend.loseHome = true
        _ = await unknown.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
        _ = await unknown.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
        ok(unknownBackend.calls.count == 2 && unknownBackend.calls[0].2 == unknownBackend.calls[1].2 && unknownBackend.rows.count == 1, "Unknown Website Home save replays identical identity and payload")
        ok(((unknownBackend.calls[1].1["requested_recipe"] as! [String: Any])["source"] as! [String: Any])["type"] as? String == "website", "Unknown Home retry retains Website classification")
        for type in RecipeSourceType.allCases {
            let id = UUID(), origin = UUID()
            let row: [String: Any] = ["id": id.uuidString, "home_id": scope.homeID.uuidString, "name": "Saved", "meal_types": ["dinner"],
                "source_type": type.rawValue, "source_name": "Publisher", "source_title": "Book", "source_author": "Author", "source_url": original,
                "origin_global_recipe_id": origin.uuidString, "is_archived": false, "tags": [], "revision": 35, "created_by": scope.userID.uuidString, "created_at": 0, "updated_at": 0]
            let meal = try JSONDecoder().decode(Meal.self, from: JSONSerialization.data(withJSONObject: row))
            var loaded = MealEditorDraft(meal: meal, details: .init(recipe: nil, ingredients: [], steps: []))
            ok(loaded.resolvedSource.type == type && loaded.sourceURL == original && loaded.revision == 35 && loaded.originGlobalRecipeID == origin, "Reload retains source, URL, revision and Community lineage")
            let vm = MealEditorViewModel(mode: .edit(mealID: id))
            vm.apply(meal: meal, recipeDetails: .init(recipe: nil, ingredients: [], steps: []))
            ok(vm.buildDraft().resolvedSource.type == type, "Existing editor retains explicit attribution")
            let communityRow: [String: Any] = ["id": origin.uuidString, "title": "Community recipe", "meal_types": [], "keywords": [], "ingredients": [], "steps": [],
                "source_type": type.rawValue, "source_title": "Book", "source_author": "Author", "source_url": original,
                "status": "active", "save_count": 1, "created_at": 0, "updated_at": 0, "revision": 19, "display_on_community": true]
            let community = try JSONDecoder().decode(GlobalRecipe.self, from: JSONSerialization.data(withJSONObject: communityRow))
            ok(community.recipeSource.type == type && community.recipeSource.url == original && community.revision == 19, "Community retrieval preserves canonical type, original URL and revision")
            loaded.ingredients = draft.ingredients; loaded.steps = draft.steps
            let backend = SaveBackend(); backend.rows[id.uuidString] = 35
            let copier = RecipeCommunityCopyCoordinator(scope: scope, validate: {}, copy: { (id, false) }, load: { _ in loaded },
                makeOwner: { id, revision in owner(backend, mealID: id, revision: revision) }, upload: { _, _ in "home/photo.jpg" })
            _ = try await copier.add(imageURL: "https://images.invalid/soup.jpg")
            let payload = backend.calls[0].1["requested_recipe"] as! [String: Any]
            ok((payload["source"] as! [String: Any])["type"] as? String == type.rawValue && (payload["source"] as! [String: Any])["url"] as? String == original, "Retained Add to Home photo-copy path preserves canonical attribution")
            ok(payload["origin_global_recipe_id"] == nil && backend.calls[0].1["requested_expected_revision"] as? Int == 35, "Existing copy leaves server lineage intact and uses loaded revision")
        }
        for code in RecipeImportAPIError.Code.allCases {
            for nested in [true, false] {
                let error: [String: Any] = ["code": code.rawValue, "message": "synthetic"]
                let envelope: [String: Any] = nested ? ["error": error] : error
                let data = try JSONSerialization.data(withJSONObject: envelope)
                let decoded = FlexibleRecipeImportErrorDecoder.decode(data: data, statusCode: 422, rawBody: "") as? RecipeImportAPIError
                ok(decoded?.code == code && decoded?.userFacingMessage.isEmpty == false, "Existing nested/flat import error mapping preserved")
            }
        }
        for (status, code) in [(401, RecipeImportAPIError.Code.authRequired), (403, .homeAccessDenied)] {
            ok((FlexibleRecipeImportErrorDecoder.decode(data: Data(), statusCode: status, rawBody: "") as? RecipeImportAPIError)?.code == code, "Auth/Home error fallback preserved")
        }
        ok(RecipeImportAPIError(code: .sourceBlocked, message: "synthetic").userFacingMessage == "Homey can't import recipes directly from this website right now.", "Source-blocked guidance unchanged")
        print("PASS: \(count) Website source attribution assertions")
    }
}
