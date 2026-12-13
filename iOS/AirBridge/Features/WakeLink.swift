import CoreBluetooth
import CryptoKit
import UIKit

/// Staying reachable while AirBridge is closed (docs/protocol.md §17). iOS suspends the app soon after it leaves the
/// screen. A Bluetooth subscription survives that: when a paired computer has something waiting, its one-byte signal
/// makes iOS run AirBridge for a few seconds, which connects over Wi-Fi, collects it and goes back to sleep.
@MainActor final class WakeLink: NSObject {
    static let shared = WakeLink()

    static let key = "WakeLinkOn"
    static var on: Bool { UserDefaults.standard.bool(forKey: key) }

    nonisolated private static let service = CBUUID(string: "A17B0017-6E0B-4B52-9C1E-5D2A61B0E001")
    nonisolated private static let hostChar = CBUUID(string: "A17B0017-6E0B-4B52-9C1E-5D2A61B0E002")
    nonisolated private static let phoneChar = CBUUID(string: "A17B0017-6E0B-4B52-9C1E-5D2A61B0E003")
    nonisolated private static let wakeChar = CBUUID(string: "A17B0017-6E0B-4B52-9C1E-5D2A61B0E004")

    nonisolated static func tag(_ id: String) -> Data { Data(SHA256.hash(data: Data("airbridge-wake|\(id)".utf8)).prefix(16)) }

    private var central: CBCentralManager?
    /// Computers found so far, kept so iOS keeps connecting to them whenever they come near.
    private var hosts: [UUID: CBPeripheral] = [:]
    /// Not a paired device of ours: left alone until AirBridge starts again.
    private var strangers: Set<UUID> = []

    /// At every launch (iOS may have started AirBridge just for this), and when the switch changes.
    func refresh() {
        if Self.on, central == nil {
            central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionRestoreIdentifierKey: "com.shazan.AirBridge.wake",
                                                                              CBCentralManagerOptionShowPowerAlertKey: false])
        } else if !Self.on, let c = central {
            c.stopScan()
            for p in hosts.values { c.cancelPeripheralConnection(p) }
            hosts = [:]; central = nil
        }
    }

    private func look() {
        guard let c = central, c.state == .poweredOn else { return }
        for p in hosts.values where p.state == .disconnected { c.connect(p) }
        // iOS keeps this scan going in the background because it names one service.
        if !c.isScanning { c.scanForPeripherals(withServices: [Self.service]) }
    }

    private func woken() { Background.wake() }
}

extension WakeLink: @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    func centralManager(_ c: CBCentralManager, willRestoreState dict: [String: Any]) {
        for p in dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? [] { hosts[p.identifier] = p; p.delegate = self }
    }

    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        guard c.state == .poweredOn else { return }
        for p in hosts.values where p.state == .connected { p.discoverServices([Self.service]) }
        look()
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) {
        guard hosts[p.identifier] == nil, !strangers.contains(p.identifier) else { return }
        hosts[p.identifier] = p
        p.delegate = self
        c.connect(p)
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) { p.discoverServices([Self.service]) }

    /// Out of range: a pending connection has no time limit, so iOS takes it up again when the computer is back.
    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) { if hosts[p.identifier] != nil { c.connect(p) } }
    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) { hosts[p.identifier] = nil }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard let s = p.services?.first(where: { $0.uuid == Self.service }) else { return }
        p.discoverCharacteristics([Self.hostChar, Self.phoneChar, Self.wakeChar], for: s)
    }

    /// The computer restarted AirBridge: its service is a new one.
    func peripheral(_ p: CBPeripheral, didModifyServices invalidated: [CBService]) { p.discoverServices([Self.service]) }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        if let h = s.characteristics?.first(where: { $0.uuid == Self.hostChar }) { p.readValue(for: h) }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        switch ch.uuid {
        case Self.hostChar:
            guard let v = ch.value, PeerStore.shared.all().contains(where: { Self.tag($0.id) == v }) else {
                strangers.insert(p.identifier)
                hosts[p.identifier] = nil
                central?.cancelPeripheralConnection(p)
                return
            }
            // Say who we are first, then listen: the computer may have something waiting already.
            if let me = ch.service?.characteristics?.first(where: { $0.uuid == Self.phoneChar }) { p.writeValue(Self.tag(Identity.id), for: me, type: .withResponse) }
        case Self.wakeChar: woken()
        default: break
        }
    }

    func peripheral(_ p: CBPeripheral, didWriteValueFor ch: CBCharacteristic, error: Error?) {
        if let w = ch.service?.characteristics?.first(where: { $0.uuid == Self.wakeChar }), !w.isNotifying { p.setNotifyValue(true, for: w) }
    }
}
