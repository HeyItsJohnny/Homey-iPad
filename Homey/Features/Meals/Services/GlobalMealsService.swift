import Foundation
import PostgREST
import Supabase

protocol GlobalMealsServicing: AnyObject {
    func fetchTrending(limit: Int) async throws -> [GlobalMeal]
    func fetchMeals(page: Int, pageSize: Int, filters: GlobalMealsFilters, selectedMealType: MealType?, searchText: String) async throws -> [GlobalMeal]
    func fetchGlobalMeal(globalMealId: UUID) async throws -> GlobalMeal
    func fetchDetail(globalMealId: UUID) async throws -> GlobalMealDetail
    func fetchExistingHomeMeal(homeId: UUID, globalMealId: UUID) async throws -> Meal?
    func fetchExistingHomeMeals(homeId: UUID) async throws -> [Meal]
    func addGlobalMealToHome(globalMeal: GlobalMeal, homeId: UUID, context: RecipeSaveContext?) async throws -> GlobalMealAddResult

}

@MainActor final class GlobalMealsService: GlobalMealsServicing {
    private let client = SupabaseManager.shared.client
    private let mealService: MealServicing
    private var modernCopies: [UUID: RecipeCommunityCopyCoordinator] = [:]
    init(mealService: MealServicing? = nil) { self.mealService = mealService ?? MealService() }

    func fetchTrending(limit: Int = 10) async throws -> [GlobalMeal] {
        try CommunityVisibilityRouting.requireDiscoveryCapability()
        do {
            try await requireAuthenticatedSession()
            let meals: [GlobalMeal] = try await publicRecipesQuery()
                .order("save_count", ascending: false)
                .order("updated_at", ascending: false)
                .limit(limit)
                .execute()
                .value

            return meals.filter { isEligibleForDiscovery($0) }
        } catch {

            throw MealServiceError.loadMealsFailed
        }
    }

    func fetchMeals(
        page: Int,
        pageSize: Int,
        filters: GlobalMealsFilters,
        selectedMealType: MealType?,
        searchText: String
    ) async throws -> [GlobalMeal] {
        try CommunityVisibilityRouting.requireDiscoveryCapability()
        do {
            try await requireAuthenticatedSession()
            let normalizedSearch = searchText.normalizedGlobalMealSearch
            let requestedMatchOffset = max(0, page) * pageSize
            let rawPageSize = max(pageSize, 30)
            var rawPage = 0
            var skippedMatches = 0
            var matchingMeals: [GlobalMeal] = []
            var rowsScanned = 0
            var shouldContinue = true

            while shouldContinue && matchingMeals.count < pageSize {
                let lowerBound = rawPage * rawPageSize
                let upperBound = lowerBound + rawPageSize - 1
                let meals: [GlobalMeal] = try await publicRecipesQuery()
                    .order(filters.sort.orderColumn, ascending: filters.sort.isAscending)
                    .order("updated_at", ascending: false)
                    .range(from: lowerBound, to: upperBound)
                    .execute()
                    .value

                rowsScanned += meals.count
                shouldContinue = meals.count == rawPageSize

                for meal in meals where isEligibleForDiscovery(meal) && meal.matchesExploreFilters(filters)
                    && meal.matchesSelectedMealType(selectedMealType)
                    && meal.matchesExploreSearch(normalizedSearch) {
                    if skippedMatches < requestedMatchOffset {
                        skippedMatches += 1
                    } else if matchingMeals.count < pageSize {
                        matchingMeals.append(meal)
                    }
                }

                rawPage += 1
            }

            return matchingMeals
        } catch {

            throw MealServiceError.loadMealsFailed
        }
    }

    func fetchGlobalMeal(globalMealId: UUID) async throws -> GlobalMeal {
        try CommunityVisibilityRouting.requireDiscoveryCapability()
        do {
            try await requireAuthenticatedSession()
            let meal: GlobalMeal = try await publicRecipesQuery()
                .eq("id", value: globalMealId.uuidString)
                .single()
                .execute()
                .value

            guard meal.id == globalMealId, isEligibleForDiscovery(meal) else { throw MealServiceError.loadRecipeFailed }

            return meal
        } catch {

            throw MealServiceError.loadRecipeFailed
        }
    }

    func fetchDetail(globalMealId: UUID) async throws -> GlobalMealDetail {
        try CommunityVisibilityRouting.requireDiscoveryCapability()
        do {
            try await requireAuthenticatedSession()
            let meal: GlobalMeal = try await publicRecipesQuery()
                .eq("id", value: globalMealId.uuidString)
                .single()
                .execute()
                .value

            guard meal.id == globalMealId, isEligibleForDiscovery(meal) else { throw MealServiceError.loadRecipeFailed }

            return GlobalMealDetail(
                meal: meal,
                recipe: meal,
                ingredients: meal.ingredients.sorted { $0.sortOrder < $1.sortOrder },
                steps: meal.steps.sorted { $0.sortOrder < $1.sortOrder }
            )
        } catch {

            throw MealServiceError.loadRecipeFailed
        }
    }

