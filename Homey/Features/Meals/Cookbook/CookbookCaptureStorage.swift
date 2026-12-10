import Foundation

nonisolated struct CookbookStoredPage: Identifiable, Sendable {
    let id: UUID
    let file: URL
}

nonisolated enum CookbookCaptureError: LocalizedError, Sendable {
    case resourceLimit, preparationFailed
    var errorDescription: String? {
        switch self {
        case .resourceLimit: "This capture exceeds safe resources (up to 40 pages and 96 MB per capture). No pages were imported. Scan a smaller set; there is no limit on recipes across captures."
        case .preparationFailed: "One or more pages could not be prepared. No pages were imported. Scan again or choose a clear page photo."
        }
    }
}

/// One preparer writes before seal/handoff; afterwards the scanner's MainActor owns cleanup.
/// Only file URLs/UUIDs are retained for pending pages, never original images or thumbnails.
nonisolated final class CookbookCapturedPages: @unchecked Sendable {
    static let maximumPages = 40
    static let maximumBytes = 96 * 1024 * 1024
    private(set) var pages: [CookbookStoredPage] = []
    private(set) var byteCount = 0
    private let byteLimit: Int
    private let pageLimit: Int
    private let directory: URL
    private var sealed = false
    init(byteLimit: Int = CookbookCapturedPages.maximumBytes, pageLimit: Int = CookbookCapturedPages.maximumPages) throws {
        self.byteLimit = byteLimit; self.pageLimit = pageLimit
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("homey-cookbook-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        do {
            var url = directory; var values = URLResourceValues(); values.isExcludedFromBackup = true
            try url.setResourceValues(values)
        } catch { try? FileManager.default.removeItem(at: directory); throw error }
    }
    func append(_ image: CookbookImage) throws {
        try Task.checkCancellation()
        guard !sealed, pages.count < pageLimit, !image.data.isEmpty, image.data.count <= 2_400_000,
              image.data.count <= byteLimit - byteCount else { throw CookbookCaptureError.resourceLimit }
        let id = UUID(), url = directory.appendingPathComponent(UUID().uuidString + ".jpg")
        do {
            #if os(iOS)
            try image.data.write(to: url, options: [.atomic, .completeFileProtection])
            #else
            try image.data.write(to: url, options: .atomic)
            #endif
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            try Task.checkCancellation()
        } catch { try? FileManager.default.removeItem(at: url); throw error }
        byteCount += image.data.count
        pages.append(.init(id: id, file: url))
    }
    func seal() { sealed = true }
    func remove(_ page: CookbookStoredPage) { try? FileManager.default.removeItem(at: page.file) }
    func discard() { try? FileManager.default.removeItem(at: directory) }
    deinit { discard() }
}

/// The exact-once gate used by the native delegate, independently testable without camera hardware.
nonisolated struct CookbookCaptureState {
    private(set) var preparing = false
    private(set) var finished = false
    mutating func begin() -> Bool {
        guard !preparing, !finished else { return false }; preparing = true; return true
    }
    mutating func finish() -> Bool {
        guard !finished else { return false }; finished = true; return true
    }
}

/// Keeps VisionKit objects on MainActor. Preparation starts only after native camera dismissal.
@MainActor struct CookbookCapturedScan {
    let pageCount: Int
    let prepare: () async throws -> CookbookCapturedPages
}
