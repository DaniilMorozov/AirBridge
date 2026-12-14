import PhotosUI
import QuickLook
import SwiftUI

/// AirWeb: a QR code anyone on the same Wi-Fi can open in a browser to swap files with this iPhone, without AirBridge.
/// Closing the screen leaves it on; Stop ends it.
struct AirWebView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var session = AirWebSession.shared
    @State private var photos: [PhotosPickerItem] = []
    @State private var pickingPhotos = false
    @State private var importing = false
    @State private var copied = false
    @State private var short: (url: String, until: Date)?
    @State private var confirmNewLink = false
    @State private var preview: URL?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    connect
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        VStack(alignment: .leading, spacing: 22) {
                            people
                            mine(ctx.date)
                            theirs(ctx.date)
                        }
                    }
                    Button { session.end(); dismiss() } label: { Text(tr("Stop AirWeb")) }.buttonStyle(PillButtonStyle(filled: false))
                    Text(tr("Keep AirBridge open while others are sending or getting files: iOS pauses it soon after you leave. The same link works again when you come back."))
                        .font(.system(size: 12)).foregroundStyle(Ink.tertiary).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
            }
            .scrollIndicators(.hidden)
            .background(PageBackground())
            .navigationTitle("AirWeb")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Done")) { dismiss() } } }
            .quickLookPreview($preview)
        }
        .preferredColorScheme(.dark)
        .onAppear { session.start() }
        .photosPicker(isPresented: $pickingPhotos, selection: $photos, maxSelectionCount: 50, matching: nil)
        .onChange(of: photos) { _, items in
            guard !items.isEmpty else { return }
            photos = []
            Task {
                for item in items {
                    guard let f = try? await item.loadTransferable(type: PickedFile.self) else { continue }
                    session.add([f.url]) { Outbox.discard(f.url) }
                }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            let staged = Outbox.stage(urls)
            session.add(staged.files, cleanup: staged.cleanup)
        }
        .confirmationDialog(tr("Make a new link?"), isPresented: $confirmNewLink, titleVisibility: .visible) {
            Button(tr("New link")) { session.newLink(); short = nil }
        } message: {
            Text(tr("The old link and QR code stop working for anyone new. Pages that are already open will show a message with the new link."))
        }
    }

    // MARK: How to join

    @ViewBuilder private var connect: some View {
        if session.failed {
            problem("exclamationmark.triangle", tr("Couldn't start AirWeb"), tr("Try again in a moment."), tr("Try again")) { session.startServer() }
        } else if session.address == nil {
            problem("wifi.slash", tr("Join a Wi-Fi network"), tr("Connect this iPhone to Wi-Fi, or turn on its Personal Hotspot. The others have to be on the same network."), nil) {}
        } else if let link = session.link {
            Card(padding: 18) {
                VStack(spacing: 14) {
                    if let qr = session.qr {
                        Image(decorative: qr, scale: 1).interpolation(.none).resizable().aspectRatio(1, contentMode: .fit)
                            .padding(12).background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .frame(maxWidth: 250)
                            .accessibilityElement().accessibilityLabel(tr("QR code for the AirWeb link"))
                    }
                    Text(tr("Scan or open this on a phone or computer on the same Wi-Fi. No app needed."))
                        .font(.system(size: 14)).foregroundStyle(Ink.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        small(copied ? tr("Copied") : tr("Copy link"), copied ? "checkmark" : "link") {
                            UIPasteboard.general.string = link
                            copied = true
                            Task { try? await Task.sleep(for: .seconds(1.5)); copied = false }
                        }
                        ShareLink(item: link) { smallLabel(tr("Share"), "square.and.arrow.up") }.buttonStyle(.plain)
                        Menu {
                            Button { askShort() } label: { Label(tr("Short link to type"), systemImage: "character.cursor.ibeam") }
                            if session.addresses.count > 1 { Button { session.nextAddress() } label: { Label(tr("Use another network"), systemImage: "network") } }
                            Button { confirmNewLink = true } label: { Label(tr("New link"), systemImage: "arrow.triangle.2.circlepath") }
                        } label: { smallLabel(tr("More"), "ellipsis") }
                    }
                    if let s = short {
                        TimelineView(.periodic(from: .now, by: 1)) { ctx in
                            let left = max(0, Int(s.until.timeIntervalSince(ctx.date)))
                            VStack(spacing: 4) {
                                Text(s.url).font(.system(size: 17, weight: .medium, design: .monospaced)).foregroundStyle(left > 0 ? Ink.text : Ink.tertiary)
                                    .minimumScaleFactor(0.6).lineLimit(1).textSelection(.enabled)
                                Text(left > 0 ? tr("Type it in the other browser. Works for {0}:{1} more.", left / 60, String(format: "%02d", left % 60)) : tr("This short link has expired."))
                                    .font(.system(size: 12)).foregroundStyle(Ink.tertiary)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
        } else {
            ProgressView().tint(Ink.text).frame(maxWidth: .infinity, minHeight: 200)
        }
    }

    private func askShort() {
        guard let s = session.shortLink() else { return }
        short = (s.url, Date().addingTimeInterval(TimeInterval(s.secondsLeft)))
    }

    private func problem(_ symbol: String, _ title: String, _ text: String, _ action: String?, _ run: @escaping () -> Void) -> some View {
        Card(padding: 20) {
            VStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 28, weight: .light)).foregroundStyle(Ink.secondary)
                Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(Ink.text)
                Text(text).font(.system(size: 14)).foregroundStyle(Ink.secondary).multilineTextAlignment(.center)
                if let action { Button(action, action: run).buttonStyle(PillButtonStyle()).padding(.top, 6) }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func small(_ title: String, _ symbol: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { smallLabel(title, symbol) }.buttonStyle(.plain)
    }

    private func smallLabel(_ title: String, _ symbol: String) -> some View {
        Label(title, systemImage: symbol).font(.system(size: 14, weight: .medium)).foregroundStyle(Ink.text).lineLimit(1).minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 44).background(Ink.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: Who is here, and the files

    private var people: some View {
        let names = session.peers.map(\.label)
        return VStack(alignment: .leading, spacing: 10) {
            Eyebrow(text: tr("Connected"))
            Card(padding: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(names.isEmpty ? tr("No one yet") : names.count == 1 ? "1 device" : tr("{0} devices", names.count)).font(.system(size: 16, weight: .semibold)).foregroundStyle(Ink.text)
                    Text(names.isEmpty ? tr("Everyone who joins sees the same files and can add or download.") : names.prefix(4).joined(separator: " · ") + (names.count > 4 ? " · +\(names.count - 4)" : ""))
                        .font(.system(size: 13)).foregroundStyle(Ink.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func mine(_ now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Eyebrow(text: tr("Shared by this iPhone"))
            ForEach(session.offered) { f in
                row("doc", f.name, [f.size >= 0 ? bytes(f.size) : nil, f.downloads > 0 ? tr("Downloaded") : nil, airWebAgo(f.added, now: now)]) {
                    cross(tr("Remove {0}", f.name)) { session.remove(f.id) }
                }
            }
            HStack(spacing: 8) {
                small(tr("Photos"), "photo.on.rectangle") { pickingPhotos = true }
                small(tr("Files"), "doc") { importing = true }
            }
        }
    }

    private func theirs(_ now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Eyebrow(text: tr("Added by others"))
            if session.received.isEmpty {
                Card(padding: 14) {
                    Text(tr("Files that others add appear here, and in the Files app under On My iPhone › AirBridge.")).font(.system(size: 14)).foregroundStyle(Ink.secondary)
                }
            }
            ForEach(session.received.reversed()) { r in
                if let url = r.saved {
                    row("doc", r.name, [bytes(r.size), r.by.map { tr("from {0}", $0) }, r.shared ? nil : tr("not shared"), airWebAgo(r.finished ?? r.started, now: now)]) {
                        if r.shared { cross(tr("Stop sharing {0}", r.name)) { session.stopSharing(r.id) } }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { preview = url }
                } else {
                    Card(padding: 12) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(r.name).font(.system(size: 15, weight: .medium)).foregroundStyle(Ink.text).lineLimit(1).truncationMode(.middle)
                            if r.failed { Text(tr("Didn't finish")).font(.system(size: 12)).foregroundStyle(Ink.tertiary) } else {
                                ProgressView(value: r.size > 0 ? min(1, Double(r.done) / Double(r.size)) : 0).tint(Ink.text)
                                Text(tr("{0} of {1}", bytes(r.done), bytes(r.size))).font(.system(size: 12).monospacedDigit()).foregroundStyle(Ink.tertiary)
                            }
                        }
                    }
                }
            }
        }
    }

    private func row<T: View>(_ symbol: String, _ name: String, _ parts: [String?], @ViewBuilder trailing: () -> T) -> some View {
        Card(padding: 12) {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.system(size: 18, weight: .light)).foregroundStyle(Ink.text).frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.system(size: 15, weight: .medium)).foregroundStyle(Ink.text).lineLimit(1).truncationMode(.middle)
                    Text(parts.compactMap { $0 }.joined(separator: " · ")).font(.system(size: 12)).foregroundStyle(Ink.tertiary).lineLimit(1)
                }
                Spacer(minLength: 4)
                trailing()
            }
        }
    }

    private func cross(_ label: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(Ink.secondary).frame(width: 44, height: 36).contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityLabel(label)
    }

    private func bytes(_ n: Int64) -> String { ByteCountFormatter.string(fromByteCount: n, countStyle: .file) }
}
