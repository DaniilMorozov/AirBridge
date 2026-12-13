import Foundation

/// Target side (protocol.md §8.6 "Passing on"): which way each edge of this Mac leads while another device's pointer is on it.
/// The edge it came in by leads back where it came from; every other edge leads where this Mac's own arrangement says.
/// Pure, the same rules as on Windows.
nonisolated struct Doors: Sendable {
    enum Way: Equatable, Sendable {
        case none
        /// Back to the device whose mouse this is.
        case home(atOnce: Bool)
        /// On to another device. `atOnce`: it just came from there, no deliberate push needed.
        case pass(to: String, atOnce: Bool)
    }

    private var controller: String?
    private var doors: [ScreenEdge: String?] = [:]   // nil = the controller's own screen
    private(set) var entry: ScreenEdge = .left

    /// `from`: the device the pointer came from, when that isn't the controller itself. `again`: back on the same edge
    /// because the device beyond it couldn't be reached.
    mutating func entered(_ controller: String, _ edge: ScreenEdge, from: String?, again: Bool) {
        if controller != self.controller || (from == nil && !again) { doors.removeAll() }
        self.controller = controller
        entry = edge
        if !again { doors.updateValue(from, forKey: edge) }
    }

    /// `placed`: the device this Mac's arrangement has on that edge (connected ones only).
    /// `shared`: everyone on that edge; where another device shares it with the one the pointer came from, its part leads to it.
    func at(_ edge: ScreenEdge, placed: String?, shared: [String] = []) -> Way {
        guard let controller else { return .none }
        if let door = doors[edge], placed == nil || placed == (door ?? controller) || !shared.contains(door ?? controller) {
            if let to = door { return .pass(to: to, atOnce: edge == entry) }
            return .home(atOnce: edge == entry)
        }
        guard let placed else { return .none }
        return placed == controller ? .home(atOnce: false) : .pass(to: placed, atOnce: false)
    }
}
