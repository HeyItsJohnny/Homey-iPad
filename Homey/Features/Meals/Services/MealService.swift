import Combine
import Foundation
import PostgREST
import Supabase

protocol MealServicing: AnyObject {
    func markImportedRecipeSaved(importID: UUID, globalRecipeID: UUID) async throws
    func markImportedRecipeSaved(importID: UUID, globalRecipeID: UUID, validate: @escaping @MainActor () async throws -> Void) async throws
    func uploadMealPhoto(homeId: UUID, mealId: UUID, imageData: Data, fileExtension: String, validate: @escaping @MainActor () async throws -> Void) async throws -> MealPhoto

    func fetchMeals(homeId: UUID) async throws -> [Meal]
    func fetchMeal(id: UUID) async throws -> Meal
    func archiveMeal(id: UUID) async throws
    func deleteMeal(id: UUID) async throws
    func searchMeals(homeId: UUID, query: String) async throws -> [Meal]
    func fetchMeals(homeId: UUID, mealType: MealType) async throws -> [Meal]
    func fetchFavoriteMeals(homeId: UUID) async throws -> [Meal]
    func fetchHouseholdFavorites(homeId: UUID, memberUserIds: Set<UUID>) async throws -> [HouseholdMealFavorite]
    func setFavorite(mealId: UUID, isFavorite: Bool) async throws
    func isFavorite(mealId: UUID) async throws -> Bool
    func fetchCollections(homeId: UUID) async throws -> [MealCollection]
    func createCollection(homeId: UUID, name: String, description: String?, iconName: String?) async throws -> MealCollection
    func updateCollection(id: UUID, name: String?, description: String?, iconName: String?) async throws -> MealCollection
    func deleteCollection(id: UUID) async throws
    func addMeal(mealId: UUID, toCollectionId collectionId: UUID) async throws
    func removeMeal(mealId: UUID, fromCollectionId collectionId: UUID) async throws
    func fetchMeals(collectionId: UUID) async throws -> [Meal]
    func fetchRecipe(mealId: UUID) async throws -> MealRecipeDetails
    func fetchImportedMeal(homeId: UUID, globalRecipeId: UUID) async throws -> Meal?
    func deleteRecipe(mealId: UUID) async throws
    func uploadMealPhoto(homeId: UUID, mealId: UUID, imageData: Data, fileExtension: String) async throws -> MealPhoto
    func deleteMealPhoto(photo: MealPhoto) async throws
    func createSignedMealPhotoURL(path: String) async throws -> URL
    func subscribeToMealChanges(homeId: UUID, onChange: @escaping @MainActor () -> Void) async throws -> MealRealtimeSubscription
}

@MainActor
final class MealService: ObservableObject, MealServicing {
    private let client = SupabaseManager.shared.client
    private let calendarService = CalendarService()
    private let imageBucket = "meal-images"

    func fetchMeals(homeId: UUID) async throws -> [Meal] {
        do {
            try await requireAuthenticatedSession()
            let meals: [Meal] = try await client
                .from("meals")
                .select()
                .eq("home_id", value: homeId.uuidString)
                .eq("is_archived", value: false)
                .order("name", ascending: true)
                .execute()
                .value
            return meals.sortedForMeals()
        } catch {
            if error is CancellationError { throw CancellationError() }
            throw MealLoadFailure.capture(operation: "meals.read", error: error,
                postgrestCode: (error as? PostgrestError)?.code)
        }
    }

    func fetchMeal(id: UUID) async throws -> Meal {
        do {
            try await requireAuthenticatedSession()
            return try await client
                .from("meals")
                .select()
                .eq("id", value: id.uuidString)
                .single()
                .execute()
                .value
        } catch {

            throw MealServiceError.loadMealFailed
        }
    }

    func archiveMeal(id: UUID) async throws {
        do {
            let userId = try await authenticatedUserId()
            try await client
                .from("meals")
                .update(ArchiveMealPayload(updatedBy: userId))
                .eq("id", value: id.uuidString)
                .execute()
        } catch {

            throw MealServiceError.archiveMealFailed
        }
    }

