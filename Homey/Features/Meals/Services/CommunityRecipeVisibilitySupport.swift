import Foundation

@MainActor extension CommunityRecipeVisibilityModel {
    func configure(context: RecipeSaveContext?) {
        guard CommunityVisibilityRouting.isEnabled, let context, context.isCurrent() else { invalidate(); return }
        configure(scope: context.scope,
            service: HomeyRecipeV2Service(transport: SupabaseRecipeV2Transport(client: SupabaseManager.shared.client,
                isContextCurrent: context.isCurrent), capability: RecipeV2Capability.hosted, isContextCurrent: context.isCurrent),
            validate: context.validate)
    }
    func matches(_ context: RecipeSaveContext?) -> Bool {
        guard let context, context.isCurrent() else { return false }
        return matches(userID: context.scope.userID, homeID: context.scope.homeID, generation: context.scope.generation)
    }
}
