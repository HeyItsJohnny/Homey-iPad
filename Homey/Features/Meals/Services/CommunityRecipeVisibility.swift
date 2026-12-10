import Combine
import Foundation

/// Community discovery and creator visibility use the deployed V2 backend.
enum CommunityVisibilityRouting {
    static var isEnabled: Bool { (RecipeV2Capability.hosted != .unavailable) }
    static func requireDiscoveryCapability() throws {
        if !isEnabled { throw RecipeV2ClientError.unavailable }
    }
    static let invalidated = Notification.Name("HomeyCommunityRecipeVisibilityInvalidated")
    static let changed = Notification.Name("HomeyCommunityRecipeVisibilityChanged")
}

/// Holds only the authenticated creator's minimal management metadata, never hidden content.
@MainActor final class CommunityRecipeVisibilityModel: ObservableObject {
    @Published private(set) var items: [CommunityRecipeManagementItem] = []
    @Published private(set) var isLoading = false
    @Published private(set) var hasLoaded = false
    @Published private(set) var busyID: UUID?
    @Published var feedback: String?
    @Published private(set) var errorMessage: String?
    struct HideConfirmation: Identifiable {
        let id: UUID
        let creatorID: UUID
        let scope: RecipeSaveScope
    }
    @Published private(set) var pendingHide: HideConfirmation?
    private var scope: RecipeSaveScope?
    private var service: HomeyRecipeV2Service?
    private var validate: (@MainActor () async throws -> Void)?
    private var generation = UUID()
    private var loadGeneration = UUID()