    func deleteMeal(id: UUID) async throws {
        do {
            try await requireAuthenticatedSession()
            let meal = try await fetchMeal(id: id)
            let eventReferences = try await fetchMealEventReferences(mealId: id, homeId: meal.homeId)
            let futureReferences = eventReferences.future
            let pastReferences = eventReferences.past
            let staleDetails = eventReferences.staleDetails

            for reference in futureReferences {
                try await calendarService.deleteEvent(eventId: reference.detail.calendarEventId)
                try await deleteMealEventDetail(calendarEventId: reference.detail.calendarEventId)
            }

            for detail in staleDetails {
                try await deleteMealEventDetail(calendarEventId: detail.calendarEventId)
            }

            guard pastReferences.isEmpty else {
                try await archiveMeal(id: id)
                return
            }

            try await deleteRecipe(mealId: id)
            try await deleteMealFavorites(mealId: id)
            try await deleteMealCollectionItems(mealId: id)
            try await deleteMealPhotoRows(mealId: id)

            try await client
                .from("meals")
                .delete()
                .eq("id", value: id.uuidString)
                .execute()
            // TODO: Enqueue these paths through an authorized backend cleanup workflow
            // after database deletion. Storage objects remain; clients cannot delete them.

        } catch {

            if isMealStillReferencedError(error) {
                throw MealServiceError.mealStillReferencedByPlanner
            }
            if let mealServiceError = error as? MealServiceError {
                throw mealServiceError
            }
            throw MealServiceError.deleteMealFailed
        }
    }

    func clearHomeMeals(homeId: UUID, currentRole: HomeMemberRole?) async throws -> ClearHomeMealsResult {
        guard currentRole == .owner else {
            throw MealServiceError.permissionDenied
        }

        do {
            try await requireAuthenticatedSession()
            let results: [ClearHomeMealsResult] = try await client
                .rpc("clear_home_meals_v2", params: MealHomeIdParameters(homeId: homeId))
                .execute()
                .value
            guard let result = results.first else {
                throw MealServiceError.deleteMealFailed
            }
            return result
        } catch let error as MealServiceError {
            throw error
        } catch {

            throw MealServiceError.deleteMealFailed
        }
    }

    func searchMeals(homeId: UUID, query: String) async throws -> [Meal] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else {
            return try await fetchMeals(homeId: homeId)
        }

