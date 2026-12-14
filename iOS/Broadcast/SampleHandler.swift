import ImageIO
import ReplayKit

/// iOS runs this outside the app and hands it every screen frame after the user pressed Start Broadcast.
nonisolated final class SampleHandler: RPBroadcastSampleHandler, @unchecked Sendable {
    private var source: ScreenSource?

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        guard let id = Glance.broadcastTarget, PeerStore.shared.hasKey(id) else {
            fail(tr("Open AirBridge, press ⋯ next to a computer and choose Show this screen there.")); return
        }
        let s = ScreenSource { [weak self] why in self?.fail(why) }
        source = s
        s.start(to: id)
    }

    private func fail(_ why: String) {
        finishBroadcastWithError(NSError(domain: "AirBridge", code: 1, userInfo: [NSLocalizedFailureReasonErrorKey: why, NSLocalizedDescriptionKey: why]))
    }

    override func broadcastFinished() {
        source?.finish()
        PeerManager.shared.shutdown()
    }

    override func processSampleBuffer(_ sb: CMSampleBuffer, with type: RPSampleBufferType) {
        guard type == .video, let pb = CMSampleBufferGetImageBuffer(sb) else { return }
        let o = (CMGetAttachment(sb, key: RPVideoSampleOrientationKey as CFString, attachmentModeOut: nil) as? NSNumber)
            .flatMap { CGImagePropertyOrientation(rawValue: $0.uint32Value) } ?? .up
        source?.frame(pb, o)
    }
}
