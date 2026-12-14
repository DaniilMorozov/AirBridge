import SwiftUI

/// Notifications and calls from the other devices (§13).
struct AlertsView: View {
    @Environment(AppModel.self) private var model

    private var sources: [PeerInfo] {
        model.readyPeers.filter { p in model.notifs.values.contains { $0.peerId == p.id } }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(model.calls.values.sorted { $0.peerName < $1.peerName }, id: \.id) { CallCard(call: $0) }
                    if sources.isEmpty && model.calls.isEmpty { empty }
                    ForEach(sources) { p in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Eyebrow(text: p.name)
                                Spacer()
                                let mine = model.notifList(for: p.id).filter { !$0.isStatus }
                                if mine.count > 1 {
                                    Button(tr("Clear all")) { for n in mine { NotifCenter.dismiss(n) } }
                                        .font(.system(size: 13, weight: .medium)).foregroundStyle(Ink.secondary)
                                }
                            }
                            ForEach(model.notifList(for: p.id)) { NotifCard(notif: $0) }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .animation(.spring(duration: 0.3), value: model.notifs.count)
            }
            .scrollIndicators(.hidden)
            .background(PageBackground())
            .navigationTitle(tr("Alerts"))
        }
    }

    private var empty: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: "bell.slash").font(.system(size: 22, weight: .light)).foregroundStyle(Ink.tertiary)
                Text(tr("Nothing here")).font(.system(size: 16, weight: .semibold)).foregroundStyle(Ink.text)
                Text(tr("Notifications and calls from your Android phone and your computers show up here while AirBridge is open."))
                    .font(.system(size: 14)).foregroundStyle(Ink.secondary)
            }
        }
        .padding(.top, 8)
    }
}

struct NotifCard: View {
    @Environment(AppModel.self) private var model
    let notif: RemoteNotif
    @State private var expanded = false
    @State private var replyText = ""

    var body: some View {
        Card(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    icon
                    Text(notif.app.isEmpty ? notif.peerName : notif.app).font(.system(size: 12, weight: .medium)).foregroundStyle(Ink.secondary)
                    Spacer()
                    Text(notif.ts, format: .relative(presentation: .named, unitsStyle: .abbreviated)).font(.system(size: 11)).foregroundStyle(Ink.tertiary)
                    if !notif.isStatus {
                        Button { NotifCenter.dismiss(notif) } label: {
                            Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Ink.tertiary)
                                .frame(width: 26, height: 26).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                if !notif.title.isEmpty {
                    Text(notif.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Ink.text).lineLimit(expanded ? nil : 1)
                }
                if expanded && !notif.msgs.isEmpty {
                    ForEach(Array(notif.msgs.enumerated()), id: \.offset) { _, m in
                        Text("\(m.me ? tr("You") : (m.from ?? "")): \(m.text)").font(.system(size: 14)).foregroundStyle(Ink.secondary)
                    }
                } else if !notif.text.isEmpty {
                    Text(notif.text).font(.system(size: 14)).foregroundStyle(Ink.secondary).lineLimit(expanded ? nil : 2)
                }
                if expanded { actions }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.spring(duration: 0.25)) { expanded.toggle() } }
        .opacity(notif.isStatus ? 0.7 : 1)
        .contextMenu {
            if !notif.isStatus { Button { NotifCenter.dismiss(notif) } label: { Label(tr("Clear"), systemImage: "xmark") } }
            Button { NotifCenter.open(notif) } label: { Label(tr("Open on {0}", notif.peerName), systemImage: "arrow.up.forward.app") }
            Divider()
            Button { NotifCenter.block(notif) } label: { Label(tr("Don't Show This Again"), systemImage: "eye.slash") }
            Button(role: .destructive) { NotifCenter.mute(notif) } label: {
                Label(tr("Mute {0}", notif.app.isEmpty ? tr("This App") : notif.app), systemImage: "bell.slash")
            }
        }
    }

    @ViewBuilder private var icon: some View {
        if let img = model.icons["\(notif.peerId)|\(notif.pkg)"] {
            Image(uiImage: img).resizable().frame(width: 18, height: 18).clipShape(RoundedRectangle(cornerRadius: 5))
        } else {
            Image(systemName: "app.badge").font(.system(size: 13)).foregroundStyle(Ink.tertiary).frame(width: 18, height: 18)
        }
    }

    @ViewBuilder private var actions: some View {
        if notif.reply {
            HStack(spacing: 8) {
                TextField(notif.replyLabel ?? tr("Reply"), text: $replyText)
                    .font(.system(size: 14))
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .background(Ink.raised, in: Capsule())
                    .submitLabel(.send)
                    .onSubmit(sendReply)
                Button(action: sendReply) {
                    Image(systemName: "arrow.up").font(.system(size: 14, weight: .bold)).foregroundStyle(Ink.onPill)
                        .frame(width: 34, height: 34).background(Ink.pill, in: Circle())
                }
                .disabled(replyText.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        if !notif.acts.isEmpty || !notif.isStatus {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(notif.acts, id: \.i) { a in
                        chip(a.label) { NotifCenter.action(notif, a) }
                    }
                    chip(tr("Open on {0}", notif.peerName)) { NotifCenter.open(notif) }
                }
            }
        }
    }

    private func chip(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Ink.text)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Ink.raised, in: Capsule())
                .overlay(Capsule().strokeBorder(Ink.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func sendReply() {
        NotifCenter.reply(notif, text: replyText)
        replyText = ""
        model.notice(tr("Reply sent"))
    }
}

struct CallCard: View {
    let call: RemoteCall

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Image(systemName: call.state == "ringing" ? "phone.arrow.down.left" : "phone.fill")
                        .font(.system(size: 22, weight: .light)).foregroundStyle(Ink.text)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(call.caller).font(.system(size: 18, weight: .semibold)).foregroundStyle(Ink.text)
                        Group {
                            if call.state == "active", let since = call.since {
                                Text(call.peerName + " · ") + Text(since, style: .timer)
                            } else {
                                Text(call.state == "ringing" ? tr("Incoming call · {0}", call.peerName) : tr("On hold · {0}", call.peerName))
                            }
                        }
                        .font(.system(size: 13)).foregroundStyle(Ink.secondary)
                    }
                }
                HStack(spacing: 10) {
                    if call.can.contains("decline") { Button(tr("Decline")) { NotifCenter.call(call, "decline") }.buttonStyle(PillButtonStyle(filled: false)) }
                    if call.can.contains("answer") { Button(tr("Answer")) { NotifCenter.call(call, "answer") }.buttonStyle(PillButtonStyle()) }
                    if call.can.contains("mute") {
                        Button(call.muted ? tr("Unmute") : tr("Mute")) { NotifCenter.call(call, call.muted ? "unmute" : "mute") }
                            .buttonStyle(PillButtonStyle(filled: false))
                    }
                    if call.can.contains("speaker") {
                        Button(call.speaker ? tr("Earpiece") : tr("Speaker")) { NotifCenter.call(call, call.speaker ? "speaker_off" : "speaker_on") }
                            .buttonStyle(PillButtonStyle(filled: false))
                    }
                    if call.can.contains("end") { Button(tr("End")) { NotifCenter.call(call, "end") }.buttonStyle(PillButtonStyle()) }
                }
                Text(tr("The call's sound stays on {0}.", call.peerName)).font(.system(size: 12)).foregroundStyle(Ink.tertiary)
            }
        }
    }
}
