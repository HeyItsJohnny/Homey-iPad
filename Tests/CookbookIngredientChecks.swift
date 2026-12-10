import Foundation

@main struct CookbookIngredientChecks {
    @MainActor static func main() async throws {
        var count = 0
        func check(_ value: Bool, _ label: String = "", line: Int = #line) { precondition(value, "\(line): \(label)"); count += 1 }
        let cases: [(String,String,String,String,String?)] = [
            ("4tbsp(56g) unsalted butter","unsalted butter","4","tablespoons",nil),
            ("4tbsp (56g) unsalted butter","unsalted butter","4","tablespoons",nil),
            ("4 tbsp (56g) unsalted butter","unsalted butter","4","tablespoons",nil),
            ("1/4 cup (12g) chives","chives","1/4","cup",nil),
            ("¼ cup (12g) chives","chives","1/4","cup",nil),
            ("8 slices cooked bacon","cooked bacon","8","slices",nil),
            ("6 large eggs","large eggs","6","",nil),
            ("1 tbsp (15g) crème fraîche","crème fraîche","1","tablespoons",nil),
            ("2 tbsp (30ml) extra-virgin olive oil","extra-virgin olive oil","2","tablespoons",nil),
            ("Ultra-garlicky mayo","Ultra-garlicky mayo","","",nil),
            ("3 large egg yolks","large egg yolks","3","",nil),
            ("Splash of white distilled vinegar","white distilled vinegar","splash","",nil),
            ("Kosher salt to taste","Kosher salt","to taste","",nil),
            ("1½ cups flour","flour","1 1/2","cups",nil),
            ("1¼ cups milk","milk","1 1/4","cups",nil),
            ("½–¾ cup flour","flour","1/2-3/4","cup",nil),
            ("1–2 cloves garlic","garlic","1-2","cloves",nil),
            ("1 slice bread","bread","1","slice",nil),
            ("½ bunch chives","chives","1/2","bunch",nil),
            ("2 bunches parsley","parsley","2","bunches",nil),
            ("4 oz cheese","cheese","4","ounces",nil),
            ("2 lb potatoes","potatoes","2","pounds",nil),
            ("50 g flour","flour","50","grams",nil),
            ("2 kg flour","flour","2","kilograms",nil),
            ("30 ml vinegar","vinegar","30","milliliters",nil),
            ("6 large eges","large eggs","6","",nil),
            ("6 large eg8>","large eggs","6","",nil),
            ("3 targe eggs","large eggs","3","",nil),
            ("¼ cup (12g) chives, thinly suced","chives","1/4","cup","thinly sliced"),
            ("1 tbps (15g) creme traiche","crème fraîche","1","tablespoons",nil),
            ("2 tsp salt","salt","2","teaspoons",nil)
        ]
        for (raw, name, quantity, unit, prep) in cases {
            let row = CookbookIngredientNormalizer.line(raw)
            check(row.name == name, "\(raw) name: \(row.name)")
            check(row.quantityText == quantity, "\(raw) quantityText: \(row.quantityText)")
            check(row.unit == unit, "\(raw) unit: \(row.unit)")
            check(row.preparation == (prep ?? ""), "\(raw) preparation")
            check(row.sourceLine == raw, "Original OCR including secondary measures stays private and exact")
        }
        for (raw, plain) in [("¼","1/4"),("½","1/2"),("¾","3/4"),("1½","1 1/2"),("1¼","1 1/4"),("1–2","1-2"),("¹⁄₄","1/4"),("1¹⁄₂","1 1/2"),("⅛","1/8"),("2.75","2.75"),("to taste","to taste")] {
            check(RecipeAmountText.plain(raw) == plain)
        }
        for (name,q,unit) in [("unsalted butter","4 tbsp (56g)","tbsp unsalted butter"),("4 tbsp (56g) unsalted butter","4 tbsp (56g)","unsalted butter"),("(56g) unsalted butter","4","tbsp")] {
            let row = CookbookIngredientNormalizer.normalize(.init(name:name,quantityText:q,unit:unit,sourceLine:"4 tbsp (56g) unsalted butter"))
            check(row.name == "unsalted butter" && row.quantityText == "4" && row.unit == "tablespoons", "Field overlap")
        }
        let duplicate = CookbookIngredientNormalizer.normalize(.init(name:"flour flour",quantityText:"1",unit:"cups flour",sourceLine:"1 cup flour"))
        check(duplicate.name == "flour" && duplicate.quantityText == "1" && duplicate.unit == "cup")
        let egg = CookbookIngredientNormalizer.normalize(.init(name:"eggs",quantityText:"6",unit:"large eggs",sourceLine:"6 large eggs"))
        check(egg.name == "large eggs" && egg.unit.isEmpty)
        let mixedFields = CookbookIngredientNormalizer.normalize(.init(name:"eggs",quantityText:"3 targe",unit:"targe",sourceLine:"3 targe eggs"))
        check(mixedFields.name == "large eggs" && mixedFields.quantityText == "3" && mixedFields.unit.isEmpty)
        let quantityUnit = CookbookIngredientNormalizer.normalize(.init(name:"butter",quantityText:"4 tbsp",unit:"butter"))
        check(quantityUnit.name == "butter" && quantityUnit.quantityText == "4" && quantityUnit.unit == "tablespoons")
        let splitName = CookbookIngredientNormalizer.normalize(.init(name:"unsalted",quantityText:"4",unit:"butter",sourceLine:"4 tbsp (56g) unsalted butter"))
        check(splitName.name == "unsalted butter" && splitName.quantityText == "4" && splitName.unit == "tablespoons")
        let saltUnit = CookbookIngredientNormalizer.normalize(.init(name:"Kosher salt",quantityText:"to taste",unit:"tsp",sourceLine:"Kosher salt to taste"))
        check(saltUnit.quantityText == "to taste" && saltUnit.unit.isEmpty)
        let taste = CookbookIngredientNormalizer.normalize(.init(name:"Kosher salt",quantityText:"to taste",unit:"to taste",sourceLine:"Kosher salt to taste"))
        check(taste.quantityText == "to taste" && taste.unit.isEmpty)
        let splash = CookbookIngredientNormalizer.normalize(.init(name:"vinegar",quantityText:"Splash",unit:"of",sourceLine:"Splash of vinegar"))
        check(splash.quantityText == "splash" && splash.unit.isEmpty)
        let nameAmount = CookbookIngredientNormalizer.normalize(.init(name:"Ultra-garlicky mayo",quantityText:"Ultra-garlicky mayo",sourceLine:"Ultra-garlicky mayo"))
        check(nameAmount.quantityText.isEmpty && nameAmount.name == "Ultra-garlicky mayo")
        let unknown = CookbookIngredientNormalizer.normalize(.init(name:"protein powder",quantityText:"2",unit:"scoops",sourceLine:"2 scoops protein powder"))
        check(unknown.unit == "scoops" && !unknown.reviewReasons.isEmpty)
        let partial = CookbookIngredientNormalizer.line("3 targe")
        check(partial.name == "targe" && partial.quantityText == "3" && !partial.reviewReasons.isEmpty)
        let corrupted = CookbookIngredientNormalizer.line("2 glo8> cheese")
        check(corrupted.name == "glo8> cheese" && !corrupted.reviewReasons.isEmpty)
        check(CookbookIngredientNormalizer.line("1/0 cup flour").reviewReasons.isEmpty == false)
        check(CookbookIngredientNormalizer.line("Miso Koji").name == "Miso Koji", "No broad fuzzy name correction")
        for name in ["1000 Island dressing", "00 flour", "5-spice powder", "2% milk", "7Up"] {
            let unchanged = CookbookIngredientNormalizer.line(name)
            check(unchanged.name == name && unchanged.quantityText.isEmpty && unchanged.unit.isEmpty)
        }
        let book = CookbookBook(title:"Invented Book",author:"Author",pageNumber:18), page = UUID()
        let raw = "¼ cup (12g) chives, thinly suced"
        let request = CookbookExtractionRequest(pageID:page,book:book,ocrText:raw)
        let encodedBook = try JSONSerialization.jsonObject(with:JSONEncoder().encode(book))
        var response:[String:Any] = ["schema_version":1,"page_id":page.uuidString,"status":"success","book":encodedBook,"error":NSNull(),"recipe":["title":"Invented dish","ingredients":[["ingredient_name":"¼ cup (12g) chives, thinly suced","quantity_text":"¼ cup (12g)","unit":"cup chives","preparation":NSNull(),"section_name":"Garnish","source_line":raw]],"steps":[["instruction":"Hollandaise:","section_name":"Hollandaise"],["instruction":"Hollandaise: 1. Whisk gently.","section_name":"Hollandaise"]],"servings_text":NSNull(),"preparation_time_text":NSNull(),"cooking_time_text":NSNull()]]
        func extraction() throws -> MealEditorDraft { try JSONDecoder().decode(CookbookExtractionResponse.self,from:JSONSerialization.data(withJSONObject:response)).draft(expected:request) }
        var draft = try extraction()
        check(draft.ingredients[0].name == "chives" && draft.ingredients[0].quantityText == "1/4" && draft.ingredients[0].unit == "cup")
        check(draft.ingredients[0].preparation == "thinly sliced" && draft.ingredients[0].sourceLine == raw)
        check(draft.steps.count == 1 && draft.steps[0].sectionName == "Hollandaise" && draft.steps[0].instruction == "Whisk gently.")
        var home = try JSONSerialization.jsonObject(with:JSONEncoder().encode(RecipeV2Payload(draft:draft))) as! [String:Any]
        var rows = home["ingredients"] as! [[String:Any]]
        check(rows[0]["quantity_text"] as? String == "1/4" && rows[0]["source_line"] as? String == raw)
        let normalizedRows = rows
        let publicData = try JSONEncoder().encode(RecipeV2Payload(draft:draft,community:true))
        check(!String(data:publicData,encoding:.utf8)!.contains("source_line") && !String(data:publicData,encoding:.utf8)!.contains("suced"))
        // A hypothetical normalization before raw evidence validation is correctly rejected.
        var recipe = response["recipe"] as! [String:Any], ingredient = (recipe["ingredients"] as! [[String:Any]])[0]
        ingredient["quantity_text"] = "1/4"; recipe["ingredients"] = [ingredient]; response["recipe"] = recipe
        do { _ = try extraction(); preconditionFailure("ASCII must not bypass raw Unicode validation") } catch { count += 1 }
        // The user's edited fields win; the original line is never re-parsed on save/reload.
        draft.ingredients[0].name = "Hand edited parsley"; draft.ingredients[0].quantityText = "1-2"; draft.ingredients[0].unit = "handfuls"; draft.ingredients[0].preparation = "torn"
        home = try JSONSerialization.jsonObject(with:JSONEncoder().encode(RecipeV2Payload(draft:draft))) as! [String:Any]; rows = home["ingredients"] as! [[String:Any]]
        check(rows[0]["ingredient_name"] as? String == "Hand edited parsley" && rows[0]["quantity_text"] as? String == "1-2" && rows[0]["unit"] as? String == "handfuls")
        let homeID=UUID(), mealID=UUID()
        let header:[String:Any] = ["id":mealID.uuidString,"home_id":homeID.uuidString,"name":"Invented dish","meal_types":[],"source_type":"cookbook","source_title":book.title,"source_author":book.author,"source_page_number":18,"is_archived":false,"is_draft":false,"tags":[],"revision":7,"created_by":UUID().uuidString,"created_at":0,"updated_at":0]
        let savedMeal = try JSONDecoder().decode(Meal.self,from:JSONSerialization.data(withJSONObject:header))
        var normalizedStored = normalizedRows[0]; normalizedStored["id"]=UUID().uuidString; normalizedStored["recipe_id"]=UUID().uuidString; normalizedStored["sort_order"]=1; normalizedStored["quantity"]=0.25; normalizedStored["quantity_kind"]="scalar"; normalizedStored["created_at"]=0; normalizedStored["updated_at"]=0
        let normalizedIngredient=try JSONDecoder().decode(RecipeIngredient.self,from:JSONSerialization.data(withJSONObject:normalizedStored))
        let storedStep:[String:Any] = ["id":UUID().uuidString,"recipe_id":UUID().uuidString,"instruction":"Whisk gently.","step_number":1,"section_name":"Hollandaise","created_at":0,"updated_at":0]
        let normalizedStep=try JSONDecoder().decode(RecipeStep.self,from:JSONSerialization.data(withJSONObject:storedStep))
        let normalizedReopen=MealEditorDraft(meal:savedMeal, details: .init(recipe:nil,ingredients:[normalizedIngredient],steps:[normalizedStep]))
        check(normalizedReopen.ingredients[0].name == "chives" && normalizedReopen.ingredients[0].quantityText == "1/4" && normalizedReopen.ingredients[0].unit == "cup" && normalizedReopen.ingredients[0].preparation == "thinly sliced")
        check(normalizedReopen.ingredients[0].sourceLine == raw && normalizedReopen.steps[0].sectionName == "Hollandaise" && normalizedReopen.steps[0].instruction == "Whisk gently.")
        let normalizedSaveAgain = try RecipeV2Payload(draft:normalizedReopen)
        check(normalizedSaveAgain.ingredients[0].quantityText == "1/4")
        var stored = rows[0]; stored["id"]=UUID().uuidString; stored["recipe_id"]=UUID().uuidString; stored["sort_order"]=1; stored["quantity"]=1; stored["quantity_kind"]="range"; stored["quantity_max"]=2; stored["created_at"]=0; stored["updated_at"]=0
        let savedRow=try JSONDecoder().decode(RecipeIngredient.self,from:JSONSerialization.data(withJSONObject:stored))
        let reopened = MealEditorDraft(meal:savedMeal, details: .init(recipe:nil,ingredients:[savedRow],steps:[]))
        check(reopened.ingredients[0].name == "Hand edited parsley" && reopened.ingredients[0].quantityText == "1-2" && reopened.ingredients[0].unit == "handfuls" && reopened.ingredients[0].preparation == "torn")
        check(reopened.ingredients[0].sourceLine == raw && reopened.resolvedSource == draft.resolvedSource && reopened.revision == 7)
        let savedAgain=try RecipeV2Payload(draft:reopened)
        check(savedAgain.ingredients[0].quantityText == "1-2")
        let local=CookbookOCREvidence.draft(text:"Invented dish\nIngredients\n4 tbsp (56g) unsalted butter\nDirections\nHollandaise\n1. Whisk gently.\nAssembly:\n2. Serve.",book:book)
        check(local.ingredients[0].name == "unsalted butter" && local.ingredients[0].quantityText == "4" && local.ingredients[0].unit == "tablespoons")
        check(local.steps.map(\.sectionName) == ["Hollandaise","Assembly"] && local.steps.map(\.instruction) == ["Whisk gently.","Serve."])
        let headings = CookbookStepNormalizer.normalize([.init(instruction:"Hollandaise"),.init(instruction:"1. Whisk gently.")])
        check(headings.count == 1 && headings[0].sectionName == "Hollandaise" && headings[0].instruction == "Whisk gently.")
        let numbered = CookbookStepNormalizer.normalize([.init(instruction:"1. Hollandaise: Whisk gently.",sectionName:"Hollandaise")])
        check(numbered[0].instruction == "Whisk gently.")
        let explicit = CookbookStepNormalizer.normalize([.init(instruction:"Mix at 1.5 speed.",sectionName:"Batter"),.init(instruction:"Serve.",sectionName:"Finish")])
        check(explicit.map(\.instruction) == ["Mix at 1.5 speed.","Serve."], "No unrelated directions rewrite")
        // Stable identity and explicit-edit semantics are model-level, not a render-time parser.
        let originalRow = MealEditorIngredient(name: "4 tbsp (56g) unsalted butter", quantityText: "4 tbsp (56g)", unit: "tbsp butter", sourceLine: "4 tbsp (56g) unsalted butter", importedQuantityText: "old", importedQuantityDisplay: "old")
        let normalizedRow = CookbookIngredientNormalizer.normalize(originalRow)
        check(normalizedRow.id == originalRow.id && normalizedRow.importedQuantityText == nil && normalizedRow.importedQuantityDisplay == nil)
        check(normalizedRow.sectionName == originalRow.sectionName && normalizedRow.sourceLine == originalRow.sourceLine)
        var explicitAmount = MealEditorIngredient(name: "flour", quantityText: "1 1/2", unit: "cups", sourceLine: "1½ cups flour", importedQuantityText: "1½", importedQuantityDisplay: "1 1/2", reviewReasons: ["internal reason"])
        check(explicitAmount.authoritativeQuantityText == "1½")
        explicitAmount.edit(\.quantityText, value: "1 1/2")
        check(explicitAmount.importedQuantityText == nil && explicitAmount.authoritativeQuantityText == "1 1/2", "Explicitly confirming the displayed amount wins over original spelling")
        check(explicitAmount.sourceLine == "1½ cups flour" && explicitAmount.reviewReasons.isEmpty)
        for key in [\MealEditorIngredient.name, \MealEditorIngredient.unit, \MealEditorIngredient.preparation] {
            var edited = normalizedRow
            edited.reviewReasons = ["internal reason"]; edited.edit(key, value: "Explicit correction")
            check(edited[keyPath: key] == "Explicit correction" && edited.reviewReasons.isEmpty && edited.sourceLine == originalRow.sourceLine)
        }
        let keptStep = MealEditorStep(instruction: "Hollandaise: 3. Whisk gently.", stepNumber: 3, sectionName: "Hollandaise")
        let kept = CookbookStepNormalizer.normalize([keptStep])
        check(kept[0].id == keptStep.id && kept[0].instruction == "Whisk gently." && kept[0].stepNumber == 1)
        // Website/Instagram-supported origins receive display spelling only, not culinary heuristics.
        let webSource = ImportedRecipeSource(originalUrl: "https://example.invalid/recipe", normalizedUrl: "https://example.invalid/recipe", domain: "example.invalid", name: "Publisher")
        let webResponse = RecipeImportResponse(importId: UUID(), globalRecipeId: nil, alreadyExists: false, normalizedUrl: webSource.normalizedUrl,
            recipe: .init(title: "Website recipe", description: nil, imageUrl: nil, prepTimeMinutes: nil, cookTimeMinutes: nil, totalTimeMinutes: nil, servings: nil, cuisine: nil, mealTypes: [.dinner], keywords: [],
                ingredients: [.init(sectionName: "Sauce", ingredientName: "00 flour", quantity: "1½", isOptional: false, sortOrder: 0)],
                steps: [.init(sectionName: "Sauce", stepText: "Sauce: Mix at 1.5 speed.", sortOrder: 0)], nutrition: nil, source: webSource))
        var webDraft = MealEditorDraft(importedResponse: webResponse)
        check(webDraft.ingredients[0].name == "00 flour" && webDraft.ingredients[0].quantityText == "1 1/2" && webDraft.ingredients[0].unit.isEmpty)
        check(webDraft.ingredients[0].authoritativeQuantityText == "1½")
        check(webDraft.steps[0].instruction == "Mix at 1.5 speed." && webDraft.steps[0].sectionName == "Sauce")
        check(try RecipeV2Payload(draft: webDraft).ingredients[0].quantityText == "1½")
        webDraft.ingredients[0].edit(\.quantityText, value: "3/4-1")
        check(try RecipeV2Payload(draft: webDraft).ingredients[0].quantityText == "3/4-1")
        let instagramSource = ImportedRecipeSource(originalUrl: "https://www.instagram.com/p/SyntheticRecipe/", normalizedUrl: "https://www.instagram.com/p/SyntheticRecipe/", domain: "instagram.com", name: "Instagram")
        let instagramResponse = RecipeImportResponse(importId: UUID(), globalRecipeId: nil, alreadyExists: false, normalizedUrl: instagramSource.normalizedUrl,
            recipe: .init(title: "Supported-origin recipe", description: nil, imageUrl: nil, prepTimeMinutes: nil, cookTimeMinutes: nil, totalTimeMinutes: nil, servings: nil, cuisine: nil, mealTypes: [.dinner], keywords: [], ingredients: webResponse.recipe.ingredients, steps: webResponse.recipe.steps, nutrition: nil, source: instagramSource))
        let instagramDraft = MealEditorDraft(importedResponse: instagramResponse)
        check(instagramDraft.resolvedSource.type == .website && instagramDraft.ingredients[0].quantityText == "1 1/2", "Website entry-point response does not classify from an Instagram-looking host")
        check(try RecipeV2Payload(draft: instagramDraft).ingredients[0].quantityText == "1½", "Explicit Website classification preserves original quantity data without new extraction functionality")
        var attributedHeader = header
        attributedHeader["source_type"] = "instagram"; attributedHeader["source_page_number"] = NSNull(); attributedHeader["source_url"] = instagramSource.originalUrl
        let attributedMeal = try JSONDecoder().decode(Meal.self, from: JSONSerialization.data(withJSONObject: attributedHeader))
        let existingInstagram = MealEditorDraft(meal: attributedMeal, details: .init(recipe: nil, ingredients: [normalizedIngredient], steps: [normalizedStep]))
        check(existingInstagram.resolvedSource.type == .instagram, "Existing explicit Instagram attribution survives record loading independently of Website Import")
        let existingID = UUID()
        let legacyRow: [String: Any] = ["id": existingID.uuidString, "recipe_id": UUID().uuidString, "ingredient_name": "Hand edited parsley", "quantity_text": "½–¾", "quantity_kind": "range", "quantity": 0.5, "quantity_max": 0.75, "unit": "handfuls", "preparation": "torn", "section_name": "Finish", "source_line": raw, "sort_order": 1, "created_at": 0, "updated_at": 0]
        let loadedLegacy = try JSONDecoder().decode(RecipeIngredient.self, from: JSONSerialization.data(withJSONObject: legacyRow))
        var existingDraft = MealEditorDraft(meal: savedMeal, details: .init(recipe: nil, ingredients: [loadedLegacy], steps: []))
        check(existingDraft.ingredients[0].id == existingID && existingDraft.ingredients[0].quantityText == "1/2-3/4")
        check(existingDraft.ingredients[0].name == "Hand edited parsley" && existingDraft.ingredients[0].unit == "handfuls" && existingDraft.ingredients[0].preparation == "torn", "Reload does not reparse old OCR over confirmed edits")
        check(try RecipeV2Payload(draft: existingDraft).ingredients[0].quantityText == "½–¾")
        existingDraft.ingredients[0].edit(\.quantityText, value: "to taste")
        check(try RecipeV2Payload(draft: existingDraft).ingredients[0].quantityText == "to taste")
        // Exercise the exact eligible-candidate draft mapper used by the backend.
        let communityJSON: [String: Any] = ["id": UUID().uuidString, "title": "Invented dish", "meal_types": ["breakfast", "dinner"], "keywords": [], "source_type": "cookbook", "source_title": book.title, "source_author": book.author, "source_page_number": 18, "status": "active", "display_on_community": true, "revision": 9, "save_count": 1, "created_at": 0, "updated_at": 0,
            "ingredients": [["ingredient_name": "4 tbsp (56g) unsalted butter", "quantity_text": "4 tbsp (56g)", "quantity_kind": "text", "unit": "tbsp butter", "section_name": "Sauce", "sort_order": 0, "is_optional": false]],
            "steps": [["step_text": "Hollandaise:", "section_name": "Hollandaise", "sort_order": 0], ["step_text": "Hollandaise: 1. Whisk gently.", "section_name": "Hollandaise", "sort_order": 1]]]
        let community = try JSONDecoder().decode(GlobalRecipe.self, from: JSONSerialization.data(withJSONObject: communityJSON))
        let reusable = try MealEditorDraft(cookbookCandidate: community)
        check(reusable.mealTypes == [.breakfast, .dinner], "Community cookbook types reach review already selected")
        check(try RecipeV2Payload(draft: reusable, community: true).mealTypes == ["breakfast", "dinner"], "Supplied candidate meal types remain multiple types in V2")
        check(reusable.ingredients[0].name == "unsalted butter" && reusable.ingredients[0].quantityText == "4" && reusable.ingredients[0].unit == "tablespoons")
        check(reusable.steps.count == 1 && reusable.steps[0].sectionName == "Hollandaise" && reusable.steps[0].instruction == "Whisk gently.")
        let reusablePublic = try JSONEncoder().encode(RecipeV2Payload(draft: reusable, community: true))
        check(!String(decoding: reusablePublic, as: UTF8.self).contains("source_line") && !String(decoding: reusablePublic, as: UTF8.self).contains("56g"))
        let printedDirections: [MealEditorStep] = [
            .init(instruction: "Step 1: Whisk gently.", stepNumber: 30, sectionName: "Sauce"),
            .init(instruction: "2) 2. Heat to 350°F.", stepNumber: 45, sectionName: "Sauce"),
            .init(instruction: "Sauce: Step 3: Simmer for 1.5 minutes.", stepNumber: 46, sectionName: "Sauce"),
            .init(instruction: "1.5 cups is the correct amount.", stepNumber: 60, sectionName: "Finish")
        ]
        let numberedReview = CookbookStepNormalizer.normalize(printedDirections)
        check(numberedReview.map(\.instruction) == ["Whisk gently.", "Heat to 350°F.", "Simmer for 1.5 minutes.", "1.5 cups is the correct amount."], "Ingestion removes printed/repeated ordinals and redundant section prefixes without interpreting meaningful numbers")
        check(numberedReview.map(\.sectionName) == ["Sauce", "Sauce", "Sauce", "Finish"], "Instruction cleanup retains hidden section metadata")
        check(numberedReview.map(\.stepNumber) == [1,2,3,4], "Review starts with sequential step ordering")
        check(numberedReview.map(\.id) == printedDirections.map(\.id), "Ordinal cleanup retains source step identity/order")
        var directionReviewDraft = reusable; directionReviewDraft.steps = numberedReview
        check(try RecipeV2Payload(draft: directionReviewDraft).steps.map(\.instruction) == numberedReview.map(\.instruction), "V2 stores clean instruction text without adding display numbering")
        print("PASS: \(count) ingredient normalization, OCR, raw evidence, field overlap, steps, public/private and V2 edit/save/reload assertions")
    }
}
