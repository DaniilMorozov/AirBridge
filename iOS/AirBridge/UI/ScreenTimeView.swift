import SwiftUI
import Charts

/// Screen time from your other devices: today against the week, when, and which apps.
struct ScreenTimeView: View {
    @State private var store = ScreenTimeStore.shared
    @State private var device: String?
    @State private var day = ScreenTimeStore.dayKey()

    private var week: [(key: String, date: Date)] {
        (0..<7).reversed().compactMap { back in
            Calendar.current.date(byAdding: .day, value: -back, to: Date()).map { (ScreenTimeStore.dayKey($0), Calendar.current.startOfDay(for: $0)) }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if store.devices.isEmpty { empty } else {
                    if store.devices.count > 1 { picker }
                    weekCard
                    hoursCard
                    appsCard
                }
                Text(tr("iOS keeps this iPhone's own Screen Time private, so it isn't included."))
                    .font(.system(size: 12)).foregroundStyle(Ink.tertiary)
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
        .background(PageBackground())
        .navigationTitle(tr("Screen time"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { store.request() }
        .refreshable { store.request(); try? await Task.sleep(for: .seconds(1)) }
    }

    private var empty: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                Text(tr("Nothing yet")).font(.system(size: 16, weight: .semibold)).foregroundStyle(Ink.text)
                Text(tr("Connect a computer, or an Android phone with Screen Time turned on in AirBridge, and its numbers show here."))
                    .font(.system(size: 14)).foregroundStyle(Ink.secondary)
            }
        }
    }

    private var picker: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                choice(tr("Every device together"), nil)
                ForEach(store.devices) { d in choice(d.name, d.id) }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func choice(_ t: String, _ id: String?) -> some View {
        Button { device = id } label: {
            Text(t).font(.system(size: 14, weight: .medium)).foregroundStyle(device == id ? Ink.onPill : Ink.text)
                .padding(.horizontal, 14).frame(height: 36)
                .background(device == id ? Ink.pill : Ink.surface, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
    }

    private var weekCard: some View {
        let days = week
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13)).foregroundStyle(Ink.secondary)
                    Text(ScreenTimeStore.text(store.total(device, day: day))).font(.system(size: 34, weight: .semibold)).foregroundStyle(Ink.text)
                        .contentTransition(.numericText())
                }
                Chart(days, id: \.key) { d in
                    BarMark(x: .value(tr("Day"), d.date, unit: .day), y: .value(tr("Hours"), Double(store.total(device, day: d.key)) / 3600), width: .ratio(0.62))
                        .foregroundStyle(d.key == day ? Ink.text : Ink.tertiary.opacity(0.55)).cornerRadius(5)
                }
                .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true).foregroundStyle(Ink.tertiary) } }
                .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) { v in
                    AxisGridLine().foregroundStyle(Ink.hairline)
                    AxisValueLabel { if let h = v.as(Double.self) { Text(tr("{0}h", Int(h))).foregroundStyle(Ink.tertiary) } }
                } }
                .frame(height: 140)
                .chartOverlay { proxy in
                    GeometryReader { g in
                        Rectangle().fill(.clear).contentShape(Rectangle()).gesture(SpatialTapGesture().onEnded { t in
                            guard let f = proxy.plotFrame, let date: Date = proxy.value(atX: t.location.x - g[f].minX) else { return }
                            let k = ScreenTimeStore.dayKey(date)
                            if days.contains(where: { $0.key == k }) { withAnimation { day = k } }
                        })
                    }
                }
            }
        }
    }

    private var title: String {
        guard let d = week.first(where: { $0.key == day })?.date else { return tr("Today") }
        return Calendar.current.isDateInToday(d) ? tr("Today") : d.formatted(.dateTime.weekday(.wide).day().month())
    }

    @ViewBuilder private var hoursCard: some View {
        let h = store.hours(device, day: day)
        if h.contains(where: { $0 > 0 }) {
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    Eyebrow(text: tr("Through the day"))
                    Chart(Array(h.enumerated()), id: \.offset) { i, s in
                        BarMark(x: .value("Hour", Double(i) + 0.5), y: .value("Minutes", Double(s) / 60), width: .fixed(7)).foregroundStyle(Ink.secondary).cornerRadius(3)
                    }
                    .chartXScale(domain: 0...24)
                    .chartXAxis { AxisMarks(values: [0, 6, 12, 18, 24]) { v in AxisValueLabel { if let x = v.as(Int.self) { Text(String(format: "%02d", x % 24)).foregroundStyle(Ink.tertiary) } } } }
                    .chartYAxis(.hidden)
                    .frame(height: 70)
                }
            }
        }
    }

    private var appsCard: some View {
        let apps = Array(store.apps(device, day: day).prefix(15))
        let top = max(1, apps.first?.seconds ?? 1)
        return VStack(alignment: .leading, spacing: 10) {
            Eyebrow(text: tr("Most used"))
            Card(padding: 14) {
                if apps.isEmpty { Text(tr("No apps that day")).font(.system(size: 14)).foregroundStyle(Ink.tertiary) }
                VStack(spacing: 13) {
                    ForEach(apps) { a in
                        HStack(spacing: 12) {
                            if let i = store.icons[a.id] { Image(uiImage: i).resizable().frame(width: 30, height: 30).clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous)) }
                            else { RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Ink.raised).frame(width: 30, height: 30).overlay(Image(systemName: "app").foregroundStyle(Ink.tertiary)) }
                            VStack(alignment: .leading, spacing: 5) {
                                HStack { Text(a.name).lineLimit(1); Spacer(); Text(ScreenTimeStore.text(a.seconds)).foregroundStyle(Ink.secondary) }
                                    .font(.system(size: 14, weight: .medium)).foregroundStyle(Ink.text)
                                GeometryReader { g in Capsule().fill(Ink.tertiary).frame(width: max(4, g.size.width * CGFloat(a.seconds) / CGFloat(top))) }.frame(height: 3)
                            }
                        }
                    }
                }
            }
        }
    }
}
