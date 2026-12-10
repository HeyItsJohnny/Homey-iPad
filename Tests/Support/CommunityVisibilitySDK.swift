import Foundation

// Auth/Home fixtures expose only the existing context contract, not real sessions.
@MainActor final class AuthenticationService {
    struct User { let id: UUID }
    struct Session { let user: User; var isExpired = false }
    enum State { case authenticated, unauthenticated }
    var currentUser: User?; var session: Session?
    var authenticationState = State.authenticated
    var recipeSaveGeneration = UUID()
    init(userID: UUID) { currentUser = User(id: userID); session = Session(user: User(id: userID)) }
}
@MainActor final class HomeService {
    var selectedHomeID: UUID? { didSet { if oldValue != selectedHomeID { recipeSaveGeneration = UUID() } } }
    var recipeSaveGeneration = UUID()
    init(homeID: UUID) { selectedHomeID = homeID }
    func selectedHomeRole(currentUserID: UUID?) -> String? { currentUserID == nil ? nil : "member" }
}
@MainActor struct SupabaseManager { static let shared = SupabaseManager(); let client = SupabaseClient() }
@MainActor enum SDKProbe { static var calls = 0 }
struct PostgrestError: Error { let code: String? }
struct ProbeUser { let id = UUID() }
struct ProbeSession { let user = ProbeUser(); let accessToken = "synthetic"; let isExpired = false }
@MainActor struct ProbeAuth {
    var session: ProbeSession { get async throws { ProbeSession() } }
    var currentSession: ProbeSession? { nil }
    func user(jwt: String) async throws -> ProbeUser { ProbeUser() }
}
@MainActor struct SupabaseClient {
    let auth = ProbeAuth()
    func from(_ table: String) -> PostgrestFilterBuilder { QueryProbe.constructions += 1; return .init(table: table) }
    func rpc<P: Encodable>(_ name: String, params: P) throws -> SDKCall {
        SDKProbe.calls += 1; throw RecipeV2ClientError.invalidRecipe
    }
}
@MainActor struct SDKCall {
    func execute<T: Decodable>() async throws -> SDKResponse<T> { throw RecipeV2ClientError.invalidRecipe }
}
struct SDKResponse<T> { let value: T }
@MainActor enum QueryProbe {
    struct Request { let table: String; let filters: [String:String]; let operation: String }
    static var constructions = 0, authCalls = 0, deletes = 0
    static var requests: [Request] = []
    static var reply = Data()
    static var failure: Error?
    static func reset(_ data: Data) { constructions = 0; authCalls = 0; deletes = 0; requests = []; reply = data; failure = nil }
}
@MainActor final class PostgrestFilterBuilder {
    let table: String
    var filters: [String:String] = [:]
    var operation = "select"
    init(table: String) { self.table = table }
    func select(_ columns: String = "*") -> Self { self }
    func eq<T>(_ field: String, value: T) -> Self { filters[field] = String(describing: value); return self }
    func order(_ field: String, ascending: Bool) -> Self { self }
    func limit(_ value: Int) -> Self { self }
    func range(from: Int, to: Int) -> Self { self }
    func single() -> Self { self }
    func delete() -> Self { QueryProbe.deletes += 1; operation = "delete"; return self }
    func execute<T: Decodable>() async throws -> SDKResponse<T> {
        QueryProbe.requests.append(.init(table: table, filters: filters, operation: operation))
        if let error = QueryProbe.failure { throw error }
        return .init(value: try JSONDecoder().decode(T.self, from: QueryProbe.reply))
    }
}
extension Notification.Name { static let homeyMealsDidChange = Notification.Name("synthetic-meals-change") }
