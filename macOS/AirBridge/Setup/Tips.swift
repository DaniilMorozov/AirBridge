import AppKit
import SwiftUI

/// What AirBridge can do and which keys do it, by what you want to do. The same topics as on Windows (GuideWindow).
@MainActor final class TipsWindow: NSObject, NSWindowDelegate {
    static let shared = TipsWindow()
    private var window: NSWindow?

    /// Once, at the first start of a version that opens the tips by itself: whoever had devices paired before doesn't need them.
    func decide(usedBefore: Bool) {
        let d = UserDefaults.standard
        guard !d.bool(forKey: "AirBridge.tipsDecided") else { return }
        d.set(true, forKey: "AirBridge.tipsDecided")
        if usedBefore { d.set(true, forKey: "AirBridge.tipsShown") }
    }

    /// The first time another computer's pointer comes to this Mac: what it can do here. Once.
    func showFirstTime() {
        guard !UserDefaults.standard.bool(forKey: "AirBridge.tipsShown") else { return }
        UserDefaults.standard.set(true, forKey: "AirBridge.tipsShown")
        show()
    }

    func show() {
        AppWindows.closeMenuPanel()
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        if window == nil {
            let host = NSHostingView(rootView: TipsView())
            host.sizingOptions = []
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 560),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Tips and Shortcuts"
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            w.backgroundColor = NSColor(Ink.page)
            w.contentMinSize = NSSize(width: 660, height: 400)
            w.contentView = host
            w.delegate = self
            w.center()
            window = w
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) { window = nil }
}

private struct Tip: Identifiable {
    let what: String
    /// "⌘ C|⌘ V" = either; spaces join keys pressed together.
    var keys: String?
    var more: String?
    /// The same from a Windows or Linux keyboard.
    var pc: String?
    var pcMore: String?
    var id: String { what }
    init(_ what: String, _ keys: String? = nil, _ more: String? = nil, pc: String? = nil, pcMore: String? = nil) {
        self.what = what; self.keys = keys; self.more = more; self.pc = pc; self.pcMore = pcMore
    }
}

private struct Topic: Identifiable {
    let icon: String, title: String, intro: String, tips: [Tip]
    var id: String { title }

    static let all: [Topic] = [
        Topic(icon: "cursorarrow.motionlines", title: "One mouse, all devices",
              intro: "Push the pointer firmly through the side of the screen where the other device sits. It carries on there, and from there on to the next one.", tips: [
            Tip("Come back", nil, "Push back through the side you came in by."),
            Tip("Come back from anywhere", "esc esc esc", "Quickly, one after the other."),
            Tip("Any keyboard works", nil, "Went through the PC to the phone? Both keyboards type on the phone. Move the PC's own mouse and its keyboard is back there."),
            Tip("Choose the sides", nil, "Displays in AirBridge's menu. Two devices can share a side; pull the end of a tile to divide it."),
            Tip("Hold on to things", nil, "With the button held the pointer stays, so a selection or a screenshot can go right up to the edge."),
        ]),
        Topic(icon: "iphone", title: "Your phone from this keyboard",
              intro: "With the pointer on your Android phone, the keyboard is the phone's too. Click a text field and just type.", tips: [
            Tip("Home", "⌘", "Tap the left one on its own.", pc: "Win", pcMore: "Tap it on its own."),
            Tip("Back", "esc", pc: "Esc|Alt ←"),
            Tip("Open apps", "⌫", "While you aren't typing. F3 works too.", pc: "Win Tab"),
            Tip("The app before this one", "⌘ tab", pc: "Alt Tab"),
            Tip("All apps", "⌘ space", pc: "Win S"),
            Tip("Notifications", "right⌘", "Again for quick settings, again to close.", pc: "Win N", pcMore: "Again for quick settings, again to close."),
            Tip("Volume", "F11/F12", pc: "Vol−/Vol+", pcMore: "The keyboard's own keys."),
            Tip("Brightness", "F1/F2", pc: "Win F5/Win F6"),
            Tip("Music: back, play, next", "F7/F8/F9", pc: "Win F7/Win F8/Win F9"),
            Tip("Do Not Disturb", "F6", pc: "Win F10"),
            Tip("Scroll, swipe pages", nil, "Two fingers. Flick and lift, and the phone glides on."),
            Tip("Long press", "H", "While you aren't typing. Or click with two fingers.", pc: "H", pcMore: "While you aren't typing. Or right-click."),
            Tip("Drag", "D", "While you aren't typing. Or click and hold.", pc: "D", pcMore: "While you aren't typing. Or hold the left button."),
            Tip("Delete a word", "⌥ ⌫", pc: "Ctrl ⌫"),
            Tip("Delete the line", "⌘ ⌫", pc: "Shift Home ⌫"),
        ]),
        Topic(icon: "doc.on.clipboard", title: "Copy here, paste there",
              intro: "What you copy on one device is ready to paste on the others. It stays between your devices.", tips: [
            Tip("Text, pictures, files", "⌘ C|⌘ V", "Up to 25 MB for a picture, 100 MB for files."),
            Tip("A part of the screen", "⌃ ⇧ ⌘ 4", "Straight to the clipboard, so you can paste it on the phone."),
            Tip("From an Android phone by itself", nil, "Switch on Typing & Clipboard in AirBridge on the phone."),
            Tip("From an iPhone", nil, "Open AirBridge on it, or use its keyboard or Back Tap."),
            Tip("Keep something back", nil, "Clipboard filters: text that fits a rule is never sent. Passwords from password managers never are."),
        ]),
        Topic(icon: "paperplane", title: "Send files",
              intro: "Straight over your own Wi-Fi, at full speed, no size limit.", tips: [
            Tip("Drag them over", nil, "Drag files through the side of the screen and let go on the other device."),
            Tip("Drop dock", nil, "Drag files up to AirBridge in the menu bar."),
            Tip("From Finder", nil, "Right-click › Services › Send with AirBridge."),
            Tip("To a device without AirBridge", nil, "AirWeb shows a code. Any phone or computer opens it in its browser."),
        ]),
        Topic(icon: "rectangle.on.rectangle", title: "See a screen, take a call",
              intro: "Other devices in a window on this Mac.", tips: [
            Tip("The phone's screen", nil, "The … next to it › Mirror Screen. Click, type and scroll in it."),
            Tip("Another computer's screen", nil, "The … next to it › Show Screen."),
            Tip("Notifications", nil, "Answer, reply or clear them here; they go from the phone too."),
            Tip("Calls", nil, "They ring here. Answer, decline or mute from the call window."),
        ]),
    ]
}

