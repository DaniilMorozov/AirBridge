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

/// Runs `block` on the main actor and returns its result, from any thread (directly when already on main).
nonisolated func mainSync<T: Sendable>(_ block: @MainActor () -> T) -> T {
    if Thread.isMainThread { return MainActor.assumeIsolated(block) }
    return DispatchQueue.main.sync { MainActor.assumeIsolated(block) }
}
