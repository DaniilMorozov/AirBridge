import SwiftUI
import UIKit

/// "Double-tap the back to send". iOS lets no app switch Back Tap on or look into the Shortcuts library, so the guide
/// does what it can: adds the ready-made shortcut in one tap, shows the exact path in Settings, and then proves it works.
/// A run of Send Clipboard is the only signal an app gets, so a step is ticked once a run shows it is done, and the last
/// step waits for a double-tap and says what happened.
struct BackTapGuide: View {
    @Environment(AppModel.self) private var model
    /// In the setup guide: no long footer.
    var compact = false

    @State private var addTapped = UserDefaults.standard.bool(forKey: "BackTapAddTapped")
    /// When the user started the test (copied the test line): a run after this is the answer.
    @State private var testStarted: Date?

    private var shortcut: URL? { Bundle.main.url(forResource: tr("Send Clipboard"), withExtension: "shortcut") }
    private var shortcutRan: Bool { model.sendRun?.viaShortcut == true }
    private var testRun: SendRun? {
        guard let start = testStarted, let run = model.sendRun, run.at >= start else { return nil }
        return run
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PhoneBackTap(state: illustration)
                .frame(maxWidth: .infinity)
                .frame(height: 200)
            statusLine
            addStep
            settingsStep
            tryStep
            if !compact {
                Text(tr("Send Clipboard is also listed under AirBridge when you set up the Action Button or add a control to Control Center."))
                    .font(.system(size: 13)).foregroundStyle(Ink.tertiary)
            }
        }
        .animation(.spring(duration: 0.35), value: model.sendRun)
        .animation(.spring(duration: 0.35), value: testStarted)
        .onChange(of: model.sendRun) { _, run in
            guard let run, testStarted != nil, run.at >= testStarted! else { return }
            UINotificationFeedbackGenerator().notificationOccurred(run.ok ? .success : .warning)
        }
    }

    private var illustration: PhoneBackTap.State {
        if let run = testRun { return run.ok ? .done : .failed }
        return testStarted != nil ? .waiting : .idle
    }

    // MARK: Status

    @ViewBuilder private var statusLine: some View {
        if let run = model.sendRun, run.viaShortcut, run.ok {
            badge("checkmark.circle.fill", tr("Working · last sent {0}", run.at.formatted(.relative(presentation: .named))))
        } else if shortcutRan {
            badge("exclamationmark.circle", tr("Set up, but the last send didn't go through"))
        } else {
            badge("circle.dashed", tr("Not set up yet"))
        }
    }

    private func badge(_ symbol: String, _ text: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Ink.text)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Ink.hairline, lineWidth: 1))
            .frame(maxWidth: .infinity)
    }

    // MARK: Steps

    private var addStep: some View {
        StepCard(number: 1, done: shortcutRan, title: tr("Add the Send Clipboard shortcut"),
                 detail: shortcutRan ? tr("Added. It has already run on this iPhone.")
                    : addTapped ? tr("In the sheet, choose Shortcuts, then tap Add Shortcut. Already did? Go on to step 2.")
                    : tr("Tap below, choose Shortcuts in the sheet, then tap Add Shortcut.")) {
            if !shortcutRan, let shortcut {
                ShareLink(item: shortcut, preview: SharePreview(tr("Send Clipboard"), image: Image(systemName: "doc.on.clipboard"))) {
                    Label(addTapped ? tr("Add it again") : tr("Add Send Clipboard"), systemImage: "plus")
                }
                .buttonStyle(PillButtonStyle(filled: !addTapped))
                .simultaneousGesture(TapGesture().onEnded {
                    addTapped = true
                    UserDefaults.standard.set(true, forKey: "BackTapAddTapped")
                })
            }
        }
    }

    private var settingsStep: some View {
        StepCard(number: 2, done: testRun?.ok == true || (shortcutRan && model.sendRun?.ok == true),
                 title: tr("Turn on double-tap in Settings"),
                 detail: tr("iOS doesn't let apps open this page or switch it on, so it's these taps in the Settings app:")) {
            FlowPath(items: [
                ("gearshape.fill", tr("Settings")), ("accessibility", tr("Accessibility")), ("hand.point.up.left.fill", tr("Touch")),
                ("hand.tap.fill", tr("Back Tap")), ("2.circle.fill", tr("Double Tap")), ("doc.on.clipboard.fill", tr("Send Clipboard")),
            ])
        }
    }

    private var tryStep: some View {
        StepCard(number: 3, done: testRun?.ok == true, title: tr("Try it"), detail: tryDetail) {
            if testStarted == nil || testRun != nil {
                Button {
                    UIPasteboard.general.string = tr("Sent from my iPhone with a double-tap ✌️")
                    testStarted = Date()
                } label: {
                    Label(testRun == nil ? tr("Copy a test line") : tr("Test again"), systemImage: "doc.on.doc")
                }
                .buttonStyle(PillButtonStyle(filled: testRun == nil))
            } else {
                HStack(spacing: 10) {
                    ProgressView().tint(Ink.text)
                    Text(tr("Waiting for a double-tap on the back…")).font(.system(size: 14, weight: .medium)).foregroundStyle(Ink.text)
                }
                .padding(.vertical, 6)
            }
        }
    }

    private var tryDetail: String {
        guard testStarted != nil else { return tr("Copies a test line. Then tap the back of your iPhone twice, firmly, near the camera.") }
        guard let run = testRun else {
            return tr("Now tap the back of your iPhone twice, near the camera. If nothing happens, check step 2, and that Send Clipboard is picked under Double Tap.")
        }
        if run.ok { return tr("{0}. It works: copy anything, double-tap, done.", run.result) }
        if !run.viaShortcut { return tr("{0}. The action ran on its own, without the shortcut: pick Send Clipboard (the shortcut) under Double Tap.", run.result) }
        return tr("{0}. Double-tap is set up; the device has to be on and on the same Wi-Fi.", run.result)
    }
}

