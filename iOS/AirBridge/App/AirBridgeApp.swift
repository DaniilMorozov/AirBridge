import SwiftUI
import UserNotifications

@main
struct AirBridgeApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase
    @State private var model = AppModel.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    guard url.scheme == "airbridge" else { return }
                    let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                    switch url.host {
                    case "pair": PeerManager.shared.pair(link: url)
                    case "send": ClipboardSync.shared.requestSend(to: q.first { $0.name == "to" }?.value)
                    case "remote": if let id = q.first(where: { $0.name == "id" })?.value { model.openRemote = .device(id) }
                    default: break
                    }
                }
        }
        .onChange(of: phase) { _, now in
            switch now {
            case .active:
                PeerManager.shared.appBecameActive()
                ClipboardSync.shared.appBecameActive()
                model.loadReceived()
                Surfaces.appActive(true)
            case .background:
                Surfaces.appActive(false)
                Background.keepAliveBriefly()
            default:
                break
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        // Builds before the share sheet kept these in the app's private Keychain group; the share sheet needs them too.
        SharedKeychain.moveToSharedGroup(service: "com.shazan.AirBridge.identity")
        SharedKeychain.moveToSharedGroup(service: "com.shazan.AirBridge.peers")
        ClipboardInbox.purgeOld()
        Outbox.purge()
        #if DEBUG
        if FakeBroadcast.runIfAsked() { return true }
        #endif
        Surfaces.start()
        if AppModel.shared.setupDone { Start.network() }
        return true
    }

    /// Banners show while AirBridge is open too.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}

/// Starts the network half once (after the setup guide, or at launch when setup is done).
@MainActor enum Start {
    private static var started = false
    static func network() {
        guard !started else { return }
        started = true
        RemoteHub.start()
        PeerManager.shared.start()
        ClipboardSync.shared.start()
        BatterySharer.shared.start()
    }
}

/// iOS suspends an app soon after it leaves the screen. A transfer in flight gets the extra half minute iOS grants, then
/// the sockets go with the app; everything reconnects when AirBridge comes back.
@MainActor enum Background {
    private static var task: UIBackgroundTaskIdentifier = .invalid

    static func keepAliveBriefly() {
        guard task == .invalid else { return }
        let busy = AppModel.shared.transfers.contains { if case .active = $0.phase { return true }; if case .waiting = $0.phase { return true }; return false }
        guard busy else { return }
        task = UIApplication.shared.beginBackgroundTask(withName: "transfers") { end() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 25) { end() }
    }

    private static func end() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}
