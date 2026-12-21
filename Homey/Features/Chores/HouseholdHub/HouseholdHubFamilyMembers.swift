import Foundation

/// Capability-scoped people only. No email, Auth identity or parent authority is represented.
nonisolated struct HouseholdHubFamilyMember: Decodable, Equatable, Identifiable, Sendable {
    let id: UUID
    let display_name: String
    let avatar_base64: String?
    var initials: String {
        let value = display_name.split(whereSeparator: { $0.isWhitespace }).prefix(2).compactMap(\.first).map(String.init).joined()
        return value.isEmpty ? "FM" : value.uppercased()
    }
    var avatarData: Data? {
        guard let text = avatar_base64, text.utf8.count <= 22_400,
              let data = Data(base64Encoded: text, options: .ignoreUnknownCharacters),
              (4...16_384).contains(data.count), data.starts(with: [0xff, 0xd8, 0xff]) else { return nil }
        return data
    }
}

nonisolated struct HouseholdHubFamilyRoster: Decodable, Sendable {
    let contract_version: Int
    let home_id: UUID
    let members: [HouseholdHubFamilyMember]
    func validate(home: UUID) throws {
        guard contract_version == 1, home_id == home, members.count <= 100,
              Set(members.map(\.id)).count == members.count,
              members.allSatisfy({ !$0.display_name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                  $0.display_name.count <= 200 && ($0.avatar_base64?.utf8.count ?? 0) <= 22_400 }) else {
            throw HouseholdHubError.invalidResponse
        }
    }
    func merging(_ snapshot: WeeklyTasksSnapshot) throws -> WeeklyTasksSnapshot {
        // A board person absent from the independently authorized roster is inconsistent; never invent them.
        let ids = Set(members.map(\.id))
        guard snapshot.members.allSatisfy({ ids.contains($0.id) }) else { throw HouseholdHubError.invalidResponse }
        var result = snapshot
        result.members = members.map { .init(id: $0.id, homeID: home_id, name: $0.display_name) }
        return result
    }
}
