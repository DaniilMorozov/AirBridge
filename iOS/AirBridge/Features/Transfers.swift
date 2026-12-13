import UIKit
import Photos
import UniformTypeIdentifiers
import UserNotifications

/// What the transfer code reports to the screen (the Mac's TransferUI, for the iPhone).
@MainActor enum TransferUI {
    static func update(_ s: TransferStatus) {
        AppModel.shared.updateTransfer(s)
        LongSend.update(s)
    }

    static func receivedFiles(_ urls: [URL], from peer: String) {
        guard !urls.isEmpty else { return }
        AppModel.shared.noteReceived(urls, from: peer)
        if PhotoSaver.on { PhotoSaver.save(urls) }
        let text = urls.count == 1 ? urls[0].lastPathComponent : tr("{0} files", urls.count)
        if UIApplication.shared.applicationState == .active {
            AppModel.shared.notice(tr("Received {0} from {1}", text, peer))
        } else {
            LocalAlerts.post(id: "rx-\(UUID().uuidString)", title: tr("Received from {0}", peer), body: text, thread: "files")
        }
    }

    static func receivedClipboard(_ urls: [URL], from peer: String) {
        ClipboardSync.shared.applyFiles(urls)
    }
}

/// Files sent from the photo picker, the document picker or the share sheet are copied into a private outbox first: the
/// originals may be security-scoped or vanish when the picker closes, and a transfer reads the file for a while.
nonisolated enum Outbox {
    static var root: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("Outbox", isDirectory: true)
    }

    /// Copies `urls` (security-scoped or not) into a fresh outbox folder. Returns the copies and a cleanup for afterwards.
    static func stage(_ urls: [URL]) -> (files: [URL], cleanup: () -> Void) {
        let dir = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var out: [URL] = []
        for u in urls {
            let scoped = u.startAccessingSecurityScopedResource()
            defer { if scoped { u.stopAccessingSecurityScopedResource() } }
            let dest = unique(dir.appendingPathComponent(u.lastPathComponent))
            if (try? FileManager.default.copyItem(at: u, to: dest)) != nil { out.append(dest) }
        }
        return (out, { try? FileManager.default.removeItem(at: dir) })
    }

    /// Writes picked data (a photo) into a fresh outbox folder.
    static func stage(data: Data, name: String) -> URL? {
        let dir = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        return (try? data.write(to: url)) == nil ? nil : url
    }

    static func discard(_ url: URL) { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    static func purge() { try? FileManager.default.removeItem(at: root) }

    private static func unique(_ url: URL) -> URL {
        var candidate = url
        var n = 2
        let base = url.deletingPathExtension().lastPathComponent, ext = url.pathExtension
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = url.deletingLastPathComponent().appendingPathComponent(ext.isEmpty ? "\(base) (\(n))" : "\(base) (\(n)).\(ext)")
            n += 1
        }
        return candidate
    }
}

/// Local notifications (banners on this iPhone).
nonisolated enum LocalAlerts {
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func post(id: String, title: String, body: String, thread: String, sound: Bool = true, userInfo: [String: String] = [:]) {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.threadIdentifier = thread
        c.userInfo = userInfo
        if sound { c.sound = .default }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: nil))
    }

    static func remove(id: String) {
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [id])
    }
}

/// Adds received pictures and videos to the photo library as well, when the user turned that on.
nonisolated enum PhotoSaver {
    static let key = "SaveReceivedPhotos"
    static var on: Bool { UserDefaults.standard.bool(forKey: key) }

    static func allowed() async -> Bool {
        let s = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        return s == .authorized || s == .limited
    }

    static func save(_ urls: [URL]) {
        let media = urls.compactMap { u -> (URL, Bool)? in
            guard let t = UTType(filenameExtension: u.pathExtension) else { return nil }
            return t.conforms(to: .image) ? (u, false) : t.conforms(to: .movie) ? (u, true) : nil
        }
        guard !media.isEmpty else { return }
        PHPhotoLibrary.shared().performChanges {
            for (u, video) in media {
                _ = video ? PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: u) : PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: u)
            }
        } completionHandler: { ok, e in if !ok { NSLog("AirBridge: couldn't save to Photos: \(e?.localizedDescription ?? "unknown")") } }
    }
}