    func configure(scope: RecipeSaveScope, service: HomeyRecipeV2Service,
                   validate: @escaping @MainActor () async throws -> Void) {
        if self.scope != scope { invalidate() }
        self.scope = scope; self.service = service; self.validate = validate
    }
    func invalidate() {
        generation = UUID(); loadGeneration = UUID()
        scope = nil; service = nil; validate = nil
        items = []; isLoading = false; hasLoaded = false; busyID = nil; feedback = nil; errorMessage = nil; pendingHide = nil
    }
    func matches(userID: UUID?, homeID: UUID, generation: String) -> Bool {
        scope?.userID == userID && scope?.homeID == homeID && scope?.generation == generation
    }
    func canHide(creatorID: UUID?) -> Bool {
        guard let scope else { return false }
        return creatorID == scope.userID && busyID == nil
    }
    func canShow(_ item: CommunityRecipeManagementItem) -> Bool {
        scope != nil && !isLoading && busyID == nil && item.status == "active" && !item.displayOnCommunity &&
            items.contains { $0.globalRecipeID == item.globalRecipeID && $0.status == "active" && !$0.displayOnCommunity }
    }
    func load() async {
        guard let service, let validate, scope != nil, busyID == nil, !isLoading else { return }
        let token = generation, loadToken = UUID(); loadGeneration = loadToken
        isLoading = true; errorMessage = nil
        defer { if generation == token && loadGeneration == loadToken { isLoading = false } }
        do {
            try await validate(); try Task.checkCancellation()
            guard generation == token else { return }
            let result = try await service.management()
            try await validate(); try Task.checkCancellation()
            guard generation == token && loadGeneration == loadToken else { return }
            guard result.count <= 100, Set(result.map(\.globalRecipeID)).count == result.count else {
                throw RecipeV2ClientError.invalidRecipe
            }
            items = result; hasLoaded = true
        } catch {
            guard generation == token && loadGeneration == loadToken else { return }
            if case RecipeSaveOwnerError.scopeChanged = error { invalidate(); return }
            // Never keep another session's data or offer restoration from failed refresh evidence.
            items = []; hasLoaded = false
            if !(error is CancellationError) { errorMessage = "Your Community recipes couldn’t be refreshed. Please retry." }
        }
    }
    func requestHide(id: UUID, creatorID: UUID?) {
        guard canHide(creatorID: creatorID), let creatorID, let scope else { return }
        pendingHide = .init(id: id, creatorID: creatorID, scope: scope)
    }
    func cancelHide() { pendingHide = nil }
    func takeHideConfirmation() -> HideConfirmation? {
        let confirmation = pendingHide; pendingHide = nil
        return confirmation
    }
    @discardableResult func confirmHide() async -> Bool {
        guard let confirmation = takeHideConfirmation() else { return false }
        return await confirmHide(confirmation)
    }
    @discardableResult func confirmHide(_ confirmation: HideConfirmation) async -> Bool {
        guard confirmation.scope == scope else { return false }
        pendingHide = nil
        return await hide(id: confirmation.id, creatorID: confirmation.creatorID)
    }
    @discardableResult func hide(id: UUID, creatorID: UUID?) async -> Bool {
        guard canHide(creatorID: creatorID) else { return false }
        return await change(id: id, visible: false)
    }
    @discardableResult func show(_ item: CommunityRecipeManagementItem) async -> Bool {
        guard canShow(item) else { return false }
        return await change(id: item.globalRecipeID, visible: true)
    }
    @discardableResult func show(_ item: CommunityRecipeManagementItem, expectedScope: RecipeSaveScope) async -> Bool {
        guard expectedScope == scope else { return false }
        return await show(item)
    }
    private func change(id: UUID, visible: Bool) async -> Bool {
        guard let service, let validate, let scope, busyID == nil else { return false }
        let token = generation
        busyID = id; feedback = nil; errorMessage = nil
        loadGeneration = UUID(); isLoading = false // Discard a pre-mutation management response.
        do {
            try await validate(); try Task.checkCancellation()
            guard generation == token else { return false }
            let result = try await service.setVisibility(.init(globalRecipeID: id, displayOnCommunity: visible))
            try await validate(); try Task.checkCancellation()
            guard generation == token else { return false }
            guard result.globalRecipeID == id, result.displayOnCommunity == visible,
                  !visible || result.status == "active" else { throw RecipeV2ClientError.invalidRecipe }
            busyID = nil
            NotificationCenter.default.post(name: CommunityVisibilityRouting.changed, object: nil,
                userInfo: ["recipeID": id, "userID": scope.userID, "homeID": scope.homeID, "visible": visible])
            feedback = visible ? "Shown on Community." : "Hidden from Community. Existing Home copies are unchanged."
            await load()
            return generation == token
        } catch {
            guard generation == token else { return false }
            if case RecipeSaveOwnerError.scopeChanged = error { invalidate(); return false }
            busyID = nil
            if !(error is CancellationError) {
                feedback = "The visibility change couldn’t be confirmed. Refresh before trying again."
            }
            NotificationCenter.default.post(name: CommunityVisibilityRouting.invalidated, object: nil,
                userInfo: ["recipeID": id, "userID": scope.userID, "homeID": scope.homeID])
            await load() // Reconcile uncertain outcomes; never fall back to DELETE.
            return false
        }
    }
}

/// Modern details render only validated public reads, never the presentation card.
@MainActor final class CommunityRecipeAccess: ObservableObject {
    @Published private(set) var detail: GlobalMealDetail?
    @Published private(set) var loading = false
    private var generation = UUID()
    func invalidate() { generation = UUID(); detail = nil; loading = false }
    func refresh(id: UUID, load: () async throws -> GlobalMealDetail, validate: () async throws -> Void) async {
        guard !loading else { return }
        let token = UUID(); generation = token; detail = nil; loading = true
        defer { if generation == token { loading = false } }
        do {
            try await validate(); try Task.checkCancellation()
            guard generation == token else { return }
            let result = try await load()
            try await validate(); try Task.checkCancellation()
            guard generation == token, result.meal.id == id, result.meal.status == "active",
                  result.meal.displayOnCommunity == true else { return }
            detail = result
        } catch { /* Remain unavailable after failed, unauthorized or stale reads. */ }
    }
}
