import Foundation

@MainActor final class SaveBackend: RecipeV2Transport {
    var calls: [(String, [String: Any], Data)] = []
    var homeReceipts: [String: [String: Any]] = [:], globalReceipts: [String: [String: Any]] = [:]
    var rows: [String: Int64] = [:]
    var loseHome = false, loseGlobal = false, loseAttachment = false, reject = false
    var afterWrite: (() -> Void)?
    var beforeReply: (() async -> Void)?
    var globalOutcome = "created"
    var conflictGlobal = false
    let globalID = UUID()
    func call<P: Encodable, R: Decodable & Sendable>(_ name: String, params: P) async throws -> R {
        let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
        let data = try encoder.encode(params), p = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        calls.append((name, p, data))
        if reject { reject = false; throw RecipeSaveOwnerError.rejected }
        let key = p["requested_request_id"] as! String
        var result: [String: Any]
        if name == "save_meal_recipe_v2" {
            let meal = p["requested_meal_id"] as! String
            if let receipt = homeReceipts[key] { result = receipt; result["outcome"] = "replayed" }
            else {
                let expected = (p["requested_expected_revision"] as! NSNumber).int64Value
                guard expected == (rows[meal] ?? 0) else { throw RecipeV2ClientError.revisionOrRequestConflict }
                let revision = expected + 7 // Deliberately not 1 or an assumed +1.
                rows[meal] = revision
                result = ["meal_id": meal, "revision": revision, "outcome": expected == 0 ? "created" : "updated"]
                homeReceipts[key] = result
            }
            let payload = p["requested_recipe"] as! [String: Any]
            let attachment = payload["primary_photo_path"] is String
            if loseHome || (loseAttachment && attachment) {
                loseHome = false; if attachment { loseAttachment = false }
                throw URLError(.timedOut)
            }
        } else {
            precondition(name == "save_global_recipe_v2")
            if conflictGlobal { throw RecipeV2ClientError.revisionOrRequestConflict }
            if let receipt = globalReceipts[key] { result = receipt; result["outcome"] = "replayed" }
            else {
                result = ["global_recipe_id": globalID.uuidString, "revision": 11, "status": "active",
                          "display_on_community": p["requested_display_on_community"]!, "outcome": globalOutcome]
                globalReceipts[key] = result
            }
            if loseGlobal { loseGlobal = false; throw URLError(.networkConnectionLost) }
        }
        afterWrite?()
        await beforeReply?()
        return try JSONDecoder().decode(R.self, from: JSONSerialization.data(withJSONObject: result))
    }
}

