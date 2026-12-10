import Foundation

struct CreateMealCollectionPayload: Encodable, Hashable, Sendable {
    let homeId: UUID
    let name: String
    let description: String?
    let iconName: String?
    let createdBy: UUID
    let updatedBy: UUID?

    enum CodingKeys: String, CodingKey {
        case homeId = "home_id"
        case name
        case description
        case iconName = "icon_name"
        case createdBy = "created_by"
        case updatedBy = "updated_by"
    }
}

struct UpdateMealCollectionPayload: Encodable, Hashable, Sendable {
    let name: String?
    let description: String?
    let iconName: String?
    let updatedBy: UUID?

    enum CodingKeys: String, CodingKey {
        case name
        case description
        case iconName = "icon_name"
        case updatedBy = "updated_by"
    }
}

struct CreateMealPhotoPayload: Encodable, Hashable, Sendable {
    let mealId: UUID
    let homeId: UUID
    let path: String
    let fileExtension: String?
    let contentType: String?
    let uploadedBy: UUID

    enum CodingKeys: String, CodingKey {
        case mealId = "meal_id"
        case homeId = "home_id"
        case path
        case fileExtension = "file_extension"
        case contentType = "content_type"
        case uploadedBy = "uploaded_by"
    }
}

struct CreateMealFavoritePayload: Encodable, Hashable, Sendable {
    let mealId: UUID
    let userId: UUID

    enum CodingKeys: String, CodingKey {
        case mealId = "meal_id"
        case userId = "user_id"
    }
}

struct CreateMealCollectionItemPayload: Encodable, Hashable, Sendable {
    let collectionId: UUID
    let mealId: UUID

    enum CodingKeys: String, CodingKey {
        case collectionId = "collection_id"
        case mealId = "meal_id"
    }
}

struct ArchiveMealPayload: Encodable, Sendable {
    let isArchived = true
    let updatedBy: UUID
    enum CodingKeys: String, CodingKey { case isArchived = "is_archived", updatedBy = "updated_by" }
}

nonisolated struct MealRecipeDetails: Hashable, Sendable {
    let recipe: MealRecipe?
    let ingredients: [RecipeIngredient]
    let steps: [RecipeStep]
}
