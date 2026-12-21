import Foundation
import Supabase

@MainActor protocol RestrictedApprovalServing {
    func page(context: RestrictedApprovalContext, session: HomeAdminSession, after: RestrictedApprovalCursor?) async throws -> RestrictedApprovalPage
    func review(context: RestrictedApprovalContext, session: HomeAdminSession, submission: UUID, decision: RestrictedReviewDecision) async throws -> UUID
}
@MainActor struct SupabaseRestrictedApprovalService: RestrictedApprovalServing {
    func page(context: RestrictedApprovalContext, session: HomeAdminSession, after: RestrictedApprovalCursor?) async throws -> RestrictedApprovalPage {
        guard RestrictedApprovalActivation.available else { throw RestrictedApprovalError.unavailable }
        try validateLocal(context, session)
        do {
            let client = SupabaseManager.shared.client
            try await validateRequester(context)
            let response = try await client.rpc("get_household_hub_parent_approvals",
                params: RestrictedApprovalReadParameters(sessionToken: session.token, after: after)).execute()
            try await validateRequester(context)
            guard response.data.count <= 524_288 else { throw RestrictedApprovalError.invalidResponse }
            return try JSONDecoder().decode(RestrictedApprovalPage.self, from: response.data)
        } catch { throw Self.failure(error, mutation: false) }
    }
    func review(context: RestrictedApprovalContext, session: HomeAdminSession, submission: UUID, decision: RestrictedReviewDecision) async throws -> UUID {
        guard RestrictedApprovalActivation.available, RestrictedApprovalActivation.reviewEnabled else { throw RestrictedApprovalError.unavailable }
        try validateLocal(context, session)
        do {
            let client = SupabaseManager.shared.client
            try await validateRequester(context)
            let result: UUID = try await client.rpc("review_chore_submission_with_admin_session",
                params: RestrictedApprovalReviewParameters(homeID: context.homeID, sessionToken: session.token,
                    submissionID: submission, decision: decision)).execute().value
            try await validateRequester(context)
            return result
        } catch { throw Self.failure(error, mutation: true) }
    }
    private func validateLocal(_ context: RestrictedApprovalContext, _ session: HomeAdminSession) throws {
        guard !session.token.isEmpty, session.role == .owner || session.role == .admin,
              session.expiresAt > Date(), context.principal.authExpiresAt > Date() else { throw RestrictedApprovalError.locked }
        try Task.checkCancellation()
    }
    private func validateRequester(_ context: RestrictedApprovalContext) async throws {
        try Task.checkCancellation()
        let sdk = try await SupabaseManager.shared.client.auth.session
        let issued = try HouseholdHubPrincipal.parse(accessToken: sdk.accessToken, userID: sdk.user.id,
            project: context.principal.project, now: Date())
        guard !sdk.isExpired, issued.sameSession(as: context.principal) else { throw RestrictedApprovalError.locked }
    }
    static func failure(_ error: Error, mutation: Bool) -> Error {
        if error is CancellationError { return error }
        if HomeAdminAuthorizationFailure.requiresRelock(error) { return RestrictedApprovalError.locked }
        if error is DecodingError { return RestrictedApprovalError.invalidResponse }
        if let error = error as? RestrictedApprovalError { return error }
        if error is AuthError { return RestrictedApprovalError.locked }
        if error is HouseholdHubError { return RestrictedApprovalError.locked }
        if let code = (error as? PostgrestError)?.code, code == "PGRST202" || code == "42883" { return RestrictedApprovalError.unavailable }
        return mutation ? RestrictedApprovalError.uncertain : RestrictedApprovalError.offline
    }
}

/// Existing PIN service/controller, constrained to the verified V2 deployment and restricted requester.
@MainActor struct RestrictedHubParentPINService: HomeAdminSessionServing {
    let context: RestrictedApprovalContext
    func unlock(homeID: UUID, pin: String) async throws -> HomeAdminSession {
        guard RestrictedApprovalActivation.available, homeID == context.homeID else { throw HomeAdminSessionError.contractUnavailable }
        let sdk = try await SupabaseManager.shared.client.auth.session
        let issued = try HouseholdHubPrincipal.parse(accessToken: sdk.accessToken, userID: sdk.user.id,
            project: context.principal.project, now: Date())
        guard issued.sameSession(as: context.principal) else { throw HomeAdminSessionError.unlockFailed }
        return try await HomeAdminSessionService(contract: .v2).unlock(homeID: homeID, pin: pin)
    }
    func lock(homeID: UUID, sessionToken: String) async {
        guard RestrictedApprovalActivation.available else { return }
        await HomeAdminSessionService(contract: .v2).lock(homeID: homeID, sessionToken: sessionToken)
    }
}
