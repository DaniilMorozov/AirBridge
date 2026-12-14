import BackgroundTasks
import UIKit

/// Big transfers keep going after you leave AirBridge (iOS 26): iOS shows their progress itself, in the Dynamic Island
/// and on the Lock Screen, with a button to stop. Small ones are done before anyone leaves and don't bother with it.
@MainActor enum LongSend {
    static let worthIt: Int64 = 40 * 1024 * 1024

    private static let prefix: String? = (Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String])?
        .first { $0.hasSuffix(".transfer.*") }.map { String($0.dropLast(1)) }
    private static var seen: Set<String> = []
    private static var running: [String: BGTask] = [:]

    /// Every progress report of every transfer comes through here.
    static func update(_ s: TransferStatus) {
        guard #available(iOS 26.0, *), let prefix else { return }
        let active: Bool = switch s.phase { case .active, .waiting: true; default: false }
        if active, s.total >= worthIt, !seen.contains(s.id), UIApplication.shared.applicationState == .active {
            seen.insert(s.id)
            begin(s, identifier: prefix + UUID().uuidString)
        }
        guard let t = running[s.id] as? BGContinuedProcessingTask else { return }
        t.progress.totalUnitCount = max(1, s.total)
        t.progress.completedUnitCount = s.done
        if !active {
            running[s.id] = nil
            let ok: Bool = if case .done = s.phase { true } else { false }
            t.setTaskCompleted(success: ok)
        }
    }

    @available(iOS 26.0, *)
    private static func begin(_ s: TransferStatus, identifier: String) {
        let id = s.id
        let ok = BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) { task in
            nonisolated(unsafe) let task = task
            MainActor.assumeIsolated {
                let still = AppModel.shared.transfers.first { $0.id == id }.map { t -> Bool in switch t.phase { case .active, .waiting: true; default: false } } ?? false
                guard still else { task.setTaskCompleted(success: true); return }
                running[id] = task
                task.expirationHandler = { DispatchQueue.main.async { MainActor.assumeIsolated { running[id] = nil; PeerManager.shared.cancelTransfer(key: id); task.setTaskCompleted(success: false) } } }
            }
        }
        guard ok else { return }
        let r = BGContinuedProcessingTaskRequest(identifier: identifier, title: s.direction == .outgoing ? tr("Sending to {0}", s.peerName) : tr("Receiving from {0}", s.peerName),
                                                 subtitle: s.fileCount == 1 ? s.firstName : tr("{0} files", s.fileCount))
        r.strategy = .fail
        do { try BGTaskScheduler.shared.submit(r) } catch { NSLog("AirBridge: no background time for this transfer: \(error.localizedDescription)") }
    }

    static var isRunning: Bool { !running.isEmpty }
}
