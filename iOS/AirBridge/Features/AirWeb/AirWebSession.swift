import Observation
import UIKit
import CoreImage.CIFilterBuiltins
import UniformTypeIdentifiers

/// The iPhone's one AirWeb session (docs/airweb.md): the server, what it offers, what came in. The same server code as the
/// Mac's. iOS stops an app soon after it leaves the screen and its sockets with it, so the server is opened again, on the
/// same port and with the same link, when AirBridge comes back: a page that is open in a browser picks up by itself.
@MainActor @Observable final class AirWebSession {
    static let shared = AirWebSession()

    struct Offered: Identifiable, Equatable {
        let id: Int
        let url: URL
        let name: String
        let size: Int64
        let added: Date
        var downloads = 0
    }

    /// One upload from a browser: in progress, saved (`saved` set) or failed. A saved one is in the shared pool,
    /// downloadable by everyone connected, until `shared` is turned off here.
    struct Received: Identifiable, Equatable {
        let id: Int
        var name: String
        let size: Int64
        var done: Int64 = 0
        let started: Date
        var finished: Date?
        var saved: URL?
        var failed = false
        /// Which browser sent it (its device label) and that page's client id.
        var by: String?
        var owner: String?
        var shared = true
        var downloads = 0
    }

    private(set) var running = false
    private(set) var offered: [Offered] = [] { didSet { bridge.setOffered(offered.map(Self.webFile)) } }
    private(set) var received: [Received] = []
    /// The browsers connected right now.
    private(set) var peers: [AirWebPeer] = []
    private(set) var addresses: [String] = []
    private(set) var address: String?
    private(set) var port: UInt16 = 0
    private(set) var failed = false
    private(set) var link: String?
    private(set) var qr: CGImage?

    @ObservationIgnored private var bridge = AirWebBridge()
    @ObservationIgnored private var server: AirWebServer?
    @ObservationIgnored private var nextId = 1
    @ObservationIgnored private var lastPort: UInt16 = 0
    /// Copies of picked files; deleted when the session ends.
    @ObservationIgnored private var cleanups: [() -> Void] = []
    @ObservationIgnored private var ticker: Timer?

    /// Anything moving right now (a download or an upload).
    var isBusy: Bool { (server?.activeTransfers ?? 0) > 0 || received.contains { $0.finished == nil && !$0.failed } }

    // MARK: Life cycle

