import Foundation

/// Uninjected services fail closed; hosted production uses the deployed V2 RPCs.
enum RecipeV2Capability: Equatable {
    case unavailable, available, isolatedSynthetic
    static let hosted: Self = .available
}

enum RecipeV2ClientError: Error, LocalizedError, Equatable {
    case unavailable, invalidSource, invalidIdentity, invalidRecipe, contributionNotAcknowledged
    case revisionOrRequestConflict
    var errorDescription: String? {
        switch self {
        case .unavailable: "The new recipe backend is not available yet."
        case .invalidSource: "Check the recipe source, book title, author and page."
        case .invalidIdentity: "Reload this recipe before saving."
        case .invalidRecipe: "Check the recipe title, ingredients and directions."
        case .contributionNotAcknowledged: "Confirm that you are authorized to share this recipe."
        case .revisionOrRequestConflict: "This recipe or save request changed. Reload it before saving again."
        }
    }
}

/// Database numeric hints are derived by the server from quantityText. Do not guess
/// a scalar for ranges/text, or round a repeating fraction into a conflicting hint.
struct RecipeV2Ingredient: Encodable, Equatable {
    let ingredientName: String
    let quantityText: String?
    let unit, sectionName, preparation, notes, sourceLine: String?
    let isOptional: Bool
    init(_ draft: MealEditorIngredient, community: Bool = false) {
        ingredientName = draft.v2IngredientName.trimmingCharacters(in: .whitespacesAndNewlines)
        quantityText = draft.authoritativeQuantityText.recipeNonblank
        unit = draft.unit.recipeNonblank
        sectionName = draft.sectionName.recipeNonblank
        preparation = draft.preparation
        notes = community ? nil : draft.notes
        sourceLine = community ? nil : draft.sourceLine
        isOptional = draft.isOptional
    }
    enum CodingKeys: String, CodingKey {
        case ingredientName = "ingredient_name", quantityText = "quantity_text"
        case unit, sectionName = "section_name", preparation, notes, sourceLine = "source_line", isOptional = "is_optional"
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(ingredientName, forKey: .ingredientName)
        // NULL is required for a missing amount; omitting the key violates v2.
        try c.encode(quantityText, forKey: .quantityText)
        try c.encodeIfPresent(unit, forKey: .unit)
        try c.encodeIfPresent(sectionName, forKey: .sectionName)
        try c.encodeIfPresent(preparation, forKey: .preparation)
        try c.encodeIfPresent(notes, forKey: .notes)
        try c.encodeIfPresent(sourceLine, forKey: .sourceLine)
        try c.encode(isOptional, forKey: .isOptional)
    }
}

struct RecipeV2Step: Encodable, Equatable {
    let instruction: String
    let timerMinutes: Int?
    let sectionName: String?
    var photoPath: String? = nil
    enum CodingKeys: String, CodingKey { case instruction, timerMinutes = "timer_minutes", sectionName = "section_name", photoPath = "photo_path" }
}

