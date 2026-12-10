import Combine
import Foundation
import SwiftUI
import UIKit

@MainActor
final class MealEditorViewModel: ObservableObject {
    @Published var name = ""
    @Published var description = ""
    @Published var selectedMealTypes: [MealType] = []
    @Published var prepTimeText = ""
    @Published var cookTimeText = ""
    @Published var servingsText = ""
    @Published var difficulty: MealDifficulty?
    @Published var cuisine = ""
    @Published var tags: [String] = []
    @Published var notes = ""
    @Published var sourceName = ""
    @Published var sourceURLText = ""
    @Published var cookbookTitle = ""
    @Published var cookbookAuthor = ""
    @Published var cookbookPage = ""
    var isCookbookSource: Bool { initialDraft.source?.type == .cookbook }
    var sourceTypeDisplayName: String { initialDraft.resolvedSource.type.displayName }
    func reviewedDraft() throws -> MealEditorDraft {
        let draft = buildDraft()
        _ = try RecipeV2Payload(draft: draft)
        return draft
    }
    @Published var existingPhotoPath: String?
    @Published var existingPhotoURL: URL?
    @Published var selectedPhotoData: Data?
    @Published var selectedPhotoImage: UIImage?
    @Published private(set) var isProcessingPhoto = false
    @Published var ingredients: [MealEditorIngredient] = []
    @Published var steps: [MealEditorStep] = []
    @Published var isDraft = true
    @Published private(set) var isLoading = false
    @Published private(set) var isSaving = false
    @Published var errorMessage: String?
    @Published var successMessage: String?
    @Published private(set) var validationErrors: [MealEditorValidationError] = []
    @Published var addToHomeRecipes = true
    @Published var shareWithCommunity = false

    // Scanner's native dropdown maps onto the same destination flags used by V2 saving.
    var reviewSaveDestination: RecipeSaveDestination {
        get { shareWithCommunity ? (addToHomeRecipes ? .homeAndCommunity : .community) : .home }
        set {
            addToHomeRecipes = newValue != .community
            shareWithCommunity = newValue != .home
        }
    }

