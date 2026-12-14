import SwiftUI
import AVFoundation

/// Pairing: scan the code a computer shows, pick a device found on the network, or type an address.
struct PairSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var mode = 0
    @State private var link = ""
    @State private var address = ""
    @State private var camera = AVCaptureDevice.authorizationStatus(for: .video)

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Picker(tr("How"), selection: $mode) {
                    Text(tr("Nearby")).tag(0)
                    Text(tr("Scan code")).tag(1)
                    Text(tr("Address")).tag(2)
                }
                .pickerStyle(.segmented)
                switch mode {
                case 0: nearby
                case 1: scan
                default: byAddress
                }
                Spacer(minLength: 0)
            }
            .padding(18)
            .navigationTitle(tr("Add a device"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Close")) { dismiss() } } }
            .background(PageBackground())
        }
        .onChange(of: model.devices.count) { old, new in if new > old { dismiss() } }
        .onChange(of: model.prompt?.id) { _, id in if id != nil { dismiss() } }
    }

    private var scan: some View {
        VStack(spacing: 14) {
            Group {
                if camera == .authorized {
                    QRScanner { code in
                        guard let url = URL(string: code), url.scheme == "airbridge" else { return }
                        PeerManager.shared.pair(link: url)
                        model.notice(tr("Pairing…"))
                        dismiss()
                    }
                } else {
                    cameraGate
                }
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: Ink.radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Ink.radius, style: .continuous).strokeBorder(Ink.hairline, lineWidth: 1))
            Text(tr("On your computer, open AirBridge and choose Add a device to show its code."))
                .font(.system(size: 14)).foregroundStyle(Ink.secondary).multilineTextAlignment(.center)
            HStack {
                TextField(tr("or paste the airbridge:// link"), text: $link)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .font(.system(size: 14))
                Button(tr("Pair")) {
                    if let url = URL(string: link.trimmingCharacters(in: .whitespacesAndNewlines)), url.scheme == "airbridge" {
                        PeerManager.shared.pair(link: url)
                        dismiss()
                    } else {
                        model.notice(tr("That isn't an AirBridge pairing link"))
                    }
                }
                .disabled(link.isEmpty)
            }
            .padding(12)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    /// The camera is asked for only after the user chose to scan and read why: a sudden "AirBridge would like to access
    /// the camera" with no context looks alarming.
    private var cameraGate: some View {
        VStack(spacing: 14) {
            Image(systemName: "qrcode.viewfinder").font(.system(size: 40, weight: .ultraLight)).foregroundStyle(Ink.text)
            Text(camera == .denied || camera == .restricted
                 ? tr("The camera is off for AirBridge. Turn it on in Settings to scan, or pair under Nearby instead.")
                 : tr("AirBridge uses the camera only to read the pairing code on your computer's screen. Nothing is recorded or saved."))
                .font(.system(size: 14)).foregroundStyle(Ink.secondary).multilineTextAlignment(.center)
            if camera == .denied || camera == .restricted {
                Button(tr("Open Settings")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .buttonStyle(PillButtonStyle(filled: false))
            } else {
                Button(tr("Scan with camera")) {
                    AVCaptureDevice.requestAccess(for: .video) { _ in
                        Task { @MainActor in camera = AVCaptureDevice.authorizationStatus(for: .video) }
                    }
                }
                .buttonStyle(PillButtonStyle())
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.ultraThinMaterial)
    }

    private var nearby: some View {
        VStack(alignment: .leading, spacing: 10) {
            if model.hosts.isEmpty {
                Card {
                    HStack(spacing: 12) {
                        ProgressView().tint(Ink.secondary)
                        Text(tr("Looking for devices running AirBridge on this network…")).font(.system(size: 14)).foregroundStyle(Ink.secondary)
                    }
                }
            }
            ForEach(model.hosts) { h in
                Button { PeerManager.shared.pairConfirm(hostId: h.id) } label: {
                    Card(padding: 14) {
                        HStack(spacing: 14) {
                            Image(systemName: Platform.symbol(h.plat)).font(.system(size: 22, weight: .light)).frame(width: 34)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(h.name).font(.system(size: 16, weight: .semibold))
                                Text(h.status ?? Platform.label(h.plat)).font(.system(size: 13)).foregroundStyle(Ink.secondary)
                            }
                            Spacer()
                        }
                        .foregroundStyle(Ink.text)
                    }
                }
                .buttonStyle(.plain)
            }
            Text(tr("Accept only if the other device shows the same digits."))
                .font(.system(size: 13)).foregroundStyle(Ink.tertiary)
        }
    }

    private var byAddress: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("192.168.1.20:47632", text: $address)
                .keyboardType(.numbersAndPunctuation)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .padding(14)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text(tr("For networks that hide devices from each other. The other device shows its address in AirBridge's settings."))
                .font(.system(size: 13)).foregroundStyle(Ink.tertiary)
            Button(tr("Connect")) {
                let parts = address.trimmingCharacters(in: .whitespaces).split(separator: ":")
                let host = parts.first.map(String.init) ?? ""
                let port = parts.count > 1 ? UInt16(parts[1]) ?? 47632 : 47632
                guard !host.isEmpty else { return }
                PeerManager.shared.pairAddress(host: host, port: port)
                model.notice(tr("Connecting to {0}…", host))
            }
            .buttonStyle(PillButtonStyle())
            .disabled(address.isEmpty)
        }
    }
}

/// A camera view that reports the first QR code it sees. Shows a note where there is no camera (the simulator).
struct QRScanner: UIViewControllerRepresentable {
    let onCode: (String) -> Void

    func makeUIViewController(context: Context) -> ScannerController {
        let c = ScannerController()
        c.onCode = onCode
        return c
    }

    func updateUIViewController(_ controller: ScannerController, context: Context) {}

    final class ScannerController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
        var onCode: ((String) -> Void)?
        private let session = AVCaptureSession()
        private var preview: AVCaptureVideoPreviewLayer?
        private var done = false

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = UIColor(white: 0.07, alpha: 1)
            // Only shown once the user allowed the camera (PairSheet asks first, with an explanation).
            setUp()
        }

        private func setUp() {
            guard let device = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: device),
                  session.canAddInput(input) else {
                note(tr("No camera here. Paste the pairing link instead."))
                return
            }
            session.addInput(input)
            let output = AVCaptureMetadataOutput()
            guard session.canAddOutput(output) else { return }
            session.addOutput(output)
            output.setMetadataObjectsDelegate(self, queue: .main)
            output.metadataObjectTypes = [.qr]
            let layer = AVCaptureVideoPreviewLayer(session: session)
            layer.videoGravity = .resizeAspectFill
            layer.frame = view.bounds
            view.layer.addSublayer(layer)
            preview = layer
            let s = session
            DispatchQueue.global(qos: .userInitiated).async { s.startRunning() }
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            preview?.frame = view.bounds
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            let s = session
            DispatchQueue.global(qos: .userInitiated).async { s.stopRunning() }
        }

        private func note(_ text: String) {
            let label = UILabel()
            label.text = text
            label.textColor = UIColor(white: 0.63, alpha: 1)
            label.font = .systemFont(ofSize: 14)
            label.numberOfLines = 0
            label.textAlignment = .center
            label.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(label)
            NSLayoutConstraint.activate([
                label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
                label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
                label.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -40),
            ])
        }

        nonisolated func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
            MainActor.assumeIsolated {
                guard !done, let code = (objects.first as? AVMetadataMachineReadableCodeObject)?.stringValue else { return }
                done = true
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                onCode?(code)
            }
        }
    }
}