        let meals = try await fetchMeals(homeId: homeId)
        return meals.filter { $0.matchesSearch(trimmedQuery) }
    }

    func fetchMeals(homeId: UUID, mealType: MealType) async throws -> [Meal] {
        let meals = try await fetchMeals(homeId: homeId)
        return meals.filter { $0.mealTypes.contains(mealType) }
    }

    func fetchFavoriteMeals(homeId: UUID) async throws -> [Meal] {
        do {
            let userId = try await authenticatedUserId()
            let favorites: [MealFavorite] = try await client
                .from("meal_favorites")
                .select("meal_id, user_id, created_at")
                .eq("user_id", value: userId.uuidString)
                .execute()
                .value
            let favoriteIds = Set(favorites.map(\.mealId))
            guard !favoriteIds.isEmpty else {
                return []
            }
            return try await fetchMeals(homeId: homeId).filter { favoriteIds.contains($0.id) }
        } catch let error as MealServiceError {
            throw error
        } catch {

            throw MealServiceError.loadFavoritesFailed
        }
    }

    func fetchHouseholdFavorites(homeId: UUID, memberUserIds: Set<UUID>) async throws -> [HouseholdMealFavorite] {
        do {
            try await requireAuthenticatedSession()
            guard !memberUserIds.isEmpty else { return [] }

            let meals = try await fetchMeals(homeId: homeId)
            let homeMealIds = Set(meals.map(\.id))
            guard !homeMealIds.isEmpty else { return [] }

            let favorites: [HouseholdMealFavorite] = try await client
                .from("meal_favorites")
                .select("meal_id, user_id, created_at")
                .execute()
                .value

            let scopedFavorites = favorites.filter { favorite in
                homeMealIds.contains(favorite.mealId) && memberUserIds.contains(favorite.userId)
            }

            return scopedFavorites
        } catch let error as MealServiceError {
            throw error
        } catch {

            throw MealServiceError.loadFavoritesFailed
        }
    }

    func setFavorite(mealId: UUID, isFavorite: Bool) async throws {
        do {
            let userId = try await authenticatedUserId()

            if isFavorite {
                try await client
                    .from("meal_favorites")
                    .upsert(CreateMealFavoritePayload(mealId: mealId, userId: userId))
                    .execute()
            } else {
                try await client
                    .from("meal_favorites")
                    .delete()
                    .eq("meal_id", value: mealId.uuidString)
                    .eq("user_id", value: userId.uuidString)
                    .execute()
            }
        } catch let error as MealServiceError {
            throw error
        } catch {

            throw MealServiceError.updateFavoriteFailed
        }
    }

    func isFavorite(mealId: UUID) async throws -> Bool {
        do {
            let userId = try await authenticatedUserId()
            let favorites: [MealFavorite] = try await client
                .from("meal_favorites")
                .select()
                .eq("meal_id", value: mealId.uuidString)
                .eq("user_id", value: userId.uuidString)
                .execute()
                .value
            return !favorites.isEmpty
        } catch let error as MealServiceError {
            throw error
        } catch {

            throw MealServiceError.loadFavoritesFailed
        }
    }

    func fetchCollections(homeId: UUID) async throws -> [MealCollection] {
        do {
            try await requireAuthenticatedSession()
            let collections: [MealCollection] = try await client
                .from("meal_collections")
                .select()
                .eq("home_id", value: homeId.uuidString)
                .order("sort_order", ascending: true)
                .execute()
                .value
            return collections.sortedForMeals()
        } catch {

            throw MealServiceError.loadCollectionsFailed
        }
    }

    func createCollection(homeId: UUID, name: String, description: String?, iconName: String?) async throws -> MealCollection {
        do {
            let userId = try await authenticatedUserId()
            let payload = try normalizedCreateCollectionPayload(
                homeId: homeId,
                name: name,
                description: description,
                iconName: iconName,
                userId: userId
            )
            return try await client
                .from("meal_collections")
                .insert(payload)
                .select()
                .single()
                .execute()
                .value
        } catch let error as MealServiceError {
            throw error
        } catch {

            throw MealServiceError.saveCollectionFailed
        }
    }

    func updateCollection(id: UUID, name: String?, description: String?, iconName: String?) async throws -> MealCollection {
        do {
            let userId = try await authenticatedUserId()
            let payload = try normalizedUpdateCollectionPayload(name: name, description: description, iconName: iconName, userId: userId)
            return try await client
                .from("meal_collections")
                .update(payload)
                .eq("id", value: id.uuidString)
                .select()
                .single()
                .execute()
                .value
        } catch let error as MealServiceError {
            throw error
        } catch {

            throw MealServiceError.saveCollectionFailed
        }
    }

    func deleteCollection(id: UUID) async throws {
        do {
            try await requireAuthenticatedSession()
            try await client
                .from("meal_collections")
                .delete()
                .eq("id", value: id.uuidString)
                .execute()
        } catch {

            throw MealServiceError.deleteCollectionFailed
        }
    }

    func addMeal(mealId: UUID, toCollectionId collectionId: UUID) async throws {
        do {
            try await requireAuthenticatedSession()
            try await client
                .from("meal_collection_items")
                .upsert(CreateMealCollectionItemPayload(collectionId: collectionId, mealId: mealId))
                .execute()
        } catch {

            throw MealServiceError.updateCollectionItemsFailed
        }
    }

    func removeMeal(mealId: UUID, fromCollectionId collectionId: UUID) async throws {
        do {
            try await requireAuthenticatedSession()
            try await client
                .from("meal_collection_items")
                .delete()
                .eq("collection_id", value: collectionId.uuidString)
                .eq("meal_id", value: mealId.uuidString)
                .execute()
        } catch {

            throw MealServiceError.updateCollectionItemsFailed
        }
    }

    func fetchMeals(collectionId: UUID) async throws -> [Meal] {
        do {
            try await requireAuthenticatedSession()
            let items: [MealCollectionItem] = try await client
                .from("meal_collection_items")
                .select()
                .eq("collection_id", value: collectionId.uuidString)
                .order("sort_order", ascending: true)
                .execute()
                .value

            var meals: [Meal] = []
            for item in items {
                let meal = try await fetchMeal(id: item.mealId)
                if !meal.isArchived {
                    meals.append(meal)
                }
            }
            return meals.sortedForMeals()
        } catch let error as MealServiceError {
            throw error
        } catch {

            throw MealServiceError.loadMealsFailed
        }
    }

    func fetchRecipe(mealId: UUID) async throws -> MealRecipeDetails {
        do {
            try await requireAuthenticatedSession()

            let recipes: [MealRecipe] = try await client
                .from("meal_recipes")
                .select()
                .eq("meal_id", value: mealId.uuidString)
                .order("created_at", ascending: true)
                .execute()
                .value

            guard let recipe = recipes.first else {

                return MealRecipeDetails(recipe: nil, ingredients: [], steps: [])
            }

            if recipes.count > 1 {

            }

            let loadedIngredients: [RecipeIngredient]
            do {

                loadedIngredients = try await client
                    .from("recipe_ingredients")
                    .select()
                    .eq("recipe_id", value: recipe.id.uuidString)
                    .order("sort_order", ascending: true)
                    .execute()
                    .value
            } catch {

                throw MealServiceError.ingredientLoadFailed
            }

            let loadedSteps: [RecipeStep]
            do {

                loadedSteps = try await client
                    .from("recipe_steps")
                    .select()
                    .eq("recipe_id", value: recipe.id.uuidString)
                    .order("step_number", ascending: true)
                    .execute()
                    .value
            } catch {

                throw MealServiceError.stepLoadFailed
            }

            let details = MealRecipeDetails(
                recipe: recipe,
                ingredients: loadedIngredients.sortedForRecipeIngredients(),
                steps: loadedSteps.sortedForRecipeSteps()
            )

            return details
        } catch let error as MealServiceError {
            throw error
        } catch {

            throw MealServiceError.loadRecipeFailed
        }
    }

    func fetchImportedMeal(homeId: UUID, globalRecipeId: UUID) async throws -> Meal? {
        do {
            try await requireAuthenticatedSession()
            let meals: [Meal] = try await client
                .from("meals")
                .select()
                .eq("home_id", value: homeId.uuidString)
                .eq("global_recipe_id", value: globalRecipeId.uuidString)
                .eq("is_archived", value: false)
                .limit(1)
                .execute()
                .value
            if let meal = meals.first {
                return meal
            }

            let originMeals: [Meal] = try await client
                .from("meals")
                .select()
                .eq("home_id", value: homeId.uuidString)
                .eq("origin_global_recipe_id", value: globalRecipeId.uuidString)
                .eq("is_archived", value: false)
                .limit(1)
                .execute()
                .value
            return originMeals.first
        } catch {

            throw MealServiceError.loadMealFailed
        }
    }

    func deleteRecipe(mealId: UUID) async throws {
        do {
            try await requireAuthenticatedSession()
            let recipes: [MealRecipe] = try await client
                .from("meal_recipes")
                .select()
                .eq("meal_id", value: mealId.uuidString)
                .execute()
                .value

            for recipe in recipes {
                try await client
                    .from("recipe_ingredients")
                    .delete()
                    .eq("recipe_id", value: recipe.id.uuidString)
                    .execute()
                try await client
                    .from("recipe_steps")
                    .delete()
                    .eq("recipe_id", value: recipe.id.uuidString)
                    .execute()
            }

            try await client
                .from("meal_recipes")
                .delete()
                .eq("meal_id", value: mealId.uuidString)
                .execute()
        } catch {

            throw MealServiceError.deleteRecipeFailed
        }
    }

    func uploadMealPhoto(homeId: UUID, mealId: UUID, imageData: Data, fileExtension: String) async throws -> MealPhoto {
        do {
            return try await uploadMealPhoto(homeId: homeId, mealId: mealId, imageData: imageData, fileExtension: fileExtension, validate: {})
        } catch is CancellationError {
            // Preserve the legacy API's existing error contract.
            throw MealServiceError.uploadPhotoFailed
        }
    }

    func uploadMealPhoto(homeId: UUID, mealId: UUID, imageData: Data, fileExtension: String, validate: @escaping @MainActor () async throws -> Void) async throws -> MealPhoto {
        var objectPath: String?
        let contentType = "image/jpeg"
        let normalizedExtension = normalizedFileExtension(fileExtension)
        do {
            try await validate()
            let userId = try await authenticatedUserId()
            try await validate()
            guard !imageData.isEmpty else {
                throw MealServiceError.invalidPhotoData
            }
            let photoId = UUID()
            objectPath = mealPhotoPath(
                homeId: homeId,
                mealId: mealId,
                photoId: photoId,
                fileExtension: normalizedExtension
            )

            try await client.storage
                .from(imageBucket)
                .upload(
                    objectPath ?? "",
                    data: imageData,
                    options: FileOptions(
                        cacheControl: "3600",
                        contentType: contentType,
                        upsert: false
                    )
                )

            try await validate()

            let uploadedPath = objectPath ?? ""
            let photoPayload = CreateMealPhotoPayload(
                mealId: mealId,
                homeId: homeId,
                path: uploadedPath,
                fileExtension: normalizedExtension,
                contentType: contentType,
                uploadedBy: userId
            )
            do {
                let saved: MealPhoto = try await client
                    .from("meal_photos")
                    .insert(photoPayload)
                    .select()
                    .single()
                    .execute()
                    .value
                try await validate()
                return saved
            } catch is CancellationError { throw CancellationError() }
              catch let error as RecipeSaveOwnerError { throw error }
              catch {
                try await validate()

                return MealPhoto(
                    id: photoId,
                    mealId: mealId,
                    homeId: homeId,
                    path: uploadedPath,
                    fileExtension: normalizedExtension,
                    contentType: contentType,
                    caption: nil,
                    sortOrder: 0,
                    uploadedBy: userId,
                    createdAt: Date(),
                    updatedAt: Date()
                )
            }
        } catch is CancellationError { throw CancellationError() }
          catch let error as RecipeSaveOwnerError { throw error }
          catch let error as MealServiceError {

            throw error
        } catch {

            throw MealServiceError.uploadPhotoFailed
        }
    }

    // Deletes database metadata only. Successful completion does not mean Storage cleanup.
    func deleteMealPhoto(photo: MealPhoto) async throws {
        do {
            try await requireAuthenticatedSession()
            try await client
                .from("meal_photos")
                .delete()
                .eq("id", value: photo.id.uuidString)
                .execute()
            // TODO: Enqueue photo.path through authorized backend cleanup after metadata
            // deletion, with a reference check before removing the Storage object.

        } catch {

            throw MealServiceError.deletePhotoFailed
        }
    }

    func createSignedMealPhotoURL(path: String) async throws -> URL {
        do {
            try await requireAuthenticatedSession()
            let normalizedPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !normalizedPath.isEmpty else {
                throw MealServiceError.invalidPhotoPath
            }
            return try await client.storage
                .from(imageBucket)
                .createSignedURL(path: normalizedPath, expiresIn: 60 * 60)
        } catch let error as MealServiceError {
            throw error
        } catch {

            throw MealServiceError.loadPhotoFailed
        }
    }

    func subscribeToMealChanges(
        homeId: UUID,
        onChange: @escaping @MainActor () -> Void
    ) async throws -> MealRealtimeSubscription {
        do {
            try await requireAuthenticatedSession()
            let homeIdString = homeId.uuidString.lowercased()
            let channel = client.channel("meals-home-\(homeIdString)")
            let meals = channel.postgresChange(
                AnyAction.self,
                schema: "public",
                table: "meals",
                filter: .eq("home_id", value: homeIdString)
            )
            let favorites = channel.postgresChange(
                AnyAction.self,
                schema: "public",
                table: "meal_favorites"
            )
            let collections = channel.postgresChange(
                AnyAction.self,
                schema: "public",
                table: "meal_collections",
                filter: .eq("home_id", value: homeIdString)
            )
            let collectionItems = channel.postgresChange(
                AnyAction.self,
                schema: "public",
                table: "meal_collection_items"
            )

            let listenerTasks = [meals, favorites, collections, collectionItems].map { stream in
                Task { @MainActor in
                    for await _ in stream {
                        guard !Task.isCancelled else {
                            return
                        }
                        onChange()
                    }
                }
            }

            try await channel.subscribeWithError()
            return MealRealtimeSubscription(channel: channel, listenerTasks: listenerTasks)
        } catch {

            throw MealServiceError.realtimeSubscriptionFailed
        }
    }

    func markImportedRecipeSaved(importID: UUID, globalRecipeID: UUID) async throws {
        try await requireAuthenticatedSession()
        try await markRecipeImportSaved(importId: importID, globalRecipeId: globalRecipeID)
    }

    func markImportedRecipeSaved(importID: UUID, globalRecipeID: UUID, validate: @escaping @MainActor () async throws -> Void) async throws {
        try await validate()
        try await requireAuthenticatedSession()
        try await validate()
        try await markRecipeImportSaved(importId: importID, globalRecipeId: globalRecipeID)
        try await validate()
    }

    private func markRecipeImportSaved(importId: UUID, globalRecipeId: UUID) async throws {
        try await client
            .from("recipe_imports")
            .update(UpdateRecipeImportTrackingPayload.saved(globalRecipeId: globalRecipeId))
            .eq("id", value: importId.uuidString)
            .execute()
    }

    private func requireAuthenticatedSession() async throws {
        _ = try await client.auth.session
    }

    private func authenticatedUserId() async throws -> UUID {
        do {
            return try await client.auth.session.user.id
        } catch {
            throw MealServiceError.unauthenticated
        }
    }

    private func fetchMealEventReferences(mealId: UUID, homeId: UUID) async throws -> MealDeleteEventReferences {
        let details: [MealEventDetail] = try await client
            .from("meal_event_details")
            .select()
            .eq("meal_id", value: mealId.uuidString)
            .order("created_at", ascending: true)
            .execute()
            .value

        guard !details.isEmpty else {
            return MealDeleteEventReferences(future: [], past: [], staleDetails: [])
        }

        let startOfToday = try await startOfTodayForHome(homeId: homeId)
        var future: [MealDeleteEventReference] = []
        var past: [MealDeleteEventReference] = []
        var staleDetails: [MealEventDetail] = []

        for detail in details {
            guard let event = try await fetchCalendarEventReference(id: detail.calendarEventId) else {
                staleDetails.append(detail)
                continue
            }

            let reference = MealDeleteEventReference(detail: detail, event: event)
            if event.endsAt >= startOfToday {
                future.append(reference)
            } else {
                past.append(reference)
            }
        }

        return MealDeleteEventReferences(future: future, past: past, staleDetails: staleDetails)
    }

    private func fetchCalendarEventReference(id: UUID) async throws -> MealDeleteCalendarEvent? {
        let events: [MealDeleteCalendarEvent] = try await client
            .from("calendar_events")
            .select("id, starts_at, ends_at, timezone")
            .eq("id", value: id.uuidString)
            .limit(1)
            .execute()
            .value
        return events.first
    }

    private func startOfTodayForHome(homeId: UUID) async throws -> Date {
        let homes: [MealDeleteHomeReference] = try await client
            .from("homes")
            .select("id, timezone")
            .eq("id", value: homeId.uuidString)
            .limit(1)
            .execute()
            .value
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = homes.first?.timezone.flatMap(TimeZone.init(identifier:)) ?? .autoupdatingCurrent
        return calendar.startOfDay(for: Date())
    }


    private func deleteMealEventDetail(calendarEventId: UUID) async throws {
        try await client
            .from("meal_event_details")
            .delete()
            .eq("calendar_event_id", value: calendarEventId.uuidString)
            .execute()
    }

    private func deleteMealFavorites(mealId: UUID) async throws {
        try await client
            .from("meal_favorites")
            .delete()
            .eq("meal_id", value: mealId.uuidString)
            .execute()
    }

    private func deleteMealCollectionItems(mealId: UUID) async throws {
        try await client
            .from("meal_collection_items")
            .delete()
            .eq("meal_id", value: mealId.uuidString)
            .execute()
    }

    private func deleteMealPhotoRows(mealId: UUID) async throws {
        try await client
            .from("meal_photos")
            .delete()
            .eq("meal_id", value: mealId.uuidString)
            .execute()
    }

    private func normalizedCreateCollectionPayload(homeId: UUID, name: String, description: String?, iconName: String?, userId: UUID) throws -> CreateMealCollectionPayload {
        CreateMealCollectionPayload(
            homeId: homeId,
            name: try normalizedRequiredName(name, error: .emptyCollectionName),
            description: normalizedOptionalString(description),
            iconName: normalizedOptionalString(iconName),
            createdBy: userId,
            updatedBy: userId
        )
    }

    private func normalizedUpdateCollectionPayload(name: String?, description: String?, iconName: String?, userId: UUID) throws -> UpdateMealCollectionPayload {
        if let name, name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw MealServiceError.emptyCollectionName
        }
        return UpdateMealCollectionPayload(
            name: name.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) },
            description: normalizedOptionalString(description),
            iconName: normalizedOptionalString(iconName),
            updatedBy: userId
        )
    }

    private func normalizedRequiredName(_ value: String, error: MealServiceError) throws -> String {
        let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedValue.isEmpty else {
            throw error
        }
        return trimmedValue
    }

    private func normalizedOptionalString(_ value: String?) -> String? {
        let trimmedValue = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmedValue.isEmpty ? nil : trimmedValue
    }

    private func mealPhotoPath(homeId: UUID, mealId: UUID, photoId: UUID, fileExtension: String) -> String {
        let normalizedExtension = normalizedFileExtension(fileExtension)
        return [
            homeId.uuidString.lowercased(),
            mealId.uuidString.lowercased(),
            "\(photoId.uuidString.lowercased()).\(normalizedExtension)"
        ].joined(separator: "/")
    }

    private func normalizedFileExtension(_ value: String) -> String {
        let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
            .lowercased()
        switch cleaned {
        case "jpeg", "jpg":
            return "jpg"
        default:
            return "jpg"
        }
    }

    private func isMealStillReferencedError(_ error: Error) -> Bool {
        guard let postgrestError = error as? PostgrestError else {
            return false
        }

        let combined = [
            postgrestError.code,
            postgrestError.message,
            postgrestError.detail,
            postgrestError.hint
        ]
        .compactMap { $0?.lowercased() }
        .joined(separator: " ")

        return combined.contains("23503") || combined.contains("meal_event_details_meal_id_fkey")
    }

}

