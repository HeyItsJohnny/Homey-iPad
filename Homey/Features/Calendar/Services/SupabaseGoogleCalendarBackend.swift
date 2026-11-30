import Foundation
import Supabase

@MainActor struct SupabaseGoogleCalendarBackend: GoogleCalendarBackend {
    private let client = SupabaseManager.shared.client
    private func headers(_ user: UUID) async throws -> [String: String] {
        let session = try await client.auth.session
        guard session.user.id == user, !session.isExpired, !session.user.isAnonymous,
              session.user.emailConfirmedAt != nil else { throw GoogleCalendarError.authentication }
        try Task.checkCancellation()
        return ["Authorization": "Bearer \(session.accessToken)", "Content-Type": "application/json"]
    }
    private func call<T: Decodable>(_ path: String, _ options: FunctionInvokeOptions) async throws -> T {
        do {
            return try await client.functions.invoke(path, options: options) { data, _ in
                guard data.count <= 1_048_576 else { throw GoogleCalendarError.invalidResponse }
                return try JSONDecoder().decode(T.self, from: data)
            }
        } catch is CancellationError { throw CancellationError() }
        catch let error as FunctionsError {
            if case .httpError(401, _) = error { throw GoogleCalendarError.authentication }
            throw GoogleCalendarError.unavailable
        } catch { throw GoogleCalendarError.unavailable }
    }
    func begin(user: UUID) async throws -> GoogleCalendarBegin {
        struct Body: Encodable { let return_target = "ipad" }
        return try await call("homey-google-calendar-oauth/begin", .init(headers: try await headers(user), body: Body()))
    }
    func complete(attempt: UUID, proof: String, user: UUID) async throws -> GoogleCalendarCompletion {
        struct Body: Encodable { let attempt_id: UUID; let completion_proof: String }
        return try await call("homey-google-calendar-oauth/complete", .init(headers: try await headers(user),
            body: Body(attempt_id: attempt, completion_proof: proof)))
    }
    func accounts(user: UUID) async throws -> [GoogleCalendarAccount] {
        try await call("homey-google-calendar/connections", .init(method: .get, headers: try await headers(user)))
    }
    func sources(connection: UUID, discover: Bool, user: UUID) async throws -> [GoogleCalendarSource] {
        struct Body: Encodable { let connection_id: UUID }
        if discover {
            return try await call("homey-google-calendar/calendars", .init(headers: try await headers(user), body: Body(connection_id: connection)))
        }
        return try await call("homey-google-calendar/sources", .init(method: .get,
            query: [URLQueryItem(name: "connection_id", value: connection.uuidString)], headers: try await headers(user)))
    }
    func statuses(connection: UUID, user: UUID) async throws -> [GoogleCalendarSyncStatus] {
        try await call("homey-google-calendar/status", .init(method: .get,
            query: [URLQueryItem(name: "connection_id", value: connection.uuidString)], headers: try await headers(user)))
    }
    func select(source: UUID, selected: Bool, user: UUID) async throws {
        struct Body: Encodable { let source_id: UUID; let selected: Bool }
        struct Response: Decodable { let status: String }
        let response: Response = try await call("homey-google-calendar/selection", .init(headers: try await headers(user), body: Body(source_id: source, selected: selected)))
        guard response.status == "saved" else { throw GoogleCalendarError.invalidResponse }
    }
    func sync(connection: UUID, source: UUID, user: UUID) async throws -> GoogleCalendarSyncResult {
        struct Body: Encodable { let connection_id: String; let source_id: String }
        let result: GoogleCalendarSyncResult = try await call("homey-google-calendar/sync", .init(headers: try await headers(user),
            body: Body(connection_id: connection.uuidString.lowercased(), source_id: source.uuidString.lowercased())))
        guard result.source_id == nil || result.source_id == source else { throw GoogleCalendarError.invalidResponse }
        return result
    }
    func disconnect(connection: UUID, user: UUID) async throws {
        struct Body: Encodable { let connection_id: UUID }
        struct Response: Decodable { let status: String }
        let response: Response = try await call("homey-google-calendar/disconnect", .init(headers: try await headers(user), body: Body(connection_id: connection)))
        guard response.status == "disconnected" else { throw GoogleCalendarError.invalidResponse }
    }
    func events(home: UUID, start: Date, end: Date, cursor: GoogleCalendarCursor?, snapshot: String?, user: UUID) async throws -> GoogleCalendarEventPage {
        struct Params: Encodable {
            let target_home_id: UUID; let range_start: Date; let range_end: Date
            let page_size = 250
            let after_source_id: UUID?; let after_occurrence_key: String?; let expected_snapshot: String?
        }
        let auth = try await headers(user)
        do {
            let result = try await client.rpc("gcal_get_events", params: Params(target_home_id: home,
                range_start: start, range_end: end, after_source_id: cursor?.source_id,
                after_occurrence_key: cursor?.occurrence_key, expected_snapshot: snapshot))
                .setHeader(name: "Authorization", value: auth["Authorization"]!).execute()
            guard result.data.count <= 8_388_608 else { throw GoogleCalendarError.invalidResponse }
            return try JSONDecoder().decode(GoogleCalendarEventPage.self, from: result.data)
        } catch let error as PostgrestError where error.code == "40001" { throw GoogleCalendarError.snapshotChanged }
        catch is CancellationError { throw CancellationError() }
        catch { throw GoogleCalendarError.unavailable }
    }
}

@MainActor extension GoogleCalendarStore {
    static let shared = GoogleCalendarStore(backend: SupabaseGoogleCalendarBackend())
}