/// Closed recipe object. Public contributions never contain Home notes, image
/// paths, origin overrides or raw source lines. Rights review remains the user's responsibility.
struct RecipeV2Payload: Encodable, Equatable {
    let schemaVersion = 1
    let title: String
    let description: String?
    let source: RecipeSourceMetadata
    let mealTypes: [String]
    let cuisine, difficulty: String?
    let servings: Decimal?
    let servingsText: String?
    let prepTimeMinutes, cookTimeMinutes: Int?
    let preparationTimeText, cookingTimeText: String?
    let tags: [String]
    let ingredients: [RecipeV2Ingredient]
    let steps: [RecipeV2Step]
    private let homeFields: HomeFields?
    struct HomeFields: Equatable {
        let primaryPhotoPath, notes: String?
        let isDraft: Bool
        let originGlobalRecipeID: UUID?
        let originGlobalRecipeRevision: Int64?
    }
    init(draft: MealEditorDraft, community: Bool = false, photoPath: String? = nil,
         originGlobalRecipeID: UUID? = nil, originGlobalRecipeRevision: Int64? = nil, isDraft: Bool = false) throws {
        let originGlobalRecipeID = originGlobalRecipeID ?? draft.originGlobalRecipeID
        let originGlobalRecipeRevision = originGlobalRecipeRevision ?? draft.originGlobalRecipeRevision
        title = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        source = draft.resolvedSource
        guard !title.isEmpty, title.count <= 256, draft.ingredients.count <= 200, draft.steps.count <= 200 else { throw RecipeV2ClientError.invalidRecipe }
        if source.type == .cookbook {
            guard source.title?.recipeNonblank != nil, source.author?.recipeNonblank != nil,
                  source.pageNumber.map({ (1...Int(Int32.max)).contains($0) }) ?? true else { throw RecipeV2ClientError.invalidSource }
        } else if source.pageNumber != nil { throw RecipeV2ClientError.invalidSource }
        if source.type == .instagram || source.type == .website {
            guard let url = source.url.flatMap(URLComponents.init(string:)),
                  ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil,
                  url.user == nil, url.password == nil else { throw RecipeV2ClientError.invalidSource }
        }
        // Imported descriptions may be protected prose. Do not automatically publish
        // them; a future dedicated rights-reviewed description control can opt in.
        description = community && source.type != .user ? nil : draft.description.recipeNonblank
        mealTypes = draft.mealTypes.map(\.rawValue).sorted()
        cuisine = draft.cuisine.recipeNonblank
        difficulty = draft.difficulty?.rawValue
        servings = draft.servings
        servingsText = draft.servingsText
        prepTimeMinutes = draft.prepTimeMinutes
        cookTimeMinutes = draft.cookTimeMinutes
        preparationTimeText = draft.preparationTimeText
        cookingTimeText = draft.cookingTimeText
        tags = draft.tags.compactMap { $0.recipeNonblank }
        guard !draft.ingredients.contains(where: {
            $0.v2IngredientName.recipeNonblank == nil && ($0.authoritativeQuantityText.recipeNonblank != nil || $0.unit.recipeNonblank != nil)
        }) else { throw RecipeV2ClientError.invalidRecipe }
        ingredients = draft.ingredients.filter { $0.name.recipeNonblank != nil }.map { .init($0, community: community) }
        steps = try draft.steps.filter { $0.instruction.recipeNonblank != nil }.map {
            let timerText = $0.timerMinutesText.trimmingCharacters(in: .whitespacesAndNewlines)
            let timer = Int(timerText)
            guard timerText.isEmpty || timer.map({ (0...100_000).contains($0) }) == true else { throw RecipeV2ClientError.invalidRecipe }
            return .init(instruction: $0.instruction, timerMinutes: timer, sectionName: $0.sectionName, photoPath: community ? nil : $0.photoPath)
        }
        if community && (ingredients.isEmpty || steps.isEmpty) { throw RecipeV2ClientError.invalidRecipe }
        if !community && (originGlobalRecipeID == nil) != (originGlobalRecipeRevision == nil) { throw RecipeV2ClientError.invalidIdentity }
        homeFields = community ? nil : .init(primaryPhotoPath: photoPath ?? draft.primaryPhotoPath, notes: draft.notes.recipeNonblank, isDraft: isDraft,
            originGlobalRecipeID: originGlobalRecipeID, originGlobalRecipeRevision: originGlobalRecipeRevision)
    }
    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version", title, description, source, mealTypes = "meal_types", cuisine, difficulty, servings
        case servingsText = "servings_text", prepTimeMinutes = "prep_time_minutes", cookTimeMinutes = "cook_time_minutes"
        case preparationTimeText = "preparation_time_text", cookingTimeText = "cooking_time_text", tags, ingredients, steps
        case isDraft = "is_draft"
        case primaryPhotoPath = "primary_photo_path", notes, originGlobalRecipeID = "origin_global_recipe_id"
        case originGlobalRecipeRevision = "origin_global_recipe_revision"
    }
    var isCommunityPayload: Bool { homeFields == nil }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(schemaVersion, forKey: .schemaVersion); try c.encode(title, forKey: .title)
        try c.encodeIfPresent(description, forKey: .description); try c.encode(source, forKey: .source)
        try c.encode(mealTypes, forKey: .mealTypes); try c.encodeIfPresent(cuisine, forKey: .cuisine)
        try c.encodeIfPresent(difficulty, forKey: .difficulty); try c.encodeIfPresent(servings, forKey: .servings)
        try c.encodeIfPresent(servingsText, forKey: .servingsText)
        try c.encodeIfPresent(prepTimeMinutes, forKey: .prepTimeMinutes); try c.encodeIfPresent(cookTimeMinutes, forKey: .cookTimeMinutes)
        try c.encodeIfPresent(preparationTimeText, forKey: .preparationTimeText); try c.encodeIfPresent(cookingTimeText, forKey: .cookingTimeText)
        try c.encode(tags, forKey: .tags); try c.encode(ingredients, forKey: .ingredients); try c.encode(steps, forKey: .steps)
        if let homeFields {
            try c.encode(homeFields.isDraft, forKey: .isDraft)
            try c.encode(homeFields.primaryPhotoPath, forKey: .primaryPhotoPath)
            try c.encode(homeFields.notes, forKey: .notes)
            try c.encodeIfPresent(homeFields.originGlobalRecipeID, forKey: .originGlobalRecipeID)
            try c.encodeIfPresent(homeFields.originGlobalRecipeRevision, forKey: .originGlobalRecipeRevision)
        }
    }
}

