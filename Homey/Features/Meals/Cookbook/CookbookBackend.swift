import Foundation
import Supabase

@MainActor protocol CookbookBackend {
    func lookup(_ page: CommunityLookupPage) async throws -> CommunityLookupResult.Page
    func candidate(_ candidate: CommunityLookupResult.Candidate) async throws -> MealEditorDraft
    func extract(_ request: CookbookExtractionRequest) async throws -> MealEditorDraft
}

@MainActor struct SupabaseCookbookBackend: CookbookBackend {
    let context: RecipeSaveContext?
    init(context: RecipeSaveContext? = nil) { self.context = context }
    private func validate() async throws { guard let context else { throw CookbookError.scopeChanged }; try await context.validate() }
    private let client = SupabaseManager.shared.client
    func lookup(_ page: CommunityLookupPage) async throws -> CommunityLookupResult.Page {
        try await validate()
        let service = HomeyRecipeV2Service(transport: SupabaseRecipeV2Transport(client: client, isContextCurrent: { context?.isCurrent() == true }), capability: RecipeV2Capability.hosted, isContextCurrent: { context?.isCurrent() == true })
        let result = try await service.lookup(CommunityLookupRequest(pages: [page]))
        guard result.pages.count == 1, let found = result.pages.first, found.pageID == page.pageID,
              (found.status == "no_candidates" && found.candidates.isEmpty) ||
              (found.status == "candidates" && !found.candidates.isEmpty && found.candidates.count <= 5) else { throw CookbookError.invalidResponse }
        return found
    }
    func candidate(_ candidate: CommunityLookupResult.Candidate) async throws -> MealEditorDraft {
        try await validate()
        let recipe = try await GlobalMealsService().fetchGlobalMeal(globalMealId: candidate.globalRecipeID)
        try await validate()
        guard recipe.status == "active", recipe.displayOnCommunity == true,
              recipe.revision == candidate.revision else { throw CookbookError.candidateChanged }
        return try MealEditorDraft(cookbookCandidate: recipe)
    }

    func extract(_ request: CookbookExtractionRequest) async throws -> MealEditorDraft {
        try await validate()
        guard request.book.isValid, !request.ocrText.isEmpty, request.ocrText.count <= 20_000,
              request.ocrText.utf8.count <= 64_000, try JSONEncoder().encode(request).count <= 96_000 else { throw CookbookError.invalidResponse }
        do {
            let response: HomeyAIHTTPResponse = try await client.functions.invoke("homey-cookbook-extractor", options: FunctionInvokeOptions(body: request)) { data, response in
                HomeyAIHTTPResponse(data: data, status: response.statusCode)
            }
            try await validate()
            guard (200..<300).contains(response.status) else { throw CookbookError.extractionFailed }
            guard response.data.count <= 256_000 else { throw CookbookError.invalidResponse }
            return try JSONDecoder().decode(CookbookExtractionResponse.self, from: response.data).draft(expected: request)
        } catch let error as FunctionsError {
            if case .httpError(let status, _) = error, [404, 503].contains(status) { throw CookbookError.extractionUnavailable }
            if case .httpError(let status, _) = error {
                if status == 401 { throw CookbookError.authenticationRequired }
                if status == 429 { throw CookbookError.rateLimited }
            }
            throw CookbookError.extractionFailed
        }
    }
}

nonisolated private struct HomeyAIHTTPResponse: Sendable { let data: Data; let status: Int }
