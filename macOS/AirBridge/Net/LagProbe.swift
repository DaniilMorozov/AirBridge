import Foundation

#if DEBUG
/// Measures how long a small message takes to a device and back through AirBridge's own connection.
nonisolated final class LagProbe: @unchecked Sendable {
    static let shared = LagProbe()
    private let lock = NSLock()
    private var times: [Double] = []
    private static let mark: Int64 = 7_000_000_000_000_000

    func take(_ msg: [String: Any]) -> Bool {
        guard let ts = msg.int64("ts"), ts >= Self.mark else { return false }
        lock.lock(); times.append(ProcessInfo.processInfo.systemUptime * 1000 - Double(ts - Self.mark) / 1000); lock.unlock()
        return true
    }

    /// `hand`: as if somebody were moving the pointer meanwhile.
    func run(to id: String, secs: Double, hand: Bool, out: String) {
        lock.lock(); times = []; lock.unlock()
        DispatchQueue.global(qos: .userInteractive).async { [self] in
            let end = ProcessInfo.processInfo.systemUptime + secs
            while ProcessInfo.processInfo.systemUptime < end {
                if hand { InputActivity.note("ptr_move") }
                PeerBus.shared.send(to: id, ["t": "ping", "ts": Self.mark + Int64(ProcessInfo.processInfo.systemUptime * 1_000_000)])
                usleep(16_000)
            }
            sleep(3)
            lock.lock(); let t = times.sorted(); lock.unlock()
            let line = t.isEmpty ? "no answer" : String(format: "%d answers: median %.0f ms, 95%% %.0f ms, worst %.0f ms", t.count, t[t.count / 2], t[t.count * 95 / 100], t.last!)
            try? line.write(toFile: out, atomically: true, encoding: .utf8)
        }
    }
}
#endif
