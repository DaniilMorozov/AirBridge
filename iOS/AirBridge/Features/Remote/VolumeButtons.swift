import AVFoundation
import MediaPlayer
import SwiftUI

/// While a remote screen is open and the switch is on, the iPhone's volume buttons turn the other device's volume up and
/// down. iOS has no volume-button event: this watches the system volume, passes each step on and puts the volume back.
/// The hidden `MPVolumeView` also keeps iOS's own volume bar off the screen.
struct VolumeButtons: UIViewRepresentable {
    let onStep: (Bool) -> Void

    func makeCoordinator() -> Watcher { Watcher(onStep) }

    func makeUIView(context: Context) -> MPVolumeView {
        let v = MPVolumeView(frame: CGRect(x: -2000, y: -2000, width: 10, height: 10))
        context.coordinator.start(v)
        return v
    }

    func updateUIView(_ v: MPVolumeView, context: Context) {}
    static func dismantleUIView(_ v: MPVolumeView, coordinator: Watcher) { coordinator.stop() }

    @MainActor final class Watcher {
        private let onStep: (Bool) -> Void
        private var seen: NSKeyValueObservation?
        private weak var view: MPVolumeView?
        private var original: Float = 0.5
        private var base: Float = 0.5

        init(_ f: @escaping (Bool) -> Void) { onStep = f }

        func start(_ v: MPVolumeView) {
            view = v
            let s = AVAudioSession.sharedInstance()
            try? s.setCategory(.ambient, options: .mixWithOthers)
            try? s.setActive(true)
            original = s.outputVolume
            // At either end one of the two buttons would change nothing, so rest just inside them.
            base = min(0.9, max(0.1, original))
            if base != original { set(base) }
            seen = s.observe(\.outputVolume, options: [.new]) { [weak self] _, c in
                guard let v = c.newValue else { return }
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.changed(v) } }
            }
        }

        private func changed(_ v: Float) {
            guard abs(v - base) > 0.01 else { return }
            onStep(v > base)
            set(base)
        }

        private func set(_ v: Float) {
            guard let slider = view?.subviews.compactMap({ $0 as? UISlider }).first else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { slider.value = v }
        }

        func stop() {
            seen?.invalidate(); seen = nil
            set(original)
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}
