import UIKit

/// Sends pointer, keyboard and action messages to one device (§8.1 direct mode: no `ctl_enter`). Moves and scrolls are
/// added up and leave at most once per display frame (§8.2 allows 120 a second). Main thread only.
@MainActor final class RemoteInput {
    let peerId: String
    let platform: String

    private var move = CGPoint.zero
    private var scroll = CGPoint.zero
    private var abs: CGPoint?
    private(set) var buttonDown = false
    private var link: CADisplayLink?
    private var glide = CGPoint.zero
    private let proxy = LinkProxy()

    init(peerId: String, platform: String) {
        self.peerId = peerId
        self.platform = platform
        proxy.tick = { [weak self] dt in self?.tick(dt) }
    }

    // MARK: Pointer

    func move(dx: CGFloat, dy: CGFloat) { move.x += dx; move.y += dy; wake() }

    /// Content motion (§8.2): positive dy moves the content up.
    func scroll(dx: CGFloat, dy: CGFloat) { scroll.x += dx; scroll.y += dy; wake() }

    /// Keeps scrolling after the fingers leave, slowing down the way iOS lists do. Points per second.
    func glide(_ v: CGPoint) {
        guard hypot(v.x, v.y) > 120 else { return }
        glide = v
        wake()
    }

    func stopGlide() { glide = .zero }

    func point(at p: CGPoint) { abs = CGPoint(x: min(1, max(0, p.x)), y: min(1, max(0, p.y))); wake() }

    func click(_ b: Int = 0, count: Int = 1) {
        flush()
        send(["t": "ptr_click", "b": b, "n": count])
    }

    /// Primary button down/up, always in pairs.
    func button(_ down: Bool) {
        guard down != buttonDown else { return }
        flush()
        buttonDown = down
        send(["t": "ptr_btn", "b": 0, "down": down])
    }

    func action(_ name: String) { flush(); send(["t": "action", "name": name]) }

    // MARK: Keys

    func key(_ hid: Int, down: Bool, mods: Int, rep: Bool = false, text: String? = nil) {
        flush()
        var m: [String: Any] = ["t": "key", "hid": hid, "down": down, "mods": mods]
        if rep { m["rep"] = true }
        if down, let text, !text.isEmpty, mods & (KeyTable.Mod.ctrl | KeyTable.Mod.gui) == 0 { m["text"] = text }
        send(m)
    }

    /// One whole key press with the modifiers around it, like a person's hand would do it.
    func press(_ hid: Int, mods: Int = 0, text: String? = nil) {
        let order: [(bit: Int, hid: Int)] = [(KeyTable.Mod.ctrl, 0xE0), (KeyTable.Mod.alt, 0xE2), (KeyTable.Mod.shift, 0xE1), (KeyTable.Mod.gui, 0xE3)]
        var held = 0
        for m in order where mods & m.bit != 0 { held |= m.bit; key(m.hid, down: true, mods: held) }
        key(hid, down: true, mods: mods, text: text)
        key(hid, down: false, mods: mods)
        for m in order.reversed() where mods & m.bit != 0 { held &= ~m.bit; key(m.hid, down: false, mods: held) }
    }

    /// Types what the iPhone's keyboard produced. Characters without a key (é, ह, emoji) go as text on a key that types
    /// nothing by itself on any target.
    func type(_ raw: String, mods: Int = 0) {
        for c in KeyTable.straighten(raw) {
            if let k = KeyTable.key(for: c) {
                press(k.hid, mods: mods | (k.shift ? KeyTable.Mod.shift : 0), text: c == "\n" || c == "\t" ? nil : String(c))
            } else if mods & (KeyTable.Mod.ctrl | KeyTable.Mod.gui) == 0 {
                press(KeyTable.space, text: String(c))
            }
        }
    }

    /// Nothing may stay held on the other device when this screen closes.
    func releaseAll() {
        move = .zero; scroll = .zero; abs = nil; glide = .zero
        if buttonDown { buttonDown = false; send(["t": "ptr_btn", "b": 0, "down": false]) }
        link?.invalidate(); link = nil
    }

    // MARK: Flushing

    private func wake() {
        guard link == nil else { return }
        let l = CADisplayLink(target: proxy, selector: #selector(LinkProxy.fire(_:)))
        l.add(to: .main, forMode: .common)
        link = l
        flush()
    }

    private func tick(_ dt: CFTimeInterval) {
        if glide != .zero {
            scroll.x += glide.x * dt; scroll.y += glide.y * dt
            let keep = pow(0.998, dt * 1000)
            glide = CGPoint(x: glide.x * keep, y: glide.y * keep)
            if hypot(glide.x, glide.y) < 12 { glide = .zero }
        }
        let idle = move == .zero && scroll == .zero && abs == nil && glide == .zero
        flush()
        if idle { link?.invalidate(); link = nil }
    }

    private func flush() {
        if let a = abs { abs = nil; send(["t": "ptr_abs", "x": r(a.x, 10000), "y": r(a.y, 10000)]) }
        if move != .zero { send(["t": "ptr_move", "dx": r(move.x, 100), "dy": r(move.y, 100)]); move = .zero }
        if scroll != .zero { send(["t": "ptr_scroll", "dx": r(scroll.x, 100), "dy": r(scroll.y, 100), "px": true]); scroll = .zero }
    }

    private func r(_ v: CGFloat, _ k: Double) -> Double { (Double(v) * k).rounded() / k }

    private func send(_ m: [String: Any]) { PeerManager.shared.send(to: peerId, m) }
}

@MainActor private final class LinkProxy: NSObject {
    var tick: ((CFTimeInterval) -> Void)?
    @objc func fire(_ l: CADisplayLink) { tick?(min(0.05, l.targetTimestamp - l.timestamp)) }
}