/// Immutable attempts are prepared once and reused byte-for-byte after uncertainty.
/// The future cutover must retain them for the editor/extension save lifetime.
struct SaveHomeRecipeV2Request: Encodable {
    let homeID, mealID, requestID: UUID
    let expectedRevision: Int64
    let recipe: RecipeV2Payload
    init(homeID: UUID, mealID: UUID, requestID: UUID, expectedRevision: Int64, recipe: RecipeV2Payload) throws {
        guard expectedRevision >= 0, !recipe.isCommunityPayload else { throw RecipeV2ClientError.invalidIdentity }
        self.homeID = homeID; self.mealID = mealID; self.requestID = requestID; self.expectedRevision = expectedRevision; self.recipe = recipe
    }
    enum CodingKeys: String, CodingKey {
        case homeID = "requested_home_id", mealID = "requested_meal_id", requestID = "requested_request_id"
        case expectedRevision = "requested_expected_revision", recipe = "requested_recipe"
    }
}
struct SaveCommunityRecipeV2Request: Encodable {
    let requestID: UUID
    let recipe: RecipeV2Payload
    let contributionAcknowledged: Bool
    let displayOnCommunity: Bool
    init(requestID: UUID, recipe: RecipeV2Payload, contributionAcknowledged: Bool, displayOnCommunity: Bool = true) throws {
        guard contributionAcknowledged else { throw RecipeV2ClientError.contributionNotAcknowledged }
        guard recipe.isCommunityPayload else { throw RecipeV2ClientError.invalidRecipe }
        self.requestID = requestID; self.recipe = recipe; self.contributionAcknowledged = contributionAcknowledged; self.displayOnCommunity = displayOnCommunity
    }
    enum CodingKeys: String, CodingKey {
        case requestID = "requested_request_id", recipe = "requested_recipe"
        case contributionAcknowledged = "requested_contribution_acknowledged", displayOnCommunity = "requested_display_on_community"
    }
}
nonisolated struct SaveHomeRecipeV2Result: Decodable, Sendable {
    let mealID: UUID
    let revision: Int64
    let outcome: String
    enum CodingKeys: String, CodingKey { case mealID = "meal_id", revision, outcome }
}
nonisolated struct SaveCommunityRecipeV2Result: Decodable, Sendable {
    let globalRecipeID: UUID
    let revision: Int64
    let status: String
    let displayOnCommunity: Bool
    let outcome: String
    enum CodingKeys: String, CodingKey { case globalRecipeID = "global_recipe_id", revision, status, displayOnCommunity = "display_on_community", outcome }
}
struct RecipeVisibilityRequest: Encodable {
    let globalRecipeID: UUID
    let displayOnCommunity: Bool
    enum CodingKeys: String, CodingKey { case globalRecipeID = "requested_global_recipe_id", displayOnCommunity = "requested_display_on_community" }
}
nonisolated struct RecipeVisibilityResult: Decodable, Sendable {
    let globalRecipeID: UUID
    let status: String
    let displayOnCommunity: Bool
    enum CodingKeys: String, CodingKey { case globalRecipeID = "global_recipe_id", status, displayOnCommunity = "display_on_community" }
}
nonisolated struct CommunityRecipeManagementItem: Decodable, Sendable {
    let globalRecipeID: UUID
    let title, status: String
    let displayOnCommunity: Bool
    let revision: Int64
    enum CodingKeys: String, CodingKey { case globalRecipeID = "global_recipe_id", title, status, displayOnCommunity = "display_on_community", revision }
}
struct CommunityLookupPage: Encodable {
    let pageID: UUID
    let title: String
    var sourceTitle: String? = nil
    var sourceAuthor: String? = nil
    var sourcePageNumber: Int? = nil
    var ingredients: [RecipeV2Ingredient] = []
    var steps: [RecipeV2Step] = []
    enum CodingKeys: String, CodingKey {
        case pageID = "page_id", title, sourceTitle = "source_title", sourceAuthor = "source_author", sourcePageNumber = "source_page_number", ingredients, steps
    }
}
struct CommunityLookupRequest: Encodable {
    let pages: [CommunityLookupPage]
    init(pages: [CommunityLookupPage]) throws {
        guard pages.count <= 15, Set(pages.map(\.pageID)).count == pages.count else { throw RecipeV2ClientError.invalidRecipe }
        guard pages.allSatisfy({ !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            $0.title.count <= 256 && ($0.sourceTitle?.count ?? 0) <= 256 && ($0.sourceAuthor?.count ?? 0) <= 256 &&
            $0.ingredients.count <= 200 && $0.steps.count <= 200 &&
            ($0.sourcePageNumber.map { (1...Int(Int32.max)).contains($0) } ?? true)
        }), try JSONEncoder().encode(pages).count <= 256_000 else { throw RecipeV2ClientError.invalidRecipe }
        self.pages = pages
    }
    enum CodingKeys: String, CodingKey { case pages = "requested_pages" }
}
nonisolated struct CommunityLookupResult: Codable, Sendable {
    let contractVersion: String
    let pages: [Page]
    nonisolated struct Page: Codable, Sendable {
        let pageID: UUID
        let status: String
        let candidates: [Candidate]
        enum CodingKeys: String, CodingKey { case pageID = "page_id", status, candidates }
    }
    nonisolated struct Candidate: Codable, Sendable {
        let globalRecipeID: UUID
        let revision: Int64
        let title: String
        let source: RecipeSourceMetadata
        let exactTitle, ingredientEvidenceAgrees, instructionEvidenceAgrees, sourceEvidenceAgrees: Bool
        let requiresReview, automaticMatch: Bool
        enum CodingKeys: String, CodingKey {
            case globalRecipeID = "global_recipe_id", revision, title, source, exactTitle = "exact_title"
            case ingredientEvidenceAgrees = "ingredient_evidence_agrees", instructionEvidenceAgrees = "instruction_evidence_agrees"
            case sourceEvidenceAgrees = "source_evidence_agrees", requiresReview = "requires_review", automaticMatch = "automatic_match"
        }
    }
    enum CodingKeys: String, CodingKey { case contractVersion = "contract_version", pages }
}

