import Foundation

enum RecipeSaveDestination: Hashable, Sendable {
    case home
    case community
    case homeAndCommunity
}

enum MealEditorMode: Hashable, Sendable {
    case create
    case imported(response: RecipeImportResponse)
    case edit(mealID: UUID)

    var mealID: UUID? {
        switch self {
        case .create, .imported:
            return nil
        case .edit(let mealID):
            return mealID
        }
    }

    var importedResponse: RecipeImportResponse? {
        switch self {
        case .imported(let response):
            return response
        case .create, .edit:
            return nil
        }
    }
}

struct MealEditorDraft: Equatable, Sendable {
    /// Seed only the trusted manual creation flow; imported and stored drafts supply their own origin.
    static var manualRecipe: Self { .init(isDraft: true, source: .init(type: .user)) }

    var isDraft = false
    var name = ""
    var description = ""
    var mealTypes: [MealType] = []
    var cuisine = ""
    var difficulty: MealDifficulty?
    var prepTimeMinutes: Int?
    var cookTimeMinutes: Int?
    var servings: Decimal?
    var primaryPhotoPath: String?
    var sourceName = ""
    var sourceURL = ""
    var notes = ""
    var tags: [String] = []
    var ingredients: [MealEditorIngredient] = []
    var steps: [MealEditorStep] = []
    var importedMetadata: ImportedMealMetadata?
    var importedImageURL: URL?
    var source: RecipeSourceMetadata?
    var revision: Int64?
    var originGlobalRecipeID: UUID?
    var originGlobalRecipeRevision: Int64?
    var servingsText: String?
    var preparationTimeText: String?
    var cookingTimeText: String?

    var resolvedSource: RecipeSourceMetadata {
        var value = source ?? .init(type: .user, title: sourceName, url: sourceURL)
        value.url = sourceURL.isEmpty ? nil : sourceURL
        return value
    }
}

struct ImportedMealMetadata: Equatable, Hashable, Sendable {
    let importId: UUID
    var globalRecipeId: UUID?
    let originalURL: String
    let normalizedURL: String
    let sourceDomain: String
    let sourceName: String?

    var sourceDisplayName: String {
        let trimmedName = sourceName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmedName.isEmpty ? sourceDomain : trimmedName
    }

    func committed(globalRecipeId: UUID) -> ImportedMealMetadata {
        var metadata = self
        metadata.globalRecipeId = globalRecipeId
        return metadata
    }
}

struct MealEditorIngredient: Identifiable, Equatable, Hashable, Sendable {
    let id: UUID
    var sectionName: String
    var name: String
    var quantityText: String
    var unit: String
    var preparation: String
    var notes: String
    var isOptional: Bool
    var sortOrder: Int
    var sourceLine: String? = nil
    var importedQuantityText: String? = nil
    var importedQuantityDisplay: String? = nil
    var reviewReasons: [String] = []
    var authoritativeQuantityText: String {
        importedQuantityDisplay == quantityText ? (importedQuantityText ?? quantityText) : quantityText
    }
    mutating func prepareCreationPresentation() {
        let original = authoritativeQuantityText
        let display = RecipeAmountText.editorDisplay(quantityText)
        if display != quantityText {
            quantityText = display; importedQuantityText = original; importedQuantityDisplay = display
        }
        unit = RecipeAmountText.editorUnit(unit)
    }
    mutating func edit(_ key: WritableKeyPath<Self, String>, value: String) {
        self[keyPath: key] = value
        reviewReasons = []
        if key == \Self.quantityText { importedQuantityText = nil; importedQuantityDisplay = nil }
    }
    var v2IngredientName: String { name }

    init(
        id: UUID = UUID(),
        sectionName: String = "Ingredients",
        name: String = "",
        quantityText: String = "",
        unit: String = "",
        preparation: String = "",
        notes: String = "",
        isOptional: Bool = false,
        sortOrder: Int = 0,
        sourceLine: String? = nil,
        importedQuantityText: String? = nil,
        importedQuantityDisplay: String? = nil,
        reviewReasons: [String] = []
    ) {
        self.id = id
        self.sectionName = sectionName
        self.name = name
        self.quantityText = quantityText
        self.unit = unit
        self.preparation = preparation
        self.notes = notes
        self.isOptional = isOptional
        self.sortOrder = sortOrder
        self.sourceLine = sourceLine
        self.importedQuantityText = importedQuantityText
        self.importedQuantityDisplay = importedQuantityDisplay
        self.reviewReasons = reviewReasons
    }
}

struct MealEditorStep: Identifiable, Equatable, Hashable, Sendable {
    let id: UUID
    var instruction: String
    var timerMinutesText: String
    var photoPath: String?
    var stepNumber: Int
    var sectionName: String? = nil

    init(
        id: UUID = UUID(),
        instruction: String = "",
        timerMinutesText: String = "",
        photoPath: String? = nil,
        stepNumber: Int = 1,
        sectionName: String? = nil
    ) {
        self.id = id
        self.instruction = instruction
        self.timerMinutesText = timerMinutesText
        self.photoPath = photoPath
        self.stepNumber = stepNumber
        self.sectionName = sectionName
    }
}

enum MealEditorValidationField: Hashable, Sendable {
    case name
    case mealTypes
    case prepTime
    case cookTime
    case servings
    case sourceURL
    case ingredients
    case steps
    case permission
    case photo
    case destination
}

struct MealEditorValidationError: Identifiable, Equatable, Sendable {
    let field: MealEditorValidationField
    let message: String

    var id: MealEditorValidationField { field }
}

enum MealEditorSaveResult: Equatable, Sendable {
    case saved(mealID: UUID, meal: Meal?, globalRecipeID: UUID?)
    case failed
}
