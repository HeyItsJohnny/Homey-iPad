import Foundation

/// Configuration and missing-field policies only. Supabase remains the identity authority.
enum GoogleSignInSupport {
    enum Failure: Error { case configuration, missingTokens }

    struct Configuration {
        let clientID: String
        let serverClientID: String
        let callbackScheme: String

        init(info: [String: Any]) throws {
            guard let clientID = info["GIDClientID"] as? String,
                  let serverClientID = info["GIDServerClientID"] as? String,
                  GoogleSignInSupport.isClientID(clientID),
                  GoogleSignInSupport.isClientID(serverClientID), clientID != serverClientID else {
                throw Failure.configuration
            }
            let scheme = clientID.split(separator: ".").reversed().joined(separator: ".")
            let types = info["CFBundleURLTypes"] as? [[String: Any]] ?? []
            guard types.contains(where: {
                ($0["CFBundleURLSchemes"] as? [String])?.contains(scheme) == true
            }) else { throw Failure.configuration }
            self.clientID = clientID
            self.serverClientID = serverClientID
            callbackScheme = scheme
        }
    }

    private static func isClientID(_ value: String) -> Bool {
        let suffix = ".apps.googleusercontent.com"
        guard value.hasSuffix(suffix) else { return false }
        let prefix = value.dropLast(suffix.count)
        return !prefix.isEmpty && prefix.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45
        }
    }

    static func names(metadata: [String: String], googleNames: [String: String]) -> [String: String] {
        func firstNonempty(_ values: String?...) -> String {
            values.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty } ?? ""
        }
        // Do not split full names or derive names from an email address.
        return [
            "first_name": firstNonempty(metadata["first_name"], metadata["given_name"], googleNames["first_name"]),
            "last_name": firstNonempty(metadata["last_name"], metadata["family_name"], googleNames["last_name"]),
            "display_name": firstNonempty(metadata["display_name"], metadata["full_name"], metadata["name"], googleNames["display_name"])
        ]
    }

    static func profileRepairs(existing: [String: String], metadata: [String: String],
                               googleNames: [String: String]) -> [MissingProfileName] {
        let available = names(metadata: metadata, googleNames: googleNames)
        var repairs = MissingProfileName.repairs(existing: existing, metadata: available)
        let first = repairs.first { $0.column == "first_name" }?.value ?? existing["first_name"] ?? ""
        let last = repairs.first { $0.column == "last_name" }?.value ?? existing["last_name"] ?? ""
        let display = available["display_name"].flatMap { $0.isEmpty ? nil : $0 }
            ?? ProfileNameFormatter.generatedDisplayName(firstName: first, lastName: last)
        if existing["display_name"]?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false,
           !display.isEmpty {
            repairs.append(MissingProfileName(column: "display_name", previousValue: existing["display_name"], value: display))
        }
        return repairs
    }
}
