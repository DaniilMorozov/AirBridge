import Foundation
import SwiftUI
import Combine
#if os(macOS)
import AppKit
#endif

/// The app in the user's language. English is the key; the other languages are in Words.json, made from i18n/*.json, the same lists
/// for every system (tools/i18n/build.py). What has no translation yet stays English.
nonisolated func tr(_ english: String, _ with: Any?...) -> String {
    var s = Words.find(english)
    for (i, v) in with.enumerated() { s = s.replacingOccurrences(of: "{\(i)}", with: v.map { "\($0)" } ?? "") }
    return s
}

@MainActor
final class Language: ObservableObject {
    static let shared = Language()
    /// Code and own name, in the order the list shows them; "" = as the system is set.
    nonisolated static let choices: [(code: String, name: String)] = [
        ("", ""), ("en", "English"), ("hi", "हिन्दी"), ("bn", "বাংলা"), ("ta", "தமிழ்"), ("te", "తెలుగు"),
        ("mr", "मराठी"), ("gu", "ગુજરાતી"), ("kn", "ಕನ್ನಡ"), ("de", "Deutsch"), ("fr", "Français"),
    ]
    @Published var chosen: String = Words.chosen {
        didSet {
            #if os(macOS)
            let titles = NSApp.windows.compactMap { w in Words.key(w.title).map { (w, $0) } }
            #endif
            // In the shared Keychain: the keyboard, the share sheet and the widgets read it too.
            SharedKeychain.set(Data(chosen.utf8), service: Words.chosenKey, account: "app")
            Words.reload()
            #if os(macOS)
            for (w, key) in titles { w.title = tr(key) } // the open windows' titles change along
            #endif
        }
    }
    static func name(_ code: String) -> String { code.isEmpty ? tr("Same as the system") : choices.first { $0.code == code }?.name ?? code }
}

nonisolated enum Words {
    static let chosenKey = "AirBridge.language"
    private static let lock = NSLock()
    nonisolated(unsafe) private static var list: [String: String]?

    static var chosen: String { SharedKeychain.string(service: chosenKey, account: "app") ?? "" }

    static var code: String {
        let c = chosen
        let want = c.isEmpty ? String((Locale.preferredLanguages.first ?? "en").prefix(2)) : c
        return Language.choices.contains { $0.code == want } ? want : "en"
    }

    static func reload() { lock.lock(); list = nil; lock.unlock() }

    private static func words() -> [String: String] {
        lock.lock(); defer { lock.unlock() }
        if let list { return list }
        var d: [String: String] = [:]
        if code != "en", let u = Bundle.main.url(forResource: "Words", withExtension: "json"), let raw = try? Data(contentsOf: u),
           let all = try? JSONSerialization.jsonObject(with: raw) as? [String: [String: String]] { d = all[code] ?? [:] }
        list = d
        return d
    }

    /// The English for a text shown now (a window's title), nil when it is none of ours.
    static func key(_ shown: String) -> String? {
        let d = words()
        return d.isEmpty ? (shown.isEmpty ? nil : shown) : d.first { $0.value == shown }?.key
    }

    static func find(_ english: String) -> String {
        let d = words()
        if d.isEmpty { return english }
        if let t = d[english] { return t }
        // One translation for "this PC", "this Mac", "this computer", and with or without the dots of a menu.
        var same = english
        for a in ["PC", "Mac", "iPhone"] { same = same.replacingOccurrences(of: "his \(a)", with: "his computer") }
        if let t = d[same] { return t }
        for end in ["…", "."] {
            if same.hasSuffix(end) { if let t = d[String(same.dropLast())] { return t + end } }
            else if let t = d[same + end] { return t.hasSuffix(end) || t.hasSuffix("।") ? String(t.dropLast()) : t }
        }
        return english
    }
}

/// Draws what is in it again when the language changes.
struct LanguageRoot<Content: View>: View {
    @ObservedObject private var language = Language.shared
    @ViewBuilder let content: () -> Content
    var body: some View { content().id(language.chosen) }
}
