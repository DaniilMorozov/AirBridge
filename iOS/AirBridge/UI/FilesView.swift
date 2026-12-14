import SwiftUI
import QuickLook
import Photos

/// Transfers in progress and the files received (kept in Files › On My iPhone › AirBridge).
struct FilesView: View {
    @Environment(AppModel.self) private var model
    @State private var preview: URL?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if !model.transfers.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Eyebrow(text: tr("Transfers"))
                                Spacer()
                                Button(tr("Clear")) { model.clearFinishedTransfers() }
                                    .font(.system(size: 13, weight: .medium)).foregroundStyle(Ink.secondary)
                            }
                            ForEach(model.transfers) { TransferRow(t: $0) }
                        }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Eyebrow(text: tr("Received"))
                        if model.received.isEmpty {
                            Card {
                                Text(tr("Files sent to this iPhone land here and in the Files app under On My iPhone › AirBridge."))
                                    .font(.system(size: 14)).foregroundStyle(Ink.secondary)
                            }
                        }
                        ForEach(model.received) { f in receivedRow(f) }
                    }
                    Button { openFilesApp() } label: { Label(tr("Open in Files"), systemImage: "folder") }
                        .buttonStyle(PillButtonStyle(filled: false))
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
            }
            .scrollIndicators(.hidden)
            .background(PageBackground())
            .navigationTitle(tr("Files"))
            .quickLookPreview($preview)
            .onAppear { model.loadReceived() }
        }
    }

    private func receivedRow(_ f: ReceivedFile) -> some View {
        Card(padding: 12) {
            HStack(spacing: 12) {
                Image(systemName: symbol(for: f.url)).font(.system(size: 20, weight: .light)).foregroundStyle(Ink.text).frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(f.url.lastPathComponent).font(.system(size: 15, weight: .medium)).foregroundStyle(Ink.text).lineLimit(1)
                    Text(f.from.map { tr("From {0}", $0) } ?? f.at.formatted(date: .abbreviated, time: .shortened))
                        .font(.system(size: 12)).foregroundStyle(Ink.tertiary)
                }
                Spacer()
                Menu {
                    ShareLink(item: f.url) { Label(tr("Share"), systemImage: "square.and.arrow.up") }
                    if isMedia(f.url) {
                        Button { saveToPhotos(f.url) } label: { Label(tr("Save to Photos"), systemImage: "photo") }
                    }
                    Button(role: .destructive) {
                        try? FileManager.default.removeItem(at: f.url)
                        model.loadReceived()
                    } label: { Label(tr("Delete"), systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis").foregroundStyle(Ink.secondary).frame(width: 32, height: 32).contentShape(Rectangle())
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { preview = f.url }
    }

    private func symbol(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "jpg", "jpeg", "png", "heic", "heif", "gif", "webp": "photo"
        case "mov", "mp4", "m4v": "film"
        case "pdf": "doc.richtext"
        case "zip": "doc.zipper"
        case "mp3", "m4a", "wav": "waveform"
        default: "doc"
        }
    }

    private func isMedia(_ url: URL) -> Bool {
        ["jpg", "jpeg", "png", "heic", "heif", "gif", "webp", "mov", "mp4", "m4v"].contains(url.pathExtension.lowercased())
    }

    private func saveToPhotos(_ url: URL) {
        let video = ["mov", "mp4", "m4v"].contains(url.pathExtension.lowercased())
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                Task { @MainActor in AppModel.shared.notice(tr("Allow AirBridge to add photos in Settings")) }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                if video { PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url) }
                else { PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: url) }
            }) { ok, _ in
                Task { @MainActor in AppModel.shared.notice(ok ? tr("Saved to Photos") : tr("Couldn't save that")) }
            }
        }
    }

    /// Opens the Files app at AirBridge's folder.
    private func openFilesApp() {
        let path = TransferService.destination.path
        if let url = URL(string: "shareddocuments://" + (path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path)) {
            UIApplication.shared.open(url)
        }
    }
}

struct TransferRow: View {
    let t: TransferStatus

    var body: some View {
        Card(padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: t.direction == .incoming ? "arrow.down" : "arrow.up")
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.text)
                    Text(title).font(.system(size: 15, weight: .medium)).foregroundStyle(Ink.text).lineLimit(1)
                    Spacer()
                    if isRunning {
                        Button { PeerManager.shared.cancelTransfer(key: t.id) } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(Ink.tertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                ProgressView(value: t.total > 0 ? Double(t.done) / Double(t.total) : 0).tint(Ink.text)
                Text(detail).font(.system(size: 12)).foregroundStyle(Ink.tertiary)
            }
        }
    }

    private var isRunning: Bool {
        switch t.phase { case .active, .waiting: true; default: false }
    }

    private var title: String {
        let what = t.fileCount == 1 ? t.firstName : tr("{0} files", t.fileCount)
        return t.direction == .incoming ? tr("{0} from {1}", what, t.peerName) : tr("{0} to {1}", what, t.peerName)
    }

    private var detail: String {
        let fmt = ByteCountFormatter()
        switch t.phase {
        case .waiting: return tr("Waiting for {0}…", t.peerName)
        case .active:
            let speed = t.bytesPerSec > 0 ? " · \(fmt.string(fromByteCount: Int64(t.bytesPerSec)))/s" : ""
            return tr("{0} of {1}{2}", fmt.string(fromByteCount: t.done), fmt.string(fromByteCount: t.total), speed)
        case .done: return tr("Done · {0}", fmt.string(fromByteCount: t.total)) + (t.elapsed > 0 ? String(format: " in %.1f s", t.elapsed) : "")
        case .failed(let why): return why
        }
    }
}
