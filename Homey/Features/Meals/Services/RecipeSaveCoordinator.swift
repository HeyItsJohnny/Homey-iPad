import Foundation

struct RecipeSaveScope: Equatable {
    let userID, homeID: UUID
    let generation: String
}
enum RecipeSavePhoto: Equatable { case data(Data), remote(String) }
enum RecipeSaveStage { case home, photo, community }
enum RecipeSaveOwnerError: Error, LocalizedError {
    case scopeChanged, busy, reloadRequired, rejected, invalidResponse, ownerRequired
    var errorDescription: String? {
        switch self {
        case .scopeChanged: "Your Home or account changed. Reopen this recipe before saving."
        case .busy: "This recipe is already saving."
        case .reloadRequired: "This recipe changed. Reload and review it before saving again."
        case .rejected: "The recipe was not accepted. Review its fields and permissions before retrying."
        case .invalidResponse: "The save could not be confirmed. Retry this same save to reconcile it."
        case .ownerRequired: "This save needs a scoped recipe save session."
        }
    }
}
struct RecipeSaveOutcome {
    let home: SaveHomeRecipeV2Result?
    let community: SaveCommunityRecipeV2Result?
}

/// One instance per reviewed recipe/candidate, owned by the editor or copy flow.
/// Pending requests outlive an uncertain response, never the owning Home/account.
@MainActor final class HomeyRecipeSaveCoordinator {
    let scope: RecipeSaveScope
    let mealID: UUID
    private let service: HomeyRecipeV2Service
    private let preservesExistingOrigin: Bool
    private let validateContext: () async throws -> Void
    private var revision: Int64?
    private var pendingHome: SaveHomeRecipeV2Request?
    private var pendingCommunity: SaveCommunityRecipeV2Request?
    private var homeIntent: Data?
    private var communityIntent: Data?
    private var photoIntent: RecipeSavePhoto?
    private var uploadedPhotoPath: String?
    private var active = true
    private var conflicted = false
    private var busy = false
    private(set) var confirmedHome: SaveHomeRecipeV2Result?
    private(set) var confirmedCommunity: SaveCommunityRecipeV2Result?
    private(set) var stage: RecipeSaveStage = .home
    var requiresReload: Bool { conflicted }
    var hasPendingWrite: Bool { pendingHome != nil || pendingCommunity != nil }
    var currentRevision: Int64? { revision }
    var attachedPhotoPath: String? { uploadedPhotoPath }
    var hasPendingHomeWrite: Bool { pendingHome != nil }
    var hasPendingCommunityWrite: Bool { pendingCommunity != nil }
    func validateScope() async throws { try await validate() }

