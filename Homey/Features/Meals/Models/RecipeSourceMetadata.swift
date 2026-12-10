import Foundation

/// Canonical recipe origins. Legacy database strings are adapted only at read boundaries.
nonisolated enum RecipeSourceType: String, Codable, CaseIterable, Sendable {
    case instagram, website, user, cookbook
    var displayName: String {
        switch self {
        case .user: "User"
        case .website: "Website"
        case .cookbook: "Cookbook"
        case .instagram: "Instagram"
        }
    }
    static func legacy(_ value: String?, url _: String?) -> Self {
        // Honor the stored classification, including legacy casing. A URL is attribution, not a type discriminator.
        let stored = value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        return Self(rawValue: stored) ?? .user
    }
}

nonisolated struct RecipeSourceMetadata: Codable, Hashable, Sendable {
    var type: RecipeSourceType
    var title: String?
    var author: String?
    var pageNumber: Int?
    var url: String?
    enum CodingKeys: String, CodingKey { case type, title, author, url; case pageNumber = "page_number" }
}

nonisolated enum RecipeQuantityKind: String, Codable, Sendable { case missing, scalar, range, text }
