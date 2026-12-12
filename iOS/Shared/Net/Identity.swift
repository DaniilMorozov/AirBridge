import Foundation
import CryptoKit
import Security
import UIKit

/// This device's protocol identity (§2.1). Kept in the Keychain group the app shares with its extensions, so the share
/// sheet connects as the same paired device as the app.
nonisolated enum Identity {
    private static let service = "com.shazan.AirBridge.identity"

    static let id: String = {
        if let s = SharedKeychain.string(service: service, account: "device-id"), UUID(uuidString: s) != nil { return s }
        // An install from before the Keychain held it kept the id in the app's own defaults.
        let legacy = UserDefaults.standard.string(forKey: "AirBridgeDeviceId").flatMap { UUID(uuidString: $0) != nil ? $0 : nil }
        let s = legacy ?? UUID().uuidString.lowercased()
        SharedKeychain.set(Data(s.utf8), service: service, account: "device-id")
        return s
    }()

    /// A fingerprint that survives reinstalling the app. iOS gives apps no hardware id, but a Keychain item outlives the
    /// app, so a random secret kept there plays that part. Only its hash is ever sent.
    static let hw: String? = {
        var secret = SharedKeychain.data(service: service, account: "hardware-fingerprint")
        if secret == nil {
            let fresh = Proto.randomBytes(32)
            if SharedKeychain.set(fresh, service: service, account: "hardware-fingerprint") { secret = fresh }
        }
        guard let secret else { return nil }
        return SHA256.hash(data: Data("airbridge-hw|".utf8) + secret).prefix(16).map { String(format: "%02x", $0) }.joined()
    }()

    /// The name the user gave this device in AirBridge. iOS hides the real device name from apps ("iPhone"), so the
    /// setup guide asks for one.
    static var name: String {
        if let s = SharedKeychain.string(service: service, account: "device-name"), !s.isEmpty { return s }
        if let s = UserDefaults.standard.string(forKey: "AirBridgeDeviceName"), !s.isEmpty { return s }
        return defaultName
    }

    static var hasCustomName: Bool { name != defaultName }

    static let defaultName: String = {
        let model = mainSync { UIDevice.current.model }
        return model.isEmpty ? "iPhone" : model
    }()

    static func setName(_ new: String) {
        let trimmed = String(new.trimmingCharacters(in: .whitespacesAndNewlines).prefix(63))
        if trimmed.isEmpty { SharedKeychain.delete(service: service, account: "device-name") }
        else { SharedKeychain.set(Data(trimmed.utf8), service: service, account: "device-name") }
    }

    /// Pixel size of the screen, for `hello.screen`.
    static let screenPixels: (w: Int, h: Int) = {
        let b = mainSync { UIScreen.main.nativeBounds }
        return (Int(b.width), Int(b.height))
    }()

    static func hello(nonce: Data, publicKey: Data, paired: Bool?) -> [String: Any] {
        let screen = screenPixels
        var msg: [String: Any] = [
            "t": "hello", "v": Proto.version, "id": id, "name": name, "plat": Proto.platform,
            "app": Proto.appVersion, "caps": Proto.caps, "nonce": nonce.base64EncodedString(),
            "pk": publicKey.base64EncodedString(), "screen": ["w": screen.w, "h": screen.h],
        ]
        if let paired { msg["paired"] = paired }
        if let hw { msg["hw"] = hw }
        return msg
    }
}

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

/// Runs `block` on the main actor and returns its result, from any thread (directly when already on main).
nonisolated func mainSync<T: Sendable>(_ block: @MainActor () -> T) -> T {
    if Thread.isMainThread { return MainActor.assumeIsolated(block) }
    return DispatchQueue.main.sync { MainActor.assumeIsolated(block) }
}
