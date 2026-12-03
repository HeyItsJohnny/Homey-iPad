import Combine
import Foundation

nonisolated enum GoogleCalendarOAuth {
    static let returnURL = URL(string: "homeyipad://calendar/google/callback")!
    static func isCallback(_ url: URL) -> Bool {
        // Consume the namespace, including malformed links; never route Calendar codes to auth.
        url.scheme == "homeyipad" && url.host == "calendar"
    }
    static func validAttemptID(_ value: String) -> Bool {
        UUID(uuidString: value).map { $0.uuidString.lowercased() == value.lowercased() } == true
    }
    static func attemptID(from url: URL) -> UUID? {
        guard url.absoluteString.utf8.count <= 256,
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme == "homeyipad", parts.percentEncodedHost == "calendar",
              parts.percentEncodedPath == "/google/callback", parts.user == nil,
              parts.password == nil, parts.port == nil, parts.fragment == nil,
              let items = parts.queryItems, items.count == 1, items[0].name == "attempt_id",
              let value = items[0].value, validAttemptID(value),
              url.absoluteString == returnURL.absoluteString + "?attempt_id=" + value else { return nil }
        return UUID(uuidString: value)
    }
    static func validProof(_ value: String) -> Bool {
        value.utf8.count == 43 && value.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95
        }
    }
}

nonisolated struct GoogleCalendarBegin: Decodable, Sendable {
    let attempt_id: UUID
    let authorization_url: URL
    let completion_proof: String
    func validatedURL() throws -> URL {
        guard var parts = URLComponents(url: authorization_url, resolvingAgainstBaseURL: false),
              parts.scheme == "https", parts.host == "accounts.google.com", parts.port == nil,
              parts.user == nil, parts.password == nil, parts.fragment == nil,
              parts.percentEncodedPath == "/o/oauth2/v2/auth", authorization_url.absoluteString.utf8.count < 8192
        else { throw GoogleCalendarError.invalidResponse }
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%20")
        guard let items = parts.queryItems, Set(items.map(\.name)).count == items.count,
              items.allSatisfy({ $0.value != nil }) else { throw GoogleCalendarError.invalidResponse }
        let values = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value!) })
        let scopes = Set((values["scope"] ?? "").split(separator: " ").map(String.init))
        guard values["response_type"] == "code", values["response_mode"] == "form_post",
              values["redirect_uri"] == "https://czddjigvnliclcjyxqoc.supabase.co/functions/v1/homey-google-calendar-oauth/callback",
              values["access_type"] == "offline", values["code_challenge_method"] == "S256",
              values["client_id"]?.hasSuffix(".apps.googleusercontent.com") == true,
              scopes == Set(["openid", "email", "https://www.googleapis.com/auth/calendar.calendarlist.readonly", "https://www.googleapis.com/auth/calendar.events.readonly"]),
              [completion_proof, values["state"] ?? "", values["nonce"] ?? "", values["code_challenge"] ?? ""].allSatisfy(GoogleCalendarOAuth.validProof),
              !values.values.contains(completion_proof),
              !["code", "access_token", "refresh_token", "id_token", "completion_proof", "code_verifier"].contains(where: { values[$0] != nil })
        else { throw GoogleCalendarError.invalidResponse }
        return authorization_url
    }
}
nonisolated struct GoogleCalendarCompletion: Decodable, Sendable {
    let connection_id: UUID; let status: String; let selected_calendars: Int; let sharing: String
}

@MainActor protocol GoogleCalendarConsentBrowser: AnyObject {
    func authenticate(_ url: URL) async throws -> URL
    func resume(with url: URL)
    func cancel()
}

