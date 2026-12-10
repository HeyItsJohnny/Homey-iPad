import CoreTransferable
import Foundation
import SwiftUI
import UniformTypeIdentifiers
import VisionKit

nonisolated final class CookbookPickedFile: Transferable, Sendable {
    let url: URL
    init(url: URL) { self.url = url }
    deinit { try? FileManager.default.removeItem(at: url) }
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            let size = try received.file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? Int.max
            guard size <= CookbookImageProcessing.maximumInputBytes else { throw CookbookError.imageTooLarge }
            let copy = FileManager.default.temporaryDirectory.appendingPathComponent("homey-cookbook-\(UUID().uuidString).image")
            try FileManager.default.copyItem(at: received.file, to: copy)
            do { try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: copy.path) }
            catch { try? FileManager.default.removeItem(at: copy); throw error }
            return Self(url: copy)
        }
    }
}

/// Native capture owns edge detection, crop, retake and completion. No extra Homey navigation bar.
struct CookbookDocumentCamera: UIViewControllerRepresentable {
    let completion: (Result<CookbookCapturedScan?, Error>) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(completion: completion) }
    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        // Public presentation traits only; VisionKit retains all capture/review/completion controls.
        controller.modalPresentationStyle = .fullScreen
        controller.overrideUserInterfaceStyle = .dark
        controller.delegate = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}
    static func dismantleUIViewController(_ controller: VNDocumentCameraViewController, coordinator: Coordinator) {
        coordinator.cancel(); controller.delegate = nil
    }
    @MainActor final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        private var state = CookbookCaptureState()
        private let completion: (Result<CookbookCapturedScan?, Error>) -> Void
        init(completion: @escaping (Result<CookbookCapturedScan?, Error>) -> Void) { self.completion = completion }
        func cancel() { _ = state.finish() }
        private func finish(_ result: Result<CookbookCapturedScan?, Error>) {
            guard state.finish() else { return }; completion(result)
        }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { finish(.success(nil)) }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) { finish(.failure(CookbookCaptureError.preparationFailed)) }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            guard state.begin() else { return }
            let count = scan.pageCount
            guard count > 0, count <= CookbookCapturedPages.maximumPages else { finish(.failure(CookbookCaptureError.resourceLimit)); return }
            finish(.success(CookbookCapturedScan(pageCount: count, prepare: {
                let pages = try CookbookCapturedPages()
                for index in 0..<count {
                    try Task.checkCancellation()
                    let data = try autoreleasepool {
                        guard let data = scan.imageOfPage(at: index).jpegData(compressionQuality: 0.85),
                              data.count <= CookbookImageProcessing.maximumInputBytes else { throw CookbookCaptureError.preparationFailed }
                        return data
                    }
                    let worker = Task.detached(priority: .userInitiated) {
                        try Task.checkCancellation()
                        let image = try CookbookImageProcessing.prepare(data: data)
                        try Task.checkCancellation()
                        try pages.append(image)
                    }
                    try await withTaskCancellationHandler(operation: { try await worker.value }, onCancel: { worker.cancel() })
                    await Task.yield()
                }
                try Task.checkCancellation()
                return pages
            })))
        }
    }
}
