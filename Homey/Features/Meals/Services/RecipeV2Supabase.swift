import Foundation
import Supabase

/// Uses the existing authenticated client. This independent guard prevents even
/// an isolated-test service capability from enabling hosted calls accidentally.
@MainActor struct SupabaseRecipeV2Transport: RecipeV2Transport {
    let client: SupabaseClient
    private let isContextCurrent: @MainActor () -> Bool
    init(client: SupabaseClient, isContextCurrent: @escaping @MainActor () -> Bool = { true }) {
        self.client = client; self.isContextCurrent = isContextCurrent
    }
    func call<P: Encodable, R: Decodable & Sendable>(_ name: String, params: P) async throws -> R {
        guard RecipeV2Capability.hosted != .unavailable else { throw RecipeV2ClientError.unavailable }
        do {
            try Task.checkCancellation()
            guard isContextCurrent() else { throw CancellationError() }
            let session = try await client.auth.session
            guard isContextCurrent() else { throw CancellationError() }
            let user = try await client.auth.user(jwt: session.accessToken)
            guard !session.isExpired, user.id == session.user.id else { throw RecipeV2ClientError.invalidIdentity }
            try Task.checkCancellation()
            guard isContextCurrent() else { throw CancellationError() }
            let result: R = try await client.rpc(name, params: params).execute().value
            try Task.checkCancellation()
            guard isContextCurrent(), client.auth.currentSession?.user.id == user.id else { throw CancellationError() }
            return result
        } catch let error as PostgrestError where error.code == "40001" {
            throw RecipeV2ClientError.revisionOrRequestConflict
        } catch let error as PostgrestError where ["22023", "22003", "22P02", "42501", "28000", "23514", "23505"].contains(error.code ?? "") {
            throw RecipeSaveOwnerError.rejected
        }
    }
}

/// Creates a scoped owner for the deployed V2 backend.
@MainActor enum RecipeSaveOwnerFactory {
    static func hosted(context: RecipeSaveContext, mealID: UUID? = nil, revision: Int64? = nil) -> HomeyRecipeSaveCoordinator? {
        guard (RecipeV2Capability.hosted != .unavailable) else { return nil }
        return HomeyRecipeSaveCoordinator(scope: context.scope, mealID: mealID, revision: revision,
            service: HomeyRecipeV2Service(transport: SupabaseRecipeV2Transport(client: SupabaseManager.shared.client, isContextCurrent: context.isCurrent),
                capability: RecipeV2Capability.hosted, isContextCurrent: context.isCurrent),
            validateContext: context.validate)
    }
}
