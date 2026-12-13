import Foundation

/// The little that the widgets, the keyboard and the screen broadcast need to know from the app. The app writes it, they
/// read it, through the Keychain group they all share (encrypted, on this iPhone only).
nonisolated struct Glance: Codable, Equatable {
    struct Device: Codable, Equatable, Hashable, Identifiable {
        var id: String
        var name: String
        var plat: String
        var connected: Bool
        var pct: Int?
        var charging = false
    }

    struct Clip: Codable, Equatable, Hashable { var text: String; var from: String; var at: Date }

    var name = "iPhone"
    var devices: [Device] = []
    var pct: Int?
    var charging = false
    /// The last few texts other devices copied, newest first.
    var clips: [Clip] = []
    var updated = Date.distantPast

    private static let service = "com.shazan.AirBridge.glance"
    static let maxClips = 8
    static let maxClipLength = 4000

    static func load() -> Glance {
        SharedKeychain.data(service: service, account: "glance").flatMap { try? JSONDecoder().decode(Glance.self, from: $0) } ?? Glance()
    }

    func save() { if let d = try? JSONEncoder().encode(self) { SharedKeychain.set(d, service: Self.service, account: "glance") } }

    mutating func add(_ text: String, from: String) {
        let t = String(text.prefix(Self.maxClipLength))
        clips.removeAll { $0.text == t }
        clips.insert(Clip(text: t, from: from, at: Date()), at: 0)
        if clips.count > Self.maxClips { clips.removeLast(clips.count - Self.maxClips) }
    }

    // MARK: Who owns the connection. A device keeps one session per iPhone, so the app and its extensions take turns.

    /// The app is on the screen right now (it refreshes this while it is).
    static var appIsActive: Bool {
        get { Double(SharedKeychain.string(service: service, account: "app-active") ?? "").map { Date().timeIntervalSince1970 - $0 < 20 } ?? false }
        set {
            if newValue { SharedKeychain.set(Data(String(Date().timeIntervalSince1970).utf8), service: service, account: "app-active") }
            else { SharedKeychain.delete(service: service, account: "app-active") }
        }
    }

    /// The device the next screen broadcast goes to.
    static var broadcastTarget: String? {
        get { SharedKeychain.string(service: service, account: "broadcast-target") }
        set {
            if let newValue { SharedKeychain.set(Data(newValue.utf8), service: service, account: "broadcast-target") }
            else { SharedKeychain.delete(service: service, account: "broadcast-target") }
        }
    }
}
