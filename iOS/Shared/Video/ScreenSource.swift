import Foundation
import ImageIO
import VideoToolbox

/// This iPhone's screen on a computer (§8.7, this iPhone as `mirror_source`): connects to the chosen computer, offers
/// the screen (`mirror_offer`) and streams the frames it is given. View only: iOS lets nothing inject touches.
nonisolated final class ScreenSource: @unchecked Sendable {
    private let q = DispatchQueue(label: "com.shazan.airbridge.broadcast", qos: .userInteractive)
    private var target: String?
    private var streaming = false
    private var started = Date()
    private var encoder: MirrorEncoder?
    private var size = CGSize.zero          // the frame as shown (after rotation)
    private var out = (w: 0, h: 0)
    private var maxSide = 1920
    private var fps = 60, bitrate = 8_000_000, maxBitrate = 8_000_000
    private var pool: CVPixelBufferPool?
    private var transfer: VTPixelTransferSession?
    private var rotation: VTPixelRotationSession?
    private var orientation: CGImagePropertyOrientation = .up
    private var sent: [(pts: UInt64, at: Double)] = []
    private var lastAck = 0.0, lastPts: UInt64 = 0, lastFrameAt = 0.0, lastChange = 0.0, lag = 0.0
    private var last: CVPixelBuffer?
    private var timer: DispatchSourceTimer?

    #if DEBUG
    /// Test hook: every encoded frame as it goes out.
    nonisolated(unsafe) static var tap: ((MirrorEncoder.Output) -> Void)?
    #endif
    /// Frames the computer may leave unacknowledged before new ones are skipped.
    #if targetEnvironment(simulator)
    private static let maxUnacked = 60 // its encoder holds many frames back; a real one returns each at once
    #else
    private static let maxUnacked = 8
    #endif
    /// The stream can't go on; the text is for the user.
    private let onFail: (String) -> Void

    init(onFail: @escaping (String) -> Void) { self.onFail = onFail }

    func start(to id: String) {
        target = id
        Proto.caps = ["mirror_source"]
        SessionHooks.peers = { [weak self] list in self?.q.async { self?.peers(list) } }
        SessionHooks.message = { [weak self] p, t, m in
            let box = m as NSDictionary
            nonisolated(unsafe) let b = box
            self?.q.async { if p.id == self?.target { self?.receive(t, b as? [String: Any] ?? [:]) } }
        }
        PeerManager.shared.start(autoConnect: false)
        PeerManager.shared.connect(peerId: id)
        q.async { self.startTimer() }
    }

    private func fail(_ why: String) { onFail(why) }

    private func peers(_ list: [PeerInfo]) {
        guard let target else { return }
        if list.contains(where: { $0.id == target }) { PeerManager.shared.send(to: target, ["t": "mirror_offer"]) }
        else if streaming { streaming = false; encoder?.invalidate(); encoder = nil }
    }

    func finish() {
        q.sync {
            timer?.cancel(); timer = nil
            if let target { PeerManager.shared.send(to: target, ["t": "mirror_stop", "reason": "user"]) }
            encoder?.invalidate(); encoder = nil
            streaming = false
        }
    }

    // MARK: Messages (q)

    private func receive(_ t: String, _ m: [String: Any]) {
        #if DEBUG
        if t != "mirror_ack" { setvbuf(stdout, nil, _IOLBF, 0); print("AirBridge source: \(t)") }
        #endif
        switch t {
        case "mirror_start":
            maxSide = min(1920, max(320, max(m.int("maxW") ?? 1920, m.int("maxH") ?? 1920)))
            fps = min(60, max(10, m.int("fps") ?? 60))
            maxBitrate = min(16_000_000, max(600_000, m.int("bitrate") ?? 8_000_000))
            bitrate = maxBitrate
            encoder?.invalidate(); encoder = nil
            sent = []; lastAck = CACurrentMediaTimeCompat(); lag = 0
            streaming = true
            size = .zero // the next frame announces itself
            if let last { submit(last) }
        case "mirror_key": encoder?.requestKeyframe()
        case "mirror_ack":
            guard let p = m.int64("pts") else { return }
            let now = CACurrentMediaTimeCompat(), pts = UInt64(bitPattern: p)
            lastAck = now
            if let hit = sent.last(where: { $0.pts <= pts }) { lag = (now - hit.at) * 1000 }
            sent.removeAll { $0.pts <= pts }
            if lag > 150 { rate(0.75) }
        case "mirror_stop":
            streaming = false
            fail(tr("The computer closed the window."))
        default: break
        }
    }

    private func rate(_ k: Double) {
        let now = CACurrentMediaTimeCompat()
        guard now - lastChange > 0.5 else { return }
        lastChange = now
        bitrate = min(maxBitrate, max(600_000, Int(Double(bitrate) * k)))
        encoder?.setBitrate(bitrate)
    }

    private func startTimer() {
        let t = DispatchSource.makeTimerSource(queue: q)
        t.schedule(deadline: .now() + 0.1, repeating: 0.1)
        t.setEventHandler { [weak self] in
            guard let self else { return }
            let now = CACurrentMediaTimeCompat()
            guard self.streaming else {
                if Date().timeIntervalSince(self.started) > 15 { self.fail(tr("The computer didn't answer. Check that AirBridge is open and up to date there.")) }
                return
            }
            self.started = Date()
            if now - self.lastAck > 4 { self.streaming = false; return }
            if self.lag < 100, self.bitrate < self.maxBitrate, now - self.lastChange > 2 { self.rate(1.2) }
            // ReplayKit sends nothing while the screen is still; the last frame again keeps the picture sharp and acked.
            if now - self.lastFrameAt > 0.1, let l = self.last { self.submit(l) }
        }
        t.resume()
        timer = t
    }

    // MARK: Frames

    /// A new screen frame. Waits for its turn: that holds the capture back instead of piling frames up (a broadcast
    /// extension may use 50 MB in all).
    func frame(_ pb: CVPixelBuffer, _ o: CGImagePropertyOrientation) {
        q.sync { autoreleasepool { self.orientation = o; self.last = pb; self.submit(pb) } }
    }

    private func submit(_ pb: CVPixelBuffer) {
        guard streaming, let target, sent.count < Self.maxUnacked else { return }
        let sideways = orientation == .left || orientation == .right || orientation == .leftMirrored || orientation == .rightMirrored
        let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb)
        let shown = sideways ? CGSize(width: h, height: w) : CGSize(width: w, height: h)
        if shown != size || encoder == nil {
            size = shown
            let k = min(1, Double(maxSide) / Double(max(shown.width, shown.height)))
            out = (max(2, Int(shown.width * k) & ~1), max(2, Int(shown.height * k) & ~1))
            encoder?.invalidate()
            encoder = MirrorEncoder.make(preferring: [.h264], width: out.w, height: out.h, fps: fps, bitrate: bitrate) { [weak self] o in self?.q.async { self?.emit(o) } }
            guard encoder != nil else { fail(tr("This iPhone couldn't encode its screen.")); return }
            pool = nil
            CVPixelBufferPoolCreate(nil, [kCVPixelBufferPoolMinimumBufferCountKey: 3] as CFDictionary,
                                    [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelBufferWidthKey: out.w,
                                     kCVPixelBufferHeightKey: out.h, kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary, &pool)
            sent = []
            PeerManager.shared.send(to: target, ["t": "mirror_info", "codec": "h264", "w": out.w, "h": out.h, "fps": fps,
                                                 "display": ["w": Int(shown.width), "h": Int(shown.height)]])
            PeerManager.shared.send(to: target, ["t": "mirror_state", "control": false, "typing": false, "locked": false])
        }
        guard let pool, let encoder else { return }
        var dst: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &dst) == kCVReturnSuccess, let dst, draw(pb, into: dst, sideways: sideways) else {
            #if DEBUG
            print("AirBridge source: couldn't scale the frame")
            #endif
            return
        }
        let now = CACurrentMediaTimeCompat()
        var pts = UInt64(now * 1_000_000)
        if pts <= lastPts { pts = lastPts + 1 }
        lastPts = pts
        lastFrameAt = now
        sent.append((pts, now))
        encoder.encode(dst, ptsUs: pts)
    }

    /// Scales (and turns, when the iPhone is held sideways) in hardware.
    private func draw(_ src: CVPixelBuffer, into dst: CVPixelBuffer, sideways: Bool) -> Bool {
        if orientation == .up {
            if transfer == nil { VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &transfer) }
            guard let transfer else { return false }
            return VTPixelTransferSessionTransferImage(transfer, from: src, to: dst) == noErr
        }
        if rotation == nil { VTPixelRotationSessionCreate(nil, &rotation) }
        guard let rotation else { return false }
        let turn: CFString = orientation == .left || orientation == .leftMirrored ? kVTRotation_CCW90 : sideways ? kVTRotation_CW90 : kVTRotation_180
        VTSessionSetProperty(rotation, key: kVTPixelRotationPropertyKey_Rotation, value: turn)
        return VTPixelRotationSessionRotateImage(rotation, src, dst) == noErr
    }

    private func emit(_ o: MirrorEncoder.Output) {
        guard streaming, let target else { return }
        if o.annexB.isEmpty { sent.removeAll { $0.pts == o.ptsUs }; return }
        var f = Data(capacity: 10 + o.annexB.count)
        f.append(Proto.videoKind)
        withUnsafeBytes(of: o.ptsUs.bigEndian) { f.append(contentsOf: $0) }
        f.append((o.keyframe ? 1 : 0) | (o.hasParameterSets ? 2 : 0))
        f.append(o.annexB)
        guard f.count <= Proto.maxBinaryFrame else { sent.removeAll { $0.pts == o.ptsUs }; encoder?.requestKeyframe(); rate(0.5); return }
        #if DEBUG
        print("AirBridge source: frame \(o.annexB.count) key \(o.keyframe)")
        Self.tap?(o)
        #endif
        PeerManager.shared.sendBinary(to: target, f)
    }
}
