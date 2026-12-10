import Foundation

extension MealEditorDraft {
    init(meal: Meal, details: MealRecipeDetails) {
        self.init()
        name = meal.name; description = meal.description ?? ""
        mealTypes = meal.mealTypes; cuisine = meal.cuisine ?? ""; difficulty = meal.difficulty
        prepTimeMinutes = meal.prepTimeMinutes; cookTimeMinutes = meal.cookTimeMinutes; servings = meal.servings
        source = meal.recipeSource; sourceName = meal.sourceName ?? ""; sourceURL = meal.sourceURL ?? ""
        revision = meal.revision; isDraft = meal.isDraft ?? false
        originGlobalRecipeID = meal.originGlobalRecipeId
        primaryPhotoPath = meal.primaryPhotoPath; notes = meal.notes ?? details.recipe?.notes ?? ""; tags = meal.tags
        servingsText = meal.servingsText; preparationTimeText = meal.preparationTimeText; cookingTimeText = meal.cookingTimeText
        ingredients = details.ingredients.map {
            var item = MealEditorIngredient(id: $0.id, sectionName: $0.sectionName ?? "Ingredients", name: $0.ingredientName,
                quantityText: $0.displayQuantity, unit: $0.unit ?? "", preparation: $0.preparation ?? "", notes: $0.notes ?? "",
                isOptional: $0.isOptional, sortOrder: $0.sortOrder)
            item.sourceLine = $0.sourceLine
            item.importedQuantityText = $0.originalQuantityText
            item.importedQuantityDisplay = item.quantityText
            return item
        }
        steps = details.steps.map {
            var item = MealEditorStep(instruction: $0.instruction, timerMinutesText: $0.timerMinutes.map(String.init) ?? "",
                photoPath: $0.photoPath, stepNumber: $0.stepNumber)
            item.sectionName = $0.sectionName
            return item
        }
    }
}

extension SaveCommunityRecipeV2Result {
    var contributionMessage: String {
        if !displayOnCommunity || status != "active" { return "Contribution confirmed. It is not displayed in Community." }
        switch outcome {
        case "created": return "Recipe shared with Community."
        case "existing": return "This recipe already exists in Community."
        default: return "Your earlier Community contribution was confirmed."
        }
    }
}

/// A Website response becomes a reviewable draft; this mapping performs no writes.
extension MealEditorDraft {
    init(importedResponse response: RecipeImportResponse) {
        self.init()
        let recipe = response.recipe
        name = recipe.title; description = recipe.description ?? ""
        mealTypes = recipe.mealTypes; cuisine = recipe.cuisine ?? ""; tags = recipe.keywords
        prepTimeMinutes = recipe.prepTimeMinutes; cookTimeMinutes = recipe.cookTimeMinutes
        servingsText = recipe.servings
        servings = recipe.servings.flatMap { Decimal(string: $0, locale: Locale(identifier: "en_US_POSIX")) }
        let publisher = recipe.source.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        sourceName = publisher.isEmpty ? recipe.source.domain : publisher
        sourceURL = recipe.source.originalUrl
        // This response enters through Website Import; neither URL hosts nor recipe text classify it.
        source = .init(type: .website, title: sourceName, url: sourceURL)
        importedImageURL = recipe.imageUrl.flatMap(URL.init(string:))
        importedMetadata = .init(importId: response.importId, globalRecipeId: response.globalRecipeId,
            originalURL: recipe.source.originalUrl, normalizedURL: recipe.source.normalizedUrl,
            sourceDomain: recipe.source.domain, sourceName: recipe.source.name)
        ingredients = recipe.ingredients.sorted { $0.sortOrder < $1.sortOrder }.enumerated().map { index, item in
            MealEditorIngredient(sectionName: item.sectionName ?? "Ingredients", name: item.ingredientName,
                quantityText: RecipeAmountText.plain(item.quantity ?? ""), isOptional: item.isOptional, sortOrder: index + 1,
                importedQuantityText: item.quantity, importedQuantityDisplay: RecipeAmountText.plain(item.quantity ?? ""))
        }
        steps = recipe.steps.sorted { $0.sortOrder < $1.sortOrder }.enumerated().map { index, item in
            var step = MealEditorStep(instruction: item.stepText, stepNumber: index + 1)
            step.sectionName = item.sectionName
            if let section = item.sectionName?.trimmingCharacters(in: .whitespacesAndNewlines), !section.isEmpty,
               let prefix = step.instruction.range(of: section + ":", options: [.anchored, .caseInsensitive]) {
                step.instruction.removeSubrange(prefix)
                step.instruction = step.instruction.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return step
        }
        steps = steps.map { original in
            var step = original
            step.instruction = RecipeInstructionText.withoutOrdinal(step.instruction)
            return step
        }
    }
}
