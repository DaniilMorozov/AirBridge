import UIKit

/// One notification from another device (§13.1).
struct RemoteNotif: Identifiable, Equatable {
    struct Msg: Equatable { let from: String?; let me: Bool; let text: String }
    struct Act: Equatable { let i: Int; let label: String }

    var id: String { "\(peerId)|\(key)" }
    let peerId: String
    var peerName: String
    let key: String
    var pkg: String
    var app: String
    var title: String
    var text: String
    var sub: String?
    var ts: Date
    var cat: String
    var conv: String?
    var msgs: [Msg]
    var reply: Bool
    var replyLabel: String?
    var acts: [Act]
    /// `ongoing` / `silent` status entries never ring or count as unread.
    var kind: String?

    var isStatus: Bool { kind != nil }
}

/// A call on another device (§13.3).
struct RemoteCall: Equatable {
    let peerId: String
    var peerName: String
    let id: String
    var state: String
    var name: String?
    var number: String?
    var since: Date?
    var muted: Bool
    var speaker: Bool
    var can: [String]

    var caller: String { name ?? number ?? tr("Unknown caller") }
}

/// Notifications and calls from other devices (§13 as a sink): kept per device, listed in the Alerts tab, and shown as
/// banners on this iPhone while AirBridge runs.
enum NotifCenter {
    static let notifsKey = "NotifsEnabled"
    static let callsKey = "CallsEnabled"
    static let bannersKey = "NotifBanners"

    static var notifsEnabled: Bool { UserDefaults.standard.object(forKey: notifsKey) as? Bool ?? true }
    static var callsEnabled: Bool { UserDefaults.standard.object(forKey: callsKey) as? Bool ?? true }
    static var bannersEnabled: Bool { UserDefaults.standard.object(forKey: bannersKey) as? Bool ?? true }

    // MARK: Hiding (this iPhone only; the notification still shows on its own device)

    /// "Mute <app>": every notification of that app from that device. Stored as "peerId|pkg|app name".
    static let mutedKey = "NotifMutedApps"
    /// "Don't show this again": one exact notification (same app, title and text), as on the Mac and Windows.
    static let blockedKey = "NotifBlockedExact"

    static var mutedApps: [String] { UserDefaults.standard.stringArray(forKey: mutedKey) ?? [] }

    static func isMuted(_ peerId: String, _ pkg: String) -> Bool {
        mutedApps.contains { $0.hasPrefix("\(peerId)|\(pkg)|") }
    }

    private static func exactKey(_ n: RemoteNotif) -> String { "\(n.peerId)|\(n.pkg)|\(n.title)|\(n.text)" }

    private static func isBlocked(_ n: RemoteNotif) -> Bool {
        (UserDefaults.standard.stringArray(forKey: blockedKey) ?? []).contains(exactKey(n))
    }

    static func mute(_ n: RemoteNotif) {
        var list = mutedApps
        list.append("\(n.peerId)|\(n.pkg)|\(n.app.isEmpty ? n.pkg : n.app)")
        UserDefaults.standard.set(list, forKey: mutedKey)
        let model = AppModel.shared
        for (id, other) in model.notifs where other.peerId == n.peerId && other.pkg == n.pkg {
            model.notifs[id] = nil
            LocalAlerts.remove(id: "n-\(id)")
        }
        model.notice(tr("{0} muted on this iPhone", n.app.isEmpty ? tr("That app") : n.app))
    }

    static func unmute(_ entry: String) {
        UserDefaults.standard.set(mutedApps.filter { $0 != entry }, forKey: mutedKey)
    }

    static func block(_ n: RemoteNotif) {
        var list = UserDefaults.standard.stringArray(forKey: blockedKey) ?? []
        list.append(exactKey(n))
        UserDefaults.standard.set(Array(list.suffix(500)), forKey: blockedKey)
        AppModel.shared.notifs[n.id] = nil
        LocalAlerts.remove(id: "n-\(n.id)")
    }

