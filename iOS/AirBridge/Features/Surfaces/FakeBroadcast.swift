#if DEBUG
import CoreGraphics
import CoreImage
import CoreText
import CoreVideo
import Foundation
import ImageIO

/// Test hook: `-AirBridgeFakeBroadcast <up|left>` streams drawn frames to the first paired computer instead of starting
/// the app, the way the broadcast extension streams the screen (the simulator has no screen broadcast).
enum FakeBroadcast {
    private static var source: ScreenSource?
    private static var timer: DispatchSourceTimer?

    static func runIfAsked() -> Bool {
        guard let mode = UserDefaults.standard.string(forKey: "AirBridgeFakeBroadcast"),
              let p = PeerStore.shared.all().first(where: { $0.plat != "android" }) else { return false }
        let s = ScreenSource { NSLog("AirBridge fake broadcast ended: \($0)") }
        source = s
        // What the other side will see: the sent frames, decoded again, the 60th saved as a picture.
        nonisolated(unsafe) var seen = 0
        let dec = MirrorDecoder(codec: .h264) { image, _ in
            seen += 1
            guard seen == 60 else { return }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("sent-\(mode).png")
            try? CIContext().writePNGRepresentation(of: CIImage(cvPixelBuffer: image), to: url, format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
            NSLog("AirBridge fake broadcast saved \(url.path)")
        }
        nonisolated(unsafe) let d = dec
        ScreenSource.tap = { _ = d.decode($0.annexB, ptsUs: $0.ptsUs, keyframe: $0.keyframe) }
        s.start(to: p.id)
        let t = DispatchSource.makeTimerSource(queue: .global(qos: .userInitiated))
        t.schedule(deadline: .now(), repeating: 1.0 / 30)
        nonisolated(unsafe) var n = 0
        t.setEventHandler { n += 1; if let f = draw(n) { s.frame(f, mode == "left" ? .left : .up) } }
        t.resume()
        timer = t
        return true
    }

    /// A portrait screen with a corner marked, so a turned picture shows.
    nonisolated private static func draw(_ n: Int) -> CVPixelBuffer? {
        var pb: CVPixelBuffer?
        CVPixelBufferCreate(nil, 1170, 2532, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary, &pb)
        guard let pb else { return nil }
        CVPixelBufferLockBaseAddress(pb, []); defer { CVPixelBufferUnlockBaseAddress(pb, []) }
        guard let c = CGContext(data: CVPixelBufferGetBaseAddress(pb), width: 1170, height: 2532, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        c.setFillColor(CGColor(red: 0.12, green: 0.16, blue: 0.3, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 1170, height: 2532))
        c.setFillColor(CGColor(red: 0.9, green: 0.3, blue: 0.2, alpha: 1)); c.fill(CGRect(x: 0, y: 2232, width: 300, height: 300)) // top left
        c.setFillColor(CGColor(gray: 1, alpha: 1)); c.fill(CGRect(x: (n * 12) % 1000, y: 1200, width: 170, height: 170))
        return pb
    }
}
#endif
