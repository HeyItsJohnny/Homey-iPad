import Foundation

/// Import boundary only. Original source_line stays verbatim and private; never run on a save or render.
@MainActor enum CookbookIngredientNormalizer {
    private struct Line {
        var name: String
        var quantityText = ""
        var unit = ""
        var preparation: String?
    }
    private static let scalar = #"(?:[0-9]+\s+[0-9]+\s*/\s*[0-9]+|[0-9]+\s*/\s*[0-9]+|[0-9]+(?:\.[0-9]+)?)"#
    private static let amount = scalar + #"(?:\s*(?:-|to)\s*"# + scalar + ")?"
    private static let units: [String: (String, String)] = [
        "tbsp":("tablespoons","tablespoons"), "tbs":("tablespoons","tablespoons"), "tbps":("tablespoons","tablespoons"), "tablespoon":("tablespoons","tablespoons"), "tablespoons":("tablespoons","tablespoons"),
        "tsp":("teaspoons","teaspoons"), "teaspoon":("teaspoons","teaspoons"), "teaspoons":("teaspoons","teaspoons"),
        "cup":("cup","cups"), "cups":("cup","cups"), "slice":("slice","slices"), "slices":("slice","slices"),
        "clove":("clove","cloves"), "cloves":("clove","cloves"), "bunch":("bunch","bunches"), "bunches":("bunch","bunches"),
        "oz":("ounce","ounces"), "ounce":("ounce","ounces"), "ounces":("ounce","ounces"),
        "lb":("pound","pounds"), "lbs":("pound","pounds"), "pound":("pound","pounds"), "pounds":("pound","pounds"),
        "g":("gram","grams"), "gram":("gram","grams"), "grams":("gram","grams"),
        "kg":("kilogram","kilograms"), "kilogram":("kilogram","kilograms"), "kilograms":("kilogram","kilograms"),
        "ml":("milliliter","milliliters"), "milliliter":("milliliter","milliliters"), "milliliters":("milliliter","milliliters"),
        "l":("liter","liters"), "liter":("liter","liters"), "liters":("liter","liters"),
        "can":("can","cans"), "cans":("can","cans"), "package":("package","packages"), "packages":("package","packages")
    ]
    static func line(_ raw: String, section: String = "Ingredients") -> MealEditorIngredient {
        var row = MealEditorIngredient(); row.name = raw; row.sectionName = section; row.sourceLine = raw
        return normalize(row)
    }
    static func normalize(_ original: MealEditorIngredient) -> MealEditorIngredient {
        var row = original
        let evidence = original.sourceLine ?? [original.quantityText, original.unit, original.name].filter { !$0.isEmpty }.joined(separator: " ")
        var name = parse(correct(original.name, evidence: evidence))
        if !original.quantityText.isEmpty, parseUnit(original.unit, quantity: original.quantityText).unit != nil {
            name.name = removingSecondary(name.name)
        }
        let raw = parse(correct(evidence, evidence: evidence))
        let quantity = parse(RecipeAmountText.plain(original.quantityText))
        row.name = name.name
        row.preparation = nonblank(original.preparation).map { correct($0, evidence: evidence) } ?? name.preparation ?? ""
        row.quantityText = original.quantityText.isEmpty ? name.quantityText : (quantity.quantityText.isEmpty ? RecipeAmountText.plain(original.quantityText) : quantity.quantityText)
        var unit = original.unit.trimmingCharacters(in: .whitespacesAndNewlines)
        if unit.isEmpty { unit = quantity.unit.isEmpty ? name.unit : quantity.unit }
        // When source and structured name agree, the raw leading amount/unit is authoritative.
        // Do not collapse AI-expanded ingredient lists or rewrite a different structured ingredient.
        let descriptive = ["to taste", "as needed", "splash", "pinch", "dash", "handful", "drizzle"]
        let splitName = original.sourceLine != nil && !name.name.isEmpty && !unit.isEmpty && sameName(name.name + " " + unit, raw.name) &&
            (!raw.unit.isEmpty || descriptive.contains(raw.quantityText) || ["large", "small", "medium"].contains(name.name.lowercased()))
        let agrees = splitName || sameName(name.name, raw.name) || duplicated(name.name, against: raw.name) ||
            ["large", "small", "medium", "extra-large"].contains { sameName($0 + " " + name.name, raw.name) }
        if agrees {
            row.name = raw.name
            row.preparation = nonblank(row.preparation) ?? raw.preparation ?? ""
            if row.quantityText.isEmpty || original.quantityText.rangeOfCharacter(from: .letters) != nil { row.quantityText = raw.quantityText.isEmpty ? row.quantityText : raw.quantityText }
            if !raw.unit.isEmpty || splitName || descriptive.contains(raw.quantityText) { unit = raw.unit }
        }
        if !name.quantityText.isEmpty && !original.quantityText.isEmpty && name.quantityText != RecipeAmountText.plain(original.quantityText), quantity.quantityText != name.quantityText {
            row.reviewReasons.append("Check the conflicting amount against the original line.")
        }
        if sameName(row.quantityText, row.name) { row.quantityText = raw.quantityText }
        if sameName(RecipeAmountText.plain(unit), row.quantityText) || (unit.lowercased() == "of" && ["splash", "pinch", "dash", "handful", "drizzle"].contains(row.quantityText)) { unit = "" }
        // A known unit followed by the ingredient is a misplaced field, not a new unit.
        if raw.unit.isEmpty, !raw.quantityText.isEmpty,
           sameName(unit, raw.name), raw.name.lowercased().hasSuffix(row.name.lowercased()) {
            row.name = raw.name; unit = ""
        } else if raw.unit.isEmpty, ["large", "small", "medium", "targe"].contains(unit.lowercased()), sameName(unit + " " + row.name, raw.name) {
            row.name = raw.name; unit = ""
        }
        let unitLine = parseUnit(unit, quantity: row.quantityText)
        if let known = unitLine.unit {
            unit = known
            if !unitLine.rest.isEmpty && !sameName(unitLine.rest, row.name) && !isSecondary(unitLine.rest) {
                row.reviewReasons.append("Check the extra text from the unit field.")
            }
        } else if sameName(unit, row.name) || (agrees && sameName(unit, raw.name)) || (agrees && ["large", "small", "medium", "targe"].contains(unit.lowercased())) {
            unit = quantity.unit.isEmpty ? name.unit : quantity.unit
        } else if isSecondary(unit) { unit = raw.unit }
        else if !unit.isEmpty { row.reviewReasons.append("Check the unfamiliar unit.") }
        row.unit = unit
        row.quantityText = RecipeAmountText.plain(row.quantityText)
        if !row.quantityText.isEmpty, leading(row.quantityText) == nil,
           row.quantityText.rangeOfCharacter(from: .decimalDigits) != nil {
            row.reviewReasons.append("Check the amount; it could not be separated safely.")
        }
        if row.quantityText.range(of: #"/0(?:\D|$)"#, options: .regularExpression) != nil {
            row.reviewReasons.append("Check the fraction denominator.")
        }
        if row.name.isEmpty || row.name.range(of: #"[<>�]|[A-Za-z][0-9][A-Za-z>]"#, options: .regularExpression) != nil ||
            ["large", "small", "medium", "targe"].contains(row.name.lowercased()) ||
            row.name.range(of: #"\b(?:eges|eg8|suced|traiche)\b"#, options: [.regularExpression, .caseInsensitive]) != nil {
            row.reviewReasons.append("Check this ingredient against the original line.")
        }
        row.reviewReasons = Array(Set(row.reviewReasons)).sorted()
        row.sourceLine = evidence // Exact scan text, including Unicode and secondary measurements.
        row.importedQuantityText = nil; row.importedQuantityDisplay = nil
        return row
    }
    private static func parse(_ raw: String) -> Line {
        var text = RecipeAmountText.plain(raw)
        // OCR sometimes joins a numeric expression to a recognized unit. Never split unknown words.
        text = text.replacingOccurrences(of: #"([0-9])(?=(?:tbsp|tbs|tbps|tsp|cups?|slices?|cloves?|bunch(?:es)?|oz|lbs?|kg|g|ml|l)(?:\s|\(|$))"#, with: "$1 ", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: #"\b(tbsp|tbs|tbps|tsp|cups?|g|kg|ml|oz|lb)(?=\()"#, with: "$1 ", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: #"([0-9])(?=\()"#, with: "$1 ", options: .regularExpression)
        var row = Line(name: text)
        // These culinary names contain numerals, not a measured amount.
        if text.range(of: #"^(?:1000[ -]+island\b|00\s+flour\b|5[ -]+spice\b)"#, options: [.regularExpression, .caseInsensitive]) != nil { return row }
        if let leading = leading(text) {
            row.quantityText = leading.quantityText; text = leading.rest
            let unit = parseUnit(text, quantity: row.quantityText)
            if let known = unit.unit { row.unit = known; text = unit.rest }
            text = removingSecondary(text)
        } else if let match = capture(#"^(?:a\s+)?(splash|pinch|dash|handful|drizzle)\s+(?:of\s+)?(.+)$"#, text) {
            row.quantityText = match[0].lowercased(); text = match[1]
        } else if let range = text.range(of: #"\s+(to taste|as needed)$"#, options: [.regularExpression, .caseInsensitive]) {
            row.quantityText = String(text[range]).trimmingCharacters(in: .whitespaces).lowercased()
            text = String(text[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        }
        if let comma = text.firstIndex(of: ",") {
            let tail = String(text[text.index(after: comma)...]).trimmingCharacters(in: .whitespaces)
            if tail.range(of: #"^(?:(?:thinly|finely|roughly|freshly)\s+)?(?:sliced|chopped|diced|minced|grated|shredded|melted|softened|rinsed|peeled|crushed|divided)\b|^for (?:serving|garnish)\b"#, options: [.regularExpression, .caseInsensitive]) != nil {
                row.preparation = tail; text = String(text[..<comma])
            }
        }
        row.name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return row
    }
    private static func leading(_ text: String) -> (quantityText: String, rest: String)? {
        guard let values = capture("^(" + amount + #")(?=\s|$)(?:\s+(.*))?$"#, RecipeAmountText.plain(text)) else { return nil }
        return (values[0], values.count > 1 ? values[1] : "")
    }
    private static func parseUnit(_ text: String, quantity: String) -> (unit: String?, rest: String) {
        let words = text.split(maxSplits: 1, whereSeparator: \.isWhitespace)
        guard let first = words.first, let forms = units[String(first).lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))] else { return (nil, text) }
        let bounds = quantity.split(separator: "-", omittingEmptySubsequences: false)
        let counts = bounds.compactMap { scalarValue(String($0)) }
        let singular = !counts.isEmpty && counts.count == bounds.count && counts.allSatisfy { $0 > 0 && $0 <= 1 }
        let unit = singular ? forms.0 : forms.1
        return (unit, words.count == 2 ? removingSecondary(String(words[1])) : "")
    }
    private static func scalarValue(_ text: String) -> Decimal? {
        let words = text.split(separator: " ")
        func part(_ text: Substring) -> Decimal? {
            let pair = text.split(separator: "/")
            if pair.count == 2, let a = Decimal(string: String(pair[0])), let b = Decimal(string: String(pair[1])), b != 0 { return a / b }
            guard text.range(of: #"^[0-9]+(?:\.[0-9]+)?$"#, options: .regularExpression) != nil else { return nil }
            return Decimal(string: String(text), locale: Locale(identifier: "en_US_POSIX"))
        }
        if words.count == 1 { return part(words[0]) }
        if words.count == 2, let a = part(words[0]), let b = part(words[1]) { return a + b }
        return nil
    }
    private static func removingSecondary(_ text: String) -> String {
        text.replacingOccurrences(of: #"^\(\s*(?:(?:about|approx\.?)\s+)?[0-9]+(?:\.[0-9]+|/[0-9]+)?\s*(?:g|kg|ml|l|oz|lb|lbs|grams?|milliliters?|ounces?)\s*\)\s*"#, with: "", options: [.regularExpression, .caseInsensitive])
    }
    private static func isSecondary(_ text: String) -> Bool { !text.isEmpty && removingSecondary(text) != text && removingSecondary(text).isEmpty }
    private static func correct(_ raw: String, evidence: String) -> String {
        var value = raw
        let replacements = [
            (#"\b(large|medium|small)\s+eges\b"#, "$1 eggs"),
            (#"\b(large|medium|small)\s+eg8>(?=\s|$|[,;)])"#, "$1 eggs"),
            (#"\btarge\s+(eggs?|egg yolks?|eges)\b"#, "large $1"),
            (#"\bcr[eè]me\s+(?:traiche|fra[iî]che)\b"#, "crème fraîche")
        ]
        for (pattern, replacement) in replacements { value = value.replacingOccurrences(of: pattern, with: replacement, options: [.regularExpression, .caseInsensitive]) }
        if evidence.range(of: #"\bchives\b"#, options: [.regularExpression, .caseInsensitive]) != nil {
            value = value.replacingOccurrences(of: #"\bthinly\s+suced\b"#, with: "thinly sliced", options: [.regularExpression, .caseInsensitive])
        }
        return value
    }
    private static func capture(_ pattern: String, _ text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<match.numberOfRanges).map { index in Range(match.range(at: index), in: text).map { String(text[$0]) } ?? "" }
    }
    private static func sameName(_ a: String, _ b: String) -> Bool {
        !a.isEmpty && a.trimmingCharacters(in: .whitespacesAndNewlines).compare(b.trimmingCharacters(in: .whitespacesAndNewlines), options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }
    private static func duplicated(_ name: String, against raw: String) -> Bool { sameName(name, raw + " " + raw) }
    private static func nonblank(_ value: String?) -> String? { value?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? value : nil }
}

@MainActor enum CookbookStepNormalizer {
    // Ingestion only: list markup must not become part of the editable instruction.
    private static func withoutOrdinal(_ text: String) -> String {
        var result = text
        while let prefix = result.range(of: #"^\s*(?:[0-9]+[.)]\s+|Step\s+[0-9]+\s*[:.)-]\s*)"#,
                                        options: [.regularExpression, .caseInsensitive]) {
            result.removeSubrange(prefix)
        }
        return result
    }
    static func heading(_ text: String) -> String? {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.lowercased().hasPrefix("for the ") && raw.split(separator: " ").count <= 7 {
            return String(raw.dropFirst(8)).trimmingCharacters(in: CharacterSet(charactersIn: ": "))
        }
        let value = raw.trimmingCharacters(in: CharacterSet(charactersIn: ": "))
        let known = ["hollandaise", "sauce", "dressing", "assembly", "to serve", "mayonnaise", "mayo"]
        return known.contains(value.lowercased()) ? value : nil
    }
    static func normalize(_ steps: [MealEditorStep]) -> [MealEditorStep] {
        var result: [MealEditorStep] = [], section: String?
        for (index, original) in steps.enumerated() {
            var step = original
            if let existing = step.sectionName?.trimmingCharacters(in: .whitespacesAndNewlines), !existing.isEmpty { section = existing }
            let trimmed = step.instruction.trimmingCharacters(in: .whitespacesAndNewlines)
            let nextIsInstruction = steps.indices.contains(index + 1) && steps[index + 1].instruction.range(of: #"^(?:[0-9]+[.)]\s+|Whisk\b|Mix\b|Add\b|Heat\b|Cook\b|Stir\b|Combine\b|Serve\b|Spread\b|Place\b)"#, options: [.regularExpression, .caseInsensitive]) != nil
            if let label = heading(trimmed), trimmed.hasSuffix(":") || nextIsInstruction || trimmed.compare(step.sectionName ?? "", options: .caseInsensitive) == .orderedSame {
                section = label; continue
            }
            step.instruction = withoutOrdinal(step.instruction.trimmingCharacters(in: .whitespacesAndNewlines))
            if let section, let prefix = step.instruction.range(of: section + ":", options: [.anchored, .caseInsensitive]) { step.instruction.removeSubrange(prefix) }
            step.instruction = withoutOrdinal(step.instruction.trimmingCharacters(in: .whitespacesAndNewlines))
            step.sectionName = section
            if !step.instruction.isEmpty { step.stepNumber = result.count + 1; result.append(step) }
        }
        return result
    }
}
