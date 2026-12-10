import Foundation

/// Display spelling helpers. Editable drafts retain original amount evidence separately.
nonisolated enum RecipeAmountText {
    /// Only familiar culinary fractions, with a tight tolerance for repeating extraction decimals.
    /// Unusual numbers, ranges and descriptive amounts retain their literal spelling.
    static func editorDisplay(_ raw: String) -> String {
        let text = plain(raw)
        guard text.range(of: #"^[0-9]+\.[0-9]+$"#, options: .regularExpression) != nil,
              let number = Double(text), number.isFinite, number >= 0, number < 1_000_000 else { return text }
        let whole = floor(number), fraction = number - whole
        for (numerator, denominator) in [(1,8),(1,6),(1,5),(1,4),(1,3),(3,8),(2,5),(1,2),(3,5),(5,8),(2,3),(3,4),(4,5),(5,6),(7,8)] {
            if abs(fraction - Double(numerator) / Double(denominator)) <= 0.00000000001 {
                return (whole > 0 ? "\(Int(whole)) " : "") + "\(numerator)/\(denominator)"
            }
        }
        return text
    }

    static func editorUnit(_ raw: String) -> String {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "tbsp", "tbsp.", "tbs", "tbs.": "tablespoons"
        case "tsp", "tsp.": "teaspoons"
        default: raw
        }
    }

    private static let fractions: [Character: String] = [
        "¼":"1/4", "½":"1/2", "¾":"3/4", "⅐":"1/7", "⅑":"1/9", "⅒":"1/10",
        "⅓":"1/3", "⅔":"2/3", "⅕":"1/5", "⅖":"2/5", "⅗":"3/5", "⅘":"4/5",
        "⅙":"1/6", "⅚":"5/6", "⅛":"1/8", "⅜":"3/8", "⅝":"5/8", "⅞":"7/8"
    ]
    static func plain(_ raw: String) -> String {
        let superscripts: [Character: Character] = ["⁰":"0", "¹":"1", "²":"2", "³":"3", "⁴":"4", "⁵":"5", "⁶":"6", "⁷":"7", "⁸":"8", "⁹":"9"]
        let subscripts: [Character: Character] = ["₀":"0", "₁":"1", "₂":"2", "₃":"3", "₄":"4", "₅":"5", "₆":"6", "₇":"7", "₈":"8", "₉":"9"]
        var result = "", previous: Character?
        for character in raw {
            if let fraction = fractions[character] {
                if result.last?.isNumber == true { result.append(" ") }
                result += fraction
            } else if let digit = superscripts[character] {
                if let previous, previous.isASCII && previous.isNumber { result.append(" ") }
                result.append(digit)
            } else if let digit = subscripts[character] { result.append(digit) }
            else { result.append(character == "⁄" ? "/" : ["–", "—", "−"].contains(character) ? "-" : character) }
            previous = character
        }
        return result.replacingOccurrences(of: #"\s*/\s*"#, with: "/", options: .regularExpression)
            .replacingOccurrences(of: #"\s*-\s*"#, with: "-", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
