import Foundation

nonisolated struct CookbookBook: Codable, Equatable, Sendable {
    var title: String
    var author: String
    var pageNumber: Int?
    enum CodingKeys: String, CodingKey { case title, author; case pageNumber = "page_number" }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(title, forKey: .title); try c.encode(author, forKey: .author)
        try c.encode(pageNumber, forKey: .pageNumber) // Explicit null is part of the shared Edge contract.
    }
    var isValid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && title.count <= 256 &&
        !author.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && author.count <= 256 &&
        (pageNumber == nil || (1...Int(Int32.max)).contains(pageNumber ?? 0))
    }
}
nonisolated struct CookbookExtractionRequest: Encodable, Sendable {
    let schemaVersion = 1
    let pageID: UUID
    let book: CookbookBook
    let ocrText: String
    enum CodingKeys: String, CodingKey { case schemaVersion = "schema_version", pageID = "page_id", book, ocrText = "ocr_text" }
}
nonisolated struct CookbookExtractionResponse: Decodable, Sendable {
    let schemaVersion: Int
    let pageID: UUID
    let status: String
    let book: CookbookBook?
    let recipe: ExtractedRecipe?
    let error: ExtractionError?
    struct ExtractionError: Decodable, Sendable { let code: String; let retryable: Bool }
    struct ExtractedRecipe: Decodable, Sendable {
        let title: String
        let mealTypes: [MealType]?
        let ingredients: [Ingredient]
        let steps: [Step]
        let servingsText: String?
        let preparationTimeText: String?
        let cookingTimeText: String?
        enum CodingKeys: String, CodingKey {
            case title, ingredients, steps
            case mealTypes = "meal_types"
            case servingsText = "servings_text", preparationTimeText = "preparation_time_text", cookingTimeText = "cooking_time_text"
        }
    }
    struct Ingredient: Decodable, Sendable {
        let ingredientName: String
        let quantityText: String?
        let unit: String?
        let sectionName: String?
        let preparation: String?
        let sourceLine: String?
        enum CodingKeys: String, CodingKey { case ingredientName = "ingredient_name", quantityText = "quantity_text", unit, sectionName = "section_name", preparation, sourceLine = "source_line" }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            guard c.contains(.quantityText) else { throw DecodingError.keyNotFound(CodingKeys.quantityText, .init(codingPath: c.codingPath, debugDescription: "quantity_text required, including null")) }
            ingredientName = try c.decode(String.self, forKey: .ingredientName)
            quantityText = try c.decodeIfPresent(String.self, forKey: .quantityText)
            unit = try c.decodeIfPresent(String.self, forKey: .unit)
            sectionName = try c.decodeIfPresent(String.self, forKey: .sectionName)
            preparation = try c.decodeIfPresent(String.self, forKey: .preparation)
            sourceLine = try c.decodeIfPresent(String.self, forKey: .sourceLine)
        }
    }
    struct Step: Decodable, Sendable {
        let instruction: String
        let sectionName: String?
        enum CodingKeys: String, CodingKey { case instruction, sectionName = "section_name" }
    }
    enum CodingKeys: String, CodingKey { case schemaVersion = "schema_version", pageID = "page_id", status, book, recipe, error }
}

