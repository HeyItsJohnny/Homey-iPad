import Foundation
import Security

@MainActor protocol HouseholdHubCapabilityStoring {
    func restore(principal: HouseholdHubPrincipal) throws -> HouseholdHubCapability?
    func save(_ capability: HouseholdHubCapability) throws
    func clear() throws
}

/// Deliberately separate from Supabase's session storage and any extension access group.
@MainActor final class HouseholdHubKeychainStore: HouseholdHubCapabilityStoring {
    private let service: String
    init(project: String) { service = "com.homey.ipad.household-hub.\(project)" }
    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrSynchronizable as String: false]
    }
    func restore(principal: HouseholdHubPrincipal) throws -> HouseholdHubCapability? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitAll
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        try validate(status)
        guard let items = result as? [Data] else { throw HouseholdHubError.storageFailed }
        let decoded = items.compactMap { try? JSONDecoder().decode(HouseholdHubCapability.self, from: $0) }
        guard decoded.count == items.count, decoded.count == 1,
              let record = decoded.first, record.principal.sameSession(as: principal) else {
            try clear(); return nil
        }
        return record
    }
    func save(_ capability: HouseholdHubCapability) throws {
        // One enrolled device principal per project. No stale alternate-Home/account records.
        try clear()
        var item = query
        item[kSecAttrAccount as String] = "\(capability.homeID):\(capability.principal.userID):\(capability.principal.sessionID)"
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        item[kSecValueData as String] = try JSONEncoder().encode(capability)
        try validate(SecItemAdd(item as CFDictionary, nil))
    }
    func clear() throws {
        let status = SecItemDelete(query as CFDictionary)
        if status != errSecItemNotFound { try validate(status) }
    }
    private func validate(_ status: OSStatus) throws {
        if status == errSecInteractionNotAllowed || status == errSecNotAvailable { throw HouseholdHubError.storageLocked }
        guard status == errSecSuccess else { throw HouseholdHubError.storageFailed }
    }
}
