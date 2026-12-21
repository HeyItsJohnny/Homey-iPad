// Generated from SharedTaskIcons/catalog.v1.json; do not edit individual mappings.
import Foundation
nonisolated struct TaskIcon: Identifiable, Equatable {
    let id, label, category, asset, keywords: String
}
nonisolated enum TaskIconActivation {
    static let hostedContractsVerified = true
    static func columns(_ base: String) -> String { hostedContractsVerified ? base + ",icon_key" : base }
}
nonisolated enum TaskIconCatalog {
    static let version = 1
    static let categories: [String] = ["Personal Care", "Bedroom", "Cleaning", "Kitchen", "Pets", "School", "Outdoors", "Family", "Activities", "Other"]
    static let icons: [TaskIcon] = [
        .init(id: "brush-teeth", label: "Brush Teeth", category: "Personal Care", asset: "TaskIcon-brush-teeth", keywords: "brush teeth toothbrush tooth brushing dental"),
        .init(id: "wash-hands", label: "Wash Hands", category: "Personal Care", asset: "TaskIcon-wash-hands", keywords: "wash hands"),
        .init(id: "bath", label: "Bath Time", category: "Personal Care", asset: "TaskIcon-bath", keywords: "bath"),
        .init(id: "shirt", label: "Get Dressed", category: "Personal Care", asset: "TaskIcon-shirt", keywords: "shirt"),
        .init(id: "shoe", label: "Put on Shoes", category: "Personal Care", asset: "TaskIcon-shoe", keywords: "shoe"),
        .init(id: "toilet-paper", label: "Bathroom", category: "Personal Care", asset: "TaskIcon-toilet-paper", keywords: "toilet paper"),
        .init(id: "moon", label: "Bedtime", category: "Personal Care", asset: "TaskIcon-moon", keywords: "moon"),
        .init(id: "bottle", label: "Drink Water", category: "Personal Care", asset: "TaskIcon-bottle", keywords: "bottle"),
        .init(id: "bed", label: "Make the Bed", category: "Bedroom", asset: "TaskIcon-bed", keywords: "bed"),
        .init(id: "hanger", label: "Hang Clothes", category: "Bedroom", asset: "TaskIcon-hanger", keywords: "hanger"),
        .init(id: "box", label: "Put Things Away", category: "Bedroom", asset: "TaskIcon-box", keywords: "box tidy toys clean"),
        .init(id: "lamp", label: "Turn Off Lights", category: "Bedroom", asset: "TaskIcon-lamp", keywords: "lamp"),
        .init(id: "basket", label: "Laundry", category: "Bedroom", asset: "TaskIcon-basket", keywords: "basket"),
        .init(id: "sock", label: "Match Socks", category: "Bedroom", asset: "TaskIcon-sock", keywords: "sock"),
        .init(id: "pillow", label: "Pillows", category: "Bedroom", asset: "TaskIcon-pillow", keywords: "pillow"),
        .init(id: "armchair", label: "Tidy Chair", category: "Bedroom", asset: "TaskIcon-armchair", keywords: "armchair"),
        .init(id: "broom", label: "Sweep", category: "Cleaning", asset: "TaskIcon-broom", keywords: "broom"),
        .init(id: "spray", label: "Clean Surfaces", category: "Cleaning", asset: "TaskIcon-spray", keywords: "spray"),
        .init(id: "bucket", label: "Mop", category: "Cleaning", asset: "TaskIcon-bucket", keywords: "bucket"),
        .init(id: "vacuum-cleaner", label: "Vacuum", category: "Cleaning", asset: "TaskIcon-vacuum-cleaner", keywords: "vacuum cleaner"),
        .init(id: "trash", label: "Take Out Trash", category: "Cleaning", asset: "TaskIcon-trash", keywords: "trash"),
        .init(id: "recycle", label: "Recycling", category: "Cleaning", asset: "TaskIcon-recycle", keywords: "recycle"),
        .init(id: "wash", label: "Wash Clothes", category: "Cleaning", asset: "TaskIcon-wash", keywords: "wash"),
        .init(id: "window", label: "Clean Windows", category: "Cleaning", asset: "TaskIcon-window", keywords: "window"),
        .init(id: "droplet", label: "Wipe Spills", category: "Cleaning", asset: "TaskIcon-droplet", keywords: "droplet"),
        .init(id: "tools-kitchen-2", label: "Set the Table", category: "Kitchen", asset: "TaskIcon-tools-kitchen-2", keywords: "tools kitchen 2"),
        .init(id: "chef-hat", label: "Cooking", category: "Kitchen", asset: "TaskIcon-chef-hat", keywords: "chef hat"),
        .init(id: "fridge", label: "Put Away Groceries", category: "Kitchen", asset: "TaskIcon-fridge", keywords: "fridge"),
        .init(id: "microwave", label: "Warm Food", category: "Kitchen", asset: "TaskIcon-microwave", keywords: "microwave"),
        .init(id: "glass", label: "Clear Cups", category: "Kitchen", asset: "TaskIcon-glass", keywords: "glass"),
        .init(id: "apple", label: "Healthy Snack", category: "Kitchen", asset: "TaskIcon-apple", keywords: "apple"),
        .init(id: "carrot", label: "Vegetables", category: "Kitchen", asset: "TaskIcon-carrot", keywords: "carrot"),
        .init(id: "bread", label: "Breakfast", category: "Kitchen", asset: "TaskIcon-bread", keywords: "bread"),
        .init(id: "egg", label: "Help with Breakfast", category: "Kitchen", asset: "TaskIcon-egg", keywords: "egg"),
        .init(id: "paw", label: "Pet Care", category: "Pets", asset: "TaskIcon-paw", keywords: "paw"),
        .init(id: "dog", label: "Walk the Dog", category: "Pets", asset: "TaskIcon-dog", keywords: "dog"),
        .init(id: "cat", label: "Feed the Cat", category: "Pets", asset: "TaskIcon-cat", keywords: "cat"),
        .init(id: "fish", label: "Feed Fish", category: "Pets", asset: "TaskIcon-fish", keywords: "fish"),
        .init(id: "bowl", label: "Pet Food", category: "Pets", asset: "TaskIcon-bowl", keywords: "bowl"),
        .init(id: "bone", label: "Pet Treat", category: "Pets", asset: "TaskIcon-bone", keywords: "bone"),
        .init(id: "book", label: "Reading", category: "School", asset: "TaskIcon-book", keywords: "book"),
        .init(id: "backpack", label: "Pack Bag", category: "School", asset: "TaskIcon-backpack", keywords: "backpack"),
        .init(id: "pencil", label: "Writing", category: "School", asset: "TaskIcon-pencil", keywords: "pencil"),
        .init(id: "ruler", label: "Schoolwork", category: "School", asset: "TaskIcon-ruler", keywords: "ruler"),
        .init(id: "calculator", label: "Math", category: "School", asset: "TaskIcon-calculator", keywords: "calculator"),
        .init(id: "notebook", label: "Homework", category: "School", asset: "TaskIcon-notebook", keywords: "notebook"),
        .init(id: "school", label: "School", category: "School", asset: "TaskIcon-school", keywords: "school"),
        .init(id: "chalkboard", label: "Learning", category: "School", asset: "TaskIcon-chalkboard", keywords: "chalkboard"),
        .init(id: "plant", label: "Water Plants", category: "Outdoors", asset: "TaskIcon-plant", keywords: "plant"),
        .init(id: "tree", label: "Garden", category: "Outdoors", asset: "TaskIcon-tree", keywords: "tree"),
        .init(id: "flower", label: "Flowers", category: "Outdoors", asset: "TaskIcon-flower", keywords: "flower"),
        .init(id: "leaf", label: "Pick Up Leaves", category: "Outdoors", asset: "TaskIcon-leaf", keywords: "leaf"),
        .init(id: "shovel", label: "Gardening", category: "Outdoors", asset: "TaskIcon-shovel", keywords: "shovel"),
        .init(id: "sun", label: "Go Outside", category: "Outdoors", asset: "TaskIcon-sun", keywords: "sun"),
        .init(id: "cloud", label: "Weather", category: "Outdoors", asset: "TaskIcon-cloud", keywords: "cloud"),
        .init(id: "umbrella", label: "Rain Gear", category: "Outdoors", asset: "TaskIcon-umbrella", keywords: "umbrella"),
        .init(id: "home", label: "Home", category: "Family", asset: "TaskIcon-home", keywords: "home"),
        .init(id: "heart", label: "Be Kind", category: "Family", asset: "TaskIcon-heart", keywords: "heart"),
        .init(id: "friends", label: "Help Someone", category: "Family", asset: "TaskIcon-friends", keywords: "friends"),
        .init(id: "users", label: "Family Time", category: "Family", asset: "TaskIcon-users", keywords: "users"),
        .init(id: "gift", label: "Give a Gift", category: "Family", asset: "TaskIcon-gift", keywords: "gift"),
        .init(id: "phone", label: "Call Family", category: "Family", asset: "TaskIcon-phone", keywords: "phone"),
        .init(id: "mail", label: "Check Mail", category: "Family", asset: "TaskIcon-mail", keywords: "mail"),
        .init(id: "calendar", label: "Remember a Plan", category: "Family", asset: "TaskIcon-calendar", keywords: "calendar"),
        .init(id: "key", label: "Bring Keys", category: "Family", asset: "TaskIcon-key", keywords: "key"),
        .init(id: "ball-football", label: "Play Ball", category: "Activities", asset: "TaskIcon-ball-football", keywords: "ball football"),
        .init(id: "bike", label: "Ride a Bike", category: "Activities", asset: "TaskIcon-bike", keywords: "bike"),
        .init(id: "music", label: "Music", category: "Activities", asset: "TaskIcon-music", keywords: "music"),
        .init(id: "palette", label: "Art", category: "Activities", asset: "TaskIcon-palette", keywords: "palette"),
        .init(id: "puzzle", label: "Puzzles", category: "Activities", asset: "TaskIcon-puzzle", keywords: "puzzle"),
        .init(id: "swimming", label: "Swimming", category: "Activities", asset: "TaskIcon-swimming", keywords: "swimming"),
        .init(id: "yoga", label: "Stretch", category: "Activities", asset: "TaskIcon-yoga", keywords: "yoga"),
        .init(id: "run", label: "Exercise", category: "Activities", asset: "TaskIcon-run", keywords: "run"),
        .init(id: "star", label: "Do Your Best", category: "Other", asset: "TaskIcon-star", keywords: "star"),
        .init(id: "checklist", label: "Task", category: "Other", asset: "TaskIcon-checklist", keywords: "checklist"),
        .init(id: "clock", label: "On Time", category: "Other", asset: "TaskIcon-clock", keywords: "clock"),
        .init(id: "alarm", label: "Wake Up", category: "Other", asset: "TaskIcon-alarm", keywords: "alarm"),
        .init(id: "bell", label: "Reminder", category: "Other", asset: "TaskIcon-bell", keywords: "bell"),
        .init(id: "flag", label: "Goal", category: "Other", asset: "TaskIcon-flag", keywords: "flag"),
        .init(id: "battery", label: "Charge Devices", category: "Other", asset: "TaskIcon-battery", keywords: "battery"),
        .init(id: "bolt", label: "Quick Job", category: "Other", asset: "TaskIcon-bolt", keywords: "bolt"),
    ]
    static let byID = Dictionary(uniqueKeysWithValues: icons.map { ($0.id, $0) })
    static let defaultIcon = byID["checklist"]!
    static func display(_ key: String?) -> TaskIcon { key.flatMap { byID[$0] } ?? defaultIcon }
    static func filtered(query: String, category: String?) -> [TaskIcon] {
        let words = query.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current).split(whereSeparator: \.isWhitespace).map(String.init)
        return icons.filter { icon in
            (category == nil || icon.category == category) && words.allSatisfy { word in
                (icon.label + " " + icon.keywords + " " + icon.category).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current).contains(word)
            }
        }
    }
}
nonisolated struct TaskIconSaveParameters<Base: Encodable>: Encodable {
    let base: Base
    let iconKey: String?
    enum CodingKeys: String, CodingKey { case iconKey = "requested_icon_key" }
    func encode(to encoder: Encoder) throws {
        try base.encode(to: encoder)
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(iconKey, forKey: .iconKey)
    }
}
nonisolated struct SetTaskIconParameters: Encodable {
    let homeID: UUID; let recordID: UUID; let engine: String; let iconKey: String?
    enum CodingKeys: String, CodingKey { case homeID = "requested_home_id", recordID = "requested_record_id", engine = "requested_engine", iconKey = "requested_icon_key" }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(homeID, forKey: .homeID); try c.encode(recordID, forKey: .recordID)
        try c.encode(engine, forKey: .engine); try c.encode(iconKey, forKey: .iconKey)
    }
}
