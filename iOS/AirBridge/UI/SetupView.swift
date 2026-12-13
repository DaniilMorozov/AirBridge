import SwiftUI

/// First-run guide, in the same order and look as the Mac, Windows and Linux ones: what AirBridge does, a name for this
/// iPhone, the permissions it needs (each explained before iOS asks), then pairing.
struct SetupView: View {
    @Environment(AppModel.self) private var model
    /// Test hook: `-AirBridgeSetupStep <n>` opens the guide on that page.
    @State private var step = UserDefaults.standard.integer(forKey: "AirBridgeSetupStep")
    @State private var name = ""
    @State private var pairing = false

    private let last = 7

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(0...last, id: \.self) { i in
                    Capsule().fill(i <= step ? Ink.text : Ink.hairline).frame(height: 3)
                }
            }
            .padding(.horizontal, 24).padding(.top, 12)

            TabView(selection: $step) {
                welcome.tag(0)
                naming.tag(1)
                network.tag(2)
                alerts.tag(3)
                clipboard.tag(4)
                backTap.tag(5)
                reach.tag(6)
                pair.tag(7)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(.spring(duration: 0.35), value: step)
        }
        .background(PageBackground())
        .sheet(isPresented: $pairing) { PairSheet().presentationBackground(.ultraThinMaterial) }
        .onAppear { name = Identity.hasCustomName ? Identity.name : "" }
    }

    // MARK: Pages

    private var welcome: some View {
        page(symbol: "point.3.connected.trianglepath.dotted", title: tr("AirBridge on your iPhone"),
             text: "Send your clipboard, photos and files to your Mac, Windows PC, Linux computer and Android phone, and see their notifications and calls here. Everything stays on your network, encrypted end to end.") {
            Button(tr("Get started")) { step = 1 }.buttonStyle(PillButtonStyle())
        }
    }

    private var naming: some View {
        page(symbol: "iphone", title: tr("Name this iPhone"),
             text: "Your other devices show this name. iOS doesn't tell apps the name you gave your phone, so type it once here.") {
            VStack(spacing: 14) {
                TextField("e.g. Asha's iPhone", text: $name)
                    .font(.system(size: 17))
                    .padding(14)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Ink.hairline, lineWidth: 1))
                    .submitLabel(.next)
                    .onSubmit(saveName)
                Button(tr("Continue"), action: saveName).buttonStyle(PillButtonStyle())
            }
        }
    }

    private var network: some View {
        page(symbol: "wifi", title: tr("Find your devices"),
             text: "AirBridge talks to your devices directly over this Wi-Fi, never through a server. iOS will ask to let AirBridge find devices on your local network: choose Allow.") {
            Button(tr("Continue")) {
                Start.network()
                step = 3
            }
            .buttonStyle(PillButtonStyle())
        }
    }

    private var alerts: some View {
        page(symbol: "bell.badge", title: tr("Notifications"),
             text: "Get a banner when a file arrives, and see your Android phone's calls and notifications. You can turn each of these off later.") {
            VStack(spacing: 10) {
                Button(tr("Allow notifications")) {
                    Task {
                        _ = await LocalAlerts.requestPermission()
                        step = 4
                    }
                }
                .buttonStyle(PillButtonStyle())
                Button(tr("Not now")) { step = 4 }.buttonStyle(PillButtonStyle(filled: false))
            }
        }
    }

    private var clipboard: some View {
        page(symbol: "doc.on.clipboard", title: tr("Clipboard without questions"),
             text: "AirBridge sends what you copied when you open it. iOS asks \"Allow Paste?\" every time unless you allow it once:\n\n1. Tap Try it below and choose Allow Paste.\n2. Tap Open Settings, then Paste from Other Apps › Allow.") {
            VStack(spacing: 10) {
                Button(tr("Try it")) { _ = UIPasteboard.general.string }.buttonStyle(PillButtonStyle(filled: false))
                Button(tr("Open Settings")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .buttonStyle(PillButtonStyle(filled: false))
                Button(tr("Continue")) { step = 5 }.buttonStyle(PillButtonStyle())
            }
        }
    }

    private var backTap: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("Double-tap the back to send")).font(.system(size: 30, weight: .bold)).foregroundStyle(Ink.text)
            Text("Copy, tap the back of your iPhone twice, and it's on your computer.")
                .font(.system(size: 16)).foregroundStyle(Ink.secondary)
            ScrollView { BackTapGuide(compact: true) }.scrollIndicators(.hidden)
            Button(model.sendRun?.ok == true ? tr("Continue") : tr("Skip for now")) { step = 6 }
                .buttonStyle(PillButtonStyle(filled: model.sendRun?.ok == true))
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, 28)
    }

    private var reach: some View {
        page(symbol: "dot.radiowaves.left.and.right", title: tr("Stay reachable"),
             text: "iOS pauses AirBridge when you leave it. With Bluetooth, your computers can wake it for a few seconds when something is waiting: what you copied, a new notification, a file.\n\nOnly a tiny signal goes over Bluetooth. Everything else stays on your Wi-Fi.") {
            VStack(spacing: 10) {
                Button(tr("Turn on")) {
                    UserDefaults.standard.set(true, forKey: WakeLink.key)
                    WakeLink.shared.refresh()
                    step = 7
                }
                .buttonStyle(PillButtonStyle())
                Button(tr("Not now")) { step = 7 }.buttonStyle(PillButtonStyle(filled: false))
            }
        }
    }

    private var pair: some View {
        page(symbol: "qrcode.viewfinder", title: tr("Pair a device"),
             text: "Open AirBridge on your computer or Android phone. Scan its pairing code, or pick it from the devices nearby.") {
            VStack(spacing: 10) {
                if !model.devices.isEmpty {
                    Card(padding: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(model.devices) { d in
                                Label(d.name, systemImage: Platform.symbol(d.plat)).foregroundStyle(Ink.text)
                            }
                        }
                    }
                }
                Button(model.devices.isEmpty ? tr("Pair a device") : tr("Pair another")) { pairing = true }
                    .buttonStyle(PillButtonStyle(filled: model.devices.isEmpty))
                Button(model.devices.isEmpty ? tr("Skip for now") : tr("Done")) { model.finishSetup() }
                    .buttonStyle(PillButtonStyle(filled: !model.devices.isEmpty))
            }
        }
    }

    private func saveName() {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { model.rename(t) }
        step = 2
    }

    private func page<Actions: View>(symbol: String, title: String, text: String, @ViewBuilder actions: () -> Actions) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer()
            Image(systemName: symbol).font(.system(size: 44, weight: .ultraLight)).foregroundStyle(Ink.text)
                .frame(width: 84, height: 84)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Ink.hairline, lineWidth: 1))
            Text(title).font(.system(size: 30, weight: .bold)).foregroundStyle(Ink.text)
            Text(text).font(.system(size: 16)).foregroundStyle(Ink.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer()
            actions()
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 28)
    }
}
