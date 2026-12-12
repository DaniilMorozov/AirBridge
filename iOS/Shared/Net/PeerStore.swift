import Foundation
import Security

/// A paired peer as persisted in the Keychain.
nonisolated struct StoredPeer: Equatable, Sendable {
    let id: String
    var name: String
    var plat: String
    /// The device's hardware fingerprint (`hello.hw`): the same physical device under an older install shares it.
    var hw: String? = nil
}

/// Long-term peer keys (§3.3). Keychain generic passwords:
/// service `com.shazan.AirBridge.peers`, account = peer id, data = raw 32-byte K,
/// generic attribute = JSON `{"name":..,"plat":..}`, label = "AirBridge – <name>".
nonisolated final class PeerStore: @unchecked Sendable {
    static let shared = PeerStore()
    private static let service = "com.shazan.AirBridge.peers"

    private let lock = NSLock()
    private var peers: [String: StoredPeer] = [:]
    private var keys: [String: Data] = [:]
    private var loaded = false

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: PeerStore.service,
            kSecMatchLimit as String: kSecMatchLimitAll,
            kSecReturnAttributes as String: true,
        ]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let items = out as? [[String: Any]] else { return }
        for item in items {
            guard let id = item[kSecAttrAccount as String] as? String else { continue }
            var name = "Unknown", plat = ""
            if let g = item[kSecAttrGeneric as String] as? Data,
               let meta = try? JSONSerialization.jsonObject(with: g) as? [String: String] {
                name = meta["name"] ?? name
                plat = meta["plat"] ?? plat
            }
            var hw: String?
            if let g = item[kSecAttrGeneric as String] as? Data,
               let meta = try? JSONSerialization.jsonObject(with: g) as? [String: String] { hw = meta["hw"] }
            peers[id] = StoredPeer(id: id, name: name, plat: plat, hw: hw)
        }
    }

    func all() -> [StoredPeer] {
        lock.lock(); defer { lock.unlock() }
        loadIfNeeded()
        return peers.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func peer(_ id: String) -> StoredPeer? {
        lock.lock(); defer { lock.unlock() }
        loadIfNeeded()
        return peers[id]
    }

    func hasKey(_ id: String) -> Bool { peer(id) != nil }

    func key(_ id: String) -> Data? {
        lock.lock(); defer { lock.unlock() }
        loadIfNeeded()
        guard peers[id] != nil else { return nil }
        if let k = keys[id] { return k }
        var q = baseQuery(id)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let k = out as? Data else { return nil }
        keys[id] = k
        return k
    }

    func save(id: String, key: Data, name: String, plat: String, hw: String? = nil) {
        lock.lock(); defer { lock.unlock() }
        loadIfNeeded()
        SecItemDelete(baseQuery(id) as CFDictionary)
        var add = baseQuery(id)
        add[kSecValueData as String] = key
        add[kSecAttrGeneric as String] = meta(name: name, plat: plat, hw: hw)
        add[kSecAttrLabel as String] = "AirBridge – \(name)"
        // Readable after the first unlock, so a session woken in the background can still authenticate.
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(add as CFDictionary, nil)
        if status != errSecSuccess { NSLog("AirBridge: Keychain save failed (\(status))") }
        peers[id] = StoredPeer(id: id, name: name, plat: plat, hw: hw)
        keys[id] = key
    }

    func rename(id: String, name: String) {
        lock.lock(); defer { lock.unlock() }
        loadIfNeeded()
        guard var p = peers[id], p.name != name else { return }
        p.name = name
        peers[id] = p
        let attrs: [String: Any] = [
            kSecAttrGeneric as String: meta(name: name, plat: p.plat, hw: p.hw),
            kSecAttrLabel as String: "AirBridge – \(name)",
        ]
        SecItemUpdate(baseQuery(id) as CFDictionary, attrs as CFDictionary)
    }

    /// Remember the fingerprint of an already paired device (older entries have none).
    func setHw(id: String, hw: String) {
        lock.lock(); defer { lock.unlock() }
        loadIfNeeded()
        guard var p = peers[id], p.hw != hw else { return }
        p.hw = hw
        peers[id] = p
        SecItemUpdate(baseQuery(id) as CFDictionary, [kSecAttrGeneric as String: meta(name: p.name, plat: p.plat, hw: hw)] as CFDictionary)
    }

    func delete(_ id: String) {
        lock.lock(); defer { lock.unlock() }
        loadIfNeeded()
        SecItemDelete(baseQuery(id) as CFDictionary)
        peers[id] = nil
        keys[id] = nil
    }

    private func baseQuery(_ id: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: PeerStore.service,
         kSecAttrAccount as String: id]
    }

    private func meta(name: String, plat: String, hw: String?) -> Data {
        var m = ["name": name, "plat": plat]
        if let hw, !hw.isEmpty { m["hw"] = hw }
        return (try? JSONSerialization.data(withJSONObject: m)) ?? Data()
    }
}

nonisolated enum PairingDebug {
    /// Test hook: `AIRBRIDGE_DEBUG_AUTO_ACCEPT=1` confirms mode-`confirm` pairings without showing a prompt. Never set in
    /// normal use.
    static let autoAccept = ProcessInfo.processInfo.environment["AIRBRIDGE_DEBUG_AUTO_ACCEPT"] == "1"
}