/// App-owned lifecycle: completion proofs stay private in this task's memory.
@MainActor final class GoogleCalendarOAuthCoordinator: ObservableObject {
    enum State: Equatable {
        case idle, beginning, awaitingReturn, completing, confirmed, cancelled
        case failed(String)
        var message: String? {
            switch self {
            case .idle: nil
            case .beginning: "Starting Google Calendar setup…"
            case .awaitingReturn: "Finish setup in your browser."
            case .completing: "Confirming Google Calendar…"
            case .confirmed: "Google Calendar connected."
            case .cancelled: "Google Calendar setup was cancelled."
            case .failed(let message): message
            }
        }
    }
    @Published private(set) var state: State = .idle
    var isBusy: Bool { state == .beginning || state == .awaitingReturn || state == .completing }
    private let backend: any GoogleCalendarBackend
    private let browser: any GoogleCalendarConsentBrowser
    private let now: () -> Date
    private var userID: UUID?
    private var revision = UUID()
    private var operation: Task<Void, Never>?
    private var expiry: Task<Void, Never>?
    private var pendingID: UUID?
    private var deadline: Date?
    var onConnected: (() async -> Void)?

    init(backend: any GoogleCalendarBackend, browser: any GoogleCalendarConsentBrowser, now: @escaping () -> Date = Date.init) {
        self.backend = backend; self.browser = browser; self.now = now
    }
    func setAuthenticatedUser(_ id: UUID?) {
        guard userID != id else { return }
        stop(); userID = id; state = .idle
    }
    func connect() {
        guard let userID, !isBusy else { return }
        let token = revision, started = now()
        state = .beginning
        operation = Task { [self] in
            do {
                let result = try await backend.begin(user: userID)
                guard current(token, userID) else { return }
                let url = try result.validatedURL(), expires = started.addingTimeInterval(300)
                guard expires > now() else { throw GoogleCalendarError.expired }
                pendingID = result.attempt_id; deadline = expires; state = .awaitingReturn
                expiry = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(max(0, expires.timeIntervalSince(self?.now() ?? .now)))) }
                    catch { return }
                    guard let self, self.current(token, userID), self.state == .awaitingReturn else { return }
                    self.stop(); self.state = .failed(GoogleCalendarError.expired.localizedDescription)
                }
                let callback = try await browser.authenticate(url)
                guard current(token, userID) else { return }
                guard now() < expires else { throw GoogleCalendarError.expired }
                guard GoogleCalendarOAuth.attemptID(from: callback) == result.attempt_id else { throw GoogleCalendarError.invalidResponse }
                // Consume before awaiting /complete: duplicate external callbacks cannot replay it.
                pendingID = nil; deadline = nil; expiry?.cancel(); expiry = nil; state = .completing
                let confirmed = try await backend.complete(attempt: result.attempt_id, proof: result.completion_proof, user: userID)
                guard current(token, userID) else { return }
                guard confirmed.status == "connected", confirmed.sharing == "private", confirmed.selected_calendars == 0 else { throw GoogleCalendarError.invalidResponse }
                let accounts = try await backend.accounts(user: userID)
                guard current(token, userID) else { return }
                guard accounts.contains(where: { $0.id == confirmed.connection_id && $0.connected }) else { throw GoogleCalendarError.invalidResponse }
                state = .confirmed
                await onConnected?()
            } catch {
                guard current(token, userID) else { return }
                if error is CancellationError || (error as? GoogleCalendarError) == .cancelled { state = .cancelled }
                else { state = .failed((error as? GoogleCalendarError ?? .unavailable).localizedDescription) }
            }
            if revision == token { pendingID = nil; deadline = nil; expiry?.cancel(); expiry = nil; operation = nil }
        }
    }
    func handle(_ url: URL, authenticatedUser: @escaping () -> UUID?) {
        guard GoogleCalendarOAuth.isCallback(url), authenticatedUser() == userID,
              state == .awaitingReturn, let deadline, deadline > now(),
              let pendingID, GoogleCalendarOAuth.attemptID(from: url) == pendingID else { return }
        browser.resume(with: url)
    }
    func cancel() { stop(); state = .cancelled }
    private func current(_ token: UUID, _ user: UUID) -> Bool {
        revision == token && userID == user && !Task.isCancelled
    }
    private func stop() {
        revision = UUID(); operation?.cancel(); operation = nil; expiry?.cancel(); expiry = nil
        pendingID = nil; deadline = nil; browser.cancel()
    }
}
