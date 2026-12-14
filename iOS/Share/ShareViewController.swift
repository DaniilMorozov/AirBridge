import SwiftUI
import UIKit

/// "AirBridge" in the share sheet: pick a device and what you shared goes straight to it, without opening the app.
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        let model = AppModel.shared
        model.finish = { [weak self] in self?.extensionContext?.completeRequest(returningItems: nil) }
        let host = UIHostingController(rootView: ShareView().environment(model))
        host.view.backgroundColor = .clear
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)

        PeerManager.shared.start(autoConnect: false)
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        Task {
            let payload = await ShareLoader.load(items)
            model.payload = payload
            model.phase = payload == nil ? .failed(tr("There's nothing here AirBridge can send.")) : .choose
        }
    }
}

struct ShareView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                if let p = model.payload {
                    Text(p.summary).font(.system(size: 15, weight: .medium)).foregroundStyle(Ink.secondary).lineLimit(1)
                }
                content
                Spacer(minLength: 0)
            }
            .padding(18)
            .background(PageBackground())
            .navigationTitle(tr("Send with AirBridge"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { model.close() } }
            }
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView().tint(Ink.text).frame(maxWidth: .infinity)
        case .choose:
            if model.devices.isEmpty {
                Card {
                    Text(tr("No devices yet. Open AirBridge and pair your computer or phone first."))
                        .font(.system(size: 15)).foregroundStyle(Ink.secondary)
                }
            }
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(model.devices) { d in
                        Button { model.pick(d) } label: { row(d) }.buttonStyle(.plain)
                    }
                }
            }
            .scrollIndicators(.hidden)
        case .connecting(let name):
            status(symbol: nil, title: tr("Connecting to {0}…", name), detail: nil)
        case .sending(let name):
            VStack(alignment: .leading, spacing: 12) {
                status(symbol: nil, title: tr("Sending to {0}…", name), detail: nil)
                if case .files = model.payload { ProgressView(value: model.progress).tint(Ink.text) }
            }
        case .done(let text):
            status(symbol: "checkmark.circle", title: text, detail: nil)
        case .failed(let why):
            VStack(spacing: 14) {
                status(symbol: "exclamationmark.circle", title: tr("Not sent"), detail: why)
                if model.payload != nil { Button(tr("Try again")) { model.retry() }.buttonStyle(PillButtonStyle(filled: false)) }
            }
        }
    }

    private func row(_ d: DeviceRow) -> some View {
        Card(padding: 14) {
            HStack(spacing: 14) {
                Image(systemName: Platform.symbol(d.plat)).font(.system(size: 22, weight: .light)).foregroundStyle(Ink.text).frame(width: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text(d.name).font(.system(size: 16, weight: .semibold)).foregroundStyle(Ink.text).lineLimit(1)
                    Text(Platform.label(d.plat)).font(.system(size: 13)).foregroundStyle(Ink.secondary)
                }
                Spacer()
                Image(systemName: "arrow.up.circle").font(.system(size: 20)).foregroundStyle(Ink.secondary)
            }
        }
    }

    private func status(symbol: String?, title: String, detail: String?) -> some View {
        Card {
            HStack(alignment: .top, spacing: 14) {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 24, weight: .light)).foregroundStyle(Ink.text)
                } else {
                    ProgressView().tint(Ink.text)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(Ink.text)
                    if let detail { Text(detail).font(.system(size: 14)).foregroundStyle(Ink.secondary) }
                }
            }
        }
    }
}