struct TipsView: View {
    @State var topic = 0
    @State var pc = false
    /// Off for drawing the page into a picture.
    var scrolls = true

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(Topic.all.enumerated()), id: \.offset) { i, t in
                    Button { topic = i } label: {
                        HStack(spacing: 10) {
                            Image(systemName: t.icon).font(.system(size: 13)).frame(width: 20)
                            Text(t.title).font(.system(size: 13, weight: i == topic ? .semibold : .regular)).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(i == topic ? Ink.text : Ink.secondary)
                        .padding(.horizontal, 10)
                        .frame(height: 34)
                        .background(RoundedRectangle(cornerRadius: 8).fill(i == topic ? Ink.raised : .clear))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(i == topic ? .isSelected : [])
                }
                Spacer(minLength: 0)
            }
            .padding(EdgeInsets(top: 44, leading: 12, bottom: 12, trailing: 12))
            .frame(width: 292)
            .background(Ink.surface)
            if scrolls { ScrollView { page }.id(topic) } else { page.frame(maxHeight: .infinity, alignment: .top) }
        }
        .background(Ink.page)
        .foregroundStyle(Ink.text)
    }

    private var page: some View {
        let t = Topic.all[min(max(0, topic), Topic.all.count - 1)]
        return VStack(alignment: .leading, spacing: 0) {
            Text(t.title).font(.system(size: 23, weight: .semibold))
            Text(t.intro).font(.system(size: 13)).foregroundStyle(Ink.secondary).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6).padding(.bottom, 16)
            if t.tips.contains(where: { $0.pc != nil }) {
                // The phone takes either, whichever computer the pointer comes from.
                Picker("", selection: $pc) { Text("Mac keyboard").tag(false); Text("Windows keyboard").tag(true) }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 300).padding(.bottom, 12)
            }
            ForEach(t.tips.map { pc && $0.pc != nil ? Tip($0.what, $0.pc, $0.pcMore) : $0 }) { tip in
                Rectangle().fill(Ink.hairline).frame(height: 1)
                HStack(alignment: .center, spacing: 20) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tip.what).font(.system(size: 13, weight: .semibold))
                        if let more = tip.more {
                            Text(more).font(.system(size: 12)).foregroundStyle(Ink.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 0)
                    if let keys = tip.keys { caps(keys) }
                }
                .padding(.vertical, 10)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(EdgeInsets(top: 40, leading: 28, bottom: 28, trailing: 34))
        .frame(maxWidth: 620, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func caps(_ keys: String) -> some View {
        let each = keys.contains("/") // one key for each thing named, not a choice
        return HStack(spacing: 4) {
            ForEach(Array(keys.split(separator: each ? "/" : "|").enumerated()), id: \.offset) { i, way in
                if i > 0 { Text(each ? "·" : "or").font(.system(size: 11)).foregroundStyle(Ink.secondary).padding(.horizontal, 4) }
                ForEach(Array(way.split(separator: " ").enumerated()), id: \.offset) { _, k in
                    Text(k == "right⌘" ? "right ⌘" : String(k))
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 7)
                        .frame(minWidth: 26, minHeight: 24)
                        .background(RoundedRectangle(cornerRadius: 5).fill(Ink.raised))
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Ink.hairline, lineWidth: 1))
                }
            }
        }
        .fixedSize()
    }
}
