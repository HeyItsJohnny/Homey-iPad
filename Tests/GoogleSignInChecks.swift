import Foundation

@main
struct GoogleSignInChecks {
    static func main() throws {
        // Synthetic public IDs; never shipped in the application's configuration.
        let ios = "123-ipad.apps.googleusercontent.com"
        let web = "123-web.apps.googleusercontent.com"
        let scheme = "com.googleusercontent.apps.123-ipad"
        let valid: [String: Any] = ["GIDClientID": ios, "GIDServerClientID": web,
            "CFBundleURLTypes": [["CFBundleURLSchemes": ["homeyipad"]], ["CFBundleURLSchemes": [scheme]]]]
        let config = try GoogleSignInSupport.Configuration(info: valid)
        precondition(config.clientID == ios && config.serverClientID == web && config.callbackScheme == scheme)
        for replacement in ["", "$(GOOGLE_IOS_CLIENT_ID)", "not-a-client", "a b.apps.googleusercontent.com", web] {
            var info = valid
            info["GIDClientID"] = replacement
            rejects(info)
        }
        var missingScheme = valid
        missingScheme["CFBundleURLTypes"] = [["CFBundleURLSchemes": ["homeyipad"]]]
        rejects(missingScheme)
        var missingWeb = valid
        missingWeb.removeValue(forKey: "GIDServerClientID")
        rejects(missingWeb)

        let metadata = ["given_name": "  Alex ", "family_name": "Rivera", "full_name": "Alex Rivera"]
        let complete = ["first_name": "Chosen", "last_name": "Surname", "display_name": "Family nickname"]
        precondition(GoogleSignInSupport.profileRepairs(existing: complete, metadata: metadata, googleNames: [:]).isEmpty)
        let incomplete = ["first_name": "Chosen", "last_name": "  ", "display_name": "Custom"]
        let repairs = GoogleSignInSupport.profileRepairs(existing: incomplete, metadata: metadata, googleNames: [:])
        precondition(repairs.count == 1 && repairs[0].column == "last_name"
            && repairs[0].previousValue == "  " && repairs[0].value == "Rivera")
        let blank = GoogleSignInSupport.profileRepairs(existing: [:], metadata: metadata, googleNames: [:])
        precondition(blank.count == 3 && blank.allSatisfy { $0.previousValue == nil })
        let names = GoogleSignInSupport.names(metadata: ["first_name": "Saved", "given_name": "Provider"],
                                              googleNames: ["first_name": "SDK", "last_name": "Fallback"])
        precondition(names["first_name"] == "Saved" && names["last_name"] == "Fallback")
        let mononym = GoogleSignInSupport.names(metadata: ["full_name": "Mononym", "email": "person@example.com"], googleNames: [:])
        precondition(mononym["first_name"] == "" && mononym["last_name"] == "")
        precondition(mononym["display_name"] == "Mononym") // Existing completion UI collects missing names.
        precondition(GoogleSignInSupport.profileRepairs(existing: [:], metadata: [:], googleNames: [:]).isEmpty)
        let generated = GoogleSignInSupport.profileRepairs(existing: [:], metadata: [:],
            googleNames: ["first_name": "Alex", "last_name": "Rivera"])
        precondition(generated.first { $0.column == "display_name" }?.value == "Alex Rivera")
        print("Passed Google configuration rejection, callback scheme, missing-field repair, preserved custom names and incomplete profile checks")
    }

    static func rejects(_ info: [String: Any]) {
        do {
            _ = try GoogleSignInSupport.Configuration(info: info)
            preconditionFailure("Invalid Google configuration accepted")
        } catch GoogleSignInSupport.Failure.configuration {
        } catch { preconditionFailure("Unexpected configuration error") }
    }
}
