import Foundation
import Supabase

@MainActor protocol HouseholdHubTransport {
    func send(_ request: HouseholdHubRequest, principal: HouseholdHubPrincipal) async throws -> Data
}

/// Uses the existing Supabase Auth client, never a second full-access client or provider.
@MainActor struct SupabaseHouseholdHubTransport: HouseholdHubTransport {
    func send(_ request: HouseholdHubRequest, principal: HouseholdHubPrincipal) async throws -> Data {
        guard request.enabled else { throw HouseholdHubError.unavailable }
        guard principal.project == "czddjigvnliclcjyxqoc" else { throw HouseholdHubError.restrictedSessionRequired }
        try Task.checkCancellation()
        let client = SupabaseManager.shared.client
        do {
            let session = try await client.auth.session
            let issued = try HouseholdHubPrincipal.parse(accessToken: session.accessToken, userID: session.user.id,
                project: principal.project, now: Date())
            guard issued.sameSession(as: principal), !session.isExpired else { throw HouseholdHubError.restrictedSessionRequired }
            let response = try await client.rpc(request.name, params: request).execute()
            try Task.checkCancellation()
            guard let active = client.auth.currentSession,
                  let current = try? HouseholdHubPrincipal.parse(accessToken: active.accessToken, userID: active.user.id,
                    project: principal.project, now: Date()), current.sameSession(as: principal) else { throw HouseholdHubError.stale }
            return response.data
        } catch let error as HouseholdHubError { throw error }
        catch is CancellationError { throw CancellationError() }
        catch let error as AuthError {
            switch error {
            case .sessionMissing, .jwtVerificationFailed: throw HouseholdHubError.restrictedSessionRequired
            default: throw HouseholdHubError.uncertain
            }
        }
        catch let error as PostgrestError {
            if ["42501", "PGRST301", "PGRST302", "PGRST303"].contains(error.code ?? "") { throw HouseholdHubError.denied }
            if error.code == "22023" { throw HouseholdHubError.invalidResponse }
            // Never display backend error details, bearer values or submitted payloads.
            throw HouseholdHubError.uncertain
        } catch { throw HouseholdHubError.uncertain }
    }
}