/// Decode only the code for classification. Never log recipe-bearing server details.
nonisolated struct RecipeV2RPCFailure: Decodable, Error {
    let code: String
    var isRevisionOrRequestConflict: Bool { code == "40001" }
}

@MainActor protocol RecipeV2Transport {
    func call<P: Encodable, R: Decodable & Sendable>(_ name: String, params: P) async throws -> R
}

@MainActor struct HomeyRecipeV2Service {
    private let transport: any RecipeV2Transport
    private let capability: RecipeV2Capability
    private let isContextCurrent: @MainActor () -> Bool
    init(transport: any RecipeV2Transport, capability: RecipeV2Capability = .unavailable, isContextCurrent: @escaping @MainActor () -> Bool) {
        self.transport = transport; self.capability = capability; self.isContextCurrent = isContextCurrent
    }
    private func requireCapability() throws {
        guard capability != .unavailable else { throw RecipeV2ClientError.unavailable }
        try Task.checkCancellation()
        guard isContextCurrent() else { throw CancellationError() }
    }
    private func scopedCall<P: Encodable, R: Decodable & Sendable>(_ name: String, params: P) async throws -> R {
        try requireCapability()
        do {
            let result: R = try await transport.call(name, params: params)
            try Task.checkCancellation()
            guard isContextCurrent() else { throw CancellationError() }
            return result
        } catch {
            try Task.checkCancellation()
            guard isContextCurrent() else { throw CancellationError() }
            if let failure = error as? RecipeV2RPCFailure, failure.isRevisionOrRequestConflict {
                throw RecipeV2ClientError.revisionOrRequestConflict
            }
            throw error
        }
    }
    func saveHome(_ request: SaveHomeRecipeV2Request) async throws -> SaveHomeRecipeV2Result {
        try requireCapability()
        let result: SaveHomeRecipeV2Result = try await scopedCall("save_meal_recipe_v2", params: request)
        guard result.mealID == request.mealID, result.revision > 0 else { throw RecipeV2ClientError.invalidIdentity }
        return result
    }
    func contribute(_ request: SaveCommunityRecipeV2Request) async throws -> SaveCommunityRecipeV2Result {
        try requireCapability()
        let result: SaveCommunityRecipeV2Result = try await scopedCall("save_global_recipe_v2", params: request)
        guard result.revision > 0 else { throw RecipeV2ClientError.invalidIdentity }
        return result
    }
    func setVisibility(_ request: RecipeVisibilityRequest) async throws -> RecipeVisibilityResult {
        try requireCapability()
        let result: RecipeVisibilityResult = try await scopedCall("set_global_recipe_visibility", params: request)
        guard result.globalRecipeID == request.globalRecipeID else { throw RecipeV2ClientError.invalidIdentity }
        return result
    }
    func lookup(_ request: CommunityLookupRequest) async throws -> CommunityLookupResult {
        try requireCapability()
        let result: CommunityLookupResult = try await scopedCall("lookup_community_recipes", params: request)
        guard result.contractVersion == "homey-cookbook-lookup-v1",
              result.pages.count == request.pages.count,
              Set(result.pages.map(\.pageID)) == Set(request.pages.map(\.pageID)),
              result.pages.allSatisfy({ $0.candidates.count <= 5 &&
                  Set($0.candidates.map(\.globalRecipeID)).count == $0.candidates.count &&
                  (($0.status == "no_candidates" && $0.candidates.isEmpty) || ($0.status == "candidates" && !$0.candidates.isEmpty)) }),
              try JSONEncoder().encode(result).count <= 256_000
        else { throw RecipeV2ClientError.invalidRecipe }
        return result
    }
    func management() async throws -> [CommunityRecipeManagementItem] {
        try requireCapability()
        let items: [CommunityRecipeManagementItem] = try await scopedCall("get_my_community_recipe_management", params: Empty())
        guard items.count <= 100, Set(items.map(\.globalRecipeID)).count == items.count else { throw RecipeV2ClientError.invalidRecipe }
        return items
    }
    private struct Empty: Encodable {}
}

private extension String {
    var recipeNonblank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
