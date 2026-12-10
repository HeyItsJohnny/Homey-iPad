import Foundation

@main struct CookbookMealTypeChecks {
    @MainActor static func main() async throws {
        var count = 0
        func ok(_ value: @autoclosure () -> Bool, _ label: String) { precondition(value(), label); count += 1 }
        let options = MealType.cookbookReviewOptions
        let names = ["Breakfast", "Lunch", "Dinner", "Dessert", "Beverage", "Snack"]
        let requested = ["breakfast", "lunch", "dinner", "dessert", "beverage", "snack"]
        let wire = ["breakfast", "lunch", "dinner", "dessert", "drink", "snack"].sorted()
        ok(options.count == 6 && Set(options).count == 6 && options.map(\.cookbookReviewDisplayName) == names, "Exactly six bubbles in requested fixed order")
        ok(MealType.allCases == [.breakfast,.lunch,.dinner,.snack,.dessert,.drink] && MealType.drink.displayName == "Drink", "Ordinary editor options/order/labels unchanged")
        let book = CookbookBook(title: "Test book", author: "Test author", pageNumber: 8), page = UUID()
        let request = CookbookExtractionRequest(pageID: page, book: book, ocrText: "1 tsp salt")
        func extracted(_ types: [String]?) throws -> MealEditorDraft {
            var recipe: [String: Any] = ["title": "Soup", "ingredients": [["ingredient_name": "salt", "quantity_text": "1", "unit": "tsp", "source_line": "1 tsp salt"]], "steps": [["instruction": "Stir."]]]
            if let types { recipe["meal_types"] = types }
            let object: [String: Any] = ["schema_version": 1, "page_id": page.uuidString, "status": "success", "book": try JSONSerialization.jsonObject(with: JSONEncoder().encode(book)), "recipe": recipe]
            return try JSONDecoder().decode(CookbookExtractionResponse.self, from: JSONSerialization.data(withJSONObject: object)).draft(expected: request)
        }
        let supplied = try extracted(["breakfast", "snack"])
        let vm = MealEditorViewModel(mode: .create, reviewDraft: supplied)
        ok(vm.selectedMealTypes == [.breakfast,.snack], "Extraction selects both valid types on opening")
        vm.toggleMealType(.dessert); vm.toggleMealType(.breakfast)
        ok(vm.selectedMealTypes == [.snack,.dessert], "Multi-select and deselect are independent")
        vm.name = "Edited soup"; vm.ingredients[0].name = "sea salt"; vm.steps[0].instruction = "Stir gently."
        ok(vm.buildDraft().mealTypes == [.snack,.dessert] && options.map(\.cookbookReviewDisplayName) == names, "Editing and selection state do not reorder/reset options")
        vm.toggleMealType(.snack); vm.toggleMealType(.dessert)
        ok(vm.selectedMealTypes.isEmpty, "Existing valid empty selection remains possible without automatic defaults")
        let empty = try extracted(nil)
        ok(empty.mealTypes.isEmpty, "Absent extraction types retain existing empty default")
        let all = try extracted(requested)
        ok(all.mealTypes == options, "All six requested extraction values map without dropping Beverage")
        for value in requested + ["drink"] {
            let decoded = try JSONDecoder().decode(MealType.self, from: JSONEncoder().encode(value))
            ok(decoded == MealType.recipeValue(value), "Typed reads support requested values and legacy backend Drink")
        }
        do { _ = try extracted(["not-a-meal-type"]); preconditionFailure("Unknown extraction type accepted") } catch { count += 1 }
        for value in ["Dinner", "BEVERAGE", "unknown"] {
            do { _ = try JSONDecoder().decode(MealType.self, from: JSONEncoder().encode(value)); preconditionFailure("Noncanonical typed meal value accepted") }
            catch { count += 1 }
        }
        let scope = RecipeSaveScope(userID: UUID(), homeID: UUID(), generation: "meal-bubbles")
        for destination in [RecipeSaveDestination.home, .community, .homeAndCommunity] {
            let backend = SaveBackend()
            let owner = HomeyRecipeSaveCoordinator(scope: scope,
                service: .init(transport: backend, capability: .isolatedSynthetic, isContextCurrent: { true }), validateContext: {})
            let editor = MealEditorViewModel(mode: .create, saveDestination: destination, owner: owner, reviewDraft: all)
            ok(editor.selectedMealTypes == options && backend.calls.isEmpty, "Review opens preselected without saving")
            if destination != .home {
                _ = await editor.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
                ok(backend.calls.isEmpty && editor.needsModernContributionAcknowledgment, "Publication consent retained")
                editor.acknowledgeModernContribution()
            }
            if destination == .homeAndCommunity { backend.loseGlobal = true }
            _ = await editor.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
            if destination == .homeAndCommunity {
                _ = await editor.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
                ok(backend.calls.count == 3 && backend.calls[1].2 == backend.calls[2].2 && backend.rows.count == 1, "Partial retry retains exact selected types/request and single Home")
            }
            ok(backend.calls.count == (destination == .homeAndCommunity ? 3 : 1), "Existing destination routing retained")
            for call in backend.calls {
                let payload = call.1["requested_recipe"] as! [String: Any]
                ok(payload["meal_types"] as? [String] == wire, "All six types serialize at each destination using current backend Drink spelling")
            }
            ok(editor.selectedMealTypes == options, "Save does not mutate UI order or selections")
        }
        for values in [requested, options.map(\.rawValue)] {
            let row: [String: Any] = ["id": UUID().uuidString, "home_id": scope.homeID.uuidString, "name": "Soup", "meal_types": values,
                "source_type": "cookbook", "source_title": book.title, "source_author": book.author, "source_page_number": 8,
                "is_archived": false, "tags": [], "revision": 7, "created_by": scope.userID.uuidString, "created_at": 0, "updated_at": 0]
            let meal = try JSONDecoder().decode(Meal.self, from: JSONSerialization.data(withJSONObject: row))
            let reloaded = MealEditorDraft(meal: meal, details: .init(recipe: nil, ingredients: [], steps: []))
            ok(reloaded.mealTypes == options, "Home retrieval retains all six with either Beverage/Drink spelling")
            let editor = MealEditorViewModel(mode: .edit(mealID: meal.id))
            editor.apply(meal: meal, recipeDetails: .init(recipe: nil, ingredients: [], steps: []))
            ok(editor.selectedMealTypes == options, "Saved recipe editor restores all six selections")
            let global: [String: Any] = ["id": UUID().uuidString, "title": "Soup", "meal_types": values, "keywords": [],
                "source_type": "cookbook", "source_title": book.title, "source_author": book.author, "status": "active", "display_on_community": true,
                "revision": 9, "save_count": 1, "created_at": 0, "updated_at": 0,
                "ingredients": [["ingredient_name": "salt", "quantity_text": "1", "quantity_kind": "scalar", "unit": "tsp", "sort_order": 1, "is_optional": false]],
                "steps": [["step_text": "Stir.", "sort_order": 1]]]
            let recipe = try JSONDecoder().decode(GlobalRecipe.self, from: JSONSerialization.data(withJSONObject: global))
            let candidate = try MealEditorDraft(cookbookCandidate: recipe)
            ok(recipe.mealTypeValues == options && candidate.mealTypes == options, "Community retrieval/candidate mapping does not silently drop Beverage")
            let payload = try RecipeV2Payload(draft: candidate)
            ok(payload.mealTypes == wire, "Reloaded candidate can save all six against current contract")
        }
        print("PASS: \(count) Cookbook meal type order, selection, extraction, V2 save/retry/reload assertions")
    }
}
