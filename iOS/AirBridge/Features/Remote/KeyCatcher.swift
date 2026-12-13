import SwiftUI
import UIKit

/// Modifiers tapped on the key row: used by the next key, or kept down after a second tap.
@MainActor @Observable final class StickyMods {
    private(set) var once = 0
    private(set) var locked = 0
    var bits: Int { once | locked }

    func tap(_ bit: Int) {
        if locked & bit != 0 { locked &= ~bit }
        else if once & bit != 0 { once &= ~bit; locked |= bit }
        else { once |= bit }
    }

    func used() { once = 0 }
    func clear() { once = 0; locked = 0 }
}

/// An invisible text target: brings up the iPhone's keyboard and passes every key on, including a Bluetooth keyboard's
/// own keys with their modifiers.
struct KeyCatcher: UIViewRepresentable {
    let input: RemoteInput
    let mods: StickyMods
    @Binding var active: Bool

    func makeUIView(context: Context) -> KeyCatcherView {
        let v = KeyCatcherView(input: input, mods: mods)
        v.ended = { active = false }
        return v
    }

    func updateUIView(_ v: KeyCatcherView, context: Context) {
        if active, !v.isFirstResponder { DispatchQueue.main.async { v.becomeFirstResponder() } }
        else if !active, v.isFirstResponder { DispatchQueue.main.async { v.resignFirstResponder() } }
    }
}

final class KeyCatcherView: UIView, UIKeyInput {
    private let input: RemoteInput
    private let mods: StickyMods
    var ended: (() -> Void)?
    /// Keys of a hardware keyboard that went out as raw presses; `insertText` must not send them again.
    private var pressed: [Int: Int] = [:]

    init(input: RemoteInput, mods: StickyMods) {
        self.input = input
        self.mods = mods
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var canBecomeFirstResponder: Bool { true }
    var hasText: Bool { true }
    var autocorrectionType: UITextAutocorrectionType = .no
    var autocapitalizationType: UITextAutocapitalizationType = .none
    var spellCheckingType: UITextSpellCheckingType = .no
    var smartQuotesType: UITextSmartQuotesType = .no
    var smartDashesType: UITextSmartDashesType = .no
    var keyboardAppearance: UIKeyboardAppearance = .dark

    @discardableResult override func resignFirstResponder() -> Bool {
        for (hid, bits) in pressed { input.key(hid, down: false, mods: bits) }
        pressed = [:]
        let ok = super.resignFirstResponder()
        if ok { DispatchQueue.main.async { self.ended?() } }
        return ok
    }

    func insertText(_ text: String) {
        guard pressed.isEmpty else { return }
        input.type(text, mods: mods.bits)
        mods.used()
    }

    func deleteBackward() {
        guard pressed.isEmpty else { return }
        input.press(KeyTable.backspace, mods: mods.bits)
        mods.used()
    }

    // MARK: Hardware keyboard

    private static func bits(_ f: UIKeyModifierFlags) -> Int {
        (f.contains(.shift) ? KeyTable.Mod.shift : 0) | (f.contains(.control) ? KeyTable.Mod.ctrl : 0)
            | (f.contains(.alternate) ? KeyTable.Mod.alt : 0) | (f.contains(.command) ? KeyTable.Mod.gui : 0)
            | (f.contains(.alphaShift) ? KeyTable.Mod.caps : 0)
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var rest: Set<UIPress> = []
        for p in presses {
            guard let k = p.key, k.keyCode.rawValue > 0 else { rest.insert(p); continue }
            let hid = k.keyCode.rawValue, bits = Self.bits(k.modifierFlags) | mods.bits
            pressed[hid] = bits
            let printable = k.characters.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value != 0x7F && !(0xF700...0xF8FF).contains($0.value) }
            input.key(hid, down: true, mods: bits, text: printable ? k.characters : nil)
        }
        if !rest.isEmpty { super.pressesBegan(rest, with: event) }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) { release(presses); super.pressesEnded(presses.filter { $0.key == nil }, with: event) }
    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) { release(presses); super.pressesCancelled(presses.filter { $0.key == nil }, with: event) }

    private func release(_ presses: Set<UIPress>) {
        for p in presses {
            guard let k = p.key, pressed.removeValue(forKey: k.keyCode.rawValue) != nil else { continue }
            input.key(k.keyCode.rawValue, down: false, mods: Self.bits(k.modifierFlags) | mods.bits)
        }
        mods.used()
    }
}
