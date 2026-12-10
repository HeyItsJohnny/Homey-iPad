import Foundation

@main struct ManualRecipeSourceChecks {
    @MainActor static func main() async throws {
        var count = 0
        func ok(_ value: @autoclosure () -> Bool, _ label: String) { precondition(value(), label); count += 1 }
        let scope = RecipeSaveScope(userID: UUID(), homeID: UUID(), generation: "manual-source")
        func owner(_ backend: SaveBackend, mealID: UUID? = nil, revision: Int64? = nil,
                   validate: @escaping () async throws -> Void = {}) -> HomeyRecipeSaveCoordinator {
            .init(scope: scope, mealID: mealID, revision: revision,
                service: .init(transport: backend, capability: .isolatedSynthetic, isContextCurrent: { true }), validateContext: validate)
        }
        func fill(_ vm: MealEditorViewModel) {
            vm.name = "Manual soup"; vm.description = "Original family recipe"; vm.selectedMealTypes = [.dinner]
            vm.ingredients = [.init(name: "salt", quantityText: "1/2", unit: "tsp")]
            vm.steps = [.init(instruction: "Stir gently.")]
        }
        let seed = MealEditorDraft.manualRecipe
        ok(seed.source?.type == .user && seed.resolvedSource.type == .user, "Manual factory explicitly initializes canonical origin")
        ok(seed.sourceURL.isEmpty && seed.source?.url == nil && seed.sourceName.isEmpty && seed.source?.title == nil, "No fabricated external attribution")
        let untouched = MealEditorViewModel(mode: .create)
        ok(untouched.buildDraft().source?.type == .user && untouched.sourceTypeDisplayName == "User", "Actual production manual initializer and label")
        ok(!untouched.hasUnsavedChanges && untouched.isDraft && untouched.ingredients.count == 1 && untouched.steps.count == 1, "Manual seed preserves initial draft/clean-state/blank rows")
        ok(untouched.buildDraft().importedMetadata == nil && untouched.buildDraft().importedImageURL == nil, "No fabricated import provenance")
        for destination in [RecipeSaveDestination.home, .community, .homeAndCommunity] {
            let backend = SaveBackend(), probe = EditorMealProbe()
            let vm = MealEditorViewModel(mode: .create, saveDestination: destination, mealService: probe, owner: owner(backend))
            ok(backend.calls.isEmpty && vm.buildDraft().source?.type == .user, "Opening manual editor performs no write")
            fill(vm)
            ok(vm.buildDraft().source?.type == .user && vm.sourceTypeDisplayName == "User", "Editing fields retains manual origin and label")
            ok(vm.reviewSaveDestination == destination, "Actual initializer respects destination")
            if destination != .home {
                _ = await vm.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
                ok(backend.calls.isEmpty && vm.needsModernContributionAcknowledgment, "Explicit Community consent required")
                vm.acknowledgeModernContribution(); vm.name = "Edited manual soup"
                ok(!vm.reviewContributionIsAcknowledged(), "Changed content invalidates publication acknowledgment")
                vm.acknowledgeModernContribution()
            }
            if destination == .home { backend.loseHome = true }
            if destination == .homeAndCommunity { backend.loseGlobal = true }
            _ = await vm.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
            if destination != .community {
                if destination == .homeAndCommunity {
                    ok(vm.modernOutcome?.home?.revision == 7 && backend.rows.count == 1, "Partial success retains confirmed Home identity/revision")
                }
                _ = await vm.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
                let offset = destination == .home ? 0 : 1
                ok(backend.calls[offset].2 == backend.calls[offset+1].2 && backend.rows.count == 1, "Unknown/partial retry replays exact request without duplicate Home")
            }
            ok(backend.calls.count == (destination == .community ? 1 : destination == .home ? 2 : 3), "Only selected V2 destinations and retries are called")
            ok(backend.rows.count == (destination == .community ? 0 : 1) && probe.legacyWrites == 0, "No Community-only Home write or V1 fallback")
            for call in backend.calls {
                let payload = call.1["requested_recipe"] as! [String: Any], source = payload["source"] as! [String: Any]
                ok(source["type"] as? String == "user" && source["url"] == nil && source["title"] == nil, "Actual Home/Community payload has user and no invented source")
                ok(payload["title"] as? String == vm.name && payload["description"] as? String == vm.description, "Source correction preserves ordinary recipe data at both destinations")
            }
        }
        let attributed = MealEditorViewModel(mode: .create); fill(attributed)
        attributed.sourceURLText = "https://publisher.invalid/Original?ref=1"; attributed.sourceName = "Family attribution"
        ok(attributed.buildDraft().source?.type == .user && attributed.sourceTypeDisplayName == "User", "User-supplied attribution URL does not reclassify manual recipe")
        let attributionPayload = try RecipeV2Payload(draft: attributed.buildDraft())
        ok(attributionPayload.source.url == attributed.sourceURLText && attributionPayload.source.title == attributed.sourceName, "Legitimate manual attribution remains editable and preserved")
        let labels: [RecipeSourceType: String] = [.user: "User", .website: "Website", .cookbook: "Cookbook", .instagram: "Instagram"]
        for type in RecipeSourceType.allCases {
            let id = UUID(), origin = UUID(), url = "https://publisher.invalid/Original?ref=1"
            let row: [String: Any] = ["id": id.uuidString, "home_id": scope.homeID.uuidString, "name": "Saved recipe", "meal_types": ["dinner"],
                "source_type": type.rawValue, "source_name": "Original attribution", "source_title": "Original attribution", "source_author": "Original Author", "source_url": url,
                "origin_global_recipe_id": origin.uuidString, "description": "Saved description", "notes": "Private note", "is_archived": false,
                "tags": ["saved"], "revision": 35, "created_by": scope.userID.uuidString, "created_at": 0, "updated_at": 0]
            let meal = try JSONDecoder().decode(Meal.self, from: JSONSerialization.data(withJSONObject: row))
            var loaded = MealEditorDraft(meal: meal, details: .init(recipe: nil, ingredients: [], steps: []))
            ok(loaded.source?.type == type && loaded.sourceURL == url && loaded.source?.title == "Original attribution", "Saved source and legitimate URL/publisher survive retrieval")
            ok(loaded.revision == 35 && loaded.originGlobalRecipeID == origin && loaded.notes == "Private note", "Revision, lineage and private metadata retained")
            let backend = SaveBackend(); backend.rows[id.uuidString] = 35
            let vm = MealEditorViewModel(mode: .edit(mealID: id), owner: owner(backend, mealID: id, revision: 35))
            vm.apply(meal: meal, recipeDetails: .init(recipe: nil, ingredients: [], steps: [])); fill(vm)
            ok(vm.buildDraft().source?.type == type && vm.sourceTypeDisplayName == labels[type]!, "Editing saved recipe preserves origin and canonical label")
            let globalRow: [String: Any] = ["id": origin.uuidString, "title": "Saved recipe", "meal_types": [], "keywords": [], "ingredients": [], "steps": [],
                "source_type": type.rawValue, "source_url": url, "status": "active", "display_on_community": true, "save_count": 1,
                "revision": 19, "created_at": 0, "updated_at": 0]
            let global = try JSONDecoder().decode(GlobalRecipe.self, from: JSONSerialization.data(withJSONObject: globalRow))
            ok(global.sourceName == labels[type]! && global.recipeSource.type == type && global.sourceURL == url, "Existing Community Detail source label and retrieval preserve canonical attribution")
            _ = await vm.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
            let payload = backend.calls[0].1["requested_recipe"] as! [String: Any], source = payload["source"] as! [String: Any]
            ok(source["type"] as? String == type.rawValue && source["url"] as? String == url && source["title"] as? String == "Original attribution", "Subsequent save preserves existing source attribution")
            ok(backend.calls[0].1["requested_expected_revision"] as? Int == 35 && vm.modernOutcome?.home?.revision == 42, "Edit uses loaded revision and server-returned revision")
            loaded.ingredients = vm.ingredients; loaded.steps = vm.steps
            let copyBackend = SaveBackend(); copyBackend.rows[id.uuidString] = 35
            let copier = RecipeCommunityCopyCoordinator(scope: scope, validate: {}, copy: { (id, false) }, load: { _ in loaded },
                makeOwner: { id, revision in owner(copyBackend, mealID: id, revision: revision) }, upload: { _, _ in "home/photo.jpg" })
            _ = try await copier.add(imageURL: "https://images.invalid/recipe.jpg")
            let copied = copyBackend.calls[0].1["requested_recipe"] as! [String: Any]
            ok((copied["source"] as! [String: Any])["type"] as? String == type.rawValue && (copied["source"] as! [String: Any])["url"] as? String == url, "Community copy attachment retains each canonical source")
            ok(copied["origin_global_recipe_id"] == nil, "Copy attachment leaves server lineage authoritative")
            let reviewed = MealEditorViewModel(mode: .create, reviewDraft: loaded)
            ok(reviewed.buildDraft().source?.type == type && reviewed.sourceTypeDisplayName == labels[type]!, "Scanner/supplied review draft overrides manual seed without reclassification")
        }
        var current = true
        let backend = SaveBackend(), scoped = MealEditorViewModel(mode: .create, owner: owner(backend, validate: { if !current { throw RecipeSaveOwnerError.scopeChanged } }))
        fill(scoped); current = false
        _ = await scoped.saveMeal(homeId: scope.homeID, permissions: HomePermissions())
        ok(backend.calls.isEmpty, "Invalid Home/account scope cannot write manual recipe")
        let deniedBackend = SaveBackend(), denied = MealEditorViewModel(mode: .create, owner: owner(deniedBackend))
        fill(denied); _ = await denied.saveMeal(homeId: scope.homeID, permissions: .restrictive)
        ok(deniedBackend.calls.isEmpty, "Manual source initialization does not bypass create permission")
        print("PASS: \(count) manual recipe source attribution assertions")
    }
}
