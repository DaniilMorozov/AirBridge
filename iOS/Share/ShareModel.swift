import SwiftUI
import Observation
import UniformTypeIdentifiers

/// What the share sheet was handed: files (photos, videos, documents) or text (a link, a selection).
enum SharePayload {
    case files([URL])
    case text(String)

    var summary: String {
        switch self {
        case .text(let t): return t.hasPrefix("http") ? tr("1 link") : tr("Text")
        case .files(let urls):
            if urls.count == 1 { return urls[0].lastPathComponent }
            let images = urls.filter { UTType(filenameExtension: $0.pathExtension)?.conforms(to: .image) == true }.count
            let videos = urls.filter { UTType(filenameExtension: $0.pathExtension)?.conforms(to: .movie) == true }.count
            if images == urls.count { return tr("{0} photos", urls.count) }
            if videos == urls.count { return tr("{0} videos", urls.count) }
            if images + videos == urls.count { return tr("{0} photos and videos", urls.count) }
            return tr("{0} files", urls.count)
        }
    }
}

/// The share sheet's state. Named `AppModel` because the shared network code reports to `AppModel.shared`; in this
/// extension it only drives one send: pick a device, connect to it, send, close.
@MainActor @Observable final class AppModel {
    static let shared = AppModel()

    enum Phase: Equatable {
        case loading
        case choose
        case connecting(String)
        case sending(String)
        case done(String)
        case failed(String)
    }

    var phase: Phase = .loading
    var payload: SharePayload?
    var devices: [DeviceRow] = []
    var readyPeers: [PeerInfo] = [] { didSet { sendIfReady() } }
    var staleOffer: StaleOffer?
    var progress: Double = 0
    /// Called once the sheet should close (after a send, or on Cancel).
    var finish: (() -> Void)?

    private var target: DeviceRow?
    private var sent = false
    private var timeout: DispatchWorkItem?

    // MARK: Hooks the network code calls

    func applyNetwork(devices: [DeviceRow], hosts: [HostRow]) { self.devices = devices }

    func notice(_ text: String) {
        if case .connecting = phase { phase = .failed(text) }
    }

    /// Pairing never happens here: a device that isn't paired yet is paired in the app.
    func showPairPrompt(_ p: PairPrompt) { PeerManager.shared.respondToPairing(promptId: p.id, accept: false) }
    func endPairPrompt(_ id: String) {}

    func transferChanged(_ s: TransferStatus) {
        guard s.direction == .outgoing, s.peerId == target?.id else { return }
        progress = s.total > 0 ? Double(s.done) / Double(s.total) : 0
        switch s.phase {
        case .done: succeed()
        case .failed(let why): phase = .failed(why)
        default: break
        }
    }

    // MARK: The user's choice

    func pick(_ d: DeviceRow) {
        guard case .choose = phase else { return }
        target = d
        sent = false
        phase = .connecting(d.name)
        if !d.connected { PeerManager.shared.connect(peerId: d.id) }
        let work = DispatchWorkItem { [weak self] in
            guard let self, case .connecting = self.phase else { return }
            self.phase = .failed(tr("Couldn't reach {0}. Check it is on and on the same Wi-Fi as this iPhone.", d.name))
        }
        timeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: work)
        sendIfReady()
    }

    func retry() {
        target = nil
        progress = 0
        phase = .choose
    }

    private func sendIfReady() {
        guard case .connecting(let name) = phase, !sent, let target, let peer = readyPeers.first(where: { $0.id == target.id }),
              let payload else { return }
        sent = true
        timeout?.cancel()
        switch payload {
        case .text(let text):
            guard peer.caps.contains("clip") else { phase = .failed(tr("{0} doesn't take text", name)); return }
            PeerManager.shared.send(to: peer.id, ["t": "clip", "kind": "text", "text": String(text.prefix(Proto.clipMaxBytes)), "ts": Proto.nowMs()])
            phase = .sending(name)
            // The message only has to leave this iPhone; give the socket a moment before the sheet closes.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.succeed() }
        case .files(let urls):
            guard peer.caps.contains("xfer") else { phase = .failed(tr("{0} doesn't take files", name)); return }
            phase = .sending(name)
            PeerManager.shared.sendFiles(urls, to: peer.id, cleanup: nil)
        }
    }

    private func succeed() {
        guard let target else { return }
        if case .text = payload { phase = .done(tr("Copied to {0}'s clipboard", target.name)) } else { phase = .done(tr("Sent to {0}", target.name)) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in self?.close() }
    }

    func close() {
        PeerManager.shared.shutdown()
        finish?()
    }
}

