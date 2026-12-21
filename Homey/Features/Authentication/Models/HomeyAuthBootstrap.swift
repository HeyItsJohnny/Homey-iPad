import Foundation

/// Routing isolation only. These claims never replace Auth.user verification or RPC authorization.
nonisolated enum HomeyAuthBootstrap {
    enum Kind: String { case personal = "authenticated" }
    private struct Role: Decodable { let role: String }
    private struct Claims: Decodable {
        let sub, session_id: UUID
        let role, iss: String
        let exp: Double
    }
    private static func payload(_ token: String) throws -> Data {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { throw AccountSessionError.changed }
        var value = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        value += String(repeating: "=", count: (4 - value.count % 4) % 4)
        guard let data = Data(base64Encoded: value) else { throw AccountSessionError.changed }
        return data
    }
    static func kind(in token: String) throws -> Kind {
        guard let kind = Kind(rawValue: try JSONDecoder().decode(Role.self, from: payload(token)).role) else {
            throw AccountSessionError.changed
        }
        return kind
    }
    /// Call only after the shared SDK's server user lookup succeeds. Native role comes from that response,
    /// never user_metadata. Recheck the active SDK account/SID/role after the lookup await.
    static func validate(candidateToken: String, activeToken: String, userID: UUID,
                                    verifiedUserID: UUID, activeUserID: UUID, verifiedRole: String?,
                                    project: String, now: Date) throws {
        let candidate = try JSONDecoder().decode(Claims.self, from: payload(candidateToken))
        let active = try JSONDecoder().decode(Claims.self, from: payload(activeToken))
        guard verifiedUserID == userID, activeUserID == userID,
              candidate.sub == userID, active.sub == userID,
              candidate.session_id == active.session_id, candidate.role == active.role,
              candidate.iss == "https://\(project).supabase.co/auth/v1", active.iss == candidate.iss,
              candidate.exp.isFinite, active.exp.isFinite,
              Date(timeIntervalSince1970: candidate.exp) > now,
              Date(timeIntervalSince1970: active.exp) > now else { throw AccountSessionError.changed }
        guard try kind(in: candidateToken) == .personal,
              verifiedRole == nil || verifiedRole == Kind.personal.rawValue else { throw AccountSessionError.changed }
    }
    static func sessionIdentifier(in token: String) -> UUID? {
        struct Identity: Decodable { let session_id: UUID }
        guard let data = try? payload(token), let claims = try? JSONDecoder().decode(Identity.self, from: data) else { return nil }
        return claims.session_id
    }
}
