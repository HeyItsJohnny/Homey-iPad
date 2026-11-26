import GoogleSignIn
import UIKit

@MainActor
enum NativeGoogleSignIn {
    struct Credentials {
        let idToken: String
        let accessToken: String
        let names: [String: String]
    }

    static func signIn(presenting: UIViewController, nonceHash: String) async throws -> Credentials {
        let configuration = try GoogleSignInSupport.Configuration(info: Bundle.main.infoDictionary ?? [:])
        let sdk = GIDSignIn.sharedInstance
        sdk.configuration = GIDConfiguration(clientID: configuration.clientID,
                                             serverClientID: configuration.serverClientID)
        // Homey restores only its Supabase session. Never silently reuse a Google
        // identity on this shared iPad, and don't retain provider tokens after exchange.
        sdk.signOut()
        defer { sdk.signOut() }
        let result = try await sdk.signIn(withPresenting: presenting, hint: nil,
                                         additionalScopes: nil, nonce: nonceHash)
        guard let idToken = result.user.idToken?.tokenString, !idToken.isEmpty,
              !result.user.accessToken.tokenString.isEmpty else {
            throw GoogleSignInSupport.Failure.missingTokens
        }
        return Credentials(idToken: idToken, accessToken: result.user.accessToken.tokenString,
                           names: ["first_name": result.user.profile?.givenName ?? "",
                                   "last_name": result.user.profile?.familyName ?? "",
                                   "display_name": result.user.profile?.name ?? ""])
    }

    static func handle(_ url: URL) -> Bool {
        guard let configuration = try? GoogleSignInSupport.Configuration(info: Bundle.main.infoDictionary ?? [:]),
              url.scheme?.lowercased() == configuration.callbackScheme.lowercased() else { return false }
        return GIDSignIn.sharedInstance.handle(url)
    }

    static func message(for error: Error) -> String? {
        let native = error as NSError
        if error is CancellationError || (native.domain == kGIDSignInErrorDomain
            && native.code == GIDSignInError.canceled.rawValue) { return nil }
        if case GoogleSignInSupport.Failure.configuration = error {
            return "Google sign-in isn't configured for this Homey build. Please use Apple or email and password."
        }
        return "We couldn't sign in with Google. Try again, or use your existing sign-in method."
    }
}
