import AVFoundation
import SwiftUI
import UIKit

/// The other device's screen, touched directly. Tap = click there, press and hold = drag, two-finger tap = right-click,
/// two fingers = scroll, pinch = zoom the picture; a zoomed picture moves with one finger. On a phone's screen one
/// finger is the finger: every drag is a real stroke.
struct ScreenSurface: UIViewRepresentable {
    let session: ScreenSession
    let input: RemoteInput
    var naturalScroll: Bool
    var canControl: Bool

    func makeUIView(context: Context) -> ScreenTouchView { ScreenTouchView(session: session, input: input) }
    func updateUIView(_ v: ScreenTouchView, context: Context) {
        v.natural = naturalScroll
        v.canControl = canControl
        v.display = session.display
    }
}

final class ScreenTouchView: UIView, UIGestureRecognizerDelegate {
    private let session: ScreenSession
    private let input: RemoteInput
    private let picture = UIView()
    var natural = true
    var canControl = true
    var display = CGSize(width: 16, height: 10) { didSet { if display != oldValue { zoom = 1; offset = .zero; setNeedsLayout() } } }

    private var zoom: CGFloat = 1
    private var offset = CGPoint.zero
    private var pinchStart: CGFloat = 1
    private var lastTap: (at: TimeInterval, p: CGPoint, n: Int)?
    private let haptic = UIImpactFeedbackGenerator(style: .light)
    private var isPhone: Bool { input.platform == "android" }

    init(session: ScreenSession, input: RemoteInput) {
        self.session = session
        self.input = input
        super.init(frame: .zero)
        clipsToBounds = true
        backgroundColor = .black
        isMultipleTouchEnabled = true
        addSubview(picture)
        picture.layer.addSublayer(session.layer)

        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
        let two = UITapGestureRecognizer(target: self, action: #selector(twoTapped(_:)))
        two.numberOfTouchesRequired = 2
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(held(_:)))
        hold.minimumPressDuration = 0.35
        let pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:)))
        pan.maximumNumberOfTouches = 1
        let scroll = UIPanGestureRecognizer(target: self, action: #selector(scrolled(_:)))
        scroll.minimumNumberOfTouches = 2
        scroll.maximumNumberOfTouches = 2
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched(_:)))
        for g in [tap, two, hold, pan, scroll, pinch] { g.delegate = self; addGestureRecognizer(g) }
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Scrolling and zooming may start together; the pinch only counts once it clearly is one.
    func gestureRecognizer(_ a: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith b: UIGestureRecognizer) -> Bool {
        (a is UIPinchGestureRecognizer && b is UIPanGestureRecognizer) || (b is UIPinchGestureRecognizer && a is UIPanGestureRecognizer)
    }

    private var fitted: CGRect {
        guard bounds.width > 0, bounds.height > 0, display.width > 0, display.height > 0 else { return bounds }
        let k = min(bounds.width / display.width, bounds.height / display.height) * zoom
        let s = CGSize(width: display.width * k, height: display.height * k)
        return CGRect(x: bounds.midX - s.width / 2 + offset.x, y: bounds.midY - s.height / 2 + offset.y, width: s.width, height: s.height)
    }

    /// Never drag the picture away from its edges.
    private func clamp() {
        let f = fitted
        let mx = max(0, (f.width - bounds.width) / 2), my = max(0, (f.height - bounds.height) / 2)
        offset = CGPoint(x: min(mx, max(-mx, offset.x)), y: min(my, max(-my, offset.y)))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        clamp()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        picture.frame = fitted
        session.layer.frame = picture.bounds
        CATransaction.commit()
    }

    private func rel(_ p: CGPoint) -> CGPoint? {
        let f = fitted
        guard f.contains(p), f.width > 0 else { return nil }
        return CGPoint(x: (p.x - f.minX) / f.width, y: (p.y - f.minY) / f.height)
    }

    private func relClamped(_ p: CGPoint) -> CGPoint {
        let f = fitted
        return CGPoint(x: (p.x - f.minX) / max(1, f.width), y: (p.y - f.minY) / max(1, f.height))
    }

    @objc private func tapped(_ g: UITapGestureRecognizer) {
        let p = g.location(in: self)
        guard canControl, let r = rel(p) else { return }
        let now = CACurrentMediaTime()
        var n = 1
        if let t = lastTap, now - t.at < 0.35, hypot(p.x - t.p.x, p.y - t.p.y) < 30 { n = min(3, t.n + 1) }
        lastTap = (now, p, n)
        haptic.impactOccurred()
        input.point(at: r)
        if isPhone { input.button(true); input.button(false) } else { input.click(0, count: n) }
    }

    @objc private func twoTapped(_ g: UITapGestureRecognizer) {
        guard canControl, let r = rel(g.location(in: self)) else { return }
        haptic.impactOccurred()
        if isPhone { input.action("back"); return }
        input.point(at: r)
        input.click(1)
    }

    @objc private func held(_ g: UILongPressGestureRecognizer) {
        guard canControl else { return }
        stroke(g.state, g.location(in: self), buzz: true)
    }

    private func stroke(_ s: UIGestureRecognizer.State, _ p: CGPoint, buzz: Bool) {
        switch s {
        case .began:
            guard let r = rel(p) else { return }
            if buzz { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
            input.point(at: r)
            input.button(true)
        case .changed: if input.buttonDown { input.point(at: relClamped(p)) }
        case .ended, .cancelled, .failed: if input.buttonDown { input.point(at: relClamped(p)); input.button(false) }
        default: break
        }
    }

    @objc private func panned(_ g: UIPanGestureRecognizer) {
        if zoom > 1.01 {
            let d = g.translation(in: self)
            g.setTranslation(.zero, in: self)
            offset.x += d.x; offset.y += d.y
            setNeedsLayout()
        } else if canControl, isPhone {
            // Start the stroke where the finger first went down, not where the pan was recognised.
            var p = g.location(in: self)
            if g.state == .began { let t = g.translation(in: self); p.x -= t.x; p.y -= t.y }
            stroke(g.state, p, buzz: false)
        } else { scrolled(g) }
    }

    @objc private func scrolled(_ g: UIPanGestureRecognizer) {
        guard canControl else { return }
        if g.state == .began, let r = rel(g.location(in: self)) { input.stopGlide(); input.point(at: r) }
        let d = g.translation(in: self)
        g.setTranslation(.zero, in: self)
        // One point here is this many of the other screen's points, so the content follows the fingers.
        let k = (natural ? -1 : 1) * display.width / max(1, fitted.width) / (isPhone ? 1.6 : 2) / 1.5
        input.scroll(dx: d.x * k, dy: d.y * k)
        if g.state == .ended { let v = g.velocity(in: self); input.glide(CGPoint(x: v.x * k, y: v.y * k)) }
    }

    @objc private func pinched(_ g: UIPinchGestureRecognizer) {
        switch g.state {
        case .began: pinchStart = zoom
        case .changed:
            let next = min(6, max(1, pinchStart * g.scale))
            guard abs(g.scale - 1) > 0.06 || zoom != pinchStart else { return }
            // Keep the point under the fingers where it is.
            let c = g.location(in: self), k = next / zoom
            offset = CGPoint(x: (c.x - bounds.midX) * (1 - k) + offset.x * k, y: (c.y - bounds.midY) * (1 - k) + offset.y * k)
            zoom = next
            setNeedsLayout()
        default: break
        }
    }
}
