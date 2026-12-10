// Offline boundaries for the extracted production editor methods. Native image
// rendering, network I/O and legacy orchestration are deliberately replaced.
struct UIImage {}
struct HomePermissions {
    struct Meals { var canCreate = true; var canEdit = true }
    var meals = Meals()
    static let restrictive = HomePermissions(meals: .init(canCreate: false, canEdit: false))
}
@MainActor final class EditorMealProbe {
    struct Photo { let path: String }
    var legacyWrites = 0, uploads = 0, tracking = 0
    var failUpload = false
    func uploadMealPhoto(homeId: UUID, mealId: UUID, imageData: Data, fileExtension: String, validate: @escaping @MainActor () async throws -> Void) async throws -> Photo {
        try await validate()
        uploads += 1
        if failUpload { failUpload = false; throw URLError(.timedOut) }
        return Photo(path: "synthetic-home/\(mealId)/photo.jpg")
    }
    func markImportedRecipeSaved(importID: UUID, globalRecipeID: UUID, validate: @escaping @MainActor () async throws -> Void) async throws { try await validate(); tracking += 1 }
}
@MainActor final class EditorGlobalProbe {
    var legacyWrites = 0
    var origin: GlobalMeal?
    func fetchGlobalMeal(globalMealId: UUID) async throws -> GlobalMeal {
        guard let origin else { throw RecipeSaveOwnerError.reloadRequired }
        return origin
    }
    func saveCommunityRecipe(draft: MealEditorDraft) async throws -> UUID { legacyWrites += 1; return UUID() }
}
extension Notification.Name { static let homeyMealsDidChange = Notification.Name("synthetic-meals-change") }