private struct MealDeleteEventReferences {
    let future: [MealDeleteEventReference]
    let past: [MealDeleteEventReference]
    let staleDetails: [MealEventDetail]
}

private struct MealDeleteEventReference {
    let detail: MealEventDetail
    let event: MealDeleteCalendarEvent
}

private struct MealDeleteCalendarEvent: Decodable {
    let id: UUID
    let startsAt: Date
    let endsAt: Date
    let timezone: String?

    enum CodingKeys: String, CodingKey {
        case id
        case startsAt = "starts_at"
        case endsAt = "ends_at"
        case timezone
    }
}

private struct MealDeleteHomeReference: Decodable {
    let id: UUID
    let timezone: String?
}

private struct MealHomeIdParameters: Encodable {
    let homeId: UUID

    enum CodingKeys: String, CodingKey {
        case homeId = "requested_home_id"
    }
}

enum MealServiceError: LocalizedError, Equatable {
    case unauthenticated
    case emptyMealName
    case emptyCollectionName
    case emptyIngredientName
    case emptyRecipeStep
    case invalidMealTime
    case invalidPhotoData
    case invalidPhotoPath
    case invalidQuantity
    case loadMealsFailed
    case loadMealFailed
    case saveMealFailed
    case archiveMealFailed
    case deleteMealFailed
    case loadFavoritesFailed
    case updateFavoriteFailed
    case loadCollectionsFailed
    case saveCollectionFailed
    case deleteCollectionFailed
    case updateCollectionItemsFailed
    case loadRecipeFailed
    case ingredientLoadFailed
    case stepLoadFailed
    case saveRecipeFailed
    case deleteRecipeFailed
    case uploadPhotoFailed
    case deletePhotoFailed
    case loadPhotoFailed
    case realtimeSubscriptionFailed
    case permissionDenied
    case duplicateImportedRecipe
    case mealStillReferencedByPlanner

