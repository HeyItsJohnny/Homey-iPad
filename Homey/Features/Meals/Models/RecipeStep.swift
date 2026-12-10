import Foundation

/// Website ingestion only. Visible list numbering is supplied by the editor, never on typing/save.
nonisolated enum RecipeInstructionText {
    static func withoutOrdinal(_ raw: String) -> String {
        var text = raw
        while let prefix = text.range(of: #"^\s*(?:[0-9]+[.)]\s+|Step\s+[0-9]+\s*[:.)-]\s*)"#,
                                      options: [.regularExpression, .caseInsensitive]) {
            text.removeSubrange(prefix)
        }
        return text
    }
}

nonisolated struct RecipeStep: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let recipeId: UUID
    let instruction: String
    let stepNumber: Int
    let timerMinutes: Int?
    let photoPath: String?
    let createdAt: Date
    let updatedAt: Date

    var sectionName: String? = nil

    enum CodingKeys: String, CodingKey {
        case sectionName = "section_name"
        case id
        case recipeId = "recipe_id"
        case instruction
        case stepNumber = "step_number"
        case timerMinutes = "timer_minutes"
        case photoPath = "photo_path"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    var sortOrder: Int {
        stepNumber
    }

    var durationMinutes: Int? {
        timerMinutes
    }
}
