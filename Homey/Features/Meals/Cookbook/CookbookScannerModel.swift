import Combine
import Foundation

struct CookbookSessionChanges {
    let scope: RecipeSaveScope
    let homeChanged: Bool
    let communityChanged: Bool
}

/// One active recipe and save owner; pending captured pages are ordered protected files.
@MainActor final class CookbookScannerModel: ObservableObject {
    enum Stage: String, CaseIterable { case text = "Scanning text", database = "Checking database", recipe = "Creating Recipe" }
    enum Phase: Equatable { case setup, ready, camera, preparing, processing(Stage), choosing, review, saving, advancing, paused, saved, failure, finished }
    enum Retry { case text, database, extraction }
    struct Review: Identifiable { let id: UUID; let draft: MealEditorDraft; let notice: String? }
    private struct Scan {
        let id: UUID
        var file: CookbookStoredPage?
        var continuation = false
        init(id: UUID = UUID(), file: CookbookStoredPage? = nil) { self.id = id; self.file = file }
        var image: Data?
        var ocr = ""
        var confidence = 0.0
        var draft = MealEditorDraft()
        var origin: CommunityLookupResult.Candidate?
        var extractionAttempted = false
    }
    @Published var bookTitle = ""
    @Published var bookAuthor = ""
    @Published private(set) var phase: Phase = .setup
    @Published private(set) var completed: Set<Stage> = []
    @Published private(set) var candidates: [CommunityLookupResult.Candidate] = []
    @Published private(set) var review: Review?
    @Published private(set) var errorMessage: String?
    @Published private(set) var retry: Retry?
    @Published private(set) var isBusy = false
    @Published private(set) var pageNumber = 0
    @Published private(set) var pageTotal = 0
    @Published private(set) var savedPageCount = 0
    @Published private(set) var skippedPageCount = 0
    @Published private(set) var informationMessage: String?
    private var pendingPages: [CookbookStoredPage] = []
    private var capturedPages: CookbookCapturedPages?
    private var captureSource: CookbookCapturedScan?
    private var pageResolved = false
    private var captureHasConfirmedCopy = false
    @Published private(set) var waitingForReviewDismissal = false
    private var isForeground = true
    private var scan: Scan?
    private var task: Task<Void, Never>?
    private var deadline: Task<Void, Never>?
    private let operationTimeout: Duration
    private var generation = UUID()
    private var operationID: UUID?
    private var scope: RecipeSaveScope?
    private var validate: (() async throws -> Void)?
    private var context: RecipeSaveContext?
    private var owner: HomeyRecipeSaveCoordinator?
    private var destination: RecipeSaveDestination?
    private var homeChanged = false
    private var communityChanged = false
    private let injectedBackend: Bool
    private var backend: any CookbookBackend
    private let recognize: (Data) async throws -> CookbookRecognizedText
    typealias OwnerFactory = (RecipeSaveScope) -> HomeyRecipeSaveCoordinator
    private let ownerFactory: OwnerFactory?
    var activeRecipeID: UUID? { scan?.id }
    var hasUnresolvedSave: Bool {
        if phase == .saving { return true }
        // SQL 40001 is a definitive reload requirement, not an uncertain write.
        if owner?.requiresReload == true { return false }
        return owner?.hasPendingWrite == true ||
            (!pageResolved && (owner?.confirmedHome != nil || owner?.confirmedCommunity != nil))
    }
    var hasPendingPages: Bool { !pendingPages.isEmpty }
    var hasUnprocessedPages: Bool { hasPendingPages || (pageTotal > 0 && scan != nil && !pageResolved) }
    var canSkipPage: Bool { !isBusy && !waitingForReviewDismissal && !hasUnresolvedSave && pageTotal > 0 && !pageResolved && [.failure, .choosing, .paused].contains(phase) }
    var hasConfirmedWrite: Bool { owner?.confirmedHome != nil || owner?.confirmedCommunity != nil }
    var canScan: Bool { isForeground && !isBusy && !waitingForReviewDismissal && !hasUnresolvedSave && !hasPendingPages && [.setup, .ready, .choosing, .paused, .saved, .failure].contains(phase) }
    var bookIsValid: Bool { book.isValid }
    private var book: CookbookBook {
        .init(title: bookTitle.trimmingCharacters(in: .whitespacesAndNewlines),
              author: bookAuthor.trimmingCharacters(in: .whitespacesAndNewlines), pageNumber: nil)
    }
    init(backend: (any CookbookBackend)? = nil, ownerFactory: OwnerFactory? = nil,
         operationTimeout: Duration = .seconds(75),
         recognize: @escaping (Data) async throws -> CookbookRecognizedText = CookbookImageProcessing.recognize) {
        injectedBackend = backend != nil; self.backend = backend ?? SupabaseCookbookBackend()
        self.ownerFactory = ownerFactory; self.recognize = recognize; self.operationTimeout = operationTimeout
    }
    func configure(_ context: RecipeSaveContext) {
        if let scope, scope != context.scope { invalidateScope(); return }
        self.context = context
        if !injectedBackend { backend = SupabaseCookbookBackend(context: context) }
        configure(scope: context.scope, validate: context.validate)
    }
    func configure(scope: RecipeSaveScope, validate: @escaping () async throws -> Void) {
        self.scope = scope; self.validate = validate
    }
    @discardableResult func beginCapture() -> Bool {
        guard canScan, bookIsValid, scope != nil else { return false }
        discardCapture(); clearScan(); scan = Scan(); phase = .camera
        return true
    }
    func cameraCancelled(interrupted: Bool = false) {
        guard phase == .camera, !isBusy else { return }
        discardCapture(); clearScan(); phase = .ready
        if interrupted { informationMessage = "Camera interrupted. No pages were imported. Scan again when you’re ready." }
    }
    func captureFailed(_ message: String) {
        guard phase == .camera, !isBusy else { return }
        errorMessage = message; phase = .failure; retry = nil
    }
    func captured(_ image: CookbookImage) {
        guard phase == .camera, !isBusy, scan != nil else { return }
        guard isForeground else { cameraCancelled(interrupted: true); return }
        guard !image.data.isEmpty, image.data.count <= 2_400_000 else { captureFailed(CookbookError.imageTooLarge.localizedDescription); return }
        pageNumber = 1; pageTotal = 1; scan?.image = image.data
        launch(retry: .text) { token in try await self.processText(token) }
    }
    func captured(_ source: CookbookCapturedScan) {
        guard phase == .camera, !isBusy, scan != nil else { return }
        guard isForeground else { cameraCancelled(interrupted: true); return }
        guard source.pageCount > 0, source.pageCount <= CookbookCapturedPages.maximumPages else {
            captureFailed(CookbookCaptureError.resourceLimit.localizedDescription); return
        }
        captureSource = source
        launch(retry: .text) { token in
            self.phase = .preparing; self.retry = nil; self.armDeadline()
            let pages = try await self.prepareCapturedPages(token)
            self.capturedPages = pages; self.pendingPages = pages.pages
            self.pageTotal = pages.pages.count; self.pageNumber = 0
            self.activateNextPage(resetGeneration: false)
            try await self.processText(token)
        }
    }
    private func prepareCapturedPages(_ token: UUID) async throws -> CookbookCapturedPages {
        guard let source = captureSource else { throw CookbookCaptureError.preparationFailed }
        defer { captureSource = nil }
        do {
            let pages = try await source.prepare()
            do {
                try await check(token)
                guard pages.pages.count == source.pageCount else { throw CookbookCaptureError.preparationFailed }
                pages.seal()
                return pages
            } catch { pages.discard(); throw error }
        } catch is CancellationError { throw CancellationError() }
        catch let error as CookbookCaptureError { throw error }
        catch { throw CookbookCaptureError.preparationFailed }
    }
    private func activateNextPage(resetGeneration: Bool = true) {
        guard !pendingPages.isEmpty else { return }
        clearScan(resetGeneration: resetGeneration)
        let page = pendingPages.removeFirst()
        scan = Scan(id: page.id, file: page); pageNumber += 1
        phase = .processing(.text)
    }
    /// Called only after the old editor is actually gone, preventing overlapping review sheets.
    func reviewDidDismiss() {
        waitingForReviewDismissal = false
        advanceIfReady()
    }
    private func advanceIfReady() {
        guard phase == .advancing, isForeground, !waitingForReviewDismissal, !isBusy,
              !hasUnresolvedSave, hasPendingPages else { return }
        activateNextPage()
        launch(retry: .text) { token in try await self.processText(token) }
    }
    func resumeReview() {
        guard phase == .paused, !isBusy, !waitingForReviewDismissal, !hasUnresolvedSave, let scan else { return }
        present(scan.draft, origin: scan.origin)
    }
    func skipCurrentPage() {
        guard canSkipPage else { return }
        if let file = scan?.file { capturedPages?.remove(file) }
        skippedPageCount += 1; pageResolved = true; review = nil
        if hasPendingPages {
            phase = .advancing; waitingForReviewDismissal = false; advanceIfReady()
        } else {
            clearScan(); capturedPages?.discard(); capturedPages = nil
            phase = savedPageCount > 0 ? .saved : .ready
            if savedPageCount == 0 {
                informationMessage = captureHasConfirmedCopy ? "Page skipped. A confirmed recipe copy may already exist. Finish to refresh your recipes." : "Page skipped. No recipe was saved from this capture."
            }
        }
    }
    private func check(_ token: UUID) async throws {
        try Task.checkCancellation()
        guard generation == token, let validate else { throw CookbookError.scopeChanged }
        try await validate()
        guard generation == token else { throw CookbookError.scopeChanged }
        try Task.checkCancellation()
    }
    private func launch(retry: Retry, work: @escaping (UUID) async throws -> Void) {
        guard !isBusy, isForeground else { return }
        let token = generation, operation = UUID()
        operationID = operation; isBusy = true; errorMessage = nil; self.retry = retry
        task = Task { [weak self] in
            guard let self else { return }
            defer {
                // Keep serialization until a cancelled operation actually returns.
                if operationID == operation { deadline?.cancel(); deadline = nil; isBusy = false; task = nil; operationID = nil }
            }
            do { try await check(token); try await work(token) }
            catch {
                guard generation == token else { return }
                errorMessage = safeMessage(error); phase = .failure
            }
        }
    }
    private func armDeadline() {
        deadline?.cancel()
        let operation = operationID
        deadline = Task { [weak self] in
            guard let self else { return }
            do { try await Task.sleep(for: operationTimeout) } catch { return }
            guard operationID == operation, isBusy else { return }
            let preparing = phase == .preparing
            cancelProcessing()
            errorMessage = preparing ? "Page preparation took too long. No pages were imported. Scan a smaller set when cancellation finishes." : "This step is taking too long. Scan again or retry after cancellation finishes."
        }
    }
    private func safeMessage(_ error: Error) -> String {
        (error as? CookbookCaptureError)?.localizedDescription ?? (error as? CookbookError)?.localizedDescription ?? (error as? RecipeSaveOwnerError)?.localizedDescription ??
        (error as? RecipeV2ClientError)?.localizedDescription ?? "This recipe could not be completed. Please try again."
    }
    private func processText(_ token: UUID) async throws {
        phase = .processing(.text); retry = .text; armDeadline()
        let recognized = try await recognizeCurrentPage(token); try await check(token)
        guard !recognized.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw CookbookError.emptyOCR }
        guard recognized.text.count <= 20_000, recognized.text.utf8.count <= 64_000 else { throw CookbookError.imageTooLarge }
        guard recognized.confidence >= 0.45 else { throw CookbookError.lowConfidence }
        scan?.ocr = recognized.text; scan?.confidence = recognized.confidence; scan?.image = nil
        if let file = scan?.file { capturedPages?.remove(file); scan?.file = nil }
        scan?.continuation = recognized.text.range(of: #"\b(?:continued|continuation)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
        scan?.draft = CookbookOCREvidence.draft(text: recognized.text, book: book)
        completed.insert(.text)
        try await lookup(token)
    }
    private func recognizeCurrentPage(_ token: UUID) async throws -> CookbookRecognizedText {
        let image: Data
        if let bytes = scan?.image { image = bytes }
        else if let file = scan?.file?.file {
            let worker = Task.detached(priority: .userInitiated) {
                try Task.checkCancellation()
                let count = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? Int.max
                guard count > 0, count <= 2_400_000 else { throw CookbookError.imageTooLarge }
                return try Data(contentsOf: file)
            }
            image = try await withTaskCancellationHandler(operation: { try await worker.value }, onCancel: { worker.cancel() })
        } else { throw CookbookError.emptyOCR }
        try await check(token)
        return try await recognize(image)
    }
    private func lookup(_ token: UUID) async throws {
        phase = .processing(.database); retry = .database; armDeadline()
        completed.remove(.database); candidates = []
        guard let scan else { throw CookbookError.scopeChanged }
        let request = try CommunityLookupRequest(pages: [CookbookOCREvidence.descriptor(id: scan.id, draft: scan.draft, book: book)])
        let found = try await backend.lookup(request.pages[0]); try await check(token)
        guard found.pageID == scan.id,
              (found.status == "no_candidates" && found.candidates.isEmpty) ||
              (found.status == "candidates" && !found.candidates.isEmpty && found.candidates.count <= 5) else { throw CookbookError.invalidResponse }
        completed.insert(.database); candidates = found.candidates
        if found.status == "no_candidates" { try await extract(token, explicitRetry: false); return }
        let complete = scan.confidence >= 0.6 && !scan.draft.ingredients.isEmpty && !scan.draft.steps.isEmpty &&
            scan.draft.ingredients.allSatisfy { !$0.quantityText.isEmpty && $0.reviewReasons.isEmpty }
        let strong = found.candidates.filter { CookbookMatchPolicy.strong($0, book: book, completeEvidence: complete) }
        if found.candidates.count == 1, strong.count == 1, let candidate = strong.first {
            let draft = try await backend.candidate(candidate); try await check(token)
            if draft.ingredients.allSatisfy({ $0.reviewReasons.isEmpty }) { present(draft, origin: candidate); return }
        }
        phase = .choosing
    }
    func choose(_ candidate: CommunityLookupResult.Candidate) {
        guard phase == .choosing, candidates.contains(where: { $0.globalRecipeID == candidate.globalRecipeID && $0.revision == candidate.revision }) else { return }
        launch(retry: .database) { token in
            self.phase = .processing(.database); self.completed.remove(.database); self.armDeadline()
            let draft = try await self.backend.candidate(candidate); try await self.check(token)
            self.completed.insert(.database); self.present(draft, origin: candidate)
        }
    }
    func rejectCandidates() {
        guard phase == .choosing, completed.contains(.database) else { return }
        launch(retry: .extraction) { token in try await self.extract(token, explicitRetry: false) }
    }
    private func extract(_ token: UUID, explicitRetry: Bool) async throws {
        guard completed.contains(.database), let scan else { throw CookbookError.lookupFailed }
        // Never replay a potentially paid request as a side effect of any other retry.
        guard !scan.extractionAttempted || explicitRetry else { throw CookbookError.extractionFailed }
        phase = .processing(.recipe); retry = .extraction; armDeadline(); self.scan?.extractionAttempted = true
        let request = CookbookExtractionRequest(pageID: scan.id, book: book, ocrText: scan.ocr)
        let draft = try await backend.extract(request); try await check(token)
        completed.insert(.recipe); present(draft, origin: nil)
    }
    private func present(_ draft: MealEditorDraft, origin: CommunityLookupResult.Candidate?) {
        guard let id = scan?.id else { return }
        var reviewed = draft
        let original = draft.resolvedSource
        let sameBook = original.type == .cookbook && original.title?.lowercased() == book.title.lowercased() && original.author?.lowercased() == book.author.lowercased()
        // Review belongs to the active scanned cookbook. Editing this copy never changes session setup.
        reviewed.source = .init(type: .cookbook, title: book.title, author: book.author,
                                pageNumber: sameBook ? original.pageNumber : nil, url: sameBook ? original.url : nil)
        reviewed.sourceName = book.title; reviewed.sourceURL = sameBook ? (original.url ?? "") : ""
        if !sameBook { reviewed.originGlobalRecipeID = nil; reviewed.originGlobalRecipeRevision = nil }
        scan?.draft = reviewed; scan?.origin = sameBook ? origin : nil
        review = .init(id: id, draft: reviewed, notice: scan?.continuation == true ? "This page may continue another recipe. Check it before saving, or skip it. Pages are kept separate." : nil); phase = .review; errorMessage = nil; retry = nil
    }
    func retryFailure() {
        guard phase == .failure, let retry, !isBusy else { return }
        launch(retry: retry) { token in
            switch retry {
            case .text: try await self.processText(token)
            case .database: try await self.lookup(token)
            case .extraction: try await self.extract(token, explicitRetry: true)
            }
        }
    }
    func cancelProcessing() {
        guard isBusy, phase != .saving else { return }
        generation = UUID(); task?.cancel(); deadline?.cancel(); deadline = nil
        errorMessage = phase == .preparing ? "Page preparation cancelled. No pages were imported. Scan again when cancellation finishes." : "Processing cancelled. Retry or skip this page when cancellation finishes."
        phase = .failure
    }
    func backgrounded() {
        isForeground = false
        if isBusy && phase != .saving { cancelProcessing() }
    }
    func foregrounded() { isForeground = true; advanceIfReady() }
    func reviewDismissed() {
        guard phase == .review, !hasUnresolvedSave else { return }
        waitingForReviewDismissal = true; review = nil; phase = .paused
    }
    func saveReviewed(_ draft: MealEditorDraft, destination: RecipeSaveDestination, acknowledged: Bool) async throws {
        guard phase == .review, !isBusy, let scope, let validate, scan != nil else { throw RecipeSaveOwnerError.busy }
        if destination != .home && !acknowledged { throw RecipeV2ClientError.contributionNotAcknowledged }
        if let previous = self.destination, previous != destination, hasUnresolvedSave { throw CookbookError.pendingSave }
        if owner == nil {
            if let ownerFactory { owner = ownerFactory(scope) }
            else if let context { owner = RecipeSaveOwnerFactory.hosted(context: context) }
        }
        guard let owner else { throw RecipeSaveOwnerError.ownerRequired }
        self.destination = destination; phase = .saving; isBusy = true
        let token = generation
        defer { isBusy = false; advanceIfReady() }
        do {
            try await check(token); try await validate()
            var content = draft
            if draft.resolvedSource == scan?.draft.resolvedSource {
                content.originGlobalRecipeID = scan?.origin?.globalRecipeID
                content.originGlobalRecipeRevision = scan?.origin?.revision
            }
            let result = try await owner.save(content, destination: destination, contributionAcknowledged: acknowledged)
            try await check(token)
            guard (destination == .community || result.home != nil),
                  (destination == .home || result.community != nil), !owner.hasPendingWrite else { throw RecipeSaveOwnerError.invalidResponse }
            homeChanged = homeChanged || result.home != nil; communityChanged = communityChanged || result.community != nil
            captureHasConfirmedCopy = true
            scan?.image = nil; scan?.ocr = ""; review = nil; pageResolved = true
            savedPageCount += 1
            if hasPendingPages { waitingForReviewDismissal = true; phase = .advancing }
            else { capturedPages?.discard(); capturedPages = nil; phase = .saved }
        } catch {
            guard generation == token else { throw CookbookError.scopeChanged }
            homeChanged = homeChanged || owner.confirmedHome != nil
            communityChanged = communityChanged || owner.confirmedCommunity != nil
            captureHasConfirmedCopy = captureHasConfirmedCopy || owner.confirmedHome != nil || owner.confirmedCommunity != nil
            phase = .review
            let message = (owner.confirmedHome == nil ? "" : "Home recipe saved. ") + safeMessage(error)
            errorMessage = message
            throw CookbookSessionError(message: message)
        }
    }
    func finish(discardPending: Bool = false) -> CookbookSessionChanges? {
        guard !isBusy, !waitingForReviewDismissal, !hasUnresolvedSave, !hasUnprocessedPages || discardPending, let scope else { return nil }
        if let context, !context.isCurrent() { invalidateScope(); return nil }
        let changes = CookbookSessionChanges(scope: scope, homeChanged: homeChanged, communityChanged: communityChanged)
        discardCapture(); clearScan(); phase = .finished
        return changes
    }
    private func discardCapture() {
        captureSource = nil; pendingPages = []; capturedPages?.discard(); capturedPages = nil
        pageNumber = 0; pageTotal = 0; savedPageCount = 0; skippedPageCount = 0
        waitingForReviewDismissal = false; informationMessage = nil
        captureHasConfirmedCopy = false
    }
    private func clearScan(resetGeneration: Bool = true) {
        owner?.invalidate(); owner = nil; destination = nil; scan = nil; review = nil
        candidates = []; completed = []; errorMessage = nil; retry = nil; pageResolved = false
        if resetGeneration { generation = UUID() }
    }
    func invalidateScope() {
        discardCapture()
        generation = UUID(); task?.cancel(); deadline?.cancel(); deadline = nil; owner?.invalidate(); owner = nil; review = nil; scan = nil; candidates = []
        scope = nil; validate = nil; context = nil; phase = .finished
    }
}

struct CookbookSessionError: LocalizedError { let message: String; var errorDescription: String? { message } }
