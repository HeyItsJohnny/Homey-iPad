import Foundation
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers

@MainActor final class ScannerBackend: CookbookBackend {
    var events: [String] = []
    var lookups: [CommunityLookupPage] = [], extractions: [CookbookExtractionRequest] = []
    var candidates: [CommunityLookupResult.Candidate] = []
    var loaded: [UUID] = []
    var lookupError = false, extractError = false, wrongID = false, candidateError = false
    var candidateSourceOverride: RecipeSourceMetadata?
    var holdExtraction = false, holdLookup = false
    var waiter: CheckedContinuation<Void, Never>?
    let text = "Invented Soup\nIngredients\n1 1/2 cups flour\n½ tsp salt\n1–2 cloves garlic\nPepper, to taste\nDirections\n1. Mix.\n2. Simmer."
    let book = CookbookBook(title: "Invented Book", author: "Author", pageNumber: nil)
    func lookup(_ page: CommunityLookupPage) async throws -> CommunityLookupResult.Page {
        events.append("lookup"); lookups.append(page)
        if holdLookup { await withCheckedContinuation { waiter = $0 } }
        if lookupError { throw URLError(.notConnectedToInternet) }
        return .init(pageID: wrongID ? UUID() : page.pageID, status: candidates.isEmpty ? "no_candidates" : "candidates", candidates: candidates)
    }
    func candidate(_ candidate: CommunityLookupResult.Candidate) async throws -> MealEditorDraft {
        loaded.append(candidate.globalRecipeID)
        if candidateError { throw CookbookError.candidateChanged }
        var draft = CookbookOCREvidence.draft(text: text, book: book)
        if let candidateSourceOverride {
            draft.source = candidateSourceOverride; draft.sourceName = candidateSourceOverride.title ?? ""
            draft.sourceURL = candidateSourceOverride.url ?? ""
        }
        return draft
    }
    func extract(_ request: CookbookExtractionRequest) async throws -> MealEditorDraft {
        events.append("extract"); extractions.append(request)
        if holdExtraction { await withCheckedContinuation { waiter = $0 } }
        if extractError { throw CookbookError.extractionUnavailable }
        return CookbookOCREvidence.draft(text: text, book: request.book)
    }
}
@main struct ScannerChecks {
    @MainActor static func main() async throws {
        var n = 0
        func check(_ value: Bool, _ label: String = "", line: Int = #line) { precondition(value, "\(line): \(label)"); n += 1 }
        func settle(_ model: CookbookScannerModel) async throws {
            for _ in 0..<4000 { if !model.isBusy { return }; try await Task.sleep(for: .milliseconds(2)) }
            preconditionFailure("Scanner did not settle")
        }
        let book = CookbookBook(title: "Invented Book", author: "Author", pageNumber: nil)
        let tiny = CookbookImage(data: Data([1]))
        let scope = RecipeSaveScope(userID: UUID(), homeID: UUID(), generation: "one")
        func model(_ backend: ScannerBackend, _ saves: SaveBackend, confidence: Double = 0.95) -> CookbookScannerModel {
            let model = CookbookScannerModel(backend: backend, ownerFactory: { scope in
                .init(scope: scope, service: .init(transport: saves, capability: .isolatedSynthetic, isContextCurrent: { true }), validateContext: {})
            }, recognize: { _ in backend.events.append("text"); return .init(text: backend.text, confidence: confidence) })
            model.configure(scope: scope, validate: {})
            model.bookTitle = book.title; model.bookAuthor = book.author
            return model
        }
        let backend = ScannerBackend(), saves = SaveBackend(), flow = model(backend, saves)
        flow.bookTitle = ""; check(!flow.bookIsValid && !flow.beginCapture(), "Required book setup")
        flow.bookTitle = book.title
        check(flow.beginCapture() && !flow.beginCapture(), "Direct capture request rejects duplicate taps")
        flow.cameraCancelled(); check(flow.phase == .ready && backend.events.isEmpty && backend.extractions.isEmpty)
        check(flow.beginCapture()); let firstPage = flow.activeRecipeID
        flow.captured(tiny); flow.captured(tiny); try await settle(flow)
        check(backend.events == ["text","lookup","extract"], "Capture automatically performs ordered OCR/lookup/one extraction")
        check(flow.phase == .review && flow.review?.id == firstPage && saves.calls.isEmpty, "Automatic editor presentation is draft only")
        check(flow.completed == Set(CookbookScannerModel.Stage.allCases))
        check(flow.review?.draft.source?.title == book.title && flow.review?.draft.source?.author == book.author)
        check(flow.review?.draft.ingredients.map(\.quantityText) == ["1 1/2","1/2","1-2","to taste"])
        try await flow.saveReviewed(flow.review!.draft, destination: .home, acknowledged: false)
        check(flow.phase == .saved && !flow.hasUnresolvedSave && flow.review == nil)
        check(saves.rows.count == 1 && saves.calls.count == 1)
        check(flow.beginCapture() && flow.activeRecipeID != firstPage && flow.bookTitle == book.title && flow.bookAuthor == book.author)
        flow.cameraCancelled()
        let changes = flow.finish(); check(changes?.scope == scope && changes?.homeChanged == true && changes?.communityChanged == false)
        // More than the former cap; one owner/page at a time with new identities each time.
        let loopBackend = ScannerBackend(), loopSaves = SaveBackend(), loop = model(loopBackend, loopSaves)
        var ids: Set<UUID> = []
        for _ in 0..<20 {
            check(loop.beginCapture()); ids.insert(loop.activeRecipeID!)
            loop.captured(tiny); try await settle(loop)
            try await loop.saveReviewed(loop.review!.draft, destination: .home, acknowledged: false)
            check(loop.phase == .saved && loop.review == nil)
        }
        check(ids.count == 20 && loopSaves.rows.count == 20 && loop.bookTitle == book.title, "Unlimited sequential session retains metadata without reusing identities")
        check(loop.finish()?.homeChanged == true)
        let candidate = CommunityLookupResult.Candidate(globalRecipeID: UUID(), revision: 9, title: "Invented Soup", source: .init(type: .cookbook, title: book.title, author: book.author, pageNumber: nil, url: nil), exactTitle: true, ingredientEvidenceAgrees: true, instructionEvidenceAgrees: true, sourceEvidenceAgrees: true, requiresReview: false, automaticMatch: true)
        let hitBackend = ScannerBackend(), hitSaves = SaveBackend(); hitBackend.candidates = [candidate]
        let hit = model(hitBackend, hitSaves); check(hit.beginCapture()); hit.captured(tiny); try await settle(hit)
        check(hit.phase == .review && hitBackend.extractions.isEmpty && hitBackend.loaded == [candidate.globalRecipeID])
        try await hit.saveReviewed(hit.review!.draft, destination: .home, acknowledged: false)
        let hitPayload = hitSaves.calls[0].1["requested_recipe"] as! [String:Any]
        check(hitPayload["origin_global_recipe_id"] as? String == candidate.globalRecipeID.uuidString && hitPayload["origin_global_recipe_revision"] as? Int == 9)
        let ambiguous = CommunityLookupResult.Candidate(globalRecipeID: UUID(), revision: 3, title: "Maybe", source: candidate.source, exactTitle: true, ingredientEvidenceAgrees: false, instructionEvidenceAgrees: false, sourceEvidenceAgrees: true, requiresReview: true, automaticMatch: false)
        let sourceBackend = ScannerBackend(), sourceSaves = SaveBackend()
        sourceBackend.candidates = [ambiguous]
        sourceBackend.candidateSourceOverride = .init(type: .website, title: "Other source", author: nil, pageNumber: nil, url: "https://example.invalid/source")
        let sourceReview = model(sourceBackend, sourceSaves)
        check(sourceReview.beginCapture()); sourceReview.captured(tiny); try await settle(sourceReview)
        sourceReview.choose(ambiguous); try await settle(sourceReview)
        check(sourceReview.review?.draft.resolvedSource.type == .cookbook && sourceReview.review?.draft.source?.title == book.title && sourceReview.review?.draft.source?.author == book.author, "Read-only Cookbook source and metadata are seeded from the owning scan session")
        var correctedSource = sourceReview.review!.draft
        correctedSource.source?.title = "Corrected recipe attribution"; correctedSource.source?.author = "Corrected author"; correctedSource.source?.pageNumber = 42
        try await sourceReview.saveReviewed(correctedSource, destination: .home, acknowledged: false)
        let sourcePayload = sourceSaves.calls[0].1["requested_recipe"] as! [String:Any]
        check((sourcePayload["source"] as! [String:Any])["type"] as? String == "cookbook" && sourcePayload["origin_global_recipe_id"] == nil, "Re-attributed candidate does not claim an unrelated source lineage")
        check(sourceReview.bookTitle == book.title && sourceReview.bookAuthor == book.author, "Editing recipe attribution does not silently replace session metadata")
        check(sourceReview.beginCapture() && sourceReview.bookTitle == book.title && sourceReview.bookAuthor == book.author, "Next scan retains setup metadata with a fresh capture")
        sourceReview.cameraCancelled(); _ = sourceReview.finish()
        let choiceBackend = ScannerBackend(), choiceSaves = SaveBackend(); choiceBackend.candidates = [candidate, ambiguous]
        let choice = model(choiceBackend, choiceSaves); check(choice.beginCapture()); choice.captured(tiny); try await settle(choice)
        check(choice.phase == .choosing && choiceBackend.extractions.isEmpty)
        let replacedPage = choice.activeRecipeID
        check(choice.beginCapture() && choice.activeRecipeID != replacedPage, "Scan Again can replace an ambiguous scan without paid work")
        choice.captured(tiny); try await settle(choice)
        choice.choose(ambiguous); try await settle(choice); check(choice.phase == .review && choice.review != nil)
        do { try await choice.saveReviewed(choice.review!.draft, destination: .community, acknowledged: false); preconditionFailure() } catch { n += 1 }
        check(choiceSaves.calls.isEmpty, "No automatic Community publication")
        choice.reviewDismissed(); check(choice.phase == .paused && choice.finish() == nil)
        choice.reviewDidDismiss()
        choice.skipCurrentPage()
        check(choice.beginCapture()); choice.captured(tiny); try await settle(choice); choice.rejectCandidates(); try await settle(choice)
        check(choice.phase == .review && choiceBackend.extractions.count == 1, "Explicit ambiguity rejection resumes automatic creation")
        let failedBackend = ScannerBackend(), failedSaves = SaveBackend(); failedBackend.lookupError = true
        let failed = model(failedBackend, failedSaves); check(failed.beginCapture()); failed.captured(tiny); try await settle(failed)
        check(failed.phase == .failure && failedBackend.extractions.isEmpty)
        failedBackend.lookupError = false; failed.retryFailure(); try await settle(failed)
        check(failed.phase == .review && failedBackend.extractions.count == 1)
        let retryHitBackend = ScannerBackend(); retryHitBackend.lookupError = true
        let retryHit = model(retryHitBackend, SaveBackend()); check(retryHit.beginCapture()); retryHit.captured(tiny); try await settle(retryHit)
        retryHitBackend.lookupError = false; retryHitBackend.candidates = [candidate]
        retryHit.retryFailure(); try await settle(retryHit)
        check(retryHit.phase == .review && retryHitBackend.extractions.isEmpty && retryHitBackend.loaded.count == 1, "Database retry retains OCR confidence for verified strong reuse")
        let badBackend = ScannerBackend(); badBackend.wrongID = true
        let bad = model(badBackend, SaveBackend()); check(bad.beginCapture()); bad.captured(tiny); try await settle(bad)
        check(bad.phase == .failure && badBackend.extractions.isEmpty, "Wrong page result is an error, never a paid miss")
        let paidBackend = ScannerBackend(); paidBackend.extractError = true
        let paid = model(paidBackend, SaveBackend()); check(paid.beginCapture()); paid.captured(tiny); try await settle(paid)
        check(paid.phase == .failure && paidBackend.extractions.count == 1)
        paid.backgrounded(); try await Task.sleep(for: .milliseconds(5)); check(paidBackend.extractions.count == 1)
        paidBackend.extractError = false; paid.foregrounded(); paid.retryFailure(); try await settle(paid)
        check(paid.phase == .review && paidBackend.extractions.count == 2, "Paid retry requires an explicit action")
        let cancelBackend = ScannerBackend(); cancelBackend.holdExtraction = true
        let cancelled = model(cancelBackend, SaveBackend()); check(cancelled.beginCapture()); cancelled.captured(tiny)
        while cancelBackend.waiter == nil { await Task.yield() }
        cancelled.cancelProcessing(); cancelled.retryFailure(); check(cancelled.isBusy && cancelBackend.extractions.count == 1 && !cancelled.beginCapture() && cancelled.finish() == nil)
        cancelBackend.holdExtraction = false; cancelBackend.waiter?.resume(); try await settle(cancelled)
        check(cancelled.phase == .failure && cancelled.review == nil)
        cancelled.retryFailure(); try await settle(cancelled); check(cancelBackend.extractions.count == 2 && cancelled.phase == .review)
        let partialBackend = ScannerBackend(), partialSaves = SaveBackend(); partialSaves.loseGlobal = true
        let partial = model(partialBackend, partialSaves); check(partial.beginCapture()); partial.captured(tiny); try await settle(partial)
        let partialDraft = partial.review!.draft
        do { try await partial.saveReviewed(partialDraft, destination: .homeAndCommunity, acknowledged: true); preconditionFailure() } catch { n += 1 }
        check(partial.phase == .review && partial.hasUnresolvedSave && partial.finish() == nil && !partial.beginCapture())
        check(partialSaves.rows.count == 1 && partialSaves.globalReceipts.count == 1)
        do { try await partial.saveReviewed(partialDraft, destination: .home, acknowledged: false); preconditionFailure() } catch { n += 1 }
        check(partialSaves.calls.count == 2, "Cannot drop an unconfirmed destination")
        try await partial.saveReviewed(partialDraft, destination: .homeAndCommunity, acknowledged: true)
        check(partial.phase == .saved && partialSaves.calls.count == 3 && partialSaves.calls[1].2 == partialSaves.calls[2].2)
        let partialChanges = partial.finish(); check(partialChanges?.homeChanged == true && partialChanges?.communityChanged == true)
        let communityBackend = ScannerBackend(), communitySaves = SaveBackend(), community = model(communityBackend, communitySaves)
        check(community.beginCapture()); community.captured(tiny); try await settle(community)
        try await community.saveReviewed(community.review!.draft, destination: .community, acknowledged: true)
        let communityChanges = community.finish(); check(communityChanges?.homeChanged == false && communityChanges?.communityChanged == true && communitySaves.rows.isEmpty)
        let staleBackend = ScannerBackend(); staleBackend.holdLookup = true
        let stale = model(staleBackend, SaveBackend()); check(stale.beginCapture()); stale.captured(tiny)
        while staleBackend.waiter == nil { await Task.yield() }
        stale.invalidateScope(); staleBackend.waiter?.resume(); try await settle(stale)
        check(stale.phase == .finished && stale.review == nil && stale.activeRecipeID == nil && staleBackend.extractions.isEmpty)
        let lowBackend = ScannerBackend(), low = model(lowBackend, SaveBackend(), confidence: 0.1)
        check(low.beginCapture()); low.captured(tiny); try await settle(low)
        check(low.phase == .failure && lowBackend.lookups.isEmpty && lowBackend.extractions.isEmpty)
        let conflictBackend = ScannerBackend(), conflictSaves = SaveBackend()
        let conflict = CookbookScannerModel(backend: conflictBackend, ownerFactory: { scope in
            let owner = HomeyRecipeSaveCoordinator(scope: scope, service: .init(transport: conflictSaves, capability: .isolatedSynthetic, isContextCurrent: { true }), validateContext: {})
            conflictSaves.rows[owner.mealID.uuidString] = 99
            return owner
        }, recognize: { _ in .init(text: conflictBackend.text, confidence: 0.95) })
        conflict.configure(scope: scope, validate: {}); conflict.bookTitle = book.title; conflict.bookAuthor = book.author
        check(conflict.beginCapture()); conflict.captured(tiny); try await settle(conflict)
        do { try await conflict.saveReviewed(conflict.review!.draft, destination: .home, acknowledged: false); preconditionFailure() } catch { n += 1 }
        check(conflict.phase == .review && !conflict.hasUnresolvedSave && conflictSaves.calls.count == 1, "Conflict is a failed review requiring reload, never Recipe Saved")
        conflict.reviewDismissed(); conflict.reviewDidDismiss(); check(conflict.phase == .paused && conflict.finish(discardPending: true) != nil, "A definitive conflict can be explicitly discarded for a reload without replaying")
        let scopedBackend = ScannerBackend(), scopedSaves = SaveBackend(), scoped = model(scopedBackend, scopedSaves)
        check(scoped.beginCapture()); scoped.captured(tiny); try await settle(scoped)
        let scopedDraft = scoped.review!.draft
        var saveWaiter: CheckedContinuation<Void, Never>?
        scopedSaves.beforeReply = { await withCheckedContinuation { saveWaiter = $0 } }
        let oldSave = Task { do { try await scoped.saveReviewed(scopedDraft, destination: .home, acknowledged: false); return false } catch { return true } }
        while saveWaiter == nil { await Task.yield() }
        scoped.invalidateScope(); scopedSaves.beforeReply = nil; saveWaiter?.resume()
        let deniedOldSave = await oldSave.value
        check(deniedOldSave && scoped.phase == .finished && scoped.review == nil && scoped.activeRecipeID == nil, "Late save cannot publish success after Home/account invalidation")
        check(scoped.finish() == nil && scopedSaves.calls.count == 1, "No new-context refresh or additional write from stale save")
        let slowBackend = ScannerBackend(); slowBackend.holdLookup = true
        let slow = CookbookScannerModel(backend: slowBackend, operationTimeout: .milliseconds(50), recognize: { _ in .init(text: slowBackend.text, confidence: 0.95) })
        slow.configure(scope: scope, validate: {}); slow.bookTitle = book.title; slow.bookAuthor = book.author
        check(slow.beginCapture()); slow.captured(tiny)
        while slowBackend.waiter == nil { await Task.yield() }
        try await Task.sleep(for: .milliseconds(100))
        check(slow.phase == .failure && slow.isBusy && slowBackend.extractions.isEmpty, "Deadline leaves processing without fabricating a paid miss or overlapping work")
        slowBackend.waiter?.resume(); try await settle(slow)
        check(!slow.isBusy && slow.review == nil)
        // A real tiny image executes ImageIO downsample and orientation normalization without camera/UI.
        let space = CGColorSpaceCreateDeviceRGB(), bitmap = CGContext(data: nil, width: 30, height: 20, bitsPerComponent: 8, bytesPerRow: 120, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let imageData = NSMutableData(), output = CGImageDestinationCreateWithData(imageData, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(output, bitmap.makeImage()!, [kCGImagePropertyOrientation: 6] as CFDictionary); precondition(CGImageDestinationFinalize(output))
        let prepared = try CookbookImageProcessing.prepare(data: imageData as Data)
        let decoded = CGImageSourceCreateWithData(prepared.data as CFData, nil)!, props = CGImageSourceCopyPropertiesAtIndex(decoded, 0, nil)! as NSDictionary
        check(props[kCGImagePropertyPixelWidth] as? Int == 20 && props[kCGImagePropertyPixelHeight] as? Int == 30)
        check(prepared.data.count <= 2400000 && !prepared.data.isEmpty)
        do { _ = try CookbookImageProcessing.prepare(data: Data(repeating: 0, count: CookbookImageProcessing.maximumInputBytes + 1)); preconditionFailure() } catch { n += 1 }
        do { _ = try await CookbookImageProcessing.recognize(Data([0])); preconditionFailure() } catch { n += 1 }
        // Exercise real Vision recognition on synthetic upright and rotated text.
        let textBitmap = CGContext(data: nil, width: 1100, height: 700, bitsPerComponent: 8, bytesPerRow: 4400, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        textBitmap.setFillColor(CGColor(gray: 1, alpha: 1)); textBitmap.fill(CGRect(x: 0, y: 0, width: 1100, height: 700))
        textBitmap.setFillColor(CGColor(gray: 0, alpha: 1))
        for (i, line) in ["Invented Soup", "Ingredients", "1 cup flour", "Directions", "Mix and simmer."].enumerated() {
            textBitmap.textPosition = CGPoint(x: 60, y: 600 - i * 100)
            let attributes: [NSAttributedString.Key: Any] = [NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica" as CFString, 48, nil)]
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: line, attributes: attributes)), textBitmap)
        }
        for orientation in [1, 6, 3, 8] {
            let rendered = NSMutableData(), destination = CGImageDestinationCreateWithData(rendered, UTType.jpeg.identifier as CFString, 1, nil)!
            CGImageDestinationAddImage(destination, textBitmap.makeImage()!, [kCGImagePropertyOrientation: orientation] as CFDictionary)
            check(CGImageDestinationFinalize(destination))
            let bounded = try CookbookImageProcessing.prepare(data: rendered as Data)
            let recognized = try await CookbookImageProcessing.recognize(bounded.data)
            check(recognized.text.lowercased().contains("soup") && recognized.confidence >= 0.45, "Real local OCR recognizes an oriented synthetic page")
        }
        // Match the real shared Edge contract, including absent printed page as explicit null.
        let request = CookbookExtractionRequest(pageID: UUID(), book: .init(title: book.title, author: book.author, pageNumber: nil), ocrText: backend.text)
        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as! [String: Any]
        check((encoded["book"] as! [String: Any])["page_number"] is NSNull)
        var response: [String: Any] = ["schema_version": 1, "page_id": request.pageID.uuidString, "status": "success", "book": encoded["book"]!, "error": NSNull(), "recipe": ["title": "Invented Soup", "ingredients": [["ingredient_name": "flour", "quantity_text": "1 1/2", "unit": "cups", "section_name": "Dough", "preparation": NSNull(), "source_line": "1 1/2 cups flour"]], "steps": [["instruction": "Mix.", "section_name": "Prepare"]], "servings_text": NSNull(), "preparation_time_text": NSNull(), "cooking_time_text": NSNull()]]
        func decodeExtraction() throws -> MealEditorDraft { try JSONDecoder().decode(CookbookExtractionResponse.self, from: JSONSerialization.data(withJSONObject: response)).draft(expected: request) }
        let extracted = try decodeExtraction()
        check(extracted.ingredients[0].quantityText == "1 1/2" && extracted.steps[0].sectionName == "Prepare")
        let published = try JSONEncoder().encode(RecipeV2Payload(draft: extracted, community: true))
        check(!String(data: published, encoding: .utf8)!.contains("source_line"))
        let good = response
        response["page_id"] = UUID().uuidString
        do { _ = try decodeExtraction(); preconditionFailure() } catch { n += 1 }
        response = good; response["schema_version"] = 2
        do { _ = try decodeExtraction(); preconditionFailure() } catch { n += 1 }
        response = good
        var badRecipe = response["recipe"] as! [String: Any]
        var badIngredient = (badRecipe["ingredients"] as! [[String: Any]])[0]
        badIngredient["quantity_text"] = "1.5"; badRecipe["ingredients"] = [badIngredient]; response["recipe"] = badRecipe
        do { _ = try decodeExtraction(); preconditionFailure() } catch { n += 1 }
        badIngredient.removeValue(forKey: "quantity_text"); badRecipe["ingredients"] = [badIngredient]; response["recipe"] = badRecipe
        do { _ = try decodeExtraction(); preconditionFailure() } catch { n += 1 }
        response = good; response["error"] = ["code": "unexpected", "retryable": false]
        do { _ = try decodeExtraction(); preconditionFailure() } catch { n += 1 }
        check(extracted.resolvedSource.title == "Invented Book" && extracted.resolvedSource.author == "Author")

        print("PASS: \(n) continuous capture/stages/lookup/extraction/review/save/loop/cancellation/privacy/OCR assertions; no network or paid AI")
    }
}
