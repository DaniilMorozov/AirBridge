import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var name = ""
    @AppStorage(ClipboardSync.autoSendKey) private var sendOnOpen = true
    @AppStorage(NotifCenter.notifsKey) private var notifs = true
    @AppStorage(NotifCenter.callsKey) private var calls = true
    @AppStorage(NotifCenter.bannersKey) private var banners = true
    @State private var muted: [String] = []

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                        .submitLabel(.done)
                        .onSubmit { model.rename(name) }
                } header: { Text("This iPhone") } footer: {
                    Text("Your other devices show this name.")
                }

                Section {
                    Toggle("Send when I open AirBridge", isOn: $sendOnOpen)
                    NavigationLink {
                        ScrollView { BackTapGuide().padding(20) }
                            .background(PageBackground())
                            .navigationTitle("Double-tap to send")
                    } label: {
                        LabeledContent("Double-tap the back to send",
                                       value: model.sendRun?.viaShortcut == true && model.sendRun?.ok == true ? "On" : "Set up")
                    }
                    Button("Stop the “Allow Paste” question") { openAppSettings() }.foregroundStyle(Ink.text)
                } header: { Text("Clipboard") } footer: {
                    Text("iOS lets apps read the clipboard only while they are open. To send without being asked each time, open Settings › AirBridge › Paste from Other Apps and choose Allow.")
                }

                Section {
                    Toggle("Notifications from my devices", isOn: $notifs)
                    Toggle("Calls on my Android phone", isOn: $calls)
                    Toggle("Banners on this iPhone", isOn: $banners)
                } header: { Text("Alerts") } footer: {
                    Text("Shown while AirBridge is open or was just used.")
                }
                .onChange(of: notifs) { _, _ in NotifCenter.settingsChanged() }
                .onChange(of: calls) { _, _ in NotifCenter.settingsChanged() }

                if !muted.isEmpty {
                    Section {
                        ForEach(muted, id: \.self) { entry in
                            let parts = entry.split(separator: "|", maxSplits: 2).map(String.init)
                            let device = model.devices.first { $0.id == parts.first }?.name ?? "a device"
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(parts.count > 2 ? parts[2] : entry)
                                    Text("from \(device)").font(.caption).foregroundStyle(Ink.tertiary)
                                }
                                Spacer()
                                Button("Unmute") { NotifCenter.unmute(entry); muted = NotifCenter.mutedApps }
                            }
                        }
                    } header: { Text("Muted apps") } footer: {
                        Text("Hidden on this iPhone only. Press and hold a notification to mute its app.")
                    }
                }

                Section("Paired devices") {
                    if model.devices.isEmpty { Text("None yet").foregroundStyle(Ink.tertiary) }
                    ForEach(model.devices) { d in
                        HStack {
                            Image(systemName: Platform.symbol(d.plat)).frame(width: 26)
                            Text(d.name)
                            Spacer()
                            Text(d.connected ? "Connected" : "Offline").foregroundStyle(Ink.tertiary)
                        }
                        .swipeActions {
                            Button("Forget", role: .destructive) { PeerManager.shared.forget(peerId: d.id) }
                        }
                    }
                }

                Section {
                    LabeledContent("Version", value: Proto.appVersion)
                    Button("Show the setup guide again") {
                        UserDefaults.standard.set(false, forKey: "SetupDone")
                        model.setupDone = false
                    }
                    .foregroundStyle(Ink.text)
                }
            }
            .scrollContentBackground(.hidden)
            .background(PageBackground())
            // Switches: a mid-grey track when on, so the white thumb stands out (the app's white tint made both white).
            .tint(Ink.toggleOn)
            .navigationTitle("Settings")
            .onAppear { name = model.deviceName; muted = NotifCenter.mutedApps }
        }
    }

    private func openAppSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }
}
