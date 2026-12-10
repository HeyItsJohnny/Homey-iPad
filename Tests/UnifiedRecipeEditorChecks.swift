import Foundation

@main struct UnifiedRecipeEditorChecks {
    @MainActor static func main() async throws {
        var count = 0
        func ok(_ value: @autoclosure () -> Bool, _ label: String) { precondition(value(), label); count += 1 }
        for (raw, display) in [("0.75","3/4"),("0.33333333333","1/3"),("1.5","1 1/2"),("0.125","1/8"),("½–¾","1/2-3/4")] {
            ok(RecipeAmountText.editorDisplay(raw) == display, "Familiar amounts display as ASCII fractions")
        }
        for raw in ["0.33333","0.74999","3.14159265","0.127","to taste","1.5-2.5","1.5 cups","0.99999999999"] {
            ok(RecipeAmountText.editorDisplay(raw) == raw, "Unusual/descriptive amounts are not rounded or reinterpreted")
        }
        for (raw, display) in [("tbsp","tablespoons"),("tsp.","teaspoons"),("TBSP","tablespoons"),("handfuls","handfuls")] {
            ok(RecipeAmountText.editorUnit(raw) == display, "Known unit abbreviations expand conservatively")
        }
        let scope = RecipeSaveScope(userID: UUID(), homeID: UUID(), generation: "unified-editor")
        let url = "https://publisher.invalid/Recipe?ref=1#Ingredients"
        let response = RecipeImportResponse(importId: UUID(), globalRecipeId: nil, alreadyExists: false, normalizedUrl: "https://publisher.invalid/Recipe",
            recipe: .init(title: "Website soup", description: "Website description", imageUrl: nil, prepTimeMinutes: 5, cookTimeMinutes: 10,
                totalTimeMinutes: 15, servings: "2", cuisine: "Preserved cuisine", mealTypes: [.breakfast,.snack], keywords: ["original"],
                ingredients: [.init(sectionName: "Soup", ingredientName: "salt", quantity: "0.75", isOptional: true, sortOrder: 0)],
                steps: [.init(sectionName: "Soup", stepText: "Soup: 1. Stir at 1.5 speed.", sortOrder: 0)], nutrition: nil,
                source: .init(originalUrl: url, normalizedUrl: "https://publisher.invalid/Recipe", domain: "publisher.invalid", name: "Publisher")))
        let imported = MealEditorViewModel(mode: .imported(response: response))
        ok(imported.ingredients[0].quantityText == "3/4" && imported.ingredients[0].authoritativeQuantityText == "0.75", "Website display keeps original amount evidence for persistence")
        ok(imported.steps[0].instruction == "Stir at 1.5 speed." && imported.steps[0].sectionName == "Soup", "Ingestion removes ordinal only, preserving meaningful numbers and hidden section")
        ok(imported.selectedMealTypes == [.breakfast,.snack] && imported.sourceTypeDisplayName == "Website", "Imported selections and source retained")
        var content = MealEditorDraft.manualRecipe
        content.name = "Soup"; content.description = "Description"; content.cuisine = "Hidden cuisine"; content.tags = ["hidden"]
        content.prepTimeMinutes = 5; content.cookTimeMinutes = 12; content.servings = 2
        content.notes = "Private notes"; content.mealTypes = MealType.cookbookReviewOptions
        content.ingredients = [.init(sectionName: "Sauce", name: "salt", quantityText: "1.5", unit: "tsp", preparation: "sifted", notes: "Private ingredient note", isOptional: true, sourceLine: "1.5 tsp salt")]
        content.steps = [.init(instruction: "Stir.", timerMinutesText: "5", photoPath: "home/step.jpg", sectionName: "Sauce")]
        let prepared = MealEditorViewModel(mode: .create, reviewDraft: content)
        ok(prepared.ingredients[0].quantityText == "1 1/2" && prepared.ingredients[0].unit == "teaspoons", "Initial basic draft uses the shared display spelling")
        ok(prepared.ingredients[0].sourceLine == "1.5 tsp salt" && prepared.ingredients[0].preparation == "sifted" && prepared.ingredients[0].sectionName == "Sauce", "Preparation, evidence and section retained behind simplified fields")
        prepared.ingredients[0].edit(\.quantityText, value: "0.74999"); prepared.ingredients[0].edit(\.unit, value: "tsp")
        prepared.name = "User edit"
        ok(prepared.buildDraft().ingredients[0].authoritativeQuantityText == "0.74999" && prepared.ingredients[0].unit == "tsp", "Typing and saving do not reformat explicit edits")
        ok(prepared.buildDraft().cuisine == "Hidden cuisine" && prepared.buildDraft().notes == "Private notes" && prepared.buildDraft().tags == ["hidden"], "Hidden recipe metadata survives shared fields")
        ok(prepared.buildDraft().steps[0].sectionName == "Sauce" && prepared.buildDraft().steps[0].timerMinutesText == "5" && prepared.buildDraft().steps[0].photoPath == "home/step.jpg", "Hidden step metadata survives basic presentation")
        for type in [RecipeSourceType.user, .website, .cookbook] {
            for destination in [RecipeSaveDestination.home, .community, .homeAndCommunity] {
                var draft = content
                draft.source = .init(type: type, title: type == .cookbook ? "Book" : "Publisher", author: type == .cookbook ? "Author" : nil, pageNumber: type == .cookbook ? 8 : nil)
                draft.sourceName = draft.source?.title ?? ""; draft.sourceURL = type == .website ? url : ""
                let backend = SaveBackend()
                let owner = HomeyRecipeSaveCoordinator(scope: scope, service: .init(transport: backend, capability: .isolatedSynthetic, isContextCurrent: { true }), validateContext: {})
                let vm = MealEditorViewModel(mode: .create, saveDestination: destination, owner: owner, reviewDraft: draft)
                ok(backend.calls.isEmpty && vm.buildDraft().source?.type == type, "Shared construction neither saves nor resets origin")
                if destination != .home {
                    _ = await vm.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
                    ok(backend.calls.isEmpty && vm.needsModernContributionAcknowledgment, "Shared UI cannot bypass publication consent")
                    vm.acknowledgeModernContribution()
                }
                if type == .website && destination == .homeAndCommunity { backend.loseGlobal = true }
                _ = await vm.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
                if type == .website && destination == .homeAndCommunity {
                    _ = await vm.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
                    ok(backend.calls.count == 3 && backend.calls[1].2 == backend.calls[2].2, "Partial Website save retains exact retry bytes")
                }
                ok(backend.rows.count == (destination == .community ? 0 : 1), "Home and Community destinations remain independent")
                for call in backend.calls {
                    let payload = call.1["requested_recipe"] as! [String: Any], source = payload["source"] as! [String: Any]
                    ok(source["type"] as? String == type.rawValue && payload["meal_types"] as? [String] == MealType.cookbookReviewOptions.map(\.rawValue).sorted(), "All sources and six selected types survive actual V2 serialization")
                    let row = (payload["ingredients"] as! [[String: Any]])[0]
                    ok(row["quantity_text"] as? String == "1.5" && row["unit"] as? String == "teaspoons" && row["section_name"] as? String == "Sauce", "Clean display preserves original quantity and hidden ingredient metadata")
                    if call.0 == "save_meal_recipe_v2" {
                        ok(payload["cuisine"] as? String == "Hidden cuisine" && payload["notes"] as? String == "Private notes" && row["source_line"] as? String == "1.5 tsp salt", "Home keeps hidden private fields")
                    } else {
                        ok(payload["notes"] == nil && row["source_line"] == nil && row["notes"] == nil, "Community still excludes private evidence and notes")
                    }
                }
            }
        }
        print("PASS: \(count) unified creation, formatting, hidden metadata, source and destination assertions")
    }
}
