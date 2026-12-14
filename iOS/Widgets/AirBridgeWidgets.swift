import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct AirBridgeWidgets: WidgetBundle {
    var body: some Widget {
        BatteriesWidget()
        SendWidget()
        SendControl()
        TrackpadControl()
        LiveStatusWidget()
    }
}

// MARK: Data

struct GlanceEntry: TimelineEntry { let date: Date; let glance: Glance }

struct GlanceProvider: TimelineProvider {
    static let sample: Glance = {
        var g = Glance()
        g.pct = 78
        g.devices = [.init(id: "1", name: "MacBook Pro", plat: "macos", connected: true, pct: 86, charging: true),
                     .init(id: "2", name: tr("Pixel"), plat: "android", connected: true, pct: 54),
                     .init(id: "3", name: "Windows PC", plat: "windows", connected: false, pct: nil)]
        return g
    }()

    func placeholder(in context: Context) -> GlanceEntry { GlanceEntry(date: .now, glance: Self.sample) }
    func getSnapshot(in context: Context, completion: @escaping (GlanceEntry) -> Void) {
        let g = Glance.load()
        completion(GlanceEntry(date: .now, glance: context.isPreview && g.devices.isEmpty ? Self.sample : g))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<GlanceEntry>) -> Void) {
        completion(Timeline(entries: [GlanceEntry(date: .now, glance: .load())], policy: .after(.now.addingTimeInterval(1800))))
    }
}

/// One battery in the widget: a device, or this iPhone.
struct Cell: Identifiable { let id: String; let name: String; let symbol: String; let pct: Int?; let charging: Bool; let live: Bool }

extension Glance {
    /// Devices with a known battery first, connected ones before the rest.
    var cells: [Cell] {
        var out: [Cell] = []
        if let pct { out.append(Cell(id: "me", name: name, symbol: "iphone", pct: pct, charging: charging, live: true)) }
        let sorted = devices.sorted { ($0.pct != nil ? 0 : 1, $0.connected ? 0 : 1, $0.name) < ($1.pct != nil ? 0 : 1, $1.connected ? 0 : 1, $1.name) }
        out += sorted.map { Cell(id: $0.id, name: $0.name, symbol: Platform.symbol($0.plat), pct: $0.pct, charging: $0.charging, live: $0.connected) }
        return out
    }
}

// MARK: Batteries

struct BatteriesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AirBridgeBatteries", provider: GlanceProvider()) { e in
            BatteriesView(glance: e.glance).containerBackground(Ink.page, for: .widget).widgetURL(AppLink.home)
        }
        .configurationDisplayName(tr("Batteries"))
        .description(tr("How full your devices were when AirBridge last heard from them."))
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

struct BatteriesView: View {
    let glance: Glance
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let cells = glance.cells
        switch family {
        case .accessoryCircular:
            let c = cells.first { $0.id != "me" && $0.pct != nil }
            Gauge(value: Double(c?.pct ?? 0), in: 0...100) { Image(systemName: c?.symbol ?? "laptopcomputer") } currentValueLabel: { Text(c?.pct.map { "\($0)" } ?? "--") }
                .gaugeStyle(.accessoryCircular)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                ForEach(cells.filter { $0.id != "me" }.prefix(3)) { c in
                    HStack { Image(systemName: c.symbol); Text(c.name).lineLimit(1); Spacer(); Text(c.pct.map { "\($0)%" } ?? "--") }.font(.caption)
                }
            }
        case .systemMedium:
            if cells.isEmpty { empty } else {
                HStack(spacing: 10) { ForEach(cells.prefix(4)) { ring($0, named: true) } }
            }
        default:
            if cells.isEmpty { empty } else {
                Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                    ForEach(0..<2, id: \.self) { r in
                        GridRow { ForEach(0..<2, id: \.self) { c in let i = r * 2 + c; if i < cells.count { ring(cells[i], named: false) } else { Circle().stroke(Ink.raised, lineWidth: 5) } } }
                    }
                }
            }
        }
    }

    private var empty: some View { Text(tr("Open AirBridge to connect your devices")).font(.system(size: 13)).foregroundStyle(Ink.secondary).multilineTextAlignment(.center) }

    private func ring(_ c: Cell, named: Bool) -> some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().stroke(Ink.raised, lineWidth: 5)
                if let p = c.pct {
                    Circle().trim(from: 0, to: CGFloat(p) / 100).stroke(c.live ? Ink.text : Ink.tertiary, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                }
                Image(systemName: c.symbol).font(.system(size: named ? 20 : 17, weight: .medium)).foregroundStyle(c.live ? Ink.text : Ink.tertiary)
                if c.charging { Image(systemName: "bolt.fill").font(.system(size: 9)).foregroundStyle(Ink.text).padding(2).background(Ink.page, in: Circle()).frame(maxHeight: .infinity, alignment: .top).offset(y: -5) }
            }
            .aspectRatio(1, contentMode: .fit)
            if named {
                Text(c.pct.map { "\($0)%" } ?? "--").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.text)
                Text(c.name).font(.system(size: 11)).foregroundStyle(Ink.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(c.name), \(c.pct.map { "\($0)%" } ?? tr("battery unknown"))\(c.charging ? ", " + tr("charging") : "")")
    }
}

