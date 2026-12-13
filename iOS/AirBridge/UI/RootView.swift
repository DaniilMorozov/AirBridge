import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack(alignment: .bottom) {
            if model.setupDone {
                MainTabs()
            } else {
                SetupView()
            }
            if let toast = model.toast {
                ToastView(text: toast)
                    .padding(.bottom, model.setupDone ? 96 : 32)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3), value: model.toast)
        .sheet(item: Binding(get: { model.prompt }, set: { if $0 == nil, let p = model.prompt { PeerManager.shared.respondToPairing(promptId: p.id, accept: false) } })) { p in
            PairPromptView(prompt: p)
                .presentationDetents([.medium])
                .presentationBackground(.ultraThinMaterial)
                .interactiveDismissDisabled(p.waiting)
        }
    }
}

struct MainTabs: View {
    @Environment(AppModel.self) private var model
    /// Test hook: `-AirBridgeTab <0-3>` opens on that tab.
    @State private var tab = UserDefaults.standard.integer(forKey: "AirBridgeTab")

    var body: some View {
        TabView(selection: $tab) {
            Tab(tr("Devices"), systemImage: "point.3.connected.trianglepath.dotted", value: 0) { HomeView() }
            Tab(tr("Alerts"), systemImage: "bell", value: 1) { AlertsView() }
                .badge(model.unreadCount + model.calls.count)
            Tab(tr("Files"), systemImage: "folder", value: 2) { FilesView() }
            Tab(tr("Settings"), systemImage: "gearshape", value: 3) { SettingsView() }
        }
        .tint(Ink.text)
    }
}

/// The 6 digits to compare with the other device (§3.3, mode `confirm`).
struct PairPromptView: View {
    let prompt: PairPrompt

    var body: some View {
        VStack(spacing: 22) {
            Image(systemName: Platform.symbol(prompt.peerPlat)).font(.system(size: 34, weight: .light)).foregroundStyle(Ink.text)
            VStack(spacing: 6) {
                Text(tr("Pair with {0}", prompt.peerName)).font(.system(size: 20, weight: .semibold)).foregroundStyle(Ink.text)
                Text(prompt.waiting ? tr("Now accept on {0}.", prompt.peerName) : tr("Check that {0} shows the same code.", prompt.peerName))
                    .font(.system(size: 14)).foregroundStyle(Ink.secondary).multilineTextAlignment(.center)
            }
            Text(spaced(prompt.digits))
                .font(.system(size: 44, weight: .semibold, design: .monospaced))
                .foregroundStyle(Ink.text)
                .padding(.vertical, 6)
            if prompt.waiting {
                ProgressView().tint(Ink.text)
                Button(tr("Cancel")) { PeerManager.shared.respondToPairing(promptId: prompt.id, accept: false) }
                    .buttonStyle(PillButtonStyle(filled: false))
            } else {
                HStack(spacing: 12) {
                    Button(tr("Cancel")) { PeerManager.shared.respondToPairing(promptId: prompt.id, accept: false) }
                        .buttonStyle(PillButtonStyle(filled: false))
                    Button(tr("They match")) { PeerManager.shared.respondToPairing(promptId: prompt.id, accept: true) }
                        .buttonStyle(PillButtonStyle())
                }
            }
        }
        .padding(24)
    }

    private func spaced(_ d: String) -> String {
        d.count == 6 ? "\(d.prefix(3)) \(d.suffix(3))" : d
    }
}
