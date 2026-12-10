import AVFoundation
import VisionKit
import PhotosUI
import SwiftUI

struct CookbookScannerView: View {
    @EnvironmentObject private var authentication: AuthenticationService
    @EnvironmentObject private var homes: HomeService
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var model = CookbookScannerModel()
    @State private var camera = false
    @State private var cameraID: UUID?
    @State private var pendingCapture: (id: UUID, scan: CookbookCapturedScan)?
    @State private var confirmingDiscard = false
    @State private var confirmingSkip = false
    @State private var showsCameraSettings = false
    @State private var photo: PhotosPickerItem?
    @State private var importing = false
    var onFinish: (CookbookSessionChanges) -> Void = { _ in }

    var body: some View {
        NavigationStack {
            ZStack {
                HomeyTheme.backgroundPrimary.ignoresSafeArea()
                GeometryReader { geometry in
                    ScrollView {
                        VStack(spacing: 24) { content }
                            .padding(28).frame(maxWidth: 680).frame(maxWidth: .infinity)
                            .frame(minHeight: geometry.size.height, alignment: isProcessing ? .center : .top)
                    }
                }
            }
            .navigationTitle("Cookbook Scanner").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if model.phase != .saved {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { finish() }.disabled(model.hasUnresolvedSave || model.isBusy || model.waitingForReviewDismissal || importing)
                    }
                }
            }
            .interactiveDismissDisabled()
            .fullScreenCover(isPresented: $camera, onDismiss: captureDismissed) {
                ZStack {
                    Color.black.ignoresSafeArea()
                    if let cameraID {
                        CookbookDocumentCamera { result in
                            guard model.activeRecipeID == cameraID, model.phase == .camera else { return }
                            switch result {
                            case .success(let scan):
                                if let scan { pendingCapture = (cameraID, scan) }
                                else { model.cameraCancelled() }
                            case .failure(let error):
                                model.captureFailed(error.localizedDescription)
                            }
                            camera = false
                        }.id(cameraID).ignoresSafeArea()
                    }
                }.preferredColorScheme(.dark)
            }
            .sheet(item: Binding(get: { model.review }, set: { if $0 == nil { model.reviewDismissed() } }), onDismiss: { model.reviewDidDismiss() }) { review in
                NavigationStack {
                    MealEditorView(mode: .create, reviewDraft: review.draft, reviewNotice: review.notice,
                        draftReviewSave: { draft, destination, acknowledged in
                            try await model.saveReviewed(draft, destination: destination, acknowledged: acknowledged)
                        }, draftReviewBlocked: { model.hasUnresolvedSave }, onCancel: { model.reviewDismissed() })
                }.interactiveDismissDisabled(model.hasUnresolvedSave)
            }
            .confirmationDialog("Discard scanned pages?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button("Discard Pages and Finish", role: .destructive) { completeFinish(discardPending: true) }
                Button("Keep Reviewing", role: .cancel) { }
            } message: { Text("Unsaved captured pages will be removed. Confirmed recipes stay saved.") }
            .confirmationDialog("Skip this page?", isPresented: $confirmingSkip, titleVisibility: .visible) {
                Button("Skip Page", role: .destructive) { model.skipCurrentPage() }
                Button("Keep Page", role: .cancel) { }
            } message: {
                Text(model.hasConfirmedWrite ? "A confirmed recipe copy may already exist. Skipping does not undo it." : "This page will not be saved. Any remaining pages will continue in order.")
            }
            .task {
                do {
                    guard let homeID = homes.selectedHomeID else { throw CookbookError.scopeChanged }
                    model.configure(try RecipeSaveContext(authentication: authentication, homes: homes, homeID: homeID))
                } catch { model.invalidateScope(); dismiss() }
            }
            .task(id: photo) { await importPhoto() }
            .onChange(of: authentication.recipeSaveGeneration) { _, _ in invalidateAndDismiss() }
            .onChange(of: homes.recipeSaveGeneration) { _, _ in invalidateAndDismiss() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { model.foregrounded() }
                else if phase == .background {
                    if model.phase == .camera {
                        pendingCapture = nil; camera = false; cameraID = nil
                        model.cameraCancelled(interrupted: true)
                    }
                    model.backgrounded()
                }
            }
            .onDisappear { if !camera && model.review == nil { model.invalidateScope() } }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: model.phase)
        }
    }
    private var isProcessing: Bool {
        if case .processing = model.phase { return true }
        if model.phase == .preparing || model.phase == .advancing { return true }
        return false
    }
    @ViewBuilder private var content: some View {
        switch model.phase {
        case .setup:
            Image(systemName: "book.closed").font(.largeTitle).foregroundStyle(HomeyTheme.primary).accessibilityHidden(true)
            Text("Scan your cookbook").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 16) {
                Text("Cookbook Title").font(.headline)
                TextField("Cookbook title", text: $model.bookTitle).textFieldStyle(.roundedBorder)
                Text("Author").font(.headline)
                TextField("Author", text: $model.bookAuthor).textFieldStyle(.roundedBorder)
            }.scannerCard()
            Text("Capture up to 40 pages at a time, then review each separately. You can start another capture afterwards. Text is recognized on your iPad, checked against Community, and created with AI when needed. Scans are never published.")
                .font(.subheadline).foregroundStyle(HomeyTheme.textSecondary)
            scanButton
        case .ready:
            Text(model.bookTitle).font(.title.bold())
            Text(model.bookAuthor).foregroundStyle(HomeyTheme.textSecondary)
            if let message = model.informationMessage { Text(message).font(.subheadline).foregroundStyle(HomeyTheme.textSecondary) }
            scanButton
            if model.pageTotal > 0 { Button("Finish", action: finish).buttonStyle(.bordered) }
        case .camera:
            ProgressView("Opening camera…")
        case .preparing:
            VStack(spacing: 20) {
                Image(systemName: "doc.on.doc").font(.largeTitle).foregroundStyle(HomeyTheme.primary)
                ProgressView("Preparing pages…")
                Button("Cancel") { model.cancelProcessing() }
            }
        case .advancing:
            ProgressView("Preparing next page…")
        case .paused:
            Text("This page hasn’t been saved.").font(.headline)
            Button("Review Recipe") { model.resumeReview() }.buttonStyle(.borderedProminent).disabled(model.waitingForReviewDismissal)
            skipButton
            if model.canScan { Button("Scan Again", action: openCamera).buttonStyle(.bordered) }
        case .processing(let stage):
            processing(stage)
        case .choosing:
            Text("Choose a recipe").font(.title.bold())
            Text("Review a Community match, or create a recipe from this scan.").foregroundStyle(HomeyTheme.textSecondary)
            ForEach(model.candidates, id: \.globalRecipeID) { candidate in
                Button(candidate.title) { model.choose(candidate) }.buttonStyle(.bordered).frame(minHeight: 44)
            }
            Button("None of these match") { model.rejectCandidates() }.buttonStyle(.borderedProminent)
            if model.canSkipPage { skipButton }
            if model.canScan { Button("Scan Again", action: openCamera) }
        case .review, .saving:
            ProgressView(model.phase == .saving ? "Saving recipe…" : "Opening recipe…")
        case .saved:
            Image(systemName: "checkmark.circle.fill").font(.largeTitle).foregroundStyle(HomeyTheme.success).accessibilityHidden(true)
            Text("Recipe Saved").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            if model.pageTotal > 1 || model.skippedPageCount > 0 {
                Text("\(model.savedPageCount) saved · \(model.skippedPageCount) skipped").font(.subheadline).foregroundStyle(HomeyTheme.textSecondary)
            }
            scanButton
            Button("Finish", action: finish).buttonStyle(.bordered).controlSize(.large)
        case .failure:
            Image(systemName: "exclamationmark.circle").font(.largeTitle).foregroundStyle(HomeyTheme.primary).accessibilityHidden(true)
            Text(model.errorMessage ?? "This recipe could not be completed.").font(.headline)
            if showsCameraSettings, let url = URL(string: UIApplication.openSettingsURLString) {
                Button("Open Settings") { openURL(url) }.buttonStyle(.bordered)
            }
            if model.isBusy { ProgressView("Finishing cancellation…") }
            if let retry = model.retry {
                Button(retryTitle(retry)) { model.retryFailure() }.buttonStyle(.borderedProminent).disabled(model.isBusy)
                if case .extraction = retry {
                    Text("A new extraction attempt may incur another AI request.").font(.caption).foregroundStyle(HomeyTheme.textSecondary)
                }
            }
            if model.canSkipPage { skipButton }
            if !model.hasPendingPages {
                Button("Scan Again", action: openCamera).buttonStyle(.bordered).disabled(!model.canScan)
                PhotosPicker(selection: $photo, matching: .images) { Label("Choose Page Photo", systemImage: "photo") }
                    .buttonStyle(.bordered).disabled(!model.canScan || importing)
            }
            if importing { ProgressView("Preparing photo…") }
            Button("Cancel", action: finish).disabled(model.isBusy)
        case .finished: EmptyView()
        }
    }
    private var skipButton: some View {
        Button("Skip Page") { confirmingSkip = true }.buttonStyle(.bordered).disabled(!model.canSkipPage)
    }
    private var scanButton: some View {
        Button("Scan Recipe", action: openCamera)
            .buttonStyle(.borderedProminent).controlSize(.large)
            .disabled(!model.canScan || !model.bookIsValid || importing)
    }
    private func processing(_ stage: CookbookScannerModel.Stage) -> some View {
        VStack(spacing: 24) {
            if model.pageTotal > 1 {
                Text("Page \(model.pageNumber) of \(model.pageTotal)").font(.subheadline).foregroundStyle(HomeyTheme.textSecondary)
            }
            Image(systemName: stage == .text ? "doc.text.viewfinder" : stage == .database ? "books.vertical" : "sparkles")
                .font(.largeTitle).foregroundStyle(HomeyTheme.primary).accessibilityHidden(true)
            Text(stage.rawValue).font(.title.bold()).accessibilityAddTraits(.isHeader)
            ProgressView().controlSize(.large).accessibilityLabel(stage.rawValue)
            HStack(spacing: 24) {
                ForEach(CookbookScannerModel.Stage.allCases, id: \.self) { item in
                    Image(systemName: model.completed.contains(item) ? "checkmark.circle.fill" : item == stage ? "circle.inset.filled" : "circle")
                        .foregroundStyle(model.completed.contains(item) ? HomeyTheme.success : HomeyTheme.primary)
                        .accessibilityLabel(item.rawValue + (model.completed.contains(item) ? ", completed" : item == stage ? ", in progress" : ", pending"))
                }
            }
            Button("Cancel") { model.cancelProcessing() }.frame(minHeight: 44)
        }.padding(.vertical, 48).frame(maxWidth: .infinity).scannerCard()
    }
    private func retryTitle(_ retry: CookbookScannerModel.Retry) -> String {
        switch retry { case .text: "Retry Scan"; case .database: "Retry Database Check"; case .extraction: "Retry Extraction" }
    }
    private func openCamera() {
        guard model.beginCapture() else { return }
        showsCameraSettings = false; pendingCapture = nil
        cameraID = model.activeRecipeID
        let id = cameraID
        guard VNDocumentCameraViewController.isSupported else {
            model.captureFailed("Document scanning is unavailable. Choose a page photo instead."); return
        }
        Task {
            let permitted: Bool
            let status = AVCaptureDevice.authorizationStatus(for: .video)
            switch status {
            case .authorized: permitted = true
            case .notDetermined: permitted = await AVCaptureDevice.requestAccess(for: .video)
            case .denied, .restricted: permitted = false
            @unknown default: permitted = false
            }
            guard !Task.isCancelled, model.activeRecipeID == id, model.phase == .camera else { return }
            if permitted { camera = true }
            else {
                showsCameraSettings = status != .restricted
                model.captureFailed(status == .restricted ? "Camera access is restricted. Choose a page photo instead." : "Allow camera access in Settings, or choose a page photo.")
            }
        }
    }
    private func captureDismissed() {
        cameraID = nil
        guard let captured = pendingCapture else {
            if model.phase == .camera { model.cameraCancelled() }
            return
        }
        pendingCapture = nil
        guard model.activeRecipeID == captured.id, model.phase == .camera else { return }
        model.captured(captured.scan)
    }
    private func importPhoto() async {
        guard let photo, model.beginCapture() else { return }
        let id = model.activeRecipeID
        importing = true; defer { importing = false; self.photo = nil }
        do {
            guard let file = try await photo.loadTransferable(type: CookbookPickedFile.self) else { throw CookbookError.imageTooLarge }
            let image = try await Task.detached(priority: .userInitiated) { try CookbookImageProcessing.prepare(file: file.url) }.value
            try Task.checkCancellation()
            guard model.activeRecipeID == id, model.phase == .camera else { return }
            model.captured(image)
        } catch { model.captureFailed("This photo could not be prepared. Choose a smaller, clear recipe page.") }
    }
    private func finish() {
        if model.hasUnprocessedPages { confirmingDiscard = true; return }
        completeFinish(discardPending: false)
    }
    private func completeFinish(discardPending: Bool) {
        if let changes = model.finish(discardPending: discardPending) { onFinish(changes); dismiss() }
        else if model.phase == .finished { dismiss() }
    }
    private func invalidateAndDismiss() { pendingCapture = nil; cameraID = nil; camera = false; model.invalidateScope(); dismiss() }
}

private extension View {
    func scannerCard() -> some View {
        padding(22).background(HomeyTheme.surfacePrimary, in: RoundedRectangle(cornerRadius: HomeyRadius.card))
            .overlay { RoundedRectangle(cornerRadius: HomeyRadius.card).stroke(HomeyTheme.borderSubtle) }
    }
}
