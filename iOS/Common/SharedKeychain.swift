import Foundation
import Security

/// Small Keychain items in the group the app shares with its extensions. That group is the first one in the
/// `keychain-access-groups` entitlement, so new items land in it without naming it (no team prefix in code).
nonisolated enum SharedKeychain {
    private static func base(_ service: String, _ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    static func data(service: String, account: String) -> Data? {
        var q = base(service, account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess ? out as? Data : nil
    }

    static func string(service: String, account: String) -> String? {
        data(service: service, account: account).map { String(decoding: $0, as: UTF8.self) }
    }

    @discardableResult
    static func set(_ value: Data, service: String, account: String) -> Bool {
        SecItemDelete(base(service, account) as CFDictionary)
        var add = base(service, account)
        add[kSecValueData as String] = value
        // Readable after the first unlock, so the share sheet and a woken app can use it with the screen locked.
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    static func delete(service: String, account: String) {
        SecItemDelete(base(service, account) as CFDictionary)
    }

    /// Moves the items of `service` that an older build stored in the app's private group into the shared group
    /// (re-adding an item puts it in the default group, which is the shared one). Only the app runs this.
    static func moveToSharedGroup(service: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecMatchLimit as String: kSecMatchLimitAll, kSecReturnAttributes as String: true,
                                kSecReturnData as String: true]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let items = out as? [[String: Any]] else { return }
        for item in items {
            guard let group = item[kSecAttrAccessGroup as String] as? String, !group.hasSuffix(sharedGroupSuffix),
                  let account = item[kSecAttrAccount as String] as? String, let value = item[kSecValueData as String] as? Data else { continue }
            var del = base(service, account)
            del[kSecAttrAccessGroup as String] = group
            SecItemDelete(del as CFDictionary)
            var add = base(service, account)
            add[kSecValueData as String] = value
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            for key in [kSecAttrGeneric, kSecAttrLabel] {
                if let v = item[key as String] { add[key as String] = v }
            }
            SecItemAdd(add as CFDictionary, nil)
        }
    }

    static let sharedGroupSuffix = "com.shazan.AirBridge.shared"
}
