import Foundation

/// Owns the retained copy RPC and any later photo intent independently. A failed
/// attachment can be retried without copying the recipe or flattening its amounts.
@MainActor final class RecipeCommunityCopyCoordinator {
    let scope: RecipeSaveScope
    private let validate: () async throws -> Void
    private let copy: () async throws -> (UUID, Bool)
    private let load: (UUID) async throws -> MealEditorDraft
    private let makeOwner: (UUID, Int64?) throws -> HomeyRecipeSaveCoordinator
    private let upload: (RecipeSavePhoto, UUID) async throws -> String
    private var copied: (UUID, Bool)?
    private var owner: HomeyRecipeSaveCoordinator?
    private var busy = false
    private var active = true

    init(scope: RecipeSaveScope, validate: @escaping () async throws -> Void,
         copy: @escaping () async throws -> (UUID, Bool), load: @escaping (UUID) async throws -> MealEditorDraft,
         makeOwner: @escaping (UUID, Int64?) throws -> HomeyRecipeSaveCoordinator,
         upload: @escaping (RecipeSavePhoto, UUID) async throws -> String) {
        self.scope = scope; self.validate = validate; self.copy = copy; self.load = load
        self.makeOwner = makeOwner; self.upload = upload
    }
    func invalidate() { active = false; owner?.invalidate() }
    private func check() async throws {
        try Task.checkCancellation()
        guard active else { throw RecipeSaveOwnerError.scopeChanged }
        try await validate()
        try Task.checkCancellation()
        guard active else { throw RecipeSaveOwnerError.scopeChanged }
    }
    func add(imageURL: String?) async throws -> GlobalMealAddResult {
        guard !busy else { throw RecipeSaveOwnerError.busy }
        busy = true; defer { busy = false }
        try await check()
        if copied == nil {
            let result = try await copy()
            try await check()
            copied = result
        }
        guard let (mealID, existed) = copied else { throw RecipeSaveOwnerError.invalidResponse }
        guard let imageURL, !imageURL.isEmpty else {
            return existed ? .alreadyExists(homeMealId: mealID) : .added(homeMealId: mealID)
        }
        do {
            let draft = try await load(mealID)
            try await check()
            // A retry may find a committed photo even when its earlier reply was lost.
            // If an owner has an unresolved write, reconcile that exact request first.
            if owner == nil, draft.primaryPhotoPath?.isEmpty == false {
                return existed ? .alreadyExists(homeMealId: mealID) : .added(homeMealId: mealID)
            }
            if owner == nil { owner = try makeOwner(mealID, draft.revision) }
            guard let owner else { throw RecipeSaveOwnerError.ownerRequired }
            _ = try await owner.save(draft, destination: .home, initialPhotoPath: draft.primaryPhotoPath,
                photo: .remote(imageURL), upload: upload)
            try await check()
            return existed ? .alreadyExists(homeMealId: mealID) : .added(homeMealId: mealID)
        } catch {
            try await check()
            if case RecipeSaveOwnerError.scopeChanged = error { throw error }
            return .addedPhotoCopyFailed(homeMealId: mealID)
        }
    }
}
