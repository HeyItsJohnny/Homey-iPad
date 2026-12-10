import Foundation

@MainActor extension MealEditorDraft {
    init(cookbookCandidate recipe: GlobalRecipe) throws {
        self.init()
        var draft = MealEditorDraft()
        draft.name = recipe.title; draft.description = ""; draft.mealTypes = recipe.mealTypeValues
        draft.source = .init(type: .legacy(recipe.sourceType, url: recipe.sourceURL), title: recipe.sourceTitle,
                                     author: recipe.sourceAuthor, pageNumber: recipe.sourcePageNumber, url: recipe.sourceURL)
        draft.sourceName = recipe.sourceTitle ?? ""; draft.sourceURL = recipe.sourceURL ?? ""
        draft.servingsText = recipe.servingsText ?? recipe.servings; draft.servings = recipe.servings.flatMap { Decimal(string: $0, locale: Locale(identifier: "en_US_POSIX")) }; draft.preparationTimeText = recipe.preparationTimeText; draft.cookingTimeText = recipe.cookingTimeText
        draft.prepTimeMinutes = recipe.prepTimeMinutes; draft.cookTimeMinutes = recipe.cookTimeMinutes
        draft.ingredients = recipe.ingredients.sorted { $0.sortOrder < $1.sortOrder }.map { item in
            var row = MealEditorIngredient(); row.name = item.ingredientName
            row.quantityText = item.quantityKind != nil ? (item.quantityText ?? "") : (item.quantity ?? "")
            row.unit = item.unit ?? ""; row.sectionName = item.sectionName ?? "Ingredients"; row.isOptional = item.isOptional; row.preparation = item.preparation ?? ""
            return CookbookIngredientNormalizer.normalize(row)
        }
        draft.steps = recipe.steps.sorted { $0.sortOrder < $1.sortOrder }.map { item in
            var row = MealEditorStep(); row.instruction = item.stepText; row.sectionName = item.sectionName; return row
        }
        draft.steps = CookbookStepNormalizer.normalize(draft.steps)
        _ = try RecipeV2Payload(draft: draft)
        self = draft
    }
}
