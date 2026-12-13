import Foundation

/// USB HID usages (page 0x07, §8.4) and the keys a typed character takes on a US keyboard, which is what every target
/// expects: `hid` says which key, `text` what it produces.
nonisolated enum KeyTable {
    static let enter = 0x28, esc = 0x29, backspace = 0x2A, tab = 0x2B, space = 0x2C
    static let forwardDelete = 0x4C, home = 0x4A, end = 0x4D, pageUp = 0x4B, pageDown = 0x4E
    static let right = 0x4F, left = 0x50, down = 0x51, up = 0x52
    static let f5 = 0x3E

    /// `key.mods` bits (§8.3).
    enum Mod { static let shift = 1, ctrl = 2, alt = 4, gui = 8, caps = 16 }

    private static let plain: [Character: Int] = {
        var m: [Character: Int] = [:]
        for (i, c) in "abcdefghijklmnopqrstuvwxyz".enumerated() { m[c] = 0x04 + i }
        for (i, c) in "1234567890".enumerated() { m[c] = 0x1E + i }
        m["\n"] = enter; m["\t"] = tab; m[" "] = space
        for (c, h) in [("-", 0x2D), ("=", 0x2E), ("[", 0x2F), ("]", 0x30), ("\\", 0x31), (";", 0x33), ("'", 0x34),
                       ("`", 0x35), (",", 0x36), (".", 0x37), ("/", 0x38)] as [(Character, Int)] { m[c] = h }
        return m
    }()

    private static let shifted: [Character: Character] = [
        "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8", "(": "9", ")": "0",
        "_": "-", "+": "=", "{": "[", "}": "]", "|": "\\", ":": ";", "\"": "'", "~": "`", "<": ",", ">": ".", "?": "/",
    ]

    /// The key for a character and whether Shift is down for it; nil for anything a US keyboard has no key for.
    static func key(for c: Character) -> (hid: Int, shift: Bool)? {
        if let h = plain[c] { return (h, false) }
        if let base = shifted[c], let h = plain[base] { return (h, true) }
        let lower = Character(c.lowercased())
        if c != lower, let h = plain[lower] { return (h, true) }
        return nil
    }

    /// iOS types curly quotes and dashes; a computer's keyboard doesn't.
    static func straighten(_ s: String) -> String {
        s.replacingOccurrences(of: "\u{2019}", with: "'").replacingOccurrences(of: "\u{2018}", with: "'")
            .replacingOccurrences(of: "\u{201C}", with: "\"").replacingOccurrences(of: "\u{201D}", with: "\"")
            .replacingOccurrences(of: "\u{2014}", with: "--").replacingOccurrences(of: "\u{2026}", with: "...")
    }
}
