import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var pairing = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var pickingPhotos = false
    @State private var importing = false
    @State private var chooseTarget: StagedSend?
    /// A device picked from a row's menu: the next pick goes there.
    @State private var fixedTarget: String?

    private var connected: [PeerInfo] { model.readyPeers }
    private var fileTargets: [PeerInfo] { connected.filter { $0.caps.contains("xfer") } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    quickActions
                    devicesSection
                    if !model.hosts.isEmpty { nearbySection }
                    Button { pairing = true } label: { Label("Add a device", systemImage: "plus") }
                        .buttonStyle(PillButtonStyle(filled: model.devices.isEmpty))
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .background(PageBackground())
            .navigationTitle("AirBridge")
            .toolbarTitleDisplayMode(.inlineLarge)
        }
        .sheet(isPresented: $pairing) { PairSheet().presentationBackground(.ultraThinMaterial) }
        .photosPicker(isPresented: $pickingPhotos, selection: $photoItems, maxSelectionCount: 50, matching: nil)
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            photoItems = []
            Task { await stagePhotos(items) }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            let staged = Outbox.stage(urls)
            route(StagedSend(files: staged.files, cleanup: staged.cleanup))
        }
        .confirmationDialog("Send to", isPresented: Binding(get: { chooseTarget != nil }, set: { if !$0 { chooseTarget?.cleanup(); chooseTarget = nil } }),
                            titleVisibility: .visible) {
            ForEach(fileTargets) { p in
                Button(p.name) { if let s = chooseTarget { send(s, to: [p.id]) }; chooseTarget = nil }
            }
            if fileTargets.count > 1 {
                Button("All \(fileTargets.count) devices") { if let s = chooseTarget { send(s, to: fileTargets.map(\.id)) }; chooseTarget = nil }
            }
        }
    }

    // MARK: Sections

    private var header: some View {
        Card {
            HStack(spacing: 14) {
                Image(systemName: "iphone").font(.system(size: 26, weight: .light)).foregroundStyle(Ink.text)
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.deviceName).font(.system(size: 17, weight: .semibold)).foregroundStyle(Ink.text)
                    Text(statusLine).font(.system(size: 13)).foregroundStyle(Ink.secondary)
                }
                Spacer()
                Circle().fill(connected.isEmpty ? Ink.tertiary : Ink.live).frame(width: 9, height: 9)
            }
        }
        .padding(.top, 6)
    }

    private var statusLine: String {
        switch connected.count {
        case 0: model.devices.isEmpty ? "Not paired with anything yet" : "Looking for your devices…"
        case 1: "Connected to \(connected[0].name)"
        default: "Connected to \(connected.count) devices"
        }
    }

    private var quickActions: some View {
        HStack(spacing: 10) {
            Button { ClipboardSync.shared.sendCurrent(manual: true) } label: { TileLabel(title: "Clipboard", symbol: "doc.on.clipboard") }
            Button { fixedTarget = nil; pickingPhotos = true } label: { TileLabel(title: "Photos", symbol: "photo.on.rectangle") }
            Button { fixedTarget = nil; importing = true } label: { TileLabel(title: "Files", symbol: "doc") }
        }
        .buttonStyle(.plain)
        .disabled(connected.isEmpty)
        .opacity(connected.isEmpty ? 0.45 : 1)
    }

    private var devicesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Eyebrow(text: "My devices")
            if model.devices.isEmpty {
                Card {
                    Text("Pair a computer or a phone that runs AirBridge. Open AirBridge there and show its pairing code, or pick it under Nearby.")
                        .font(.system(size: 14)).foregroundStyle(Ink.secondary)
                }
            }
            ForEach(model.devices) { d in deviceRow(d) }
        }
    }

    private func deviceRow(_ d: DeviceRow) -> some View {
        Card(padding: 14) {
            HStack(spacing: 14) {
                Image(systemName: Platform.symbol(d.plat)).font(.system(size: 22, weight: .light)).foregroundStyle(d.connected ? Ink.text : Ink.tertiary)
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text(d.name).font(.system(size: 16, weight: .semibold)).foregroundStyle(Ink.text).lineLimit(1)
                    HStack(spacing: 6) {
                        Text(d.connected ? "Connected" : (d.status ?? "Not connected"))
                        if let b = model.batteries[d.id] {
                            Text("·")
                            Image(systemName: b.symbol)
                            Text("\(b.pct)%")
                        }
                    }
                    .font(.system(size: 13)).foregroundStyle(Ink.secondary).lineLimit(1)
                }
                Spacer()
                Menu {
                    if d.connected {
                        Button { fixedTarget = d.id; pickingPhotos = true } label: { Label("Send photos", systemImage: "photo.on.rectangle") }
                        Button { fixedTarget = d.id; importing = true } label: { Label("Send files", systemImage: "doc") }
                        Button { PeerManager.shared.disconnect(peerId: d.id) } label: { Label("Disconnect", systemImage: "bolt.horizontal") }
                    } else {
                        Button { PeerManager.shared.connect(peerId: d.id) } label: { Label("Connect", systemImage: "bolt.horizontal.fill") }
                    }
                    Button(role: .destructive) { PeerManager.shared.forget(peerId: d.id) } label: { Label("Forget", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).foregroundStyle(Ink.secondary)
                        .frame(width: 36, height: 36).contentShape(Rectangle())
                }
            }
        }
    }

    private var nearbySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Eyebrow(text: "Nearby")
            ForEach(model.hosts) { h in
                Button { PeerManager.shared.pairConfirm(hostId: h.id) } label: {
                    Card(padding: 14) {
                        HStack(spacing: 14) {
                            Image(systemName: Platform.symbol(h.plat)).font(.system(size: 22, weight: .light)).foregroundStyle(Ink.secondary).frame(width: 34)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(h.name).font(.system(size: 16, weight: .semibold)).foregroundStyle(Ink.text)
                                Text(h.status ?? "Tap to pair").font(.system(size: 13)).foregroundStyle(Ink.secondary)
                            }
                            Spacer()
                            Image(systemName: "plus.circle").foregroundStyle(Ink.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Sending

    private func stagePhotos(_ items: [PhotosPickerItem]) async {
        var files: [URL] = []
        for item in items {
            if let f = try? await item.loadTransferable(type: PickedFile.self) { files.append(f.url) }
        }
        guard !files.isEmpty else { model.notice("Couldn't read those photos"); return }
        route(StagedSend(files: files, cleanup: { for f in files { Outbox.discard(f) } }))
    }

    private func route(_ s: StagedSend) {
        if let id = fixedTarget { fixedTarget = nil; send(s, to: [id]); return }
        switch fileTargets.count {
        case 0: s.cleanup(); model.notice("No device is connected")
        case 1: send(s, to: [fileTargets[0].id])
        default: chooseTarget = s
        }
    }

    private func send(_ s: StagedSend, to ids: [String]) {
        let left = CountDown(ids.count, then: s.cleanup)
        for id in ids { PeerManager.shared.sendFiles(s.files, to: id, cleanup: { left.one() }) }
    }
}

/// Files picked and copied into the outbox, waiting for a target.
struct StagedSend {
    let files: [URL]
    let cleanup: () -> Void
}

/// A photo or video from the photo picker, copied into the outbox under its own name.
struct PickedFile: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .item) { received in
            let staged = Outbox.stage([received.file])
            guard let url = staged.files.first else { throw CocoaError(.fileReadUnknown) }
            return PickedFile(url: url)
        }
    }
}
