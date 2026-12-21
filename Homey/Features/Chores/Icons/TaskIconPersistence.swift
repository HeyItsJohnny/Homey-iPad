import Foundation
import Supabase

nonisolated enum TaskIconError: Error, LocalizedError {
    case unavailable, scope, invalidEngine
    var errorDescription: String? { "Icon editing is not available yet. Please try again after setup." }
}
nonisolated enum TaskIconEngine: String { case template, daily }
nonisolated enum TaskIconSaveRoute {
    case chore, classified, daily
    var legacy: String {
        switch self { case .chore: "save_chore_template"; case .classified: "save_classified_chore_template"; case .daily: "save_daily_task" }
    }
    var modern: String {
        switch self { case .chore: "save_chore_template_with_icon"; case .classified: "save_classified_chore_template_with_icon"; case .daily: "save_daily_task_with_icon" }
    }
}

/// Ordinary personal-parent persistence only. Restricted board transport never calls this type.
@MainActor enum TaskIconPersistence {
    private static func scope() async throws -> (UUID, UUID) {
        let client = SupabaseManager.shared.client
        let session = try await client.auth.session
        let user = try await client.auth.user(jwt: session.accessToken)
        guard user.role == "authenticated", !user.isAnonymous, user.emailConfirmedAt != nil,
              let active = client.auth.currentSession,
              let sid = HouseholdHubPrincipal.sessionIdentifier(in: session.accessToken),
              try HomeyAuthBootstrap.restrictedPrincipal(candidateToken: session.accessToken, activeToken: active.accessToken,
                userID: session.user.id, verifiedUserID: user.id, activeUserID: active.user.id, verifiedRole: user.role,
                project: "czddjigvnliclcjyxqoc", now: Date()) == nil else { throw TaskIconError.scope }
        return (user.id, sid)
    }
    private static func check(_ scope: (UUID, UUID)) throws {
        try Task.checkCancellation()
        guard let active = SupabaseManager.shared.client.auth.currentSession, !active.isExpired,
              active.user.id == scope.0, HouseholdHubPrincipal.sessionIdentifier(in: active.accessToken) == scope.1 else { throw TaskIconError.scope }
    }
    static func set(homeID: UUID, recordID: UUID, engine: TaskIconEngine, key: String?) async throws {
        guard TaskIconActivation.hostedContractsVerified else { throw TaskIconError.unavailable }
        let expected = try await scope()
        let result: UUID = try await SupabaseManager.shared.client.rpc("set_task_icon",
            params: SetTaskIconParameters(homeID: homeID, recordID: recordID, engine: engine.rawValue, iconKey: key)).execute().value
        try check(expected)
        guard result == recordID else { throw TaskIconError.scope }
    }
    static func save<Base: Encodable>(route: TaskIconSaveRoute, parameters: Base, key: String?) async throws -> UUID {
        guard TaskIconActivation.hostedContractsVerified || key == nil else { throw TaskIconError.unavailable }
        let expected = try await scope()
        let client = SupabaseManager.shared.client
        let result: UUID
        if TaskIconActivation.hostedContractsVerified {
            result = try await client.rpc(route.modern, params: TaskIconSaveParameters(base: parameters, iconKey: key)).execute().value
        } else {
            result = try await client.rpc(route.legacy, params: parameters).execute().value
        }
        try check(expected)
        return result
    }
}

nonisolated struct DailyTaskSaveParameters: Encodable, Equatable {
    let homeID: UUID; let taskID: UUID?; let name: String; let points: Int; let assigneeIDs: [UUID]
    enum CodingKeys: String, CodingKey {
        case homeID = "requested_home_id", taskID = "requested_task_id", name = "requested_name"
        case points = "requested_points", assigneeIDs = "requested_assignee_ids"
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(homeID, forKey: .homeID); try c.encode(taskID, forKey: .taskID)
        try c.encode(name, forKey: .name); try c.encode(points, forKey: .points); try c.encode(assigneeIDs, forKey: .assigneeIDs)
    }
}

nonisolated struct ClassifiedTaskIconParameters<Base: Encodable>: Encodable {
    let base: Base
    let itemType: ChoreItemType
    enum CodingKeys: String, CodingKey { case itemType = "requested_item_type" }
    func encode(to encoder: Encoder) throws {
        try base.encode(to: encoder)
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(itemType.rawValue, forKey: .itemType)
    }
}
