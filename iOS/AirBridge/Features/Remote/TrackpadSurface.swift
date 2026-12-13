import SwiftUI
import UIKit

/// What a multi-finger swipe does on the device being driven (§8.5), the same as AirBridge on Android.
nonisolated enum RemoteGesture {
    enum Direction { case up, down, left, right }

    static func swipe(_ d: Direction, platform: String) -> String {
        if platform == "android" {
            switch d { case .up: return "recents"; case .down: return "notifications"; case .left, .right: return "last_app" }
        }
        switch d {
        case .up: return "mission_control"
        case .down: return "app_expose"
        case .right: return "desktop_left"
        case .left: return "desktop_right"
        }
    }

    static func pinch(apart: Bool, platform: String) -> String {
        platform == "android" ? (apart ? "home" : "app_drawer") : (apart ? "show_desktop" : "app_drawer")
    }
}

/// The trackpad: one finger moves and clicks, tap then hold (or press and hold) drags, two fingers scroll, right-click
/// and pinch, three or more swipe between desktops and apps.
struct TrackpadSurface: UIViewRepresentable {
    let input: RemoteInput
    var speed: Double
    var naturalScroll: Bool

    func makeUIView(context: Context) -> TrackpadView { TrackpadView(input: input) }
    func updateUIView(_ v: TrackpadView, context: Context) { v.speed = speed; v.natural = naturalScroll }
    static func dismantleUIView(_ v: TrackpadView, coordinator: ()) { v.cancelAll() }
}

final class TrackpadView: UIView {
    private let input: RemoteInput
    var speed = 2.2
    var natural = true

    private struct Finger { var start: CGPoint; var last: CGPoint }
    private enum Mode { case undecided, move, drag, scroll, zoom, multi, done }

    private var fingers: [ObjectIdentifier: Finger] = [:]
    private var mode = Mode.undecided
    private var most = 0
    private var began: TimeInterval = 0
    private var travel: CGFloat = 0
    private var startSpread: CGFloat = 0, lastSpread: CGFloat = 0
    private var lastTap: (at: TimeInterval, p: CGPoint, count: Int)?
    private var velocity = CGPoint.zero
    private var lastMoveAt: TimeInterval = 0
    private var hold: DispatchWorkItem?
    private let tapHaptic = UIImpactFeedbackGenerator(style: .light)
    private let holdHaptic = UIImpactFeedbackGenerator(style: .medium)

    init(input: RemoteInput) {
        self.input = input
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        isAccessibilityElement = true
        accessibilityLabel = tr("Trackpad")
        accessibilityTraits = .allowsDirectInteraction
    }

    required init?(coder: NSCoder) { fatalError() }