@main struct CoordinatorChecks {
    @MainActor static func main() async throws {
        var count = 0
        func ok(_ condition: @autoclosure () -> Bool, _ label: String) { precondition(condition(), label); count += 1 }
        let scope = RecipeSaveScope(userID: UUID(), homeID: UUID(), generation: "first")
        func draft(_ title: String = "Soup") -> MealEditorDraft {
            var d = MealEditorDraft(); d.name = title; d.notes = "Private household note"
            d.source = .init(type: .cookbook, title: "Book", author: "Author", pageNumber: 12, url: nil)
            d.ingredients = [.init(name: "salt", quantityText: "½–¾", unit: "tsp")]
            d.ingredients[0].sourceLine = "Private raw page line"
            d.steps = [.init(instruction: "Simmer.", photoPath: "private-home/step.jpg")]; return d
        }
        func owner(_ backend: SaveBackend, mealID: UUID? = nil, revision: Int64? = nil,
                   validate: @escaping () async throws -> Void = {}) -> HomeyRecipeSaveCoordinator {
            .init(scope: scope, mealID: mealID, revision: revision,
                  service: .init(transport: backend, capability: .isolatedSynthetic, isContextCurrent: { true }), validateContext: validate)
        }
        let b = SaveBackend(), o = owner(SaveBackend())
        _ = o // Every owner has an identity before its first network attempt.
        let c = owner(b), stableID = c.mealID
        b.loseHome = true
        do { _ = try await c.save(draft(), destination: .home); preconditionFailure() } catch is URLError { count += 1 }
        ok(c.hasPendingWrite && c.confirmedHome == nil && b.rows.count == 1, "Unknown create retains frozen request after server commit")
        let confirmed = try await c.save(draft(), destination: .home)
        ok(confirmed.home?.mealID == stableID && confirmed.home?.revision == 7 && confirmed.home?.outcome == "replayed", "Same identity reconciles unknown create")
        ok(b.calls[0].2 == b.calls[1].2 && b.rows.count == 1, "Retry bytes/request UUID/meal UUID remain identical")
        _ = try await c.save(draft(), destination: .home)
        ok(b.calls.count == 2, "Confirmed unchanged intent creates no extra write")
        _ = try await c.save(draft("Edited"), destination: .home)
        ok(b.calls[2].1["requested_expected_revision"] as? Int == 7 && c.currentRevision == 14, "Edits use actual returned revision")
        ok(b.calls[2].1["requested_request_id"] as? String != b.calls[1].1["requested_request_id"] as? String, "New user intent receives new request")
        let payload = b.calls[2].1["requested_recipe"] as! [String: Any]
        let source = payload["source"] as! [String: Any], ingredient = (payload["ingredients"] as! [[String: Any]])[0]
        ok(source["author"] as? String == "Author" && source["page_number"] as? Int == 12 && ingredient["quantity_text"] as? String == "½–¾", "Book source and original amounts survive owner")
        ok((payload["steps"] as! [[String: Any]])[0]["photo_path"] as? String == "private-home/step.jpg", "Home step-photo references survive content editing")
        let editBackend = SaveBackend(), editID = UUID()
        editBackend.rows[editID.uuidString] = 21
        let editor = owner(editBackend, mealID: editID, revision: 21)
        _ = try await editor.save(draft(), destination: .home)
        ok(editor.mealID == editID && editor.currentRevision == 28, "Loaded existing recipe revision used")
        let conflict = owner(editBackend, mealID: editID, revision: 21)
        do { _ = try await conflict.save(draft("Stale"), destination: .home); preconditionFailure() } catch RecipeV2ClientError.revisionOrRequestConflict { count += 1 }
        let conflictCalls = editBackend.calls.count
        do { _ = try await conflict.save(draft("Another"), destination: .home); preconditionFailure() } catch RecipeSaveOwnerError.reloadRequired { count += 1 }
        ok(editBackend.calls.count == conflictCalls, "Conflict never overwrites or falls back")
        let missingRevision = owner(editBackend, mealID: editID)
        do { _ = try await missingRevision.save(draft(), destination: .home); preconditionFailure() } catch RecipeSaveOwnerError.reloadRequired { count += 1 }
        let photos = SaveBackend(), photoOwner = owner(photos)
        var uploads = 0
        let upload: (RecipeSavePhoto, UUID) async throws -> String = { _, id in
            uploads += 1; precondition(id == photoOwner.mealID)
            if uploads == 1 { throw URLError(.networkConnectionLost) }
            return "synthetic-home/photo.jpg"
        }
        do { _ = try await photoOwner.save(draft(), destination: .home, photo: .data(Data([1])), upload: upload); preconditionFailure() } catch is URLError { count += 1 }
        ok(photoOwner.confirmedHome != nil && photos.rows.count == 1, "Failed upload preserves saved recipe")
        photos.loseAttachment = true
        do { _ = try await photoOwner.save(draft(), destination: .home, photo: .data(Data([1])), upload: upload); preconditionFailure() } catch is URLError { count += 1 }
        _ = try await photoOwner.save(draft(), destination: .home, photo: .data(Data([1])), upload: upload)
        ok(uploads == 2 && photos.rows.count == 1 && photos.calls.count == 3, "Photo retry uses one create and exact pending attachment")
        ok(photos.calls[1].2 == photos.calls[2].2 && photos.calls[1].1["requested_expected_revision"] as? Int == 7, "Photo write keeps request and base revision after unknown outcome")
        _ = try await photoOwner.save(draft(), destination: .home, initialPhotoPath: nil)
        ok((photos.calls.last!.1["requested_recipe"] as! [String: Any])["primary_photo_path"] is NSNull,
           "Explicit photo removal clears cached upload instead of restoring it")
        let community = SaveBackend(), both = owner(community)
        community.loseGlobal = true
        do { _ = try await both.save(draft(), destination: .homeAndCommunity, contributionAcknowledged: true); preconditionFailure() } catch is URLError { count += 1 }
        ok(both.confirmedHome != nil && both.hasPendingWrite, "Partial Home success retains Community request")
        let shared = try await both.save(draft(), destination: .homeAndCommunity, contributionAcknowledged: true)
        ok(community.calls.filter { $0.0 == "save_meal_recipe_v2" }.count == 1 && shared.community?.outcome == "replayed", "Community retry never repeats Home write")
        ok(community.calls[1].2 == community.calls[2].2, "Community uncertain request is exact replay")
        let publicPayload = community.calls[1].1["requested_recipe"] as! [String: Any]
        ok(publicPayload["notes"] == nil && publicPayload["primary_photo_path"] == nil && publicPayload["is_draft"] == nil, "Public payload excludes Home-only fields")
        ok((publicPayload["steps"] as! [[String: Any]])[0]["photo_path"] == nil, "Private step photos excluded from Community")
        ok((publicPayload["ingredients"] as! [[String: Any]])[0]["source_line"] == nil, "Raw page lines never auto-published")
        let only = SaveBackend(), publicOnly = owner(only)
        do { _ = try await publicOnly.save(draft(), destination: .community); preconditionFailure() } catch RecipeV2ClientError.contributionNotAcknowledged { count += 1 }
        ok(only.calls.isEmpty, "No publication without acknowledgment")
        only.globalOutcome = "existing"
        let hidden = try await publicOnly.save(draft(), destination: .community, contributionAcknowledged: true, displayOnCommunity: false)
        ok(only.rows.isEmpty && hidden.home == nil && hidden.community?.outcome == "existing" && hidden.community?.displayOnCommunity == false, "Community-only and hidden/existing result are explicit")
        var valid = true
        let switching = SaveBackend(), scoped = owner(switching, validate: { if !valid { throw RecipeSaveOwnerError.scopeChanged } })
        switching.afterWrite = { valid = false }
        do { _ = try await scoped.save(draft(), destination: .homeAndCommunity, contributionAcknowledged: true); preconditionFailure() } catch RecipeSaveOwnerError.scopeChanged { count += 1 }
        ok(scoped.confirmedHome == nil && switching.calls.count == 1, "User/Home generation change suppresses result and contribution")
        scoped.invalidate()
        do { _ = try await scoped.save(draft(), destination: .home); preconditionFailure() } catch RecipeSaveOwnerError.scopeChanged { count += 1 }
        let rejected = SaveBackend(), rejectedOwner = owner(rejected)
        rejected.reject = true
        do { _ = try await rejectedOwner.save(draft(), destination: .home); preconditionFailure() } catch RecipeSaveOwnerError.rejected { count += 1 }
        ok(!rejectedOwner.hasPendingWrite, "Definitive rejection permits corrected new intent")
        var manual = draft(); manual.source = nil; manual.sourceURL = ""; manual.isDraft = true
        _ = try await rejectedOwner.save(manual, destination: .home)
        ok((rejected.calls.last!.1["requested_recipe"] as! [String: Any])["is_draft"] as? Bool == true, "Draft intent uses actual V2 field")
        for url in ["https://instagram.com/reel/ExactCase/", "https://example.invalid/Recipe"] {
            var imported = manual; imported.sourceURL = url
            let sourceBackend = SaveBackend()
            _ = try await owner(sourceBackend).save(imported, destination: .home)
            let stored = (sourceBackend.calls[0].1["requested_recipe"] as! [String: Any])["source"] as! [String: Any]
            ok(stored["type"] as? String == "user" && stored["url"] as? String == url, "A manual attribution URL survives without inferring Website/Instagram type")
        }
        ok(RecipeV2Capability.hosted == .available, "Production hosted V2 available")
        let changed = SaveBackend(), changeOwner = owner(changed)
        changed.loseHome = true
        do { _ = try await changeOwner.save(draft("Before timeout"), destination: .home); preconditionFailure() } catch is URLError { count += 1 }
        _ = try await changeOwner.save(draft("After timeout"), destination: .home)
        ok(changed.calls[0].2 == changed.calls[1].2 && changed.calls[2].1["requested_expected_revision"] as? Int == 7 && changed.rows.count == 1, "Changed draft reconciles old intent before new request")
        let copiedID = UUID(), copyBackend = SaveBackend()
        copyBackend.rows[copiedID.uuidString] = 35
        var copies = 0, copyUploads = 0
        var copiedDraft = draft("Copied recipe")
        copiedDraft.revision = 35; copiedDraft.originGlobalRecipeID = UUID()
        let copier = RecipeCommunityCopyCoordinator(scope: scope, validate: {}, copy: { copies += 1; return (copiedID, false) },
            load: { _ in copiedDraft }, makeOwner: { id, revision in owner(copyBackend, mealID: id, revision: revision) },
            upload: { _, id in
                precondition(id == copiedID); copyUploads += 1
                if copyUploads == 1 { throw URLError(.timedOut) }
                return "copied-home/photo.jpg"
            })
        let firstCopy = try await copier.add(imageURL: "https://example.invalid/image.jpg")
        ok(firstCopy == .addedPhotoCopyFailed(homeMealId: copiedID) && copies == 1, "Copy success survives photo failure")
        let secondCopy = try await copier.add(imageURL: "https://example.invalid/image.jpg")
        ok(secondCopy == .added(homeMealId: copiedID) && copies == 1 && copyUploads == 2, "Copy retry attaches photo without recopying")
        let copiedPayload = copyBackend.calls.last!.1["requested_recipe"] as! [String: Any]
        ok(copiedPayload["origin_global_recipe_id"] == nil && (copiedPayload["ingredients"] as! [[String:Any]])[0]["quantity_text"] as? String == "½–¾", "Existing-copy edit preserves server lineage and original quantity")
        let existingCopy = RecipeCommunityCopyCoordinator(scope: scope, validate: {}, copy: { (copiedID, true) },
            load: { _ in var value = copiedDraft; value.primaryPhotoPath = "existing/photo.jpg"; return value },
            makeOwner: { _,_ in preconditionFailure("No attachment for already copied image") }, upload: { _,_ in preconditionFailure() })
        let duplicate = try await existingCopy.add(imageURL: "https://example.invalid/image.jpg")
        ok(duplicate == .alreadyExists(homeMealId: copiedID), "Duplicate copy UUID behavior and existing photo preserved")
        var currentScope = true
        let staleCopy = RecipeCommunityCopyCoordinator(scope: scope, validate: { if !currentScope { throw RecipeSaveOwnerError.scopeChanged } },
            copy: { currentScope = false; return (copiedID, false) }, load: { _ in preconditionFailure() },
            makeOwner: { _,_ in preconditionFailure() }, upload: { _,_ in preconditionFailure() })
        do { _ = try await staleCopy.add(imageURL: nil); preconditionFailure() } catch RecipeSaveOwnerError.scopeChanged { count += 1 }
        let cancelledBackend = SaveBackend(), cancelledOwner = owner(cancelledBackend)
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            do { _ = try await cancelledOwner.save(draft(), destination: .home); return false } catch is CancellationError { return true } catch { return false }
        }
        let cancelled = await task.value
        ok(cancelled && cancelledBackend.calls.isEmpty, "Cancelled owner makes no write")
        let authentication = AuthenticationService(userID: scope.userID), homes = HomeService(homeID: scope.homeID)
        let context = try RecipeSaveContext(authentication: authentication, homes: homes, homeID: scope.homeID)
        ok(context.isCurrent(), "Actual context accepts captured Home/user/session generation")
        homes.selectedHomeID = UUID(); homes.selectedHomeID = scope.homeID
        ok(!context.isCurrent(), "Actual context rejects switching away and back")
        let accountContext = try RecipeSaveContext(authentication: authentication, homes: homes, homeID: scope.homeID)
        authentication.recipeSaveGeneration = UUID()
        ok(!accountContext.isCurrent(), "Actual context rejects same-account new session generation")
        let changedAccount = try RecipeSaveContext(authentication: authentication, homes: homes, homeID: scope.homeID)
        authentication.currentUser = .init(id: UUID())
        ok(!changedAccount.isCurrent(), "Actual context rejects changed user")
        let busyBackend = SaveBackend(), busyOwner = owner(busyBackend)
        var held: CheckedContinuation<Void, Never>?
        busyBackend.beforeReply = { await withCheckedContinuation { held = $0 } }
        let firstTap = Task { @MainActor in try await busyOwner.save(draft(), destination: .home) }
        while held == nil { await Task.yield() }
        do { _ = try await busyOwner.save(draft(), destination: .home); preconditionFailure() } catch RecipeSaveOwnerError.busy { count += 1 }
        busyBackend.beforeReply = nil; held?.resume(); held = nil
        _ = try await firstTap.value
        ok(busyBackend.calls.count == 1 && busyBackend.rows.count == 1, "Concurrent taps produce one request and recipe")
        let interruptedBackend = SaveBackend(), interruptedOwner = owner(interruptedBackend)
        interruptedBackend.beforeReply = { await withCheckedContinuation { held = $0 } }
        let interrupted = Task { @MainActor in
            do { _ = try await interruptedOwner.save(draft(), destination: .home); return false } catch is CancellationError { return true } catch { return false }
        }
        while held == nil { await Task.yield() }
        interrupted.cancel(); interruptedBackend.beforeReply = nil; held?.resume(); held = nil
        let wasInterrupted = await interrupted.value
        ok(wasInterrupted && interruptedOwner.confirmedHome == nil && interruptedOwner.hasPendingHomeWrite, "In-flight cancellation suppresses confirmation and retains uncertainty")
        _ = try await interruptedOwner.save(draft(), destination: .home)
        ok(interruptedBackend.calls[0].2 == interruptedBackend.calls[1].2 && interruptedBackend.rows.count == 1, "Retry reconciles a cancelled committed request exactly")
        print("PASS: \(count) V2 save-owner lifecycle assertions")
    }
}
