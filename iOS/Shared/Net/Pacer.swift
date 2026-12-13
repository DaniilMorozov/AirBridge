import Foundation

/// Whether a hand is at a pointer or keyboard between this device and another one right now (either way).
nonisolated enum InputActivity {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var at: TimeInterval = -10

    static func note(_ type: String?) {
        guard let type, type.hasPrefix("ptr_") || type == "key" || type.hasPrefix("ctl_enter") else { return }
        lock.lock(); at = ProcessInfo.processInfo.systemUptime; lock.unlock()
    }
    /// Within the last second and a half.
    static var busy: Bool { lock.lock(); defer { lock.unlock() }; return ProcessInfo.processInfo.systemUptime - at < 1.5 }
}

/// How much of a file may be on its way at once (docs/protocol.md §6.1 "Files give way"). Everything between two devices goes
/// through one connection, so a pointer move waits behind all file data sent before it. While a hand is controlling something
/// only a few milliseconds' worth is let out, worked out from the speed and the delay the acks show; otherwise enough for full
/// speed, but never seconds' worth. Pure; the same on Windows and Android.
nonisolated struct Pacer {
    /// Acks this often are asked for in `xfer_offer`.
    static let ackEvery: Int64 = 128 * 1024
    /// Smaller pieces while a hand is controlling: one piece is the least a pointer move can wait.
    static let smallChunk = 64 * 1024

    /// The receiver acks as often as asked; older ones only every MiB.
    var fine = false
    private var marks: [(end: Int64, at: TimeInterval)] = []
    private var base: TimeInterval = .infinity
    private var rates: [(at: TimeInterval, rate: Double)] = []
    private var from: (bytes: Int64, at: TimeInterval)?

    mutating func sent(_ total: Int64, at now: TimeInterval) { marks.append((total, now)) }

    mutating func acked(_ total: Int64, at now: TimeInterval) {
        var last: TimeInterval?
        while let m = marks.first, m.end <= total { last = m.at; marks.removeFirst() }
        if let last { base = min(base, max(0.001, now - last)) } // the way there and back with nothing waiting
        guard let f = from else { from = (total, now); return }
        guard now - f.at >= 0.25 else { return }
        rates.append((now, Double(total - f.bytes) / (now - f.at)))
        rates.removeAll { now - $0.at > 2 }
        from = (total, now)
    }

    /// The most that may be unacknowledged.
    func limit(busy: Bool) -> Int64 {
        let least: Int64 = fine ? 2 * Self.ackEvery : 5 << 19
        guard let best = rates.map(\.rate).max(), base.isFinite else { return busy ? max(least, 1 << 20) : 4 << 20 }
        // A hand there: the usual speed, not the best moment's, and next to nothing waiting.
        let usual = rates.reduce(0) { $0 + $1.rate } / Double(rates.count)
        return busy ? max(least, Int64(usual * (base + 0.008))) : max(4 << 20, Int64(best * (base + 0.15)))
    }
}