    var errorDescription: String? {
        switch self {
        case .unauthenticated:
            return "Your session has expired. Please sign in again."
        case .emptyMealName:
            return "Enter a meal name."
        case .emptyCollectionName:
            return "Enter a collection name."
        case .emptyIngredientName:
            return "Enter an ingredient name."
        case .emptyRecipeStep:
            return "Enter each recipe step."
        case .invalidMealTime:
            return "Meal times cannot be negative."
        case .invalidPhotoData:
            return "We could not prepare that meal photo. Please choose another image."
        case .invalidPhotoPath:
            return "We could not load that meal photo."
        case .invalidQuantity:
            return "Check the ingredient quantity."
        case .loadMealsFailed:
            return "We could not load meals."
        case .loadMealFailed:
            return "We could not load this meal."
        case .saveMealFailed:
            return "We could not save this meal."
        case .archiveMealFailed:
            return "We could not archive this meal."
        case .deleteMealFailed:
            return "We could not delete this meal."
        case .loadFavoritesFailed:
            return "We could not load favorite meals."
        case .updateFavoriteFailed:
            return "We could not update favorites."
        case .loadCollectionsFailed:
            return "We could not load meal collections."
        case .saveCollectionFailed:
            return "We could not save this collection."
        case .deleteCollectionFailed:
            return "We could not delete this collection."
        case .updateCollectionItemsFailed:
            return "We could not update this collection."
        case .loadRecipeFailed:
            return "We could not load this recipe."
        case .ingredientLoadFailed:
            return "We could not load recipe ingredients."
        case .stepLoadFailed:
            return "We could not load recipe directions."
        case .saveRecipeFailed:
            return "We could not save this recipe."
        case .deleteRecipeFailed:
            return "We could not delete this recipe."
        case .uploadPhotoFailed:
            return "We could not upload this meal photo."
        case .deletePhotoFailed:
            return "We could not delete this meal photo."
        case .loadPhotoFailed:
            return "We could not load this meal photo."
        case .realtimeSubscriptionFailed:
            return "Meal updates are temporarily unavailable."
        case .permissionDenied:
            return "You do not have permission to perform this action."
        case .duplicateImportedRecipe:
            return "This recipe is already in your Home."
        case .mealStillReferencedByPlanner:
            return "This meal is still referenced by planned calendar events. Homey could not safely delete it."
        }
    }
}