/// One numbered step: a ring that fills with a tick once the step is proven done.
private struct StepCard<Extra: View>: View {
    let number: Int
    let done: Bool
    let title: String
    let detail: String
    @ViewBuilder var extra: Extra

    var body: some View {
        Card(padding: 14) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    Circle().strokeBorder(done ? Color.clear : Ink.hairline, lineWidth: 1.5)
                        .background(Circle().fill(done ? Ink.pill : Color.clear))
                    if done {
                        Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Ink.onPill)
                    } else {
                        Text("\(number)").font(.system(size: 13, weight: .bold)).foregroundStyle(Ink.text)
                    }
                }
                .frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: 8) {
                    Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(Ink.text)
                    Text(detail).font(.system(size: 14)).foregroundStyle(Ink.secondary).fixedSize(horizontal: false, vertical: true)
                    extra
                }
            }
        }
    }
}

/// The Settings path as chips with arrows between them, wrapping onto more lines.
private struct FlowPath: View {
    let items: [(String, String)]

    var body: some View {
        WrapLayout(spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                HStack(spacing: 6) {
                    Label(item.1, systemImage: item.0)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(i == items.count - 1 ? Ink.onPill : Ink.text)
                        .padding(.horizontal, 9).padding(.vertical, 6)
                        .background(i == items.count - 1 ? AnyShapeStyle(Ink.pill) : AnyShapeStyle(Ink.raised), in: Capsule())
                    if i < items.count - 1 {
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Ink.tertiary)
                    }
                }
            }
        }
    }
}

/// Lays children out left to right and wraps to the next line when the row is full.
private struct WrapLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width { y += row + spacing; x = 0; row = 0 }
            x += size.width + spacing
            row = max(row, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, width), height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX { y += row + spacing; x = bounds.minX; row = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            row = max(row, size.height)
        }
    }
}

/// The back of an iPhone with a finger tapping twice near the camera: rings pulse while waiting, a tick when it worked.
struct PhoneBackTap: View {
    enum State { case idle, waiting, done, failed }
    let state: State

    var body: some View {
        TimelineView(.animation(paused: state == .done || state == .failed)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            ZStack {
                // The phone, seen from the back.
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(LinearGradient(colors: [Ink.raised, Ink.surface], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Ink.hairline, lineWidth: 1.5))
                    .frame(width: 96, height: 180)
                // Camera bump.
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Ink.page.opacity(0.7))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Ink.hairline, lineWidth: 1))
                    .frame(width: 40, height: 40)
                    .offset(x: -20, y: -58)
                // Where the finger taps, with two rings going out per cycle.
                ZStack {
                    ForEach(0..<2, id: \.self) { i in
                        let phase = ((t + Double(i) * 0.22).truncatingRemainder(dividingBy: 1.6)) / 1.6
                        Circle()
                            .strokeBorder(Ink.text.opacity(state == .idle || state == .waiting ? (1 - phase) * 0.7 : 0), lineWidth: 2)
                            .frame(width: 18 + phase * 54, height: 18 + phase * 54)
                    }
                    Circle().fill(Ink.text.opacity(state == .done || state == .failed ? 0 : 0.85)).frame(width: 12, height: 12)
                }
                .offset(y: 4)
                if state == .done || state == .failed {
                    Image(systemName: state == .done ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .font(.system(size: 40, weight: .regular))
                        .foregroundStyle(Ink.text)
                        .transition(.scale.combined(with: .opacity))
                }
                Text("×2").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(Ink.secondary)
                    .offset(x: 70, y: 4)
                    .opacity(state == .done || state == .failed ? 0 : 1)
            }
        }
        .accessibilityLabel(tr("Tap the back of the iPhone twice"))
    }
}
