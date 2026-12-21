import Foundation

nonisolated enum FamilyHubQRActivation {
    static let signInEnabled = true
    static var liveEnabled: Bool {
        signInEnabled && HouseholdHubActivation.authHookVerified && HouseholdHubActivation.enrollmentEnabled
    }
}
nonisolated enum FamilyHubQRError: Error, LocalizedError {
    case invalid, expired, unavailable, personalSession, uncertain, identity, cancelled
    var errorDescription: String? {
        switch self {
        case .invalid: "This isn't a Family Hub setup code. Scan the setup QR on the parent's iPhone."
        case .expired: "This setup code has expired. Generate a new QR on the parent's iPhone."
        case .unavailable: "Family Hub sign-in is not available yet."
        case .personalSession: "Sign out of the current account before setting up a Family Hub."
        case .uncertain: "Sign-in could not be confirmed. Check the current session before scanning a new code."
        case .identity: "This device sign-in could not be verified. Return to setup and generate a new QR."
        case .cancelled: "Setup was cancelled."
        }
    }
}

/// Transient, single-consumption bearer. Never Encodable or exposed in reflection/UI.
@MainActor final class FamilyHubQRCredential: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    private var hash: String?
    let homeID, deviceUserID: UUID
    let issuedAt, authExpiresAt: Date
    nonisolated var description: String { "<private Family Hub QR credential>" }
    nonisolated var debugDescription: String { description }
    nonisolated var customMirror: Mirror { Mirror(self, children: [:]) }
    private init(hash: String, home: UUID, device: UUID, issued: Date, expires: Date) {
        self.hash = hash; homeID = home; deviceUserID = device; issuedAt = issued; authExpiresAt = expires
    }
    func validate(now: Date) throws {
        guard hash != nil else { throw FamilyHubQRError.invalid }
        guard issuedAt <= now.addingTimeInterval(10), authExpiresAt > issuedAt,
              authExpiresAt.timeIntervalSince(issuedAt) <= 86400 else { throw FamilyHubQRError.invalid }
        guard now < authExpiresAt, now < issuedAt.addingTimeInterval(60) else { throw FamilyHubQRError.expired }
    }
    func consume(now: Date) throws -> String {
        try validate(now: now)
        guard let value = hash else { throw FamilyHubQRError.invalid }
        hash = nil; return value
    }
    func clear() { hash = nil }
    static func decode(_ text: String, now: Date) throws -> FamilyHubQRCredential {
        guard text.utf8.count <= 8192 else { throw FamilyHubQRError.invalid }
        // Flat, strict JSON grammar detects duplicates and trailing content before decoding.
        // No URL interpretation, JSON5, nested values, numeric coercion or unknown keys.
        var parser = FamilyHubQRJSON(bytes: Array(text.utf8))
        let fields = try parser.object()
        let expected: Set<String> = ["contract_version","project","home_id","device_user_id","type","token_hash","issued_at","auth_expires_at"]
        guard Set(fields.keys) == expected, fields["contract_version"] == "1",
              fields["project"] == "czddjigvnliclcjyxqoc", fields["type"] == "email",
              let rawHome = fields["home_id"], let home = canonicalUUID(rawHome),
              let rawDevice = fields["device_user_id"], let device = canonicalUUID(rawDevice),
              let hash = fields["token_hash"], (32...2048).contains(hash.count),
              hash.utf8.allSatisfy({ $0 > 32 && $0 < 127 }),
              let rawStart = fields["issued_at"], let rawEnd = fields["auth_expires_at"] else { throw FamilyHubQRError.invalid }
        let credential = FamilyHubQRCredential(hash: hash, home: home, device: device,
            issued: try timestamp(rawStart), expires: try timestamp(rawEnd))
        try credential.validate(now: now)
        return credential
    }
    private static func canonicalUUID(_ raw: String) -> UUID? {
        guard raw.count == 36, let id = UUID(uuidString: raw), id.uuidString.lowercased() == raw.lowercased() else { return nil }
        return id
    }
    private static func timestamp(_ raw: String) throws -> Date {
        // Phase 3F handler uses JavaScript Date.toISOString(): millisecond UTC, unchanged by iPhone QR rendering.
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = TimeZone(secondsFromGMT: 0); f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'"; f.isLenient = false
        guard raw.utf8.count == 24, let date = f.date(from: raw), f.string(from: date) == raw else { throw FamilyHubQRError.invalid }
        return date
    }
}

nonisolated private struct FamilyHubQRJSON {
    let bytes: [UInt8]
    var index = 0
    mutating func whitespace() { while index < bytes.count && [9,10,13,32].contains(bytes[index]) { index += 1 } }
    mutating func take(_ byte: UInt8) throws {
        whitespace(); guard index < bytes.count, bytes[index] == byte else { throw FamilyHubQRError.invalid }; index += 1
    }
    mutating func string() throws -> String {
        whitespace(); let start = index; try take(34)
        while index < bytes.count {
            let byte = bytes[index]; index += 1
            if byte == 92 {
                guard index < bytes.count else { throw FamilyHubQRError.invalid }; index += 1
            } else if byte == 34 {
                guard let value = try? JSONDecoder().decode(String.self, from: Data(bytes[start..<index])) else { throw FamilyHubQRError.invalid }
                return value
            }
        }
        throw FamilyHubQRError.invalid
    }
    mutating func object() throws -> [String:String] {
        try take(123); var fields: [String:String] = [:]
        while true {
            let key = try string(); try take(58)
            guard fields[key] == nil else { throw FamilyHubQRError.invalid }
            if key == "contract_version" { try take(49); fields[key] = "1" }
            else { fields[key] = try string() }
            whitespace(); guard index < bytes.count else { throw FamilyHubQRError.invalid }
            if bytes[index] == 125 { index += 1; break }
            try take(44)
            guard fields.count < 8 else { throw FamilyHubQRError.invalid }
        }
        whitespace(); guard index == bytes.count else { throw FamilyHubQRError.invalid }
        return fields
    }
}

@MainActor protocol FamilyHubQRAuthenticating {
    func redeemFamilyHubQR(_ credential: FamilyHubQRCredential) async throws -> HouseholdHubPrincipal
}

@MainActor protocol FamilyHubQRAuthTransport {
    func redeem(_ credential: FamilyHubQRCredential) async throws -> HouseholdHubPrincipal
}