    var cookbookReviewSourceValidationMessage: String? {
        guard isCookbookSource else { return "This recipe needs cookbook attribution. Scan the page again." }
        guard !cookbookTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "Enter the cookbook name." }
        guard !cookbookAuthor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "Enter the author." }
        if !cookbookPage.isEmpty {
            guard let page = Int(cookbookPage), page > 0, page <= Int(Int32.max) else { return "Page # must be a positive whole number, or leave it blank." }
        }
        return nil
    }

    @Published private(set) var needsModernContributionAcknowledgment = false
    @Published private(set) var modernOutcome: RecipeSaveOutcome?
    private var modernOwner: HomeyRecipeSaveCoordinator?
    private var modernContext: RecipeSaveContext?
    private var acknowledgedModernDraft: MealEditorDraft?

    let mode: MealEditorMode
    private let mealService: MealServicing
    private let globalMealsService: GlobalMealsServicing
    private var initialDraft = MealEditorDraft()
    private var loadedMealID: UUID?
    private var persistedMealID: UUID?
    private var initialAddToHomeRecipes = true
    private var initialShareWithCommunity = false

    init(mode: MealEditorMode, saveDestination: RecipeSaveDestination = .home, mealService: MealServicing? = nil, globalMealsService: GlobalMealsServicing? = nil, modernOwner: HomeyRecipeSaveCoordinator? = nil, reviewDraft: MealEditorDraft? = nil) {
        self.mode = mode
        self.modernOwner = modernOwner
        self.mealService = mealService ?? MealService()
        self.globalMealsService = globalMealsService ?? GlobalMealsService()
        persistedMealID = mode.mealID
        switch mode {
        case .create, .imported:
            addToHomeRecipes = saveDestination != .community
            shareWithCommunity = saveDestination != .home
        case .edit:
            addToHomeRecipes = true
            shareWithCommunity = false
        }
        if case .create = mode { initialDraft = .manualRecipe }
        if let importedResponse = mode.importedResponse {
            applyImportedResponse(importedResponse)
        } else {
            ingredients = [MealEditorIngredient(sortOrder: 1)]
            steps = [MealEditorStep(stepNumber: 1)]
        }
        if let reviewDraft { apply(draft: reviewDraft) }
        if mode.mealID == nil {
            for index in ingredients.indices { ingredients[index].prepareCreationPresentation() }
        }
        captureInitialDraft()
    }

    var title: String {
        if persistedMealID != nil {
            return "Edit Meal"
        }

        switch mode {
        case .create, .imported:
            return "Create Meal"
        case .edit:
            return "Edit Meal"
        }
    }

    var subtitle: String {
        if persistedMealID != nil {
            return "Make changes to your recipe."
        }

        switch mode {
        case .create, .imported:
            return "Add a meal and recipe to your family's shared library."
        case .edit:
            return "Make changes to your recipe."
        }
    }

    var hasUnsavedChanges: Bool {
        buildDraft() != initialDraft
            || selectedPhotoData != nil
            || addToHomeRecipes != initialAddToHomeRecipes
            || shareWithCommunity != initialShareWithCommunity
    }

    var hasPhoto: Bool {
        selectedPhotoImage != nil || existingPhotoPath != nil || existingPhotoURL != nil
    }

    var isCreatingNewMeal: Bool {
        persistedMealID == nil && mode.mealID == nil
    }

    var showsDestinationControls: Bool {
        mode.mealID == nil
    }

    var hasSelectedSaveDestination: Bool {
        !showsDestinationControls || addToHomeRecipes || shareWithCommunity
    }

    private var permissionDeniedMessage: String {
        isCreatingNewMeal
            ? "You do not have permission to create meals in this Home."
            : "You do not have permission to edit meals in this Home."
    }

    func loadMealIfNeeded(homeId: UUID?) async {
        guard case .edit(let mealID) = mode else { return }
        guard loadedMealID != mealID else { return }
        guard homeId != nil else {
            errorMessage = "Choose a Home before editing this meal."
            return
        }

        let capturedContext = modernContext
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {

            let meal = try await mealService.fetchMeal(id: mealID)

            guard capturedContext?.isCurrent() == true, meal.homeId == homeId else { throw RecipeSaveOwnerError.scopeChanged }
            let recipeDetails = try await mealService.fetchRecipe(mealId: mealID)

            guard !Task.isCancelled, capturedContext?.isCurrent() == true else { return }

            apply(meal: meal, recipeDetails: recipeDetails)
            loadedMealID = mealID
            persistedMealID = mealID
            captureInitialDraft()

            if let path = existingPhotoPath {
                do {

                    existingPhotoURL = try await mealService.createSignedMealPhotoURL(path: path)
                } catch {
                    existingPhotoURL = nil

                }
            }
        } catch {

            guard capturedContext?.isCurrent() == true, !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
    }

    func retry(homeId: UUID?) async {
        loadedMealID = nil
        await loadMealIfNeeded(homeId: homeId)
    }

    func validateForDraft(permissions: HomePermissions) -> Bool {
        validationErrors = baseValidationErrors(permissions: permissions, requiresCompleteRecipe: false)
        return validationErrors.isEmpty
    }

    func validateForPublish(permissions: HomePermissions) -> Bool {
        validationErrors = baseValidationErrors(permissions: permissions, requiresCompleteRecipe: true)
        return validationErrors.isEmpty
    }

    func saveDraft(homeId: UUID?, permissions: HomePermissions) async -> MealEditorSaveResult {
        await saveModern(homeId: homeId, permissions: permissions, saveAsDraft: true)
    }
    func saveMeal(homeId: UUID?, permissions: HomePermissions) async -> MealEditorSaveResult {
        await saveModern(homeId: homeId, permissions: permissions, saveAsDraft: false)
    }

    func configureModernContext(_ context: RecipeSaveContext) {
        if let existing = modernContext, existing.scope != context.scope {
            modernOwner?.invalidate()
            errorMessage = RecipeSaveOwnerError.scopeChanged.localizedDescription
            return
        }
        modernContext = context
    }

    func invalidateModernSave() { modernOwner?.invalidate() }

    func acknowledgeModernContribution() {
        acknowledgedModernDraft = buildDraft()
        needsModernContributionAcknowledgment = false
    }

    func reviewContributionIsAcknowledged() -> Bool {
        if acknowledgedModernDraft == buildDraft() { return true }
        needsModernContributionAcknowledgment = true
        return false
    }

    func cancelModernAcknowledgment() { needsModernContributionAcknowledgment = false }

    private func saveModern(homeId: UUID?, permissions: HomePermissions, saveAsDraft: Bool) async -> MealEditorSaveResult {
        guard !isSaving else { return .failed }
        let destination: RecipeSaveDestination = saveAsDraft || !shareWithCommunity ? .home : (addToHomeRecipes ? .homeAndCommunity : .community)
        guard let homeId, hasSelectedSaveDestination || !showsDestinationControls,
              !saveAsDraft || addToHomeRecipes else {
            errorMessage = "Choose a Home and a supported save destination."
            return .failed
        }
        validationErrors = destination == .community
            ? communityValidationErrors(requiresCompleteRecipe: true)
            : baseValidationErrors(permissions: permissions, requiresCompleteRecipe: !saveAsDraft)
        guard validationErrors.isEmpty else { return .failed }
        if modernOwner == nil {
            guard let context = modernContext, context.scope.homeID == homeId, context.isCurrent() else {
                errorMessage = RecipeSaveOwnerError.scopeChanged.localizedDescription; return .failed
            }
            modernOwner = RecipeSaveOwnerFactory.hosted(context: context, mealID: persistedMealID, revision: initialDraft.revision)
        }
        guard let owner = modernOwner else { errorMessage = RecipeV2ClientError.unavailable.localizedDescription; return .failed }
        guard owner.scope.homeID == homeId else { owner.invalidate(); errorMessage = RecipeSaveOwnerError.scopeChanged.localizedDescription; return .failed }
        let reviewed = buildDraft()
        let acknowledges = acknowledgedModernDraft == reviewed
        if destination != .home && !acknowledges {
            needsModernContributionAcknowledgment = true
            return .failed
        }
        isSaving = true; errorMessage = nil
        defer { isSaving = false }
        do {
            var draft = reviewed
            draft.isDraft = saveAsDraft
            if destination != .community, owner.currentRevision == 0,
               let originID = draft.importedMetadata?.globalRecipeId {
                if initialDraft.originGlobalRecipeRevision == nil {
                    try await owner.validateScope()
                    let origin = try await globalMealsService.fetchGlobalMeal(globalMealId: originID)
                    try await owner.validateScope()
                    guard origin.id == originID, origin.isCommunityVisible, let revision = origin.revision, revision > 0 else {
                        throw RecipeSaveOwnerError.reloadRequired
                    }
                    initialDraft.originGlobalRecipeID = originID
                    initialDraft.originGlobalRecipeRevision = revision
                }
                draft.originGlobalRecipeID = initialDraft.originGlobalRecipeID
                draft.originGlobalRecipeRevision = initialDraft.originGlobalRecipeRevision
                if acknowledges {
                    var acknowledged = reviewed
                    acknowledged.originGlobalRecipeID = draft.originGlobalRecipeID
                    acknowledged.originGlobalRecipeRevision = draft.originGlobalRecipeRevision
                    acknowledgedModernDraft = acknowledged
                }
            }
            let photo: RecipeSavePhoto? = selectedPhotoData.map(RecipeSavePhoto.data)
                ?? (existingPhotoPath == nil ? draft.importedImageURL.map { .remote($0.absoluteString) } : nil)
            let result = try await owner.save(draft, destination: destination, contributionAcknowledged: acknowledges,
                initialPhotoPath: existingPhotoPath, photo: photo, upload: { [mealService] photo, mealID in
                    let data: Data
                    switch photo {
                    case .data(let selected): data = selected
                    case .remote(let value):
                        guard let url = URL(string: value) else { throw MealServiceError.invalidPhotoData }
                        data = try await self.downloadImportedSourceImage(from: url)
                    }
                    return try await mealService.uploadMealPhoto(homeId: homeId, mealId: mealID, imageData: data, fileExtension: "jpg", validate: owner.validateScope).path
                })
            try await owner.validateScope()
            modernOutcome = result
            if let metadata = draft.importedMetadata,
               let globalID = result.community?.globalRecipeID ?? metadata.globalRecipeId {
                try await mealService.markImportedRecipeSaved(importID: metadata.importId, globalRecipeID: globalID, validate: owner.validateScope)
                try await owner.validateScope()
            }
            if let home = result.home {
                persistedMealID = home.mealID; loadedMealID = home.mealID
                draft.revision = home.revision
                draft.primaryPhotoPath = owner.attachedPhotoPath ?? existingPhotoPath
            }
            if destination == .home && owner.hasPendingCommunityWrite {
                errorMessage = "Your Home recipe is saved. The earlier Community request remains unconfirmed. Turning sharing off does not withdraw it. Check Community before contributing again."
                return .failed
            }
            if destination == .community && owner.hasPendingHomeWrite {
                errorMessage = "Your Community contribution was confirmed. The earlier Home save remains unconfirmed. Reconcile it before closing this recipe."
                return .failed
            }
            apply(draft: draft)
            selectedPhotoData = nil
            captureInitialDraft()
            successMessage = result.community?.contributionMessage
            NotificationCenter.default.post(name: .homeyMealsDidChange, object: nil)
            guard let id = result.home?.mealID ?? result.community?.globalRecipeID else { throw RecipeSaveOwnerError.invalidResponse }
            return .saved(mealID: id, meal: nil, globalRecipeID: result.community?.globalRecipeID)
        } catch {
            // A scoped owner retains confirmed stages and immutable pending writes.
            // Do not let stale UI publish even an error into a different session.
            if modernContext?.isCurrent() == false || error is CancellationError { return .failed }
            if case RecipeSaveOwnerError.scopeChanged = error { return .failed }
            modernOutcome = .init(home: owner.confirmedHome, community: owner.confirmedCommunity)
            if let home = owner.confirmedHome { persistedMealID = home.mealID; loadedMealID = home.mealID }
            errorMessage = (owner.confirmedHome == nil ? "" : "Your Home recipe is saved. ") + error.localizedDescription
            return .failed
        }
    }

    func discardChanges() {
        apply(draft: initialDraft)
        addToHomeRecipes = initialAddToHomeRecipes
        shareWithCommunity = initialShareWithCommunity
        selectedPhotoData = nil
        selectedPhotoImage = nil

        validationErrors = []
        errorMessage = nil
    }

    func setPhotoData(_ data: Data) async {
        isProcessingPhoto = true
        defer { isProcessingPhoto = false }

        do {
            let processedPhoto = try processedJPEGPhoto(from: data)
            selectedPhotoData = processedPhoto.data
            selectedPhotoImage = processedPhoto.image

            validationErrors.removeAll { $0.field == .photo }

        } catch {
            selectedPhotoData = nil
            selectedPhotoImage = nil

            validationErrors.append(MealEditorValidationError(field: .photo, message: "We could not prepare that photo. Please choose another image."))

        }
    }

    func removePhoto() {
        existingPhotoPath = nil
        existingPhotoURL = nil
        selectedPhotoData = nil
        selectedPhotoImage = nil

        isProcessingPhoto = false
    }

    func toggleMealType(_ mealType: MealType) {
        if selectedMealTypes.contains(mealType) {
            selectedMealTypes.removeAll { $0 == mealType }
        } else {
            selectedMealTypes.append(mealType)
        }
    }

    func addTag(_ value: String) {
        let trimmedValue = value.trimmed
        guard !trimmedValue.isEmpty else { return }
        guard !tags.contains(where: { $0.caseInsensitiveCompare(trimmedValue) == .orderedSame }) else { return }
        tags.append(trimmedValue)
        tags.sort { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    func removeTag(_ tag: String) {
        tags.removeAll { $0 == tag }
    }

    func addIngredient(sectionName: String = "Ingredients") {
        ingredients.append(MealEditorIngredient(sectionName: sectionName, sortOrder: ingredients.count + 1))
    }

    func duplicateIngredient(_ ingredient: MealEditorIngredient) {
        var copy = ingredient
        copy = MealEditorIngredient(
            sectionName: ingredient.sectionName,
            name: ingredient.name,
            quantityText: ingredient.quantityText,
            unit: ingredient.unit,
            preparation: ingredient.preparation,
            notes: ingredient.notes,
            isOptional: ingredient.isOptional,
            sortOrder: ingredients.count + 1
        )
        copy.sourceLine = ingredient.sourceLine
        copy.importedQuantityText = ingredient.importedQuantityText
        copy.importedQuantityDisplay = ingredient.importedQuantityDisplay
        copy.reviewReasons = ingredient.reviewReasons

        ingredients.append(copy)
    }

    func deleteIngredient(_ ingredient: MealEditorIngredient) {
        ingredients.removeAll { $0.id == ingredient.id }
        if ingredients.isEmpty { addIngredient() }
        renumberIngredients()
    }

    func moveIngredients(from source: IndexSet, to destination: Int) {
        ingredients.move(fromOffsets: source, toOffset: destination)
        renumberIngredients()
    }

    func addStep() {
        steps.append(MealEditorStep(stepNumber: steps.count + 1))
    }

    func duplicateStep(_ step: MealEditorStep) {
        var copy = MealEditorStep(instruction: step.instruction, timerMinutesText: step.timerMinutesText, photoPath: step.photoPath, stepNumber: steps.count + 1)
        copy.sectionName = step.sectionName
        steps.append(copy)
    }

    func deleteStep(_ step: MealEditorStep) {
        steps.removeAll { $0.id == step.id }
        if steps.isEmpty { addStep() }
        renumberSteps()
    }

    func moveSteps(from source: IndexSet, to destination: Int) {
        steps.move(fromOffsets: source, toOffset: destination)
        renumberSteps()
    }

    func validationMessage(for field: MealEditorValidationField) -> String? {
        validationErrors.first(where: { $0.field == field })?.message
    }

    private func downloadImportedSourceImage(from url: URL) async throws -> Data {
        return try await RecipePhotoDownload.jpeg(from: url)
    }

    private func baseValidationErrors(permissions: HomePermissions, requiresCompleteRecipe: Bool) -> [MealEditorValidationError] {
        var errors: [MealEditorValidationError] = []
        let canSave = isCreatingNewMeal ? permissions.meals.canCreate : permissions.meals.canEdit
        if !canSave {
            errors.append(MealEditorValidationError(field: .permission, message: permissionDeniedMessage))
        }
        if name.trimmed.isEmpty {
            errors.append(MealEditorValidationError(field: .name, message: "Meal name is required."))
        } else if name.trimmed.count > 120 {
            errors.append(MealEditorValidationError(field: .name, message: "Use 120 characters or fewer."))
        }
        if requiresCompleteRecipe && selectedMealTypes.isEmpty {
            errors.append(MealEditorValidationError(field: .mealTypes, message: "Choose at least one meal type."))
        }
        validateNonNegativeInt(prepTimeText, field: .prepTime, message: "Prep time cannot be negative.", errors: &errors)
        validateNonNegativeInt(cookTimeText, field: .cookTime, message: "Cook time cannot be negative.", errors: &errors)
        validateServings(errors: &errors)
        validateSourceURL(errors: &errors)
        validateIngredients(errors: &errors)
        validateSteps(errors: &errors)
        return errors
    }

    private func communityValidationErrors(requiresCompleteRecipe: Bool) -> [MealEditorValidationError] {
        var errors: [MealEditorValidationError] = []
        if name.trimmed.isEmpty {
            errors.append(MealEditorValidationError(field: .name, message: "Meal name is required."))
        } else if name.trimmed.count > 120 {
            errors.append(MealEditorValidationError(field: .name, message: "Use 120 characters or fewer."))
        }
        if requiresCompleteRecipe && selectedMealTypes.isEmpty {
            errors.append(MealEditorValidationError(field: .mealTypes, message: "Choose at least one meal type."))
        }
        validateNonNegativeInt(prepTimeText, field: .prepTime, message: "Prep time cannot be negative.", errors: &errors)
        validateNonNegativeInt(cookTimeText, field: .cookTime, message: "Cook time cannot be negative.", errors: &errors)
        validateServings(errors: &errors)
        validateSourceURL(errors: &errors)
        validateIngredients(errors: &errors)
        validateSteps(errors: &errors)
        return errors
    }

    private func validateNonNegativeInt(_ value: String, field: MealEditorValidationField, message: String, errors: inout [MealEditorValidationError]) {
        let trimmedValue = value.trimmed
        guard !trimmedValue.isEmpty else { return }
        guard let intValue = Int(trimmedValue), intValue >= 0 else {
            errors.append(MealEditorValidationError(field: field, message: message))
            return
        }
    }

    private func validateServings(errors: inout [MealEditorValidationError]) {
        let trimmedValue = servingsText.trimmed
        guard !trimmedValue.isEmpty else { return }
        guard let servings = Decimal(string: trimmedValue, locale: Locale(identifier: "en_US_POSIX")), servings > 0 else {
            errors.append(MealEditorValidationError(field: .servings, message: "Servings must be greater than zero."))
            return
        }
    }

    private func validateSourceURL(errors: inout [MealEditorValidationError]) {
        let trimmedValue = sourceURLText.trimmed
        guard !trimmedValue.isEmpty else { return }
        guard let url = URL(string: trimmedValue), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme), url.host != nil else {
            errors.append(MealEditorValidationError(field: .sourceURL, message: "Enter a valid URL."))
            return
        }
    }

    private func validateIngredients(errors: inout [MealEditorValidationError]) {
            if ingredients.contains(where: { $0.v2IngredientName.trimmed.isEmpty && (!$0.authoritativeQuantityText.trimmed.isEmpty || !$0.unit.trimmed.isEmpty) }) {
                errors.append(.init(field: .ingredients, message: "Enter each ingredient name."))
            }

    }

    private func validateSteps(errors: inout [MealEditorValidationError]) {
        do {
            for step in steps where !step.instruction.trimmed.isEmpty { _ = try optionalInt(step.timerMinutesText, field: .steps) }
        } catch {
            errors.append(MealEditorValidationError(field: .steps, message: error.localizedDescription))
        }
    }

    private var sourceForDraft: RecipeSourceMetadata? {
        guard var source = initialDraft.source else { return nil }
        if source.type == .cookbook {
            source.title = cookbookTitle; source.author = cookbookAuthor
            source.pageNumber = cookbookPage.isEmpty ? nil : (Int(cookbookPage) ?? 0)
        } else { source.title = sourceName.nilIfTrimmedEmpty }
        return source
    }

    private func buildDraft() -> MealEditorDraft {
        MealEditorDraft(
            isDraft: isDraft,
            name: name.trimmed,
            description: description.trimmed,
            mealTypes: selectedMealTypes,
            cuisine: cuisine.trimmed,
            difficulty: difficulty,
            prepTimeMinutes: Int(prepTimeText.trimmed),
            cookTimeMinutes: Int(cookTimeText.trimmed),
            servings: Decimal(string: servingsText.trimmed, locale: Locale(identifier: "en_US_POSIX")),
            primaryPhotoPath: existingPhotoPath,
            sourceName: sourceName.trimmed,
            sourceURL: sourceURLText.trimmed,
            notes: notes.trimmed,
            tags: tags,
            ingredients: ingredients,
            steps: steps,
            importedMetadata: initialDraft.importedMetadata,
            importedImageURL: selectedPhotoData == nil ? existingPhotoURL : nil,
            source: sourceForDraft,
            revision: initialDraft.revision,
            originGlobalRecipeID: initialDraft.originGlobalRecipeID,
            originGlobalRecipeRevision: initialDraft.originGlobalRecipeRevision,
            servingsText: servingsText.trimmed == (initialDraft.servings.map(String.init(describing:)) ?? "") ? initialDraft.servingsText : servingsText.nilIfTrimmedEmpty,
            preparationTimeText: Int(prepTimeText) == initialDraft.prepTimeMinutes ? initialDraft.preparationTimeText : nil,
            cookingTimeText: Int(cookTimeText) == initialDraft.cookTimeMinutes ? initialDraft.cookingTimeText : nil
        )
    }

    private func apply(meal: Meal, recipeDetails: MealRecipeDetails) {
        isDraft = meal.isDraft ?? isDraft
        initialDraft.source = meal.recipeSource
        cookbookTitle = meal.recipeSource.title ?? ""; cookbookAuthor = meal.recipeSource.author ?? ""
        cookbookPage = meal.recipeSource.pageNumber.map(String.init) ?? ""
        initialDraft.revision = meal.revision
        initialDraft.originGlobalRecipeID = meal.originGlobalRecipeId
        // Step 4 stores origin ID, but not its revision. Revalidate it at V2 cutover.
        initialDraft.originGlobalRecipeRevision = nil
        initialDraft.servingsText = meal.servingsText
        initialDraft.preparationTimeText = meal.preparationTimeText
        initialDraft.cookingTimeText = meal.cookingTimeText
        name = meal.name
        description = meal.description ?? ""
        selectedMealTypes = meal.mealTypes
        cuisine = meal.cuisine ?? ""
        difficulty = meal.difficulty
        prepTimeText = meal.prepTimeMinutes.map(String.init) ?? ""
        cookTimeText = meal.cookTimeMinutes.map(String.init) ?? ""
        servingsText = meal.servings.map(String.init(describing:)) ?? ""
        existingPhotoPath = meal.primaryPhotoPath
        sourceName = meal.sourceName ?? ""
        sourceURLText = meal.sourceURL ?? ""
        notes = meal.notes ?? recipeDetails.recipe?.notes ?? ""
        tags = meal.tags
        ingredients = recipeDetails.ingredients.enumerated().map { index, ingredient in
            var draft = MealEditorIngredient(
                id: ingredient.id,
                sectionName: ingredient.sectionName ?? "Ingredients",
                name: ingredient.ingredientName,
                quantityText: ingredient.displayQuantity,
                unit: ingredient.unit ?? "",
                preparation: ingredient.preparation ?? "",
                notes: ingredient.notes ?? "",
                isOptional: ingredient.isOptional,
                sortOrder: index + 1
            )
            draft.sourceLine = ingredient.sourceLine
            draft.importedQuantityText = ingredient.originalQuantityText
            draft.importedQuantityDisplay = draft.quantityText
            return draft
        }
        if ingredients.isEmpty { addIngredient() }
        steps = recipeDetails.steps.enumerated().map { index, step in
            var draft = MealEditorStep(
                instruction: step.instruction,
                timerMinutesText: step.timerMinutes.map(String.init) ?? "",
                photoPath: step.photoPath,
                stepNumber: index + 1
            )
            draft.sectionName = step.sectionName
            return draft
        }
        if steps.isEmpty { addStep() }
    }

    private func applyImportedResponse(_ response: RecipeImportResponse) {
        apply(draft: MealEditorDraft(importedResponse: response))
    }

    private func apply(draft: MealEditorDraft) {
        initialDraft = draft
        cookbookTitle = draft.source?.title ?? ""; cookbookAuthor = draft.source?.author ?? ""
        cookbookPage = draft.source?.pageNumber.map(String.init) ?? ""
        isDraft = draft.isDraft
        name = draft.name
        description = draft.description
        selectedMealTypes = draft.mealTypes
        cuisine = draft.cuisine
        difficulty = draft.difficulty
        prepTimeText = draft.prepTimeMinutes.map(String.init) ?? ""
        cookTimeText = draft.cookTimeMinutes.map(String.init) ?? ""
        servingsText = draft.servings.map(String.init(describing:)) ?? ""
        existingPhotoPath = draft.primaryPhotoPath
        sourceName = draft.sourceName
        sourceURLText = draft.sourceURL
        notes = draft.notes
        tags = draft.tags
        ingredients = draft.ingredients.isEmpty ? [MealEditorIngredient(sortOrder: 1)] : draft.ingredients
        steps = draft.steps.isEmpty ? [MealEditorStep(stepNumber: 1)] : draft.steps
        existingPhotoURL = draft.importedImageURL
    }

    private func captureInitialDraft() {
        initialDraft = buildDraft()
        initialAddToHomeRecipes = addToHomeRecipes
        initialShareWithCommunity = shareWithCommunity
    }

    private func renumberIngredients() {
        for index in ingredients.indices {
            ingredients[index].sortOrder = index + 1
        }
    }

    private func renumberSteps() {
        for index in steps.indices {
            steps[index].stepNumber = index + 1
        }
    }

    private func optionalInt(_ value: String, field: MealEditorValidationField) throws -> Int? {
        let trimmedValue = value.trimmed
        guard !trimmedValue.isEmpty else { return nil }
        guard let intValue = Int(trimmedValue), intValue >= 0 else {
            throw MealServiceError.invalidMealTime
        }
        return intValue
    }

    private func processedJPEGPhoto(from data: Data) throws -> ProcessedMealPhoto {
        guard !data.isEmpty, let image = UIImage(data: data) else {
            throw MealServiceError.invalidPhotoData
        }
        let maxDimension: CGFloat = 2048
        let size = image.size
        let scale = min(1, maxDimension / max(size.width, size.height))
        let targetSize = CGSize(width: size.width * scale, height: size.height * scale)

        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let renderedImage = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        guard let jpegData = renderedImage.jpegData(compressionQuality: 0.82), !jpegData.isEmpty else {
            throw MealServiceError.invalidPhotoData
        }
        return ProcessedMealPhoto(
            data: jpegData,
            image: renderedImage,
            originalPixelSize: size,
            resizedPixelSize: targetSize,
            originalByteCount: data.count
        )
    }
}

private struct ProcessedMealPhoto {
    let data: Data
    let image: UIImage
    let originalPixelSize: CGSize
    let resizedPixelSize: CGSize
    let originalByteCount: Int
}

private extension String {
    var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var nilIfTrimmedEmpty: String? {
        let trimmedValue = trimmed
        return trimmedValue.isEmpty ? nil : trimmedValue
    }
}
