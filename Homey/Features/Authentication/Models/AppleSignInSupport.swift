import AuthenticationServices
import CryptoKit
import Foundation
import Security

/// Local request checks only. Supabase verifies Apple's signature, audience,
/// expiry and nonce; decoded client claims are never authentication authority.
enum AppleSignInSupport {
    enum Failure: Error { case randomGeneration, missingIdentityToken, invalidResponse }

    static func nonce() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
            throw Failure.randomGeneration
        }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    static func hash(_ nonce: String) -> String {
        SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func identityToken(_ data: Data?) throws -> String {
        guard let data, let token = String(data: data, encoding: .utf8),
              !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw Failure.missingIdentityToken
        }
        return token
    }

    static func names(_ name: PersonNameComponents?) -> [String: String] {
        ["first_name": name?.givenName ?? "", "last_name": name?.familyName ?? ""]
            .mapValues { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.value.isEmpty }
    }

    static func message(for error: Error) -> String? {
        let native = error as NSError
        if native.domain == ASAuthorizationError.errorDomain,
           native.code == ASAuthorizationError.canceled.rawValue { return nil }
        if error is URLError { return "Check your internet connection and try Sign in with Apple again." }
        if case Failure.missingIdentityToken = error {
            return "Apple didn't provide an identity token. Please try again."
        }
        return "We couldn't sign in with Apple. Try again, or use your existing sign-in method."
    }

    /// All writes use the Supabase user ID and compare-and-set existing values.
    /// Apple names only supply missing fields; profile values win over metadata.
    static func profileRepairs(existing: [String: String], metadata: [String: String],
                               appleNames: [String: String]) -> [MissingProfileName] {
        let available = metadata.merging(appleNames) { saved, apple in
            saved.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? apple : saved
        }
        var repairs = MissingProfileName.repairs(existing: existing, metadata: available)
        let first = repairs.first { $0.column == "first_name" }?.value ?? existing["first_name"] ?? ""
        let last = repairs.first { $0.column == "last_name" }?.value ?? existing["last_name"] ?? ""
        let display = ProfileNameFormatter.generatedDisplayName(firstName: first, lastName: last)
        if existing["display_name"]?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false,
           !display.isEmpty {
            repairs.append(MissingProfileName(column: "display_name", previousValue: existing["display_name"], value: display))
        }
        return repairs
    }
}

/// One consumer per native request; a view disappearing can cancel only before
/// exchange. The service serializes SDK mutations until the exchange completes.
struct AppleSignInAttempt {
    let id: String
    let nonce: String
    let revision: UInt64
    private(set) var isExchanging = false

    mutating func consume(id: String?, revision: UInt64) -> Bool {
        guard id == self.id, revision == self.revision, !isExchanging else { return false }
        isExchanging = true
        return true
    }
}
