import Foundation
import Auth

/// Captured by a UI owner before asynchronous work. Equality of IDs alone cannot
/// detect switching away and back or signing back into the same account.
@MainActor struct RecipeSaveContext {
    let scope: RecipeSaveScope
    let isCurrent: @MainActor () -> Bool
    let validate: @MainActor () async throws -> Void

    init(scope: RecipeSaveScope, isCurrent: @escaping @MainActor () -> Bool, validate: @escaping @MainActor () async throws -> Void) {
        self.scope = scope; self.isCurrent = isCurrent; self.validate = validate
    }

    init(authentication: AuthenticationService, homes: HomeService, homeID: UUID) throws {
        guard let userID = authentication.currentUser?.id else { throw RecipeSaveOwnerError.scopeChanged }
        let authGeneration = authentication.recipeSaveGeneration, homeGeneration = homes.recipeSaveGeneration
        scope = .init(userID: userID, homeID: homeID, generation: "\(authGeneration):\(homeGeneration)")
        let current: @MainActor () -> Bool = { [weak authentication, weak homes] in
            guard let authentication, let homes else { return false }
            return authentication.authenticationState == .authenticated &&
                authentication.currentUser?.id == userID && authentication.session?.user.id == userID &&
                authentication.session?.isExpired == false && authentication.recipeSaveGeneration == authGeneration &&
                homes.selectedHomeID == homeID && homes.recipeSaveGeneration == homeGeneration &&
                homes.selectedHomeRole(currentUserID: userID) != nil
        }
        isCurrent = current
        validate = {
            try Task.checkCancellation()
            guard current() else { throw RecipeSaveOwnerError.scopeChanged }
            // The coordinator is only constructed for modern routing. The SDK and
            // SQL independently validate the session and locked Home membership.
        }
    }
}