// MARK: - The rest of what the network code calls, as no-ops: the share sheet only sends.

@MainActor enum TransferUI {
    static func update(_ s: TransferStatus) { AppModel.shared.transferChanged(s) }
    static func receivedFiles(_ urls: [URL], from peer: String) {}
    static func receivedClipboard(_ urls: [URL], from peer: String) { for u in urls { try? FileManager.default.removeItem(at: u) } }
}

nonisolated enum ClipboardSync {
    static func receive(_ msg: [String: Any], from peerId: String) {}
}

nonisolated enum DeviceBatteries {
    static func receive(from peerId: String, _ msg: [String: Any]) {}
}

nonisolated enum NotifCenter {
    static func receive(from peer: PeerInfo, _ msg: [String: Any]) {}
    static func peersChanged(_ peers: [PeerInfo]) {}
}

nonisolated final class BatterySharer: Sendable {
    static let shared = BatterySharer()
    func peersChanged(_ peers: [PeerInfo]) {}
}

nonisolated enum ClipboardInbox {
    static var directory: URL { FileManager.default.temporaryDirectory.appendingPathComponent("clip-in", isDirectory: true) }
}

// MARK: - Reading what was shared

enum ShareLoader {
    /// Copies every shared file into this extension's temporary folder (the originals vanish when the sheet closes) and
    /// collects shared links and text.
    static func load(_ items: [NSExtensionItem]) async -> SharePayload? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var files: [URL] = []
        var texts: [String] = []
        for provider in items.flatMap({ $0.attachments ?? [] }) {
            let types = provider.registeredContentTypes
            if types.contains(where: { $0.conforms(to: .url) && !$0.conforms(to: .fileURL) }),
               let url = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL, !url.isFileURL {
                texts.append(url.absoluteString)
            } else if let type = types.first(where: { $0.conforms(to: .data) && !$0.conforms(to: .plainText) && !$0.conforms(to: .url) })
                        ?? types.first(where: { $0.conforms(to: .fileURL) }),
                      let file = await copyFile(provider, type: type, into: dir) {
                files.append(file)
            } else if let text = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String, !text.isEmpty {
                texts.append(text)
            }
        }
        if !files.isEmpty { return .files(files) }
        if !texts.isEmpty { return .text(texts.joined(separator: "\n")) }
        return nil
    }

    private static func copyFile(_ provider: NSItemProvider, type: UTType, into dir: URL) async -> URL? {
        await withCheckedContinuation { cont in
            _ = provider.loadFileRepresentation(for: type, openInPlace: false) { url, _, _ in
                guard let url else { cont.resume(returning: nil); return }
                var name = url.lastPathComponent
                if let suggested = provider.suggestedName, !suggested.isEmpty {
                    let ext = url.pathExtension.isEmpty ? (type.preferredFilenameExtension ?? "") : url.pathExtension
                    name = (suggested as NSString).pathExtension.isEmpty && !ext.isEmpty ? "\(suggested).\(ext)" : suggested
                }
                var dest = dir.appendingPathComponent(Proto.sanitizeFileName(name))
                var n = 2
                while FileManager.default.fileExists(atPath: dest.path) {
                    let base = (name as NSString).deletingPathExtension, ext = (name as NSString).pathExtension
                    dest = dir.appendingPathComponent(ext.isEmpty ? "\(base) (\(n))" : "\(base) (\(n)).\(ext)")
                    n += 1
                }
                let ok = (try? FileManager.default.copyItem(at: url, to: dest)) != nil
                cont.resume(returning: ok ? dest : nil)
            }
        }
    }
}