    func start() {
        guard !running else { return }
        running = true
        let b = AirWebBridge()
        bridge = b
        server = AirWebServer(token: AirWebServer.newToken(), host: b)
        b.sink = { [weak self] event in
            let target = self
            onMain { target?.handle(event) }
        }
        b.setName(Identity.name)
        let dest = TransferService.destination
        DispatchQueue.global(qos: .utility).async { AirWebUpload.purgeLeftovers(in: dest) }
        startServer()
        refreshAddresses()
        // The browsers lose the page if this iPhone locks itself: not while AirWeb is on and AirBridge is in front.
        UIApplication.shared.isIdleTimerDisabled = true
        ticker = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in
            MainActor.assumeIsolated { AirWebSession.shared.refreshAddresses() }
        }
    }

    func startServer() {
        guard let server else { return }
        do {
            let p = try server.start(preferred: lastPort)
            port = p
            lastPort = p
            failed = false
        } catch {
            port = 0
            failed = true
        }
        updateLink()
    }

    /// Back on the screen: the sockets iOS closed meanwhile are opened again.
    func returned() {
        guard running else { return }
        UIApplication.shared.isIdleTimerDisabled = true
        server?.stop()
        startServer()
        refreshAddresses()
    }

    /// Stops the server and empties the pool. Uploads stay in the Files app.
    func end() {
        guard running else { return }
        running = false
        UIApplication.shared.isIdleTimerDisabled = false
        ticker?.invalidate()
        ticker = nil
        server?.stop()
        server = nil
        port = 0
        peers = []
        offered = []
        received = []
        updateLink()
        cleanups.forEach { $0() }
        cleanups = []
    }

    // MARK: Files offered

    /// Offers `urls` (already copied into the outbox); `cleanup` deletes the copies when the session ends.
    func add(_ urls: [URL], cleanup: @escaping () -> Void) {
        cleanups.append(cleanup)
        let now = Date()
        for url in urls {
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize
            offered.append(Offered(id: nextId, url: url, name: url.lastPathComponent.precomposedStringWithCanonicalMapping, size: Int64(size ?? -1), added: now))
            nextId += 1
        }
    }

    func remove(_ id: Int) { offered.removeAll { $0.id == id } }

    /// A new link on purpose; pages open on the old one are told where to go.
    func newLink() { server?.rotate(); updateLink() }

    /// A short, typeable link for a computer that can't scan the code, and how long it still works.
    func shortLink() -> (url: String, secondsLeft: Int64)? {
        guard let a = address, port != 0, let server else { return nil }
        let s = server.issueShort()
        return ("\(a):\(port)/j/\(s.code)", s.secondsLeft)
    }

    /// Stops sharing an uploaded file with the other browsers (it stays in the Files app).
    func stopSharing(_ id: Int) {
        guard let i = received.firstIndex(where: { $0.id == id }) else { return }
        received[i].shared = false
        bridge.unshare(AirWebServer.uploadIdBase + id)
    }

    private static func webFile(_ f: Offered) -> AirWebFile {
        let ext = f.url.pathExtension
        let mime = ext.isEmpty ? nil : UTType(filenameExtension: ext)?.preferredMIMEType
        return AirWebFile(id: f.id, url: f.url, name: f.name, size: f.size, mime: mime,
                          added: Int64(f.added.timeIntervalSince1970 * 1000))
    }

    // MARK: Server events

    private func handle(_ e: AirWebBridge.Event) {
        switch e {
        case let .started(id, name, size, by):
            received.append(Received(id: id, name: name, size: size, started: Date(), by: by?.label, owner: by?.id))
        case let .progress(id, done):
            if let i = received.firstIndex(where: { $0.id == id }) { received[i].done = done }
        case let .finished(id, saved):
            guard let i = received.firstIndex(where: { $0.id == id }) else { return }
            received[i].finished = Date()
            if let saved {
                received[i].saved = saved
                received[i].name = saved.lastPathComponent
                received[i].done = received[i].size
                AppModel.shared.loadReceived()
                if PhotoSaver.on { PhotoSaver.save([saved]) }
            } else {
                received[i].failed = true
            }
        case let .downloaded(id):
            if id >= AirWebServer.uploadIdBase {
                if let i = received.firstIndex(where: { $0.id == id - AirWebServer.uploadIdBase }) { received[i].downloads += 1 }
            } else if let i = offered.firstIndex(where: { $0.id == id }) {
                offered[i].downloads += 1
            }
        case let .peers(list):
            peers = list
        }
    }

    // MARK: Address, link, QR

    /// Re-reads this iPhone's addresses; keeps the one in use if it is still there.
    func refreshAddresses() {
        let list = AirWebAddresses.current()
        if addresses != list { addresses = list }
        let next = address.flatMap { list.contains($0) ? $0 : nil } ?? list.first
        if address != next {
            address = next
            updateLink()
        }
    }

    /// Several addresses (Wi-Fi and its own hotspot): show the next one.
    func nextAddress() {
        guard addresses.count > 1 else { return }
        let i = address.flatMap { addresses.firstIndex(of: $0) } ?? -1
        address = addresses[(i + 1) % addresses.count]
        updateLink()
    }

    private func updateLink() {
        let new = address.flatMap { a in server.flatMap { port != 0 ? AirWebServer.url(address: a, port: port, token: $0.token) : nil } }
        guard new != link else { return }
        link = new
        qr = new.flatMap(Self.qrCode)
        #if DEBUG
        // Test hook: the link for docs/airweb.md's checks (tools/airwebcheck).
        try? (new ?? "").write(to: FileManager.default.temporaryDirectory.appendingPathComponent("airweb-link.txt"), atomically: true, encoding: .utf8)
        #endif
    }

    /// Black on white, scaled up with nearest-neighbour sampling so the modules stay sharp.
    private static func qrCode(_ text: String) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.samplingNearest()
            .transformed(by: CGAffineTransform(scaleX: 12, y: 12)) else { return nil }
        return CIContext().createCGImage(output, from: output.extent.integral)
    }
}

