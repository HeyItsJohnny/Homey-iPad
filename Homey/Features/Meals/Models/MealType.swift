import Foundation

nonisolated enum MealType: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case breakfast
    case lunch
    case dinner
    case snack
    case dessert
    case drink

    /// Scanner display order is independent of selection and the ordinary editor's order.
    static let cookbookReviewOptions: [Self] = [.breakfast, .lunch, .dinner, .dessert, .drink, .snack]
    var cookbookReviewDisplayName: String { self == .drink ? "Beverage" : displayName }

    /// Hosted V2 currently requires `drink`; accept the requested display spelling on reads.
    static func recipeValue(_ value: String) -> Self? {
        let value = value.lowercased()
        return value == "beverage" ? .drink : Self(rawValue: value)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let value = try container.decode(String.self)
        let type: Self? = value == "beverage" ? .drink : Self(rawValue: value)
        guard let type else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unknown meal type.")
        }
        self = type
    }

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .breakfast:
            return "Breakfast"
        case .lunch:
            return "Lunch"
        case .dinner:
            return "Dinner"
        case .snack:
            return "Snack"
        case .dessert:
            return "Dessert"
        case .drink:
            return "Drink"
        }
    }

    var systemImageName: String {
        switch self {
        case .breakfast:
            return "sunrise.fill"
        case .lunch:
            return "takeoutbag.and.cup.and.straw.fill"
        case .dinner:
            return "fork.knife"
        case .snack:
            return "carrot.fill"
        case .dessert:
            return "birthday.cake.fill"
        case .drink:
            return "cup.and.saucer.fill"
        }
    }
}