enum CookbookError: Error, LocalizedError {
    case authenticationRequired, rateLimited, invalidBook, imageTooLarge, emptyOCR, lowConfidence, invalidResponse, lookupFailed, candidateChanged, extractionUnavailable, extractionFailed, scopeChanged, reviewRequired, pendingSave
    var errorDescription: String? {
        switch self {
        case .authenticationRequired: "Sign in again before creating this recipe."
        case .rateLimited: "The recipe creation limit has been reached. Try again later."
        case .invalidBook: "Enter the cookbook title, author and a positive optional printed page number."
        case .imageTooLarge: "Choose a smaller, clear photo of one recipe page."
        case .emptyOCR: "No readable recipe text was found. Scan this page again."
        case .lowConfidence: "The text is difficult to read. Scan a clearer recipe page."
        case .invalidResponse: "The response could not be verified. Retry this page without saving it again."
        case .lookupFailed: "Community could not be checked. Retry the check; extraction has not started."
        case .candidateChanged: "That Community recipe changed or is unavailable. Check Community again."
        case .extractionUnavailable: "Recipe creation isn’t available right now. Try again later or scan again."
        case .extractionFailed: "Recipe creation could not be confirmed. A new extraction attempt may incur another request."
        case .scopeChanged: "Your Home or account changed. Reopen the scanner in the intended Home."
        case .reviewRequired: "Review this recipe before choosing Save."
        case .pendingSave: "A save may already have reached Homey. Retry the same save to reconcile it before replacing or removing this page."
        }
    }
}

@MainActor extension CookbookExtractionResponse {
    func draft(expected: CookbookExtractionRequest) throws -> MealEditorDraft {
        guard schemaVersion == 1, pageID == expected.pageID, status == "success", error == nil, book == expected.book,
              let recipe, !recipe.title.isEmpty, recipe.title.count <= 256,
              !recipe.ingredients.isEmpty, recipe.ingredients.count <= 200,
              !recipe.steps.isEmpty, recipe.steps.count <= 200 else { throw CookbookError.invalidResponse }
        var draft = MealEditorDraft()
        draft.name = recipe.title; draft.description = ""
        draft.mealTypes = recipe.mealTypes ?? []
        draft.source = .init(type: .cookbook, title: expected.book.title, author: expected.book.author,
                                     pageNumber: expected.book.pageNumber, url: nil)
        draft.sourceName = expected.book.title; draft.sourceURL = ""
        draft.servingsText = recipe.servingsText; draft.preparationTimeText = recipe.preparationTimeText; draft.cookingTimeText = recipe.cookingTimeText
        draft.ingredients = try recipe.ingredients.map { item in
            guard !item.ingredientName.isEmpty, item.ingredientName.count <= 512,
                  (item.quantityText?.count ?? 0) <= 256, (item.sourceLine?.count ?? 0) <= 4096,
                  (item.unit?.count ?? 0) <= 128, (item.sectionName?.count ?? 0) <= 256,
                  (item.preparation?.count ?? 0) <= 512,
                  let line = item.sourceLine, !line.isEmpty, expected.ocrText.contains(line),
                  item.quantityText.map({ line.contains($0) }) ?? true else { throw CookbookError.invalidResponse }
            var row = MealEditorIngredient(); row.name = item.ingredientName; row.quantityText = item.quantityText ?? ""
            row.unit = item.unit ?? ""; row.sectionName = item.sectionName ?? "Ingredients"; row.preparation = item.preparation ?? ""; row.sourceLine = item.sourceLine
            return CookbookIngredientNormalizer.normalize(row)
        }
        draft.steps = try recipe.steps.map { item in
            guard !item.instruction.isEmpty, item.instruction.count <= 8192 else { throw CookbookError.invalidResponse }
            var row = MealEditorStep(); row.instruction = item.instruction; row.sectionName = item.sectionName; return row
        }
        draft.steps = CookbookStepNormalizer.normalize(draft.steps)
        _ = try RecipeV2Payload(draft: draft)
        return draft
    }
}

@MainActor enum CookbookMatchPolicy {
    static func strong(_ candidate: CommunityLookupResult.Candidate, book: CookbookBook, completeEvidence: Bool) -> Bool {
        completeEvidence && candidate.automaticMatch && !candidate.requiresReview && candidate.exactTitle &&
        candidate.ingredientEvidenceAgrees && candidate.instructionEvidenceAgrees && candidate.sourceEvidenceAgrees &&
        candidate.source.type == .cookbook && candidate.source.title?.lowercased() == book.title.lowercased() &&
        candidate.source.author?.lowercased() == book.author.lowercased() &&
        (book.pageNumber == nil || candidate.source.pageNumber == book.pageNumber)
    }
}
