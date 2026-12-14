import Foundation
import LocalAuthentication
import Observation

/// Unlock an Android phone with this iPhone's Face ID or Touch ID (§16), like a Mac's Touch ID: after a match this
/// iPhone only asks the phone to open, and the phone enters the lock its owner enrolled there. No code is stored, sent
/// or seen here. Biometrics only: the passcode is never accepted in their place.
@MainActor @Observable final class FaceUnlock {
    static let shared = FaceUnlock()

    struct PhoneLock: Equatable { var locked = false, allowed = false, enrolled = false, ready = false }

    private(set) var phones: [String: PhoneLock] = [:]
    private(set) var busy: Set<String> = []
    private var waiting: [String: (id: String, name: String)] = [:]

    nonisolated static var available: Bool {
        var err: NSError?
        if LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err) { return true }
        return (err as? LAError)?.code == .biometryLockout
    }

    /// "Face ID", "Touch ID", as this iPhone has it.
    static var label: String {
        let c = LAContext()
        _ = c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        return c.biometryType == .touchID ? tr("Touch ID") : tr("Face ID")
    }

    func canOffer(_ id: String) -> Bool { Self.available && phones[id].map { $0.locked && $0.allowed } == true }

    func unlock(_ id: String, name: String) {
        guard !busy.contains(id) else { return }
        guard phones[id]?.allowed == true else { AppModel.shared.notice(tr("Turn on unlocking in AirBridge on {0} first", name)); return }
        busy.insert(id)
        let ctx = LAContext()
        ctx.localizedFallbackTitle = ""
        Task {
            do {
                try await ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: tr("Unlock {0}", name))
            } catch {
                busy.remove(id)
                switch (error as? LAError)?.code {
                case .userCancel, .appCancel, .systemCancel: break
                case .biometryLockout: AppModel.shared.notice(tr("Too many tries. Lock and unlock this iPhone once, then try again."))
                default: AppModel.shared.notice(tr("{0} didn't recognise you", Self.label))
                }
                return
            }
            let req = UUID().uuidString
            waiting[id] = (req, name)
            guard PeerManager.shared.send(to: id, ["t": "unlock_request", "id": req]) else { end(id, tr("{0} is offline", name)); return }
            try? await Task.sleep(for: .seconds(12))
            if waiting[id]?.id == req { end(id, tr("{0} didn't answer", name)) }
        }
    }

    private func end(_ id: String, _ text: String) { waiting[id] = nil; busy.remove(id); AppModel.shared.notice(text) }

    func receive(_ id: String, _ t: String, _ m: [String: Any]) {
        if t == "unlock_state" {
            phones[id] = PhoneLock(locked: m.bool("locked") ?? false, allowed: m.bool("allowed") ?? false,
                                   enrolled: m.bool("enrolled") ?? false, ready: m.bool("ready") ?? false)
        } else if t == "unlock_result", let w = waiting[id], m.str("id") == w.id {
            if m.bool("ok") == true { end(id, tr("{0} unlocked", w.name)); return }
            switch m.str("reason") {
            case "not_allowed": end(id, tr("Turn on unlocking in AirBridge on {0} first", w.name))
            case "needs_enroll", "needs_enroll_app": end(id, tr("Set up {0}'s lock in AirBridge there, under Settings › Unlock with a computer", w.name))
            case "rejected": end(id, tr("{0} didn't accept the lock. If you changed it, set it up again in AirBridge there.", w.name))
            case "service_off": end(id, tr("AirBridge's accessibility service is off on {0}", w.name))
            case "already_open": end(id, tr("{0} is already open", w.name))
            default: end(id, tr("{0} didn't open. Try again.", w.name))
            }
        }
    }

    func peersChanged(_ ids: Set<String>) {
        for k in phones.keys where !ids.contains(k) { phones[k] = nil }
        for k in waiting.keys where !ids.contains(k) { end(k, tr("{0} disconnected", waiting[k]?.name ?? tr("The phone"))) }
    }
}