private extension Meal {
    func matchesSearch(_ query: String) -> Bool {
        let normalizedQuery = query.lowercased()
        return [name, description, cuisine, notes, sourceName]
            .compactMap { $0?.lowercased() }
            .contains { $0.contains(normalizedQuery) }
            || tags.contains { $0.lowercased().contains(normalizedQuery) }
            || mealTypes.contains { $0.displayName.lowercased().contains(normalizedQuery) }
    }
}

extension Array where Element == Meal {
    func sortedForMeals() -> [Meal] {
        sorted { lhs, rhs in
            lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }
}

private extension Array where Element == MealCollection {
    func sortedForMeals() -> [MealCollection] {
        sorted { lhs, rhs in
            if lhs.sortOrder != rhs.sortOrder {
                return lhs.sortOrder < rhs.sortOrder
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }
}

private extension Array where Element == RecipeIngredient {
    func sortedForRecipeIngredients() -> [RecipeIngredient] {
        sorted { lhs, rhs in
            if lhs.sortOrder != rhs.sortOrder {
                return lhs.sortOrder < rhs.sortOrder
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }
}

private extension Array where Element == RecipeStep {
    func sortedForRecipeSteps() -> [RecipeStep] {
        sorted { lhs, rhs in
            lhs.sortOrder < rhs.sortOrder
        }
    }
}
