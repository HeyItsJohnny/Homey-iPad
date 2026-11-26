import AuthenticationServices
import Foundation

@main
struct AppleSignInChecks {
    static func main() throws {
        var count = 0
        func check(_ condition: @autoclosure () -> Bool, _ label: String) {
            precondition(condition(), label); count += 1
        }
        let nonces = try (0..<100).map { _ in try AppleSignInSupport.nonce() }
        check(Set(nonces).count == 100, "fresh independent nonces")
        check(nonces.allSatisfy { $0.count == 64 }, "256 bits of secure random data")
        check(AppleSignInSupport.hash("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", "SHA256 known vector")
        for data: Data? in [nil, Data(), Data(" \n".utf8), Data([0xff])] {
            do { _ = try AppleSignInSupport.identityToken(data); preconditionFailure("invalid token accepted") }
            catch AppleSignInSupport.Failure.missingIdentityToken { count += 1 }
        }
        let token = try AppleSignInSupport.identityToken(Data("opaque-token".utf8))
        check(token == "opaque-token", "token forwarded without trusting decoded claims")
        var name = PersonNameComponents(); name.givenName = " Ada "; name.familyName = " Lovelace\n"
        let names = AppleSignInSupport.names(name)
        check(names == ["first_name": "Ada", "last_name": "Lovelace"], "capture first authorization name")
        check(AppleSignInSupport.names(nil).isEmpty, "returning Apple authorization may omit name")
        let initial = AppleSignInSupport.profileRepairs(existing: [:], metadata: [:], appleNames: names)
        check(initial.count == 3 && initial.last?.value == "Ada Lovelace", "new profile from Apple names")
        let missing = AppleSignInSupport.profileRepairs(existing: [:], metadata: [:], appleNames: [:])
        check(missing.isEmpty, "missing names need completion")
        let saved = ["first_name": "Custom", "last_name": "Person", "display_name": "My nickname"]
        check(AppleSignInSupport.profileRepairs(existing: saved, metadata: names, appleNames: names).isEmpty,
              "existing iPhone or iPad profile preserved")
        let repair = AppleSignInSupport.profileRepairs(existing: ["first_name": "Custom", "last_name": "Person", "display_name": " \n"], metadata: names, appleNames: names)
        check(repair.count == 1 && repair[0].value == "Custom Person" && repair[0].previousValue == " \n", "blank display compare-and-set from saved names")
        check(!ProfileNameFormatter.isComplete(firstName: "Ada", lastName: "", displayName: "Ada"), "home blocked for missing last name")
        check(!ProfileNameFormatter.isComplete(firstName: "Ada", lastName: "Lovelace", displayName: " "), "blank display blocks completion")
        check(ProfileNameFormatter.isComplete(firstName: "Ada", lastName: "Lovelace", displayName: "Custom"), "edited display allowed")
        let id = UUID()
        check(EmailVerification.permitsHomeAccess(sessionID: id, userID: id, email: "abc@privaterelay.appleid.com", emailConfirmed: true, anonymous: false, expired: false), "Hide My Email server confirmed identity")
        check(!EmailVerification.permitsHomeAccess(sessionID: id, userID: UUID(), email: "abc@privaterelay.appleid.com", emailConfirmed: true, anonymous: false, expired: false), "different account rejected")
        check(!EmailVerification.permitsHomeAccess(sessionID: id, userID: id, email: "abc@privaterelay.appleid.com", emailConfirmed: false, anonymous: false, expired: false), "unverified Apple identity blocked")
        var attempt = AppleSignInAttempt(id: "request", nonce: "raw", revision: 3)
        check(!attempt.consume(id: "old", revision: 3), "stale view callback")
        check(!attempt.consume(id: "request", revision: 4), "stale auth revision")
        check(attempt.consume(id: "request", revision: 3), "current callback accepted")
        check(!attempt.consume(id: "request", revision: 3), "duplicate exchange rejected")
        check(AppleSignInSupport.message(for: ASAuthorizationError(.canceled)) == nil, "silent cancellation")
        check(AppleSignInSupport.message(for: URLError(.notConnectedToInternet))?.contains("connection") == true, "network error safe")
        let secret = "sensitive backend details"
        check(AppleSignInSupport.message(for: NSError(domain: secret, code: 1))?.contains(secret) == false, "safe backend failure")
        print("Passed \(count) Apple authentication policy checks")
    }
}
