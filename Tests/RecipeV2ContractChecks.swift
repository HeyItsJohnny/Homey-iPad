import Foundation

@MainActor final class RecordingRecipeTransport: RecipeV2Transport {
    var calls: [(String, Data)] = []
    var reply = Data()
    var failure: Error?
    var onCall: (() -> Void)?
    func call<P: Encodable, R: Decodable & Sendable>(_ name: String, params: P) async throws -> R {
        calls.append((name, try JSONEncoder().encode(params)))
        onCall?()
        if let failure { throw failure }
        return try JSONDecoder().decode(R.self, from: reply)
    }
}

@main struct RecipeV2ContractChecks {
    static func tryObject<T: Encodable>(_ value: T) -> [String: Any] {
        try! JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as! [String: Any]
    }
    @MainActor static func main() async throws {
        var checks = 0
        func check(_ value: @autoclosure () -> Bool, _ name: String) {
            precondition(value(), name); checks += 1
        }
        func object<T: Encodable>(_ value: T) throws -> [String: Any] {
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as! [String: Any]
        }
        func rejects(_ operation: () throws -> Void) {
            do { try operation(); preconditionFailure("Expected rejection") } catch { checks += 1 }
        }
        let home = UUID(), meal = UUID(), requestID = UUID(), global = UUID()
        var draft = MealEditorDraft()
        draft.name = "Synthetic recipe"; draft.description = "Private descriptive prose"
        draft.ingredients = [.init(name: "flour", quantityText: "1½", unit: "cups", notes: "Private ingredient note")]
        draft.steps = [.init(instruction: "Mix and cook", timerMinutesText: "5")]
        draft.ingredients[0].sourceLine = "Original private OCR line"
        draft.notes = "Household private note"
        for type in RecipeSourceType.allCases {
            draft.source = .init(type: type, title: type == .cookbook ? "Synthetic Book" : "Source", author: type == .cookbook ? "Synthetic Author" : nil, pageNumber: type == .cookbook ? 12 : nil, url: nil)
            draft.sourceURL = type == .instagram ? "https://www.instagram.com/reel/CaseSensitive/" : (type == .website ? "https://example.invalid/CaseSensitive" : "")
            let payload = try RecipeV2Payload(draft: draft)
            let source = try object(payload)["source"] as! [String: Any]
            check(source["type"] as? String == type.rawValue, "Four canonical source values")
            if type == .cookbook {
                check(source["title"] as? String == "Synthetic Book" && source["author"] as? String == "Synthetic Author", "Book attribution distinct from recipe name")
                check(source["page_number"] as? Int == 12 && source["url"] == nil, "Optional page and no fake URL")
            }
        }
        draft.source?.author = nil
        rejects { _ = try RecipeV2Payload(draft: draft) }
        draft.source?.author = "Synthetic Author"
        draft.source?.pageNumber = 0
        rejects { _ = try RecipeV2Payload(draft: draft) }
        draft.source?.pageNumber = nil
        for quantity in ["1/2", "1 1/2", "½", "1½", "1–2", "½–¾", "to taste"] {
            draft.ingredients[0].quantityText = quantity
            let ingredient = try object(RecipeV2Payload(draft: draft))["ingredients"] as! [[String: Any]]
            check(ingredient[0]["quantity_text"] as? String == quantity, "Original amount survives unchanged")
            check(ingredient[0]["quantity"] == nil && ingredient[0]["quantity_kind"] == nil, "Server derives hints; no lossy client approximation")
        }
        draft.ingredients[0].quantityText = ""
        let missing = try object(RecipeV2Payload(draft: draft))["ingredients"] as! [[String: Any]]
        check(missing[0]["quantity_text"] is NSNull, "Missing amount explicitly null")
        draft.ingredients[0].quantityText = "½–¾"
        let payload = try RecipeV2Payload(draft: draft)
        let attempt = try SaveHomeRecipeV2Request(homeID: home, mealID: meal, requestID: requestID, expectedRevision: 7, recipe: payload)
        let first = try object(attempt), retry = try object(attempt)
        check(NSDictionary(dictionary: first).isEqual(to: retry), "Retry immutable envelope is identical")
        check(Set(first.keys) == Set(["requested_home_id", "requested_meal_id", "requested_request_id", "requested_expected_revision", "requested_recipe"]), "Exact Home argument names")
        check(first["requested_expected_revision"] as? Int == 7 && first["requested_request_id"] as? String == requestID.uuidString, "Stable revision and request identity")
        rejects { _ = try SaveHomeRecipeV2Request(homeID: home, mealID: meal, requestID: requestID, expectedRevision: -1, recipe: payload) }
        let publicPayload = try RecipeV2Payload(draft: draft, community: true)
        let pub = try object(publicPayload)
        check(pub["notes"] == nil && pub["primary_photo_path"] == nil && pub["description"] == nil, "Cookbook Home notes/photos/prose excluded")
        let pi = pub["ingredients"] as! [[String: Any]]
        check(pi[0]["notes"] == nil && pi[0]["source_line"] == nil, "Private ingredient evidence excluded from publication")
        rejects { _ = try SaveCommunityRecipeV2Request(requestID: requestID, recipe: publicPayload, contributionAcknowledged: false) }
        rejects { _ = try SaveCommunityRecipeV2Request(requestID: requestID, recipe: payload, contributionAcknowledged: true) }
        let contribution = try SaveCommunityRecipeV2Request(requestID: requestID, recipe: publicPayload, contributionAcknowledged: true)
        let contributionJSON = try object(contribution)
        check(Set(contributionJSON.keys) == Set(["requested_request_id", "requested_recipe", "requested_contribution_acknowledged", "requested_display_on_community"]), "Exact Community argument names")
        check(contributionJSON["requested_display_on_community"] as? Bool == true, "New contributions default visible")
        let wireFailure = try JSONDecoder().decode(RecipeV2RPCFailure.self, from: Data(#"{"code":"40001","message":"Recipe revision conflict","details":null}"#.utf8))
        check(wireFailure.isRevisionOrRequestConflict, "40001 classification includes stale/request conflict")
        let transport = RecordingRecipeTransport()
        let disabled = HomeyRecipeV2Service(transport: transport, isContextCurrent: { true })
        do { _ = try await disabled.saveHome(attempt); preconditionFailure() } catch RecipeV2ClientError.unavailable { checks += 1 }
        do { _ = try await disabled.contribute(contribution); preconditionFailure() } catch RecipeV2ClientError.unavailable { checks += 1 }
        do { _ = try await disabled.management(); preconditionFailure() } catch RecipeV2ClientError.unavailable { checks += 1 }
        do { _ = try await disabled.setVisibility(.init(globalRecipeID: global, displayOnCommunity: false)); preconditionFailure() } catch RecipeV2ClientError.unavailable { checks += 1 }
        do { _ = try await disabled.lookup(CommunityLookupRequest(pages: [])); preconditionFailure() } catch RecipeV2ClientError.unavailable { checks += 1 }
        check(transport.calls.isEmpty && RecipeV2Capability.hosted == .available, "Production V2 enabled while default uninjected service stays fail closed")
        let isolated = HomeyRecipeV2Service(transport: transport, capability: .isolatedSynthetic, isContextCurrent: { true })
        transport.reply = Data("{\"meal_id\":\"\(meal)\",\"revision\":8,\"outcome\":\"replayed\"}".utf8)
        let homeResult = try await isolated.saveHome(attempt)
        check(homeResult.mealID == meal && homeResult.revision == 8 && homeResult.outcome == "replayed", "Typed Home replay response")
        transport.reply = Data("{\"global_recipe_id\":\"\(global)\",\"revision\":1,\"status\":\"active\",\"display_on_community\":true,\"outcome\":\"existing\"}".utf8)
        let communityResult = try await isolated.contribute(contribution)
        check(communityResult.globalRecipeID == global && communityResult.outcome == "existing", "Typed Community dedupe response")
        transport.reply = Data("{\"global_recipe_id\":\"\(global)\",\"status\":\"active\",\"display_on_community\":false}".utf8)
        let visibility = try await isolated.setVisibility(.init(globalRecipeID: global, displayOnCommunity: false))
        check(!visibility.displayOnCommunity, "Creator hide response decoded")
        let visibilityJSON = try object(RecipeVisibilityRequest(globalRecipeID: global, displayOnCommunity: false))
        check(Set(visibilityJSON.keys) == Set(["requested_global_recipe_id", "requested_display_on_community"]), "Exact visibility arguments")
        transport.reply = Data("[{\"global_recipe_id\":\"\(global)\",\"title\":\"Owned synthetic\",\"status\":\"active\",\"display_on_community\":false,\"revision\":2}]".utf8)
        let management = try await isolated.management()
        check(management.count == 1 && !management[0].displayOnCommunity, "Own hidden management metadata")
        let page = CommunityLookupPage(pageID: UUID(), title: draft.name)
        let lookup = try CommunityLookupRequest(pages: [page])
        transport.reply = Data("{\"contract_version\":\"homey-cookbook-lookup-v1\",\"pages\":[{\"page_id\":\"\(page.pageID)\",\"status\":\"no_candidates\",\"candidates\":[]}]}".utf8)
        let lookupResult = try await isolated.lookup(lookup)
        check(lookupResult.pages[0].status == "no_candidates", "True lookup miss is a result")
        rejects { _ = try CommunityLookupRequest(pages: [page, page]) }
        rejects { _ = try CommunityLookupRequest(pages: (0..<16).map { _ in .init(pageID: UUID(), title: "Synthetic") }) }
        transport.failure = RecipeV2ClientError.revisionOrRequestConflict
        let count = transport.calls.count
        do { _ = try await isolated.saveHome(attempt); preconditionFailure() } catch RecipeV2ClientError.revisionOrRequestConflict { checks += 1 }
        check(transport.calls.count == count + 1 && transport.calls.last?.0 == "save_meal_recipe_v2", "No fallback after V2 failure")
        check(transport.calls.map(\.0).contains("get_my_community_recipe_management"), "All management calls use named APIs")
        let ingredientJSON = "{\"id\":\"\(UUID())\",\"recipe_id\":\"\(UUID())\",\"ingredient_name\":\"salt\",\"quantity\":0.5,\"quantity_text\":\"½–¾\",\"quantity_kind\":\"range\",\"quantity_max\":0.75,\"source_line\":\"½–¾ tsp salt\",\"unit\":\"tsp\",\"sort_order\":0,\"is_optional\":false,\"created_at\":0,\"updated_at\":0}"
        let loaded = try JSONDecoder().decode(RecipeIngredient.self, from: Data(ingredientJSON.utf8))
        check(loaded.quantityText == "½–¾" && loaded.quantityKind == .range && loaded.quantityMax == 0.75 && loaded.sourceLine == "½–¾ tsp salt", "Home raw/numeric amount fields decoded")
        check(loaded.displayQuantity == "1/2-3/4", "Home display uses plain fractions without changing stored authoritative text")
        let communityAmount = try JSONDecoder().decode(GlobalRecipeIngredient.self, from: Data(#"{"ingredient_name":"flour","sort_order":0,"is_optional":false,"quantity":"1½ cups","quantity_text":"1½","quantity_kind":"scalar","quantity_value":1.5,"unit":"cups"}"#.utf8))
        check(communityAmount.displayQuantity == "1 1/2 cups" && communityAmount.quantityValue == Decimal(string: "1.5"), "Community textual quantity and numeric value stay separate")
        check(tryObject(payload)["schema_version"] as? Int == 1, "SQL requires schema_version 1")
        var evidenceDraft = MealEditorIngredient(name: "salt", quantityText: "to taste")
        check(evidenceDraft.authoritativeQuantityText == "to taste" && evidenceDraft.v2IngredientName == "salt", "Website V1 display retains V2 evidence")
        evidenceDraft.quantityText = "½–¾"
        check(evidenceDraft.authoritativeQuantityText == "½–¾", "Quantity edit overrides stale evidence")
        evidenceDraft.name = "pepper"
        check(evidenceDraft.v2IngredientName == "pepper", "Name edit overrides stale evidence")
        transport.failure = wireFailure
        do { _ = try await isolated.saveHome(attempt); preconditionFailure() } catch RecipeV2ClientError.revisionOrRequestConflict { checks += 1 }
        transport.failure = nil
        var current = true
        let scoped = HomeyRecipeV2Service(transport: transport, capability: .isolatedSynthetic, isContextCurrent: { current })
        let before = transport.calls.count
        current = false
        do { _ = try await scoped.saveHome(attempt); preconditionFailure() } catch is CancellationError { checks += 1 }
        check(transport.calls.count == before, "Home switch/logout rejects before transport")
        current = true
        transport.onCall = { current = false }
        transport.reply = Data("{\"meal_id\":\"\(meal)\",\"revision\":9,\"outcome\":\"updated\"}".utf8)
        do { _ = try await scoped.saveHome(attempt); preconditionFailure() } catch is CancellationError { checks += 1 }
        transport.onCall = nil
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            do { _ = try await isolated.saveHome(attempt); preconditionFailure() } catch is CancellationError { return true } catch { return false }
        }
        let cancelled = await task.value
        check(cancelled, "Task cancellation propagated")
        rejects { _ = try CommunityLookupRequest(pages: [.init(pageID: UUID(), title: "")]) }
        rejects { _ = try CommunityLookupRequest(pages: [.init(pageID: UUID(), title: String(repeating: "a", count: 257))]) }
        let candidate = "{\"global_recipe_id\":\"\(global)\",\"revision\":2,\"title\":\"Synthetic\",\"source\":{\"type\":\"cookbook\",\"title\":\"Book\",\"author\":\"Author\"},\"exact_title\":true,\"ingredient_evidence_agrees\":true,\"instruction_evidence_agrees\":true,\"source_evidence_agrees\":true,\"requires_review\":false,\"automatic_match\":true}"
        func lookupReply(_ candidates: [String]) -> Data {
            Data("{\"contract_version\":\"homey-cookbook-lookup-v1\",\"pages\":[{\"page_id\":\"\(page.pageID)\",\"status\":\"candidates\",\"candidates\":[\(candidates.joined(separator: ","))]}]}".utf8)
        }
        transport.reply = lookupReply([candidate])
        let matched = try await isolated.lookup(lookup)
        check(matched.pages[0].candidates[0].automaticMatch, "Candidate evidence decoded")
        transport.reply = lookupReply(Array(repeating: candidate, count: 6))
        do { _ = try await isolated.lookup(lookup); preconditionFailure() } catch RecipeV2ClientError.invalidRecipe { checks += 1 }
        transport.reply = Data("{\"contract_version\":\"unexpected\",\"pages\":[]}".utf8)
        do { _ = try await isolated.lookup(lookup); preconditionFailure() } catch RecipeV2ClientError.invalidRecipe { checks += 1 }
        var legacyDraft = MealEditorDraft(name: " Manual ", mealTypes: [.dinner], servings: 2,
            primaryPhotoPath: "synthetic/photo.jpeg", ingredients: [.init(name: "flour", quantityText: "0.5", unit: "cups")],
            steps: [.init(instruction: "Mix", timerMinutesText: "5", photoPath: "synthetic/step.jpeg")])
        let modernParameters = try RecipeV2Payload(draft: legacyDraft)
        check(tryObject(modernParameters)["title"] as? String == "Manual", "Modern manual payload normalizes title")
        let source = ImportedRecipeSource(originalUrl: "https://example.invalid/Recipe", normalizedUrl: "https://example.invalid/Recipe", domain: "example.invalid", name: "Publisher")
        let response = RecipeImportResponse(importId: UUID(), globalRecipeId: nil, alreadyExists: false, normalizedUrl: source.normalizedUrl,
            recipe: .init(title: "Website recipe", description: nil, imageUrl: "https://example.invalid/photo.jpg", prepTimeMinutes: 5,
                cookTimeMinutes: 10, totalTimeMinutes: 15, servings: "2", cuisine: nil, mealTypes: [.dinner], keywords: [],
                ingredients: [.init(sectionName: nil, ingredientName: "salt", quantity: "to taste", isOptional: false, sortOrder: 0)],
                steps: [.init(sectionName: nil, stepText: "Mix", sortOrder: 0)], nutrition: nil, source: source))
        var imported = MealEditorDraft(importedResponse: response)
        check(imported.ingredients[0].name == "salt" && imported.ingredients[0].quantityText == "to taste", "Website adapter preserves original text amount")
        check(imported.ingredients[0].authoritativeQuantityText == "to taste" && imported.ingredients[0].v2IngredientName == "salt", "Actual Website adapter preserves V2 evidence")
        imported.importedMetadata = .init(importId: response.importId, globalRecipeId: nil, originalURL: source.originalUrl, normalizedURL: source.normalizedUrl, sourceDomain: source.domain, sourceName: source.name)
        let importedCommunity = try RecipeV2Payload(draft: imported, community: true)
        let importedSource = try object(importedCommunity)["source"] as! [String: Any]
        check(importedSource["type"] as? String == "website" && importedSource["url"] as? String == source.originalUrl, "Website Community canonical source")
        let photo = MealService().mealPhotoPath(homeId: home, mealId: meal, photoId: global, fileExtension: "JPG")
        check(photo.contains(home.uuidString.lowercased()) && photo.contains(meal.uuidString.lowercased()), "Photo path retains Home/meal scope")
        legacyDraft.originGlobalRecipeID = global
        let publicCopy = try RecipeV2Payload(draft: legacyDraft, community: true)
        check(tryObject(publicCopy)["origin_global_recipe_id"] == nil, "Public Home copy excludes private lineage")
        let mealJSON: [String: Any] = ["id": meal.uuidString, "home_id": home.uuidString, "name": "Recipe title", "meal_types": ["dinner"],
            "source_type": "cookbook", "source_title": "Book title", "source_author": "Author", "source_page_number": 42,
            "revision": 17, "origin_global_recipe_id": global.uuidString, "tags": [], "is_archived": false,
            "created_by": UUID().uuidString, "created_at": 0, "updated_at": 0]
        let loadedMeal = try JSONDecoder().decode(Meal.self, from: JSONSerialization.data(withJSONObject: mealJSON))
        check(loadedMeal.name == "Recipe title" && loadedMeal.recipeSource.title == "Book title" && loadedMeal.recipeSource.author == "Author" && loadedMeal.recipeSource.pageNumber == 42, "Read header separates recipe and cookbook attribution")
        check(loadedMeal.revision == 17 && loadedMeal.originGlobalRecipeId == global, "Header revision and lineage retained")
        var globalJSON: [String: Any] = ["id": global.uuidString, "title": "Community", "meal_types": [], "keywords": [], "ingredients": [], "steps": [],
            "source_type": "user", "status": "active", "save_count": 0, "created_at": 0, "updated_at": 0]
        let oldGlobal = try JSONDecoder().decode(GlobalRecipe.self, from: JSONSerialization.data(withJSONObject: globalJSON))
        check(oldGlobal.displayOnCommunity == nil && oldGlobal.isCommunityVisible, "Deployed V1 Community rows remain visible without new column")
        globalJSON["display_on_community"] = false
        let hidden = try JSONDecoder().decode(GlobalRecipe.self, from: JSONSerialization.data(withJSONObject: globalJSON))
        check(!hidden.isCommunityVisible, "Explicit hidden rows excluded from discovery/detail eligibility")
        let rawCommunity = try object(communityAmount)
        check(rawCommunity["quantity"] as? String == "1½ cups" && rawCommunity["quantity_value"] is NSNumber, "Community round trip keeps text quantity separate from numeric value")
        check(tryObject(publicPayload)["is_draft"] == nil, "Community cannot carry Home draft flag")
        let createAttempt = try SaveHomeRecipeV2Request(homeID: home, mealID: meal, requestID: requestID, expectedRevision: 0, recipe: payload)
        check(createAttempt.expectedRevision == 0 && createAttempt.mealID == meal, "Explicit stable create identity with zero revision")
        print("PASS: \(checks) V2 contract and capability assertions")
    }
}
