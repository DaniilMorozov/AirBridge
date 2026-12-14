import UIKit
import Observation

/// Time in one app on one day, as another device reported it (§15).
nonisolated struct TimeApp: Codable, Hashable, Identifiable { var id: String; var name: String; var seconds: Int }
nonisolated struct TimeDay: Codable, Hashable { var day: String; var seconds: Int; var hours: [Int]; var apps: [TimeApp]; var unlocks: Int?; var notifs: Int? }
nonisolated struct TimeDevice: Codable, Hashable, Identifiable { var id: String; var name: String; var plat: String; var updated: Date; var days: [TimeDay] }

/// Your other devices' screen time. Kept on this iPhone only (30 days), and forgotten with the device. iOS never lets an
/// app read or pass on the iPhone's own Screen Time, so it isn't part of this.
@MainActor @Observable final class ScreenTimeStore {
    static let shared = ScreenTimeStore()

    private(set) var devices: [TimeDevice] = []
    private(set) var icons: [String: UIImage] = [:]

    private static var file: URL { URL.applicationSupportDirectory.appending(path: "screen-time.json") }
    private static var iconDir: URL { URL.applicationSupportDirectory.appending(path: "screen-time-icons", directoryHint: .isDirectory) }

    private init() {
        devices = (try? JSONDecoder().decode([TimeDevice].self, from: Data(contentsOf: Self.file))) ?? []
        for u in (try? FileManager.default.contentsOfDirectory(at: Self.iconDir, includingPropertiesForKeys: nil)) ?? [] {
            if let id = u.deletingPathExtension().lastPathComponent.removingPercentEncoding, let img = UIImage(contentsOfFile: u.path) { icons[id] = img }
        }
    }

    static func dayKey(_ d: Date = Date()) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// The page is open: ask everyone who can answer for fresh numbers.
    func request() {
        for p in PeerManager.shared.peers() where p.caps.contains("screentime_source") {
            PeerManager.shared.send(to: p.id, ["t": "screen_time_request"])
        }
    }

    func receive(_ peer: PeerInfo, _ t: String, _ m: [String: Any]) {
        if t == "screen_time_icon" {
            guard let id = m.str("id"), id.count <= 200, icons[id] == nil, let d = m.str("png").flatMap({ Data(base64Encoded: $0) }), d.count <= 96 * 1024,
                  let img = UIImage(data: d) else { return }
            icons[id] = img
            try? FileManager.default.createDirectory(at: Self.iconDir, withIntermediateDirectories: true)
            if let name = id.addingPercentEncoding(withAllowedCharacters: .urlUnreservedStrict) { try? d.write(to: Self.iconDir.appending(path: name + ".png")) }
            return
        }
        guard let raw = m["days"] as? [[String: Any]] else { return }
        let days = raw.suffix(31).compactMap(Self.parse)
        guard !days.isEmpty else { return }
        var all = Dictionary((devices.first { $0.id == peer.id }?.days ?? []).map { ($0.day, $0) }, uniquingKeysWith: { a, _ in a })
        for d in days { all[d.day] = d }
        let kept = Array(all.values.sorted { $0.day < $1.day }.suffix(30))
        devices.removeAll { $0.id == peer.id }
        devices.append(TimeDevice(id: peer.id, name: peer.name, plat: peer.platform, updated: Date(), days: kept))
        devices.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        save()
    }

    func forget(_ id: String) { devices.removeAll { $0.id == id }; save() }

    private func save() {
        try? FileManager.default.createDirectory(at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(devices).write(to: Self.file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private nonisolated static func parse(_ d: [String: Any]) -> TimeDay? {
        guard let day = d.str("day"), day.count == 10, let s = d.int("s") else { return nil }
        let hours = (d["hours"] as? [Any])?.compactMap { ($0 as? NSNumber)?.intValue } ?? []
        let apps = (d["apps"] as? [[String: Any]] ?? []).prefix(50).compactMap { a -> TimeApp? in
            guard let id = a.str("id"), !id.isEmpty, id.count <= 200, let s = a.int("s"), s > 0 else { return nil }
            return TimeApp(id: id, name: String((a.str("name") ?? id).prefix(80)), seconds: min(86_400, s))
        }
        return TimeDay(day: day, seconds: min(86_400, max(0, s)), hours: hours.count == 24 ? hours.map { min(3600, max(0, $0)) } : [],
                       apps: apps, unlocks: d.int("unlocks"), notifs: d.int("notifs"))
    }

    // MARK: What the page shows. `device` nil = all of them.

    func days(_ device: String?) -> [TimeDevice] { device.map { id in devices.filter { $0.id == id } } ?? devices }

    func total(_ device: String?, day: String) -> Int { days(device).reduce(0) { $0 + ($1.days.first { $0.day == day }?.seconds ?? 0) } }

    func hours(_ device: String?, day: String) -> [Int] {
        var out = [Int](repeating: 0, count: 24)
        for d in days(device) { for (i, v) in (d.days.first { $0.day == day }?.hours ?? []).enumerated() where i < 24 { out[i] += v } }
        return out
    }

    func apps(_ device: String?, day: String) -> [TimeApp] {
        var by: [String: TimeApp] = [:]
        for d in days(device) { for a in d.days.first(where: { $0.day == day })?.apps ?? [] { by[a.id, default: TimeApp(id: a.id, name: a.name, seconds: 0)].seconds += a.seconds } }
        return by.values.sorted { $0.seconds != $1.seconds ? $0.seconds > $1.seconds : $0.name < $1.name }
    }

    nonisolated static func text(_ s: Int) -> String {
        let h = s / 3600, m = (s % 3600) / 60
        return h == 0 ? tr("{0}m", m) : (m == 0 ? tr("{0}h", h) : tr("{0}h {1}m", h, m))
    }
}
