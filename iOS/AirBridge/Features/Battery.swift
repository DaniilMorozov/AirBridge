import UIKit

/// Tells devices that list batteries (`battery_sink`) how full this iPhone is (`dev_battery`, §14): once when a device
/// connects and whenever the percentage or charging changes. iOS reports battery changes only while the app runs.
nonisolated final class BatterySharer: @unchecked Sendable {
    static let shared = BatterySharer()

    private let queue = DispatchQueue(label: "com.shazan.airbridge.battery-share")
    private var sentTo: Set<String> = []
    private var last: Level?

    struct Level: Equatable, Sendable { let pct: Int; let charging: Bool }

    @MainActor func start() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        for name in [UIDevice.batteryLevelDidChangeNotification, UIDevice.batteryStateDidChangeNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                BatterySharer.shared.changed()
            }
        }
    }

    /// The battery now, or nil where there is none to report (the simulator says "unknown").
    static func read() -> Level? {
        mainSync {
            let d = UIDevice.current
            guard d.batteryState != .unknown, d.batteryLevel >= 0 else { return nil }
            let charging = d.batteryState == .charging || d.batteryState == .full
            return Level(pct: min(100, max(0, Int((d.batteryLevel * 100).rounded()))), charging: charging)
        }
    }

    static func message(_ l: Level) -> [String: Any] { ["t": "dev_battery", "pct": l.pct, "charging": l.charging] }

    func peersChanged(_ peers: [PeerInfo]) {
        queue.async { [self] in
            let sinks = peers.filter { $0.caps.contains("battery_sink") }
            sentTo = sentTo.intersection(sinks.map(\.id))
            guard let level = Self.read() else { return }
            last = level
            for p in sinks where !sentTo.contains(p.id) {
                if PeerManager.shared.send(to: p.id, Self.message(level)) { sentTo.insert(p.id) }
            }
        }
    }

    private func changed() {
        queue.async { [self] in
            guard let level = Self.read(), level != last else { return }
            last = level
            for p in PeerManager.shared.peers() where p.caps.contains("battery_sink") {
                _ = PeerManager.shared.send(to: p.id, Self.message(level))
            }
        }
    }
}

/// Other devices' batteries (§14), shown next to them while they are connected.
nonisolated enum DeviceBatteries {
    static func receive(from peerId: String, _ msg: [String: Any]) {
        guard let pct = msg.int("pct"), (0...100).contains(pct) else { return }
        let charging = msg.bool("charging") ?? false
        onMain { AppModel.shared.batteries[peerId] = BatteryLevel(pct: pct, charging: charging); Surfaces.update() }
    }
}

struct BatteryLevel: Equatable, Sendable {
    let pct: Int
    let charging: Bool

    var symbol: String {
        if charging { return "battery.100percent.bolt" }
        switch pct {
        case 88...: return "battery.100percent"
        case 63..<88: return "battery.75percent"
        case 38..<63: return "battery.50percent"
        case 13..<38: return "battery.25percent"
        default: return "battery.0percent"
        }
    }
}
