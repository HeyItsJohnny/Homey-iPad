import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

@main struct CookbookVisionKitChecks {
    @MainActor static func main() async throws {
        var n = 0
        func check(_ value: Bool, _ label: String = "", line: Int = #line) { precondition(value, "\(line): \(label)"); n += 1 }
        func settle(_ model: CookbookScannerModel) async throws {
            for _ in 0..<4000 { if !model.isBusy { return }; try await Task.sleep(for: .milliseconds(2)) }
            preconditionFailure("Native page work did not settle")
        }
        func image(_ index: Int) throws -> CookbookImage {
            let bitmap = CGContext(data: nil, width: 20, height: 14, bitsPerComponent: 8, bytesPerRow: 80,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            bitmap.setFillColor(CGColor(red: CGFloat(index % 20) / 20, green: 0.3, blue: 0.6, alpha: 1))
            bitmap.fill(CGRect(x: 0, y: 0, width: 20, height: 14))
            let data = NSMutableData(), target = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
            CGImageDestinationAddImage(target, bitmap.makeImage()!, [kCGImagePropertyOrientation: index % 2 == 0 ? 1 : 6] as CFDictionary)
            precondition(CGImageDestinationFinalize(target))
            return try CookbookImageProcessing.prepare(data: data as Data)
        }
        let images = try (0..<20).map(image)
        let scope = RecipeSaveScope(userID: UUID(), homeID: UUID(), generation: "native-capture")
        func model(_ backend: ScannerBackend, _ saves: SaveBackend,
                   recognize: ((Data) async throws -> CookbookRecognizedText)? = nil) -> CookbookScannerModel {
            let m = CookbookScannerModel(backend: backend, ownerFactory: { scope in
                .init(scope: scope, service: .init(transport: saves, capability: .isolatedSynthetic, isContextCurrent: { true }), validateContext: {})
            }, recognize: recognize ?? { _ in backend.events.append("text"); return .init(text: backend.text, confidence: 0.95) })
            m.configure(scope: scope, validate: {}); m.bookTitle = backend.book.title; m.bookAuthor = backend.book.author
            return m
        }
        func store(_ images: [CookbookImage]) throws -> CookbookCapturedPages {
            let result = try CookbookCapturedPages()
            for image in images { try result.append(image) }
            return result
        }
        func capture(_ model: CookbookScannerModel, _ pages: CookbookCapturedPages) {
            precondition(model.beginCapture())
            model.captured(CookbookCapturedScan(pageCount: pages.pages.count, prepare: { pages }))
        }
        var gate = CookbookCaptureState()
        check(gate.begin() && !gate.begin(), "Duplicate native Done callbacks are ignored")
        check(gate.finish() && !gate.finish() && !gate.begin(), "Only one completion/cancel/error reaches the parent")
        var cancelledGate = CookbookCaptureState()
        check(cancelledGate.finish() && !cancelledGate.begin() && !cancelledGate.finish(), "Dismantled native delegate cannot deliver late pages")
        let files = try store(Array(images.prefix(3)))
        check(files.pages.count == 3 && Set(files.pages.map(\.id)).count == 3, "Unique identities preserve native page order")
        for (index, page) in files.pages.enumerated() {
            check(try Data(contentsOf: page.file) == images[index].data)
            let attributes = try FileManager.default.attributesOfItem(atPath: page.file.path)
            check((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600, "Private spool file permissions")
        }
        check(files.byteCount == images.prefix(3).reduce(0) { $0 + $1.data.count })
        let fileURLs = files.pages.map(\.file); files.remove(files.pages[0])
        check(!FileManager.default.fileExists(atPath: fileURLs[0].path))
        files.discard(); check(fileURLs.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) })
        let budget = try CookbookCapturedPages(byteLimit: images[0].data.count)
        try budget.append(images[0])
        do { try budget.append(images[1]); preconditionFailure("Byte limit ignored") } catch { n += 1 }
        budget.seal()
        do { try budget.append(images[0]); preconditionFailure("Sealed spool mutated") } catch { n += 1 }
        budget.discard()
        let pageBound = try CookbookCapturedPages()
        for _ in 0..<CookbookCapturedPages.maximumPages { try pageBound.append(images[0]) }
        check(pageBound.pages.count == 40, "Per-capture safety limit is not the obsolete 15-page cap")
        do { try pageBound.append(images[0]); preconditionFailure("Capture page budget ignored") } catch { n += 1 }
        pageBound.discard()
        let cancelBackend = ScannerBackend(), cancel = model(cancelBackend, SaveBackend())
        check(cancel.beginCapture()); cancel.cameraCancelled()
        check(cancel.phase == .ready && cancelBackend.events.isEmpty && cancel.bookTitle == cancelBackend.book.title)
        check(cancel.beginCapture()); cancel.captureFailed("Camera access denied")
        check(cancel.phase == .failure && cancelBackend.extractions.isEmpty && cancel.bookAuthor == cancelBackend.book.author)
        for count in [0, 41] {
            let b = ScannerBackend(), m = model(b, SaveBackend()); check(m.beginCapture())
            m.captured(CookbookCapturedScan(pageCount: count, prepare: { preconditionFailure("Unsafe native count prepared") }))
            check(m.phase == .failure && b.events.isEmpty && !m.hasPendingPages, "Unsafe captures fail explicitly without partially importing pages")
        }
        let mismatchBackend = ScannerBackend(), mismatch = model(mismatchBackend, SaveBackend()), mismatchFiles = try store([images[0]])
        let mismatchURL = mismatchFiles.pages[0].file
        check(mismatch.beginCapture()); mismatch.captured(.init(pageCount: 2, prepare: { mismatchFiles })); try await settle(mismatch)
        check(mismatch.phase == .failure && mismatchBackend.events.isEmpty && !FileManager.default.fileExists(atPath: mismatchURL.path), "Mismatched capture is atomic and cleans its files")
        // Three native sessions exceed both 15 recipes and the per-capture resource bound, without a lifetime cap.
        let backend = ScannerBackend(), saves = SaveBackend()
        var recognized: [Data] = []
        let sequence = model(backend, saves, recognize: { data in
            recognized.append(data); backend.events.append("text")
            let continuation = recognized.count == 2 ? "\nContinued" : ""
            return .init(text: backend.text + continuation, confidence: 0.95)
        })
        var pageIDs = Set<UUID>()
        for session in 0..<3 {
            let spool = try store(images), ids = spool.pages.map(\.id), urls = spool.pages.map(\.file)
            check(spool.pages.count == 20 && backend.events.count == session * 60, "No processing merely from capture preparation")
            capture(sequence, spool); try await settle(sequence)
            for index in 0..<20 {
                check(sequence.phase == .review && sequence.activeRecipeID == ids[index] && sequence.pageNumber == index + 1)
                check(recognized[session * 20 + index] == images[index].data, "OCR consumes original native order")
                check(backend.events.suffix(3) == ["text", "lookup", "extract"], "Each page checks Community before automatic AI")
                check(!FileManager.default.fileExists(atPath: urls[index].path), "Usable OCR releases the active file before network review/save")
                check(saves.calls.count == session * 20 + index, "Unreviewed pages never persist")
                if session == 0 && index == 1 { check(sequence.review?.notice != nil, "Obvious continuation cues require explicit review without merging pages") }
                pageIDs.insert(sequence.activeRecipeID!)
                try await sequence.saveReviewed(sequence.review!.draft, destination: .home, acknowledged: false)
                if index < 19 {
                    check(sequence.phase == .advancing && !sequence.hasUnresolvedSave && sequence.finish() == nil && !sequence.canScan, "No early success, Finish or replacement while pending pages remain")
                    check(backend.extractions.count == session * 20 + index + 1, "Next OCR/AI waits for old editor dismissal")
                    sequence.reviewDidDismiss(); sequence.reviewDidDismiss(); try await settle(sequence)
                } else {
                    check(sequence.phase == .saved && !sequence.hasPendingPages && sequence.savedPageCount == 20)
                    check(urls.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) })
                }
            }
        }
        check(pageIDs.count == 60 && saves.rows.count == 60 && recognized.count == 60, "No lifetime recipe cap or repeated page identity")
        check(Set(saves.calls.map { $0.1["requested_request_id"] as! String }).count == 60, "Every page gets an independent V2 request")
        check(Set(saves.calls.map { $0.1["requested_meal_id"] as! String }).count == 60, "Every page gets a fresh save owner/meal identity")
        check(Set(backend.extractions.map(\.pageID)).count == 60 && backend.lookups.map(\.pageID) == backend.extractions.map(\.pageID))
        check(sequence.bookTitle == backend.book.title && sequence.bookAuthor == backend.book.author)
        let sequenceChanges = sequence.finish()
        check(sequenceChanges?.homeChanged == true && sequenceChanges?.communityChanged == false && sequenceChanges?.scope == scope)
        // Partial/unknown writes hold the active identity and queue until reconciliation succeeds.
        let partialBackend = ScannerBackend(), partialSaves = SaveBackend(), partial = model(partialBackend, partialSaves)
        let partialFiles = try store(Array(images.prefix(3))); capture(partial, partialFiles); try await settle(partial)
        let firstID = partial.activeRecipeID; partialSaves.loseGlobal = true
        do { try await partial.saveReviewed(partial.review!.draft, destination: .homeAndCommunity, acknowledged: true); preconditionFailure() } catch { n += 1 }
        check(partial.hasUnresolvedSave && !partial.canSkipPage && partial.finish(discardPending: true) == nil && !partial.beginCapture())
        partial.skipCurrentPage(); partial.reviewDismissed(); partial.reviewDidDismiss()
        check(partial.activeRecipeID == firstID && partial.phase == .review && partialBackend.extractions.count == 1)
        do { try await partial.saveReviewed(partial.review!.draft, destination: .home, acknowledged: false); preconditionFailure() } catch { n += 1 }
        check(partialSaves.calls.count == 2, "Required destinations cannot be dropped in a partial save")
        try await partial.saveReviewed(partial.review!.draft, destination: .homeAndCommunity, acknowledged: true)
        check(partialSaves.calls[1].2 == partialSaves.calls[2].2 && partialSaves.rows.count == 1, "Unknown Community receipt replays without duplicate Home save")
        partial.reviewDidDismiss(); try await settle(partial)
        check(partial.activeRecipeID != firstID && partial.pageNumber == 2)
        try await partial.saveReviewed(partial.review!.draft, destination: .community, acknowledged: true)
        check(partialSaves.rows.count == 1 && partial.phase == .advancing, "Community-only page never creates another Home row")
        partial.reviewDidDismiss(); try await settle(partial)
        partial.reviewDismissed(); check(partial.phase == .paused && partial.hasPendingPages == false && partial.finish() == nil)
        partial.reviewDidDismiss(); partial.skipCurrentPage()
        check(partial.phase == .saved && partial.savedPageCount == 2 && partial.skippedPageCount == 1)
        let partialChanges = partial.finish(); check(partialChanges?.homeChanged == true && partialChanges?.communityChanged == true)
        let conflictBackend = ScannerBackend(), conflictSaves = SaveBackend(), conflict = model(conflictBackend, conflictSaves)
        conflictSaves.conflictGlobal = true
        capture(conflict, try store(Array(images.prefix(2)))); try await settle(conflict)
        do { try await conflict.saveReviewed(conflict.review!.draft, destination: .homeAndCommunity, acknowledged: true); preconditionFailure() } catch { n += 1 }
        check(!conflict.hasUnresolvedSave && conflict.hasConfirmedWrite && conflict.phase == .review, "Definitive Community conflict retains truthful Home success without Recipe Saved")
        conflict.reviewDismissed(); conflict.reviewDidDismiss(); conflict.skipCurrentPage(); try await settle(conflict)
        conflict.reviewDismissed(); conflict.reviewDidDismiss(); conflict.skipCurrentPage()
        check(conflict.phase == .ready && conflict.savedPageCount == 0 && conflict.informationMessage?.contains("confirmed recipe copy") == true, "Skipping after a definitive partial conflict does not falsely claim no recipe was saved")
        check(conflict.finish()?.homeChanged == true && conflictSaves.rows.count == 1 && conflictSaves.calls.count == 2, "Explicitly handled conflict refreshes its confirmed copy without duplicate writes")
        // Failed page recovery preserves the rest; cancelling review pauses rather than drops a page.
        let failedBackend = ScannerBackend(), failed = model(failedBackend, SaveBackend()); failedBackend.lookupError = true
        let failedFiles = try store(Array(images.prefix(3))), failedURLs = failedFiles.pages.map(\.file)
        capture(failed, failedFiles); try await settle(failed)
        check(failed.phase == .failure && failed.canSkipPage && failedBackend.extractions.isEmpty && failed.finish() == nil && !failed.canScan)
        failedBackend.lookupError = false; failed.skipCurrentPage(); try await settle(failed)
        check(failed.pageNumber == 2 && failed.skippedPageCount == 1 && failed.review != nil)
        let cancelledReviewID = failed.activeRecipeID, calls = failedBackend.extractions.count
        failed.reviewDismissed(); failed.reviewDidDismiss()
        check(failed.phase == .paused && failed.activeRecipeID == cancelledReviewID && failed.finish() == nil)
        failed.resumeReview(); check(failed.phase == .review && failedBackend.extractions.count == calls, "Review reopening does not repeat a paid request")
        failed.reviewDismissed(); failed.reviewDidDismiss(); failed.skipCurrentPage(); try await settle(failed)
        failed.reviewDismissed(); failed.reviewDidDismiss(); failed.skipCurrentPage()
        check(failed.phase == .ready && failed.savedPageCount == 0 && failed.skippedPageCount == 3 && failed.informationMessage != nil, "All-skipped capture never claims Recipe Saved")
        check(failedURLs.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) })
        // Background during a confirmed save cannot start the next page behind the app.
        let backgroundBackend = ScannerBackend(), backgroundSaves = SaveBackend(), background = model(backgroundBackend, backgroundSaves)
        capture(background, try store(Array(images.prefix(2)))); try await settle(background)
        background.backgrounded()
        try await background.saveReviewed(background.review!.draft, destination: .home, acknowledged: false)
        background.reviewDidDismiss()
        check(background.phase == .advancing && backgroundBackend.extractions.count == 1)
        background.foregrounded(); try await settle(background)
        check(background.pageNumber == 2 && background.review != nil && backgroundBackend.extractions.count == 2)
        check(background.finish() == nil && background.finish(discardPending: true)?.homeChanged == true, "Discarding unsaved pages requires explicit handling and keeps confirmed refresh flags")
        // Cancellation/stale-result suppression retains serialization and removes pending files on scope change.
        let staleBackend = ScannerBackend(), stale = model(staleBackend, SaveBackend()); staleBackend.holdLookup = true
        let staleFiles = try store(Array(images.prefix(2))), staleURLs = staleFiles.pages.map(\.file)
        capture(stale, staleFiles)
        while staleBackend.waiter == nil { await Task.yield() }
        stale.backgrounded(); stale.foregrounded()
        check(stale.isBusy && !stale.canSkipPage && !stale.canScan && staleBackend.extractions.isEmpty)
        stale.invalidateScope(); staleBackend.waiter?.resume(); try await settle(stale)
        check(stale.phase == .finished && stale.review == nil && staleBackend.extractions.isEmpty && stale.finish() == nil)
        check(staleURLs.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) })
        let preparingBackend = ScannerBackend(), preparing = model(preparingBackend, SaveBackend())
        let preparingFiles = try store(Array(images.prefix(2))), preparingURLs = preparingFiles.pages.map(\.file)
        var preparedWaiter: CheckedContinuation<Void, Never>?
        check(preparing.beginCapture())
        preparing.captured(.init(pageCount: 2, prepare: { await withCheckedContinuation { preparedWaiter = $0 }; return preparingFiles }))
        while preparedWaiter == nil { await Task.yield() }
        preparing.backgrounded(); check(preparing.isBusy && !preparing.canScan)
        preparedWaiter?.resume(); try await settle(preparing)
        check(preparing.phase == .failure && preparing.pageTotal == 0 && preparingBackend.events.isEmpty)
        check(preparingURLs.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) }, "Cancelled native preparation rejects the entire capture and cleans returned files")
        print("PASS: \(n) native capture gate/storage/order/multipage/automatic processing/review/save/retry/skip/scope/memory assertions; offline synthetic pages only")
    }
}