    init(scope: RecipeSaveScope, mealID: UUID? = nil, revision: Int64? = nil,
         service: HomeyRecipeV2Service, validateContext: @escaping () async throws -> Void) {
        self.scope = scope; self.mealID = mealID ?? UUID()
        self.preservesExistingOrigin = mealID != nil
        self.revision = mealID == nil ? 0 : revision
        self.service = service; self.validateContext = validateContext
    }
    func invalidate() { active = false }
    private func validate() async throws {
        try Task.checkCancellation()
        guard active else { throw RecipeSaveOwnerError.scopeChanged }
        try await validateContext()
        guard active else { throw RecipeSaveOwnerError.scopeChanged }
        try Task.checkCancellation()
    }
    private func bytes<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
        return try encoder.encode(value)
    }
    private func classify(_ error: Error) {
        if case RecipeV2ClientError.revisionOrRequestConflict = error { conflicted = true }
    }
    private func isDefiniteRejection(_ error: Error) -> Bool {
        if case RecipeSaveOwnerError.rejected = error { return true }
        return false
    }

    func save(_ draft: MealEditorDraft, destination: RecipeSaveDestination,
              contributionAcknowledged: Bool = false, displayOnCommunity: Bool = true,
              initialPhotoPath: String? = nil, newOriginSelection: Bool = false, photo: RecipeSavePhoto? = nil,
              upload: ((RecipeSavePhoto, UUID) async throws -> String)? = nil) async throws -> RecipeSaveOutcome {
        guard !busy else { throw RecipeSaveOwnerError.busy }
        guard !conflicted else { throw RecipeSaveOwnerError.reloadRequired }
        busy = true; defer { busy = false }
        try await validate()
        if destination != .community {
            if photo == nil { photoIntent = nil; uploadedPhotoPath = nil }
            stage = .home
            try await saveHome(draft, photoPath: uploadedPhotoPath ?? initialPhotoPath, newOriginSelection: newOriginSelection)
            if let photo {
                stage = .photo
                if photoIntent != photo || uploadedPhotoPath == nil {
                    guard let upload else { throw RecipeSaveOwnerError.ownerRequired }
                    try await validate()
                    let path = try await upload(photo, mealID)
                    try await validate()
                    photoIntent = photo; uploadedPhotoPath = path
                }
                stage = .home
                try await saveHome(draft, photoPath: uploadedPhotoPath, newOriginSelection: newOriginSelection)
            }
        }
        if destination != .home {
            stage = .community
            guard contributionAcknowledged else { throw RecipeV2ClientError.contributionNotAcknowledged }
            try await contribute(draft, acknowledged: contributionAcknowledged, display: displayOnCommunity)
        }
        return .init(home: confirmedHome, community: confirmedCommunity)
    }
    private func saveHome(_ draft: MealEditorDraft, photoPath: String?, newOriginSelection: Bool) async throws {
        var content = draft
        content.primaryPhotoPath = photoPath
        if preservesExistingOrigin && !newOriginSelection {
            // SQL retains Home lineage when no NEW origin selection is supplied.
            content.originGlobalRecipeID = nil; content.originGlobalRecipeRevision = nil
        }
        let payload = try RecipeV2Payload(draft: content, isDraft: content.isDraft)
        let intent = try bytes(payload)
        // Reconcile the frozen old request first, even if the user edited fields
        // after a timeout. Only a confirmed result permits a new intended write.
        if let pendingHome { try await sendHome(pendingHome) }
        if homeIntent == intent { return }
        guard let revision else { throw RecipeSaveOwnerError.reloadRequired }
        let request = try SaveHomeRecipeV2Request(homeID: scope.homeID, mealID: mealID,
            requestID: UUID(), expectedRevision: revision, recipe: payload)
        pendingHome = request
        try await sendHome(request)
    }
    private func sendHome(_ request: SaveHomeRecipeV2Request) async throws {
        try await validate()
        do {
            let result = try await service.saveHome(request)
            try await validate()
            guard result.mealID == mealID, result.revision > 0,
                  ["created", "updated", "replayed"].contains(result.outcome) else { throw RecipeSaveOwnerError.invalidResponse }
            revision = result.revision; confirmedHome = result
            homeIntent = try bytes(request.recipe); pendingHome = nil
        } catch {
            classify(error)
            if isDefiniteRejection(error) { pendingHome = nil }
            throw error
        }
    }
    private func contribute(_ draft: MealEditorDraft, acknowledged: Bool, display: Bool) async throws {
        let payload = try RecipeV2Payload(draft: draft, community: true)
        let intent = try bytes(payload) + Data([display ? 1 : 0])
        if let pendingCommunity { try await sendCommunity(pendingCommunity) }
        if communityIntent == intent { return }
        // An edited recipe is a new explicit contribution intent. Do not confuse
        // a replay/existing response with a newly published original.
        let desired = try SaveCommunityRecipeV2Request(requestID: UUID(), recipe: payload,
            contributionAcknowledged: acknowledged, displayOnCommunity: display)
        pendingCommunity = desired
        try await sendCommunity(desired)
    }
    private func sendCommunity(_ request: SaveCommunityRecipeV2Request) async throws {
        try await validate()
        do {
            let result = try await service.contribute(request)
            try await validate()
            guard result.revision > 0, ["created", "existing", "replayed"].contains(result.outcome) else { throw RecipeSaveOwnerError.invalidResponse }
            confirmedCommunity = result
            communityIntent = try bytes(request.recipe) + Data([request.displayOnCommunity ? 1 : 0])
            pendingCommunity = nil
        } catch {
            classify(error)
            if isDefiniteRejection(error) { pendingCommunity = nil }
            throw error
        }
    }
}