    /// Network queue: hand over to the main actor.
    nonisolated static func receive(from peer: PeerInfo, _ msg: [String: Any]) {
        nonisolated(unsafe) let m = msg
        onMain { NotifCenter.handle(peer, m) }
    }

    /// Ready peers changed: tell sources what this iPhone wants (`notif_sub`), forget what left.
    nonisolated static func peersChanged(_ peers: [PeerInfo]) {
        onMain {
            let model = AppModel.shared
            let ids = Set(peers.map(\.id))
            let newSources = peers.filter { ($0.caps.contains("notif_source") || $0.caps.contains("call_source")) && !model.subscribed.contains($0.id) }
            model.subscribed = model.subscribed.intersection(ids)
            for p in newSources {
                model.subscribed.insert(p.id)
                sendSub(to: p.id)
            }
            model.notifs = model.notifs.filter { ids.contains($0.value.peerId) }
            model.calls = model.calls.filter { ids.contains($0.key) }
            ClipboardSync.shared.peersChanged(peers)
        }
    }

    static func sendSub(to peerId: String) {
        PeerManager.shared.send(to: peerId, ["t": "notif_sub", "notifs": notifsEnabled, "calls": callsEnabled])
    }

    /// The user flipped a switch: every source hears it (a `true` makes it resync).
    static func settingsChanged() {
        for p in PeerManager.shared.peers() where p.caps.contains("notif_source") || p.caps.contains("call_source") {
            sendSub(to: p.id)
        }
        let model = AppModel.shared
        if !notifsEnabled { model.notifs.removeAll() }
        if !callsEnabled { model.calls.removeAll() }
    }

    private static func handle(_ peer: PeerInfo, _ msg: [String: Any]) {
        let model = AppModel.shared
        let t = msg.str("t") ?? ""
        switch t {
        case "notif_state":
            if msg.bool("notifs") == false { model.removeNotifs(of: peer.id) }
            if msg.bool("calls") == false { model.calls[peer.id] = nil }
        case "notif_reset":
            model.removeNotifs(of: peer.id)
        case "notif_icon":
            if let pkg = msg.str("pkg"), let b64 = msg.str("png"), let data = Data(base64Encoded: b64), let img = UIImage(data: data) {
                model.icons["\(peer.id)|\(pkg)"] = img
            }
        case "notif_post":
            guard notifsEnabled, let n = parse(peer, msg) else { return }
            guard !isMuted(peer.id, n.pkg), !isBlocked(n) else { return }
            let isNew = model.notifs[n.id] == nil
            model.notifs[n.id] = n
            model.order[peer.id, default: []].removeAll { $0 == n.key }
            model.order[peer.id, default: []].insert(n.key, at: 0)
            if msg.bool("alert") == true, !n.isStatus { banner(n, fresh: isNew) }
        case "notif_remove":
            if let key = msg.str("key") {
                model.notifs["\(peer.id)|\(key)"] = nil
                LocalAlerts.remove(id: "n-\(peer.id)|\(key)")
            }
        case "notif_order":
            if let keys = msg["keys"] as? [String] { model.order[peer.id] = keys }
        case "notif_result":
            if msg.bool("ok") == false {
                let why: String
                switch msg.str("reason") {
                case "gone": why = tr("That notification is gone")
                case "no_reply": why = tr("That notification can't be answered")
                case "off": why = tr("{0} stopped sharing notifications", peer.name)
                default: why = tr("{0} couldn't do that", peer.name)
                }
                model.notice(why)
            }
        case "call_state":
            guard callsEnabled, let id = msg.str("id"), let state = msg.str("state") else { return }
            if state == "ended" {
                model.calls[peer.id] = nil
                LocalAlerts.remove(id: "call-\(peer.id)")
                return
            }
            let call = RemoteCall(peerId: peer.id, peerName: peer.name, id: id, state: state, name: msg.str("name"),
                                  number: msg.str("number"),
                                  since: msg.int64("since").map { Date(timeIntervalSince1970: Double($0) / 1000) },
                                  muted: msg.bool("muted") ?? false, speaker: msg.bool("speaker") ?? false,
                                  can: (msg["can"] as? [String]) ?? [])
            let wasRinging = model.calls[peer.id]?.state == "ringing" && model.calls[peer.id]?.id == id
            model.calls[peer.id] = call
            if state == "ringing", !wasRinging, bannersEnabled {
                LocalAlerts.post(id: "call-\(peer.id)", title: tr("Call on {0}", peer.name), body: call.caller, thread: "calls")
            } else if state != "ringing" {
                LocalAlerts.remove(id: "call-\(peer.id)")
            }
        case "call_result":
            if msg.bool("ok") == false { model.notice(tr("{0} couldn't do that", peer.name)) }
        default:
            break
        }
    }