    func fetchExistingHomeMeal(homeId: UUID, globalMealId: UUID) async throws -> Meal? {
        do {
            try await requireAuthenticatedSession()
            let meals: [Meal] = try await client
                .from("meals")
                .select()
                .eq("home_id", value: homeId.uuidString)
                .eq("origin_global_recipe_id", value: globalMealId.uuidString)
                .limit(1)
                .execute()
                .value
            return meals.first
        } catch {

            throw MealServiceError.loadMealFailed
        }
    }

    func fetchExistingHomeMeals(homeId: UUID) async throws -> [Meal] {
        do {
            try await requireAuthenticatedSession()
            return try await client
                .from("meals")
                .select()
                .eq("home_id", value: homeId.uuidString)
                .execute()
                .value
        } catch {

            throw MealServiceError.loadMealsFailed
        }
    }

    func addGlobalMealToHome(globalMeal: GlobalMeal, homeId: UUID, context: RecipeSaveContext?) async throws -> GlobalMealAddResult {
        guard let context else { throw RecipeSaveOwnerError.ownerRequired }
        guard (RecipeV2Capability.hosted != .unavailable) else { throw RecipeV2ClientError.unavailable }
        guard context.scope.homeID == homeId else { throw RecipeSaveOwnerError.scopeChanged }
        for (id, copy) in modernCopies where copy.scope != context.scope {
            copy.invalidate(); modernCopies[id] = nil
        }
        if modernCopies[globalMeal.id] == nil {
            modernCopies[globalMeal.id] = RecipeCommunityCopyCoordinator(scope: context.scope, validate: context.validate,
                copy: { [weak self] in
                    guard let self else { throw RecipeSaveOwnerError.scopeChanged }
                    if let existing = try await self.fetchExistingHomeMeal(homeId: homeId, globalMealId: globalMeal.id) { return (existing.id, true) }
                    try await context.validate()
                    let id: UUID = try await self.client.rpc("add_global_meal_to_home", params: AddGlobalMealToHomeRPCParameters(
                        requestedGlobalMealId: globalMeal.id, requestedHomeId: homeId)).execute().value
                    return (id, false)
                }, load: { [mealService] id in
                    let meal = try await mealService.fetchMeal(id: id)
                    guard meal.homeId == homeId else { throw RecipeSaveOwnerError.scopeChanged }
                    let detail = try await mealService.fetchRecipe(mealId: id)
                    return MealEditorDraft(meal: meal, details: detail)
                }, makeOwner: { id, revision in
                    guard let owner = RecipeSaveOwnerFactory.hosted(context: context, mealID: id, revision: revision) else { throw RecipeV2ClientError.unavailable }
                    return owner
                }, upload: { [weak self] photo, id in
                    guard let self else { throw RecipeSaveOwnerError.scopeChanged }
                    guard case .remote(let url) = photo else { throw MealServiceError.invalidPhotoData }
                    let data = try await self.downloadGlobalMealImage(urlString: url)
                    try await context.validate()
                    return try await self.mealService.uploadMealPhoto(homeId: homeId, mealId: id, imageData: data, fileExtension: "jpg", validate: context.validate).path
                })
        }
        guard let copy = modernCopies[globalMeal.id] else { throw RecipeSaveOwnerError.invalidResponse }
        return try await copy.add(imageURL: globalMeal.imageURL)
    }

    private func downloadGlobalMealImage(urlString: String) async throws -> Data {
        guard let url = URL(string: urlString) else { throw MealServiceError.invalidPhotoData }
        return try await RecipePhotoDownload.jpeg(from: url)
    }

    private func publicRecipesQuery() throws -> PostgrestFilterBuilder {
        try CommunityVisibilityRouting.requireDiscoveryCapability()
        var query = client.from("global_recipes").select().eq("status", value: "active")
         query = query.eq("display_on_community", value: true)
        return query
    }

    private func isEligibleForDiscovery(_ meal: GlobalMeal) -> Bool {
        meal.isCommunityVisible && (meal.displayOnCommunity == true)
    }

    private func requireAuthenticatedSession() async throws {
        _ = try await client.auth.session
    }

}

private struct AddGlobalMealToHomeRPCParameters: Encodable {
    let requestedGlobalMealId: UUID
    let requestedHomeId: UUID

    enum CodingKeys: String, CodingKey {
        case requestedGlobalMealId = "requested_global_meal_id"
        case requestedHomeId = "requested_home_id"
    }
}

private extension String {
    var normalizedGlobalMealSearch: String {
        trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

extension Meal {
    var globalOriginIdForExplore: UUID? {
        originGlobalRecipeId
    }
}
