import SwiftUI

struct ImportedRecipePreviewView: View {
    let response: RecipeImportResponse
    let saveDestination: RecipeSaveDestination
    var onOpenSavedRecipe: (UUID, Meal?, UUID?) -> Void

    init(
        response: RecipeImportResponse,
        homeId: UUID? = nil,
        saveDestination: RecipeSaveDestination = .home,
        onOpenSavedRecipe: @escaping (UUID, Meal?, UUID?) -> Void = { _, _, _ in }
    ) {
        self.response = response
        self.saveDestination = saveDestination
        self.onOpenSavedRecipe = onOpenSavedRecipe
    }

    var body: some View {
        MealEditorView(mode: .imported(response: response), saveDestination: saveDestination, onSaved: { mealID, meal, globalRecipeID in
            onOpenSavedRecipe(mealID, meal, globalRecipeID)
        })
    }
}