/// The server's view of the session, safe to call from its connection threads.
nonisolated final class AirWebBridge: AirWebHost, @unchecked Sendable {
    enum Event: Sendable {
        case started(id: Int, name: String, size: Int64, by: AirWebPeer?)
        case progress(id: Int, done: Int64)
        case finished(id: Int, saved: URL?)
        case downloaded(id: Int)
        case peers([AirWebPeer])
    }

    private let lock = NSLock()
    /// What this iPhone added.
    private var files: [AirWebFile] = []
    /// What browsers uploaded (pool id → file). Kept here, not in the session, so a file is in the pool before its
    /// upload is answered (the session only hears about it a moment later, on the main thread).
    private var uploads: [Int: AirWebFile] = [:]
    private var uploaders: [Int: AirWebPeer] = [:]
    private var name = "iPhone"
    var sink: (@Sendable (Event) -> Void)? {
        get { lock.withLock { _sink } }
        set { lock.withLock { _sink = newValue } }
    }
    private var _sink: (@Sendable (Event) -> Void)?

    /// Read once from the app bundle.
    private static let pageText: String = {
        guard let url = Bundle.main.url(forResource: "airweb", withExtension: "html"),
              let s = try? String(contentsOf: url, encoding: .utf8) else { return "<!doctype html><title>AirWeb</title>" }
        return s
    }()

    func setOffered(_ list: [AirWebFile]) { lock.withLock { files = list } }
    func setName(_ n: String) { lock.withLock { name = n } }

    func deviceName() -> String { lock.withLock { name } }
    func page() -> String { Self.pageText }
    /// The shared pool: this iPhone's files, then the uploads in the order they arrived.
    func offered() -> [AirWebFile] { lock.withLock { files + uploads.values.sorted { $0.id < $1.id } } }

    /// Takes an uploaded file out of the pool (it stays in the Files app).
    func unshare(_ poolId: Int) { _ = lock.withLock { uploads.removeValue(forKey: poolId) } }

    func freeSpace() -> Int64 {
        var dir = TransferService.destination
        if !FileManager.default.fileExists(atPath: dir.path) { dir = dir.deletingLastPathComponent() }
        guard let free = try? dir.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage else { return -1 }
        // Keep a margin so a full upload never leaves the iPhone with no space at all.
        return max(0, free - 64 * 1024 * 1024)
    }

    func uploadDirectory() throws -> URL {
        let dir = TransferService.destination
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func cleanName(_ raw: String) -> String {
        Proto.sanitizeFileName(raw.precomposedStringWithCanonicalMapping)
    }

    func uploadStarted(id: Int, name: String, size: Int64, by: AirWebPeer?) {
        if let by { lock.withLock { uploaders[id] = by } }
        sink?(.started(id: id, name: name, size: size, by: by))
    }
    func peersChanged(_ peers: [AirWebPeer]) { sink?(.peers(peers)) }

    /// The QR code of `text` from CoreImage, one module per pixel (no quiet zone; the page adds it).
    func qr(_ text: String) -> [[Bool]]? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let image = filter.outputImage else { return nil }
        let w = Int(image.extent.width), h = Int(image.extent.height)
        guard w > 0, w == h, w < 200 else { return nil }
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let space = CGColorSpaceCreateDeviceRGB()
        CIContext(options: [.workingColorSpace: NSNull()]).render(image, toBitmap: &pixels, rowBytes: w * 4,
                                                                  bounds: image.extent, format: .RGBA8, colorSpace: space)
        // Row 0 of the bitmap is the top of the image; a dark module has a low red value.
        return (0..<h).map { y in (0..<w).map { x in pixels[(y * w + x) * 4] < 128 } }
    }
    func uploadProgress(id: Int, done: Int64) { sink?(.progress(id: id, done: done)) }
    func uploadFinished(id: Int, saved: URL?) {
        let by: AirWebPeer? = lock.withLock { uploaders.removeValue(forKey: id) }
        if let saved {
            let values = try? saved.resourceValues(forKeys: [.fileSizeKey])
            let ext = saved.pathExtension
            let file = AirWebFile(id: AirWebServer.uploadIdBase + id, url: saved, name: saved.lastPathComponent,
                                  size: Int64(values?.fileSize ?? -1),
                                  mime: ext.isEmpty ? nil : UTType(filenameExtension: ext)?.preferredMIMEType,
                                  added: Int64(Date().timeIntervalSince1970 * 1000), by: by?.label, owner: by?.id)
            lock.withLock { uploads[file.id] = file }
        }
        sink?(.finished(id: id, saved: saved))
    }
    func downloaded(_ file: AirWebFile) { sink?(.downloaded(id: file.id)) }
}

/// This iPhone's IPv4 addresses other devices can reach: Wi-Fi, a cable, its own hotspot. Wi-Fi first. Mobile data, VPN
/// tunnels, AWDL and link-local addresses are left out.
nonisolated enum AirWebAddresses {
    private static let skipped = ["lo", "utun", "awdl", "llw", "ipsec", "ppp", "pdp_ip", "gif", "stf", "anpi", "ap", "feth"]

    static func current() -> [String] {
        var found: [(name: String, ip: String)] = []
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return [] }
        defer { freeifaddrs(list) }
        var p = list
        while let ifa = p?.pointee {
            defer { p = ifa.ifa_next }
            guard let sa = ifa.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET) else { continue }
            let flags = Int32(ifa.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_RUNNING != 0, flags & IFF_LOOPBACK == 0 else { continue }
            let name = String(cString: ifa.ifa_name)
            if skipped.contains(where: { name.hasPrefix($0) }) { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0
            else { continue }
            let ip = String(cString: host)
            if ip.hasPrefix("169.254.") || ip.hasPrefix("127.") { continue }
            if !found.contains(where: { $0.ip == ip }) { found.append((name, ip)) }
        }
        return found.sorted { a, b in
            let ra = a.name == "en0" ? 0 : 1, rb = b.name == "en0" ? 0 : 1
            return ra != rb ? ra < rb : a.name.localizedStandardCompare(b.name) == .orderedAscending
        }.map(\.ip)
    }
}

/// "Now", "10 sec ago" … "59 min ago", "1 hr ago" … then a date.
nonisolated func airWebAgo(_ date: Date, now: Date) -> String {
    let s = Int(max(0, now.timeIntervalSince(date)))
    switch s {
    case ..<10: return "Now"
    case ..<60: return "\(s / 10 * 10) sec ago"
    case ..<3600: return s < 120 ? "1 min ago" : tr("{0} min ago", s / 60)
    case ..<86_400: return s < 7200 ? "1 hr ago" : "\(s / 3600) hr ago"
    default:
        let sameYear = Calendar.current.isDate(date, equalTo: now, toGranularity: .year)
        return sameYear ? date.formatted(.dateTime.day().month(.abbreviated))
                        : date.formatted(.dateTime.day().month(.abbreviated).year())
    }
}
