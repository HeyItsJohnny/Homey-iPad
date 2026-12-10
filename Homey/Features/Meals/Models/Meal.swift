import Foundation

nonisolated struct Meal: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let homeId: UUID
    let name: String
    let description: String?
    let mealTypes: [MealType]
    let cuisine: String?
    let difficulty: MealDifficulty?
    let prepTimeMinutes: Int?
    let cookTimeMinutes: Int?
    let servings: Decimal?
    let primaryPhotoPath: String?
    let sourceName: String?
    let sourceURL: String?
    let sourceType: String?
    let originGlobalRecipeId: UUID?
    let globalRecipeId: UUID?
    let importedAt: Date?
    let notes: String?
    let tags: [String]
    let isArchived: Bool
    let createdBy: UUID
    let updatedBy: UUID?
    let createdAt: Date
    let updatedAt: Date

    var isDraft: Bool? = nil
    var sourceTitle: String? = nil
    var sourceAuthor: String? = nil
    var sourcePageNumber: Int? = nil
    var revision: Int64? = nil
    var servingsText: String? = nil
    var preparationTimeText: String? = nil
    var cookingTimeText: String? = nil
    var recipeSource: RecipeSourceMetadata {
        .init(type: .legacy(sourceType, url: sourceURL), title: sourceTitle ?? sourceName,
              author: sourceAuthor, pageNumber: sourcePageNumber, url: sourceURL)
    }

    enum CodingKeys: String, CodingKey {
        case isDraft = "is_draft"
        case sourceTitle = "source_title"
        case sourceAuthor = "source_author"
        case sourcePageNumber = "source_page_number"
        case revision = "revision"
        case servingsText = "servings_text"
        case preparationTimeText = "preparation_time_text"
        case cookingTimeText = "cooking_time_text"

        case id
        case homeId = "home_id"
        case name
        case description
        case mealTypes = "meal_types"
        case cuisine
        case difficulty
        case prepTimeMinutes = "prep_time_minutes"
        case cookTimeMinutes = "cook_time_minutes"
        case servings
        case primaryPhotoPath = "primary_photo_path"
        case sourceName = "source_name"
        case sourceURL = "source_url"
        case sourceType = "source_type"
        case originGlobalRecipeId = "origin_global_recipe_id"
        case globalRecipeId = "global_recipe_id"
        case importedAt = "imported_at"
        case notes
        case tags
        case isArchived = "is_archived"
        case createdBy = "created_by"
        case updatedBy = "updated_by"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isDraft = try container.decodeIfPresent(Bool.self, forKey: .isDraft)
        sourceTitle = try container.decodeIfPresent(String.self, forKey: .sourceTitle)
        sourceAuthor = try container.decodeIfPresent(String.self, forKey: .sourceAuthor)
        sourcePageNumber = try container.decodeIfPresent(Int.self, forKey: .sourcePageNumber)
        revision = try container.decodeIfPresent(Int64.self, forKey: .revision)
        servingsText = try container.decodeIfPresent(String.self, forKey: .servingsText)
        preparationTimeText = try container.decodeIfPresent(String.self, forKey: .preparationTimeText)
        cookingTimeText = try container.decodeIfPresent(String.self, forKey: .cookingTimeText)
        id = try container.decode(UUID.self, forKey: .id)
        homeId = try container.decode(UUID.self, forKey: .homeId)
        name = try container.decode(String.self, forKey: .name)
        description = try container.decodeIfPresent(String.self, forKey: .description)
        mealTypes = try container.decodeIfPresent([MealType].self, forKey: .mealTypes) ?? []
        cuisine = try container.decodeIfPresent(String.self, forKey: .cuisine)
        difficulty = try container.decodeIfPresent(MealDifficulty.self, forKey: .difficulty)
        prepTimeMinutes = try container.decodeIfPresent(Int.self, forKey: .prepTimeMinutes)
        cookTimeMinutes = try container.decodeIfPresent(Int.self, forKey: .cookTimeMinutes)
        servings = try MealModelDecoding.decodeDecimalIfPresent(from: container, forKey: .servings)
        primaryPhotoPath = try container.decodeIfPresent(String.self, forKey: .primaryPhotoPath)
        sourceName = try container.decodeIfPresent(String.self, forKey: .sourceName)
        sourceURL = try container.decodeIfPresent(String.self, forKey: .sourceURL)
        sourceType = try container.decodeIfPresent(String.self, forKey: .sourceType)
        originGlobalRecipeId = try container.decodeIfPresent(UUID.self, forKey: .originGlobalRecipeId)
        globalRecipeId = try container.decodeIfPresent(UUID.self, forKey: .globalRecipeId)
        importedAt = try container.decodeIfPresent(Date.self, forKey: .importedAt)
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        isArchived = try container.decode(Bool.self, forKey: .isArchived)
        createdBy = try container.decode(UUID.self, forKey: .createdBy)
        updatedBy = try container.decodeIfPresent(UUID.self, forKey: .updatedBy)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
    }
}
