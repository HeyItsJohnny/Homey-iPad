import Combine
import Foundation

enum ProfilePhotoAction: Equatable {
    case upload(Data)
    case remove
}

enum ProfilePhotoOutcome: Equatable {
    case succeeded, failed, ignored
}

/// UI operation state only. Storage/profile writes remain in AuthenticationService.
@MainActor
final class ProfilePhotoUpdate: ObservableObject {
    @Published private(set) var isUpdating = false
    @Published private(set) var pendingAction: ProfilePhotoAction?
    private var operationID: UUID?

    func reset() {
        operationID = nil
        isUpdating = false
        pendingAction = nil
    }

    func perform(_ action: ProfilePhotoAction, isCurrent: () -> Bool,
                 save: (ProfilePhotoAction) async -> Bool,
                 refresh: () async -> Void) async -> ProfilePhotoOutcome {
        guard !isUpdating, isCurrent(), !Task.isCancelled else { return .ignored }
        let token = UUID()
        operationID = token
        pendingAction = action
        isUpdating = true
        defer { if operationID == token { isUpdating = false } }
        let saved = await save(action)
        guard operationID == token, isCurrent(), !Task.isCancelled else { return .ignored }
        guard saved else { return .failed }
        await refresh()
        guard operationID == token, isCurrent(), !Task.isCancelled else { return .ignored }
        pendingAction = nil
        return .succeeded
    }
}