// MARK: Send clipboard

struct SendWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AirBridgeSend", provider: GlanceProvider()) { e in
            SendView(glance: e.glance).containerBackground(Ink.page, for: .widget)
        }
        .configurationDisplayName(tr("Send clipboard"))
        .description(tr("Sends what you copied, to every device or just one."))
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
    }
}

struct SendView: View {
    let glance: Glance
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack { AccessoryWidgetBackground(); Image(systemName: "doc.on.clipboard").font(.system(size: 20, weight: .medium)) }.widgetURL(AppLink.send())
        case .systemMedium:
            VStack(alignment: .leading, spacing: 10) {
                Label(tr("Send clipboard to"), systemImage: "doc.on.clipboard").font(.system(size: 13, weight: .medium)).foregroundStyle(Ink.secondary)
                HStack(spacing: 8) {
                    tile(tr("All"), "square.stack.3d.up", AppLink.send())
                    ForEach(glance.devices.prefix(3)) { d in tile(d.name, Platform.symbol(d.plat), AppLink.send(to: d.id)) }
                }
            }
        default:
            VStack(alignment: .leading) {
                Image(systemName: "doc.on.clipboard").font(.system(size: 26, weight: .medium)).foregroundStyle(Ink.text)
                Spacer()
                Text(tr("Send clipboard")).font(.system(size: 16, weight: .semibold)).foregroundStyle(Ink.text)
                Text(glance.devices.isEmpty ? tr("No devices yet") : glance.devices.count == 1 ? tr("to {0}", glance.devices[0].name) : tr("to {0} devices", glance.devices.count))
                    .font(.system(size: 13)).foregroundStyle(Ink.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .widgetURL(AppLink.send())
        }
    }

    private func tile(_ name: String, _ symbol: String, _ url: URL) -> some View {
        Link(destination: url) {
            VStack(spacing: 7) {
                Image(systemName: symbol).font(.system(size: 20, weight: .medium))
                Text(name).font(.system(size: 11, weight: .medium)).lineLimit(1)
            }
            .foregroundStyle(Ink.text).padding(.horizontal, 4).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Ink.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}

// MARK: Control Center, Lock Screen buttons, Action Button

struct SendControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.shazan.AirBridge.iOS.send") {
            ControlWidgetButton(action: OpenAndSendIntent()) { Label(tr("Send Clipboard"), systemImage: "doc.on.clipboard") }
        }
        .displayName(.init(stringLiteral: tr("Send Clipboard")))
        .description(.init(stringLiteral: tr("Sends what you copied to your devices.")))
    }
}

struct TrackpadControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.shazan.AirBridge.iOS.trackpad") {
            ControlWidgetButton(action: OpenTrackpadIntent()) { Label(tr("Trackpad"), systemImage: "rectangle.and.hand.point.up.left") }
        }
        .displayName(.init(stringLiteral: tr("Trackpad")))
        .description(.init(stringLiteral: tr("This iPhone as your computer's trackpad.")))
    }
}

// MARK: Live Activity

struct LiveStatusWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LiveStatus.self) { ctx in
            VStack(alignment: .leading, spacing: 11) {
                Label(tr("Send clipboard"), systemImage: "doc.on.clipboard").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.text)
                buttons(ctx.state.devices)
            }
            .padding(15)
            .activityBackgroundTint(Ink.page.opacity(0.85))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { ctx in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) { Text(tr("Send clipboard")).font(.system(size: 14, weight: .semibold)) }
                DynamicIslandExpandedRegion(.bottom) { buttons(ctx.state.devices) }
            } compactLeading: {
                Image(systemName: "doc.on.clipboard").font(.system(size: 13, weight: .medium))
            } compactTrailing: {
                Text("\(ctx.state.devices.count)").font(.system(size: 13, weight: .semibold))
            } minimal: {
                Image(systemName: "doc.on.clipboard").font(.system(size: 12, weight: .medium))
            }
            .widgetURL(AppLink.send())
        }
    }

    private func buttons(_ devices: [Glance.Device]) -> some View {
        HStack(spacing: 8) {
            ForEach(devices.prefix(3)) { d in
                Link(destination: AppLink.send(to: d.id)) {
                    Label(d.name, systemImage: Platform.symbol(d.plat)).font(.system(size: 13, weight: .medium)).lineLimit(1).foregroundStyle(Ink.text)
                        .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 42)
                        .background(Ink.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
    }
}