    private var centre: CGPoint {
        let n = CGFloat(max(1, fingers.count))
        let s = fingers.values.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.last.x, y: $0.y + $1.last.y) }
        return CGPoint(x: s.x / n, y: s.y / n)
    }

    private var spread: CGFloat {
        let c = centre
        guard fingers.count > 1 else { return 0 }
        return fingers.values.reduce(0) { $0 + hypot($1.last.x - c.x, $1.last.y - c.y) } / CGFloat(fingers.count)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        input.stopGlide()
        if fingers.isEmpty {
            mode = .undecided; most = 0; travel = 0; velocity = .zero
            began = event?.timestamp ?? 0
        }
        for t in touches { let p = t.location(in: self); fingers[ObjectIdentifier(t)] = Finger(start: p, last: p) }
        most = max(most, fingers.count)
        if fingers.count > 1 {
            hold?.cancel()
            // A second finger during a one-finger move turns into a scroll; a drag keeps going until it is let go.
            if mode == .move || mode == .undecided { mode = fingers.count > 2 ? .multi : .undecided }
            for k in fingers.keys { fingers[k]!.start = fingers[k]!.last }
            startSpread = spread; lastSpread = startSpread
        } else {
            scheduleHold(at: touches.first!.location(in: self), now: event?.timestamp ?? 0)
        }
    }

    /// Tap then touch again and move = drag; or press still for a moment.
    private func scheduleHold(at p: CGPoint, now: TimeInterval) {
        if let t = lastTap, now - t.at < 0.3, hypot(p.x - t.p.x, p.y - t.p.y) < 44 { return }
        let w = DispatchWorkItem { [weak self] in
            guard let self, self.mode == .undecided, self.fingers.count == 1, self.travel < 8 else { return }
            self.startDrag()
        }
        hold = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42, execute: w)
    }

    private func startDrag() { mode = .drag; holdHaptic.impactOccurred(); input.button(true) }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        let before = centre
        for t in touches { fingers[ObjectIdentifier(t)]?.last = t.location(in: self) }
        let d = CGPoint(x: centre.x - before.x, y: centre.y - before.y)
        travel += hypot(d.x, d.y)
        let now = event?.timestamp ?? 0

        switch fingers.count {
        case 1:
            if mode == .undecided, travel > 6, most == 1 {
                hold?.cancel()
                if let t = lastTap, began - t.at < 0.3 { lastTap = nil; startDrag() } else { mode = .move }
            }
            guard mode == .move || mode == .drag else { return }
            // Slow movements stay exact, quick flicks cross the screen.
            let pace = hypot(d.x, d.y)
            let gain = speed * (0.75 + min(1.4, Double(pace) / 9))
            input.move(dx: d.x * gain, dy: d.y * gain)
        case 2:
            let s = spread
            if mode == .undecided {
                if abs(s - startSpread) > 16, abs(s - startSpread) > travel * 0.8 { mode = .zoom; lastSpread = s }
                else if travel > 8 { mode = .scroll }
            }
            if mode == .scroll {
                let k: CGFloat = natural ? -1 : 1
                input.scroll(dx: d.x * k, dy: d.y * k)
                let dt = max(0.004, now - lastMoveAt)
                let v = CGPoint(x: d.x * k / dt, y: d.y * k / dt)
                velocity = CGPoint(x: velocity.x * 0.7 + v.x * 0.3, y: velocity.y * 0.7 + v.y * 0.3)
            } else if mode == .zoom, abs(s - lastSpread) > 14 {
                input.action(s > lastSpread ? "zoom_in" : "zoom_out")
                lastSpread = s
                tapHaptic.impactOccurred(intensity: 0.5)
            }
        default:
            if mode == .undecided { mode = .multi }
            guard mode == .multi else { return }
            multi()
        }
        lastMoveAt = now
    }

    private func multi() {
        let n = CGFloat(fingers.count)
        let s = fingers.values.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.last.x - $1.start.x, y: $0.y + $1.last.y - $1.start.y) }
        let m = CGPoint(x: s.x / n, y: s.y / n)
        let pinch = spread - startSpread
        if abs(pinch) > 34, abs(pinch) > hypot(m.x, m.y) {
            finishMulti(RemoteGesture.pinch(apart: pinch > 0, platform: input.platform))
        } else if max(abs(m.x), abs(m.y)) > 52 {
            let dir: RemoteGesture.Direction = abs(m.x) > abs(m.y) ? (m.x > 0 ? .right : .left) : (m.y > 0 ? .down : .up)
            finishMulti(RemoteGesture.swipe(dir, platform: input.platform))
        }
    }

    private func finishMulti(_ action: String) { mode = .done; holdHaptic.impactOccurred(); input.action(action) }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let now = event?.timestamp ?? 0
        let p = touches.first?.location(in: self) ?? .zero
        for t in touches { fingers[ObjectIdentifier(t)] = nil }
        guard fingers.isEmpty else { return }
        hold?.cancel()
        switch mode {
        case .drag: input.button(false)
        case .scroll: if now - lastMoveAt < 0.05 { input.glide(velocity) }
        case .undecided, .multi where travel < 8 && now - began < 0.35: tap(p, now)
        default: break
        }
        mode = .undecided
    }

    private func tap(_ p: CGPoint, _ now: TimeInterval) {
        guard now - began < 0.35 else { return }
        tapHaptic.impactOccurred()
        switch most {
        case 1:
            var n = 1
            if let t = lastTap, began - t.at < 0.3, hypot(p.x - t.p.x, p.y - t.p.y) < 44 { n = min(3, t.count + 1) }
            lastTap = (now, p, n)
            input.click(0, count: n)
        case 2: input.click(1)
        case 3: input.click(2)
        default: break
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { cancelAll() }

    func cancelAll() {
        hold?.cancel()
        fingers = [:]
        mode = .undecided
        input.button(false)
    }
}
