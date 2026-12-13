import Foundation

/// Thread-safe view of who controls whom, shared by the controller (event-tap thread) and the injector (its own
/// queue) so they can refuse control loops (protocol.md §8.6): this Mac never controls a peer that is controlling
/// it; when a person takes the mouse on either side, the last hand wins.
nonisolated final class ControlGate: @unchecked Sendable {
    static let shared = ControlGate()

    private let lock = NSLock()
    private var _controlling: String?
    private var _acked = false
    private var _controlledBy: String?
    private var _mirrorFocus: String?

    /// Peer whose cursor/keyboard the Mac's own mouse and keyboard currently drive (set by `Controller`).
    var controlling: String? {
        get { lock.lock(); defer { lock.unlock() }; return _controlling }
        set { lock.lock(); _controlling = newValue; _acked = false; lock.unlock() }
    }

    /// The target we drive answered: its cursor is up.
    func acked() { lock.lock(); _acked = true; lock.unlock() }

    /// A `ctl_enter` from the peer this Mac is driving: someone took the mouse over there and pushed back, so it is let in.
    /// Only when both crossed at the same moment does one give way: the one with the higher id keeps its own crossing.
    func refusesEnter(from peer: String, me: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return _controlling == peer && !_acked && me > peer
    }

    /// Phone whose mirror window has keyboard focus (set by the mirror window). While it is set, that window is
    /// the phone's controller and pushing through a screen edge never captures the cursor for the same phone.
    var mirrorFocus: String? {
        get { lock.lock(); defer { lock.unlock() }; return _mirrorFocus }
        set { lock.lock(); _mirrorFocus = newValue; lock.unlock() }
    }

    /// Peer that currently holds the Mac's control lease (set by `Injector`).
    var controlledBy: String? {
        get { lock.lock(); defer { lock.unlock() }; return _controlledBy }
        set { lock.lock(); _controlledBy = newValue; lock.unlock() }
    }
}