    private static func parse(_ peer: PeerInfo, _ msg: [String: Any]) -> RemoteNotif? {
        guard let key = msg.str("key"), !key.isEmpty, key.count <= 64 else { return nil }
        let msgs = ((msg["msgs"] as? [[String: Any]]) ?? []).compactMap { m -> RemoteNotif.Msg? in
            guard let text = m.str("text") else { return nil }
            return RemoteNotif.Msg(from: m.str("from"), me: m.bool("me") ?? false, text: text)
        }
        let acts = ((msg["acts"] as? [[String: Any]]) ?? []).compactMap { a -> RemoteNotif.Act? in
            guard let i = a.int("i"), let label = a.str("label") else { return nil }
            return RemoteNotif.Act(i: i, label: label)
        }
        return RemoteNotif(peerId: peer.id, peerName: peer.name, key: key, pkg: msg.str("pkg") ?? "", app: msg.str("app") ?? "",
                           title: String((msg.str("title") ?? "").prefix(200)), text: String((msg.str("text") ?? "").prefix(2000)),
                           sub: msg.str("sub"), ts: msg.int64("ts").map { Date(timeIntervalSince1970: Double($0) / 1000) } ?? Date(),
                           cat: msg.str("cat") ?? "other", conv: msg.str("conv"), msgs: msgs, reply: msg.bool("reply") ?? false,
                           replyLabel: msg.str("reply_label"), acts: acts, kind: msg.str("kind"))
    }

    private static func banner(_ n: RemoteNotif, fresh: Bool) {
        guard bannersEnabled else { return }
        let title = n.title.isEmpty ? n.app : n.title
        let body = n.text.isEmpty ? n.app : n.text
        LocalAlerts.post(id: "n-\(n.id)", title: title, body: body, thread: "\(n.peerId)|\(n.pkg)",
                         userInfo: ["peer": n.peerId, "key": n.key])
    }

    // MARK: Commands (§13.2)

    static func dismiss(_ n: RemoteNotif) {
        PeerManager.shared.send(to: n.peerId, ["t": "notif_dismiss", "key": n.key])
        AppModel.shared.notifs[n.id] = nil
        LocalAlerts.remove(id: "n-\(n.id)")
    }

    static func reply(_ n: RemoteNotif, text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        PeerManager.shared.send(to: n.peerId, ["t": "notif_reply", "key": n.key, "text": String(t.prefix(4000))])
    }

    static func action(_ n: RemoteNotif, _ a: RemoteNotif.Act) {
        PeerManager.shared.send(to: n.peerId, ["t": "notif_action", "key": n.key, "i": a.i])
    }

    static func open(_ n: RemoteNotif) {
        PeerManager.shared.send(to: n.peerId, ["t": "notif_open", "key": n.key])
    }

    static func call(_ c: RemoteCall, _ op: String) {
        PeerManager.shared.send(to: c.peerId, ["t": "call_action", "id": c.id, "op": op])
    }
}
