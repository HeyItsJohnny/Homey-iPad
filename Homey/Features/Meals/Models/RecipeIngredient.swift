import Foundation

nonisolated struct RecipeIngredient: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let recipeId: UUID
    let sectionName: String?
    let ingredientName: String
    let quantity: Decimal?
    let unit: String?
    let preparation: String?
    let notes: String?
    let sortOrder: Int
    let isOptional: Bool
    let pantryItemId: UUID?
    let createdAt: Date
    let updatedAt: Date

    var quantityText: String? = nil
    var quantityKind: RecipeQuantityKind? = nil
    var quantityMax: Decimal? = nil
    var sourceLine: String? = nil
    var originalQuantityText: String { quantityText ?? quantity.map(String.init(describing:)) ?? "" }
    var displayQuantity: String { RecipeAmountText.editorDisplay(originalQuantityText) }

    enum CodingKeys: String, CodingKey {
        case quantityText = "quantity_text"
        case quantityKind = "quantity_kind"
        case quantityMax = "quantity_max"
        case sourceLine = "source_line"

        case id
        case recipeId = "recipe_id"
        case sectionName = "section_name"
        case ingredientName = "ingredient_name"
        case quantity
        case unit
        case preparation
        case notes
        case sortOrder = "sort_order"
        case isOptional = "is_optional"
        case pantryItemId = "pantry_item_id"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    var name: String {
        ingredientName
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        quantityText = try container.decodeIfPresent(String.self, forKey: .quantityText)
        quantityKind = try container.decodeIfPresent(RecipeQuantityKind.self, forKey: .quantityKind)
        quantityMax = try MealModelDecoding.decodeDecimalIfPresent(from: container, forKey: .quantityMax)
        sourceLine = try container.decodeIfPresent(String.self, forKey: .sourceLine)

        id = try container.decode(UUID.self, forKey: .id)
        recipeId = try container.decode(UUID.self, forKey: .recipeId)
        sectionName = try container.decodeIfPresent(String.self, forKey: .sectionName)
        ingredientName = try container.decode(String.self, forKey: .ingredientName)
        quantity = try MealModelDecoding.decodeDecimalIfPresent(from: container, forKey: .quantity)
        unit = try container.decodeIfPresent(String.self, forKey: .unit)
        preparation = try container.decodeIfPresent(String.self, forKey: .preparation)
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
        sortOrder = try container.decode(Int.self, forKey: .sortOrder)
        isOptional = try container.decodeIfPresent(Bool.self, forKey: .isOptional) ?? false
        pantryItemId = try container.decodeIfPresent(UUID.self, forKey: .pantryItemId)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
    }
}
