import Testing
@testable import AirBridgeCore

/// §8.6 "Passing on" and §8.1 one device per edge, the same cases as Windows' AirBridge.InputTests.
struct CrossingTests {
    private let arranged: [ScreenEdge: String] = [.right: "phone", .left: "pc"]

    @Test func everyEdgeLeadsWhereYouWouldExpect() {
        var d = Doors()
        #expect(d.at(.top, placed: nil) == .none)
        d.entered("pc", .top, from: nil, again: false)
        #expect(d.at(.top, placed: arranged[.top]) == .home(atOnce: true))
        #expect(d.at(.left, placed: arranged[.left]) == .home(atOnce: false))
        #expect(d.at(.right, placed: arranged[.right]) == .pass(to: "phone", atOnce: false))
        #expect(d.at(.bottom, placed: arranged[.bottom]) == .none)
        d.entered("pc", .right, from: "phone", again: false)
        #expect(d.at(.right, placed: arranged[.right]) == .pass(to: "phone", atOnce: true))
        #expect(d.at(.top, placed: nil) == .home(atOnce: false))
        d.entered("linux", .left, from: nil, again: false)
        #expect(d.at(.top, placed: nil) == .none)
        #expect(d.at(.left, placed: nil) == .home(atOnce: true))
    }

    @Test func devicesShareAnEdge() {
        func at(_ e: ScreenEdge?, _ a: Double, _ b: Double) -> Placement { Placement(edge: e, start: a, end: b) }
        func fits(_ p: Placement?, _ e: ScreenEdge?, _ a: Double, _ b: Double) -> Bool { p != nil && p!.edge == e && abs(p!.start - a) < 1e-6 && abs(p!.end - b) < 1e-6 }
        var m = ["mac": at(.left, 0.2, 0.7), "phone": at(.right, 0.25, 0.75)]
        #expect(Layout.place(&m, "mac", edge: .right, start: 0, end: 0.5, name: "Mac") == ["mac", "phone"])
        #expect(fits(m["mac"], .right, 0, 0.5) && fits(m["phone"], .right, 0.5, 1)) // half each
        _ = Layout.place(&m, "mac", edge: .right, start: 0, end: 0.7, name: "Mac")
        #expect(fits(m["mac"], .right, 0, 0.7) && fits(m["phone"], .right, 0.7, 1)) // the other gives way
        _ = Layout.place(&m, "mac", edge: .right, start: 0, end: 0.3, name: "Mac")
        #expect(fits(m["mac"], .right, 0, 0.3) && fits(m["phone"], .right, 0.3, 1)) // and follows
        _ = Layout.place(&m, "mac", edge: .right, start: 0, end: 1, name: "Mac")
        #expect(fits(m["mac"], .right, 0, 0.9) && fits(m["phone"], .right, 0.9, 1)) // nobody is squeezed out
        _ = Layout.place(&m, "phone", edge: .right, start: 0.5, end: 1, name: "Phone")
        #expect(fits(m["mac"], .right, 0, 0.5) && fits(m["phone"], .right, 0.5, 1))
        _ = Layout.place(&m, "mac", edge: .right, start: 0.5, end: 1, name: "Mac")
        #expect(fits(m["phone"], .right, 0, 0.5) && fits(m["mac"], .right, 0.5, 1)) // they change places
        _ = Layout.place(&m, "tab", edge: .right, start: 0.6, end: 0.9, name: "Tab")
        #expect(m.values.allSatisfy { $0.edge == .right && abs($0.end - $0.start - 1.0 / 3) < 1e-6 } && Set(m.values.map(\.start)).count == 3)
        _ = Layout.place(&m, "tab", edge: nil, start: 0.2, end: 0.7, name: "Tab")
        #expect(m["tab"]?.edge == nil && abs(m["mac"]!.end - m["mac"]!.start + m["phone"]!.end - m["phone"]!.start - 1) < 1e-6)
        var d = Doors()
        d.entered("mac", .right, from: nil, again: false)
        #expect(d.at(.right, placed: "mac", shared: ["mac", "phone"]) == .home(atOnce: true))
        #expect(d.at(.right, placed: "phone", shared: ["mac", "phone"]) == .pass(to: "phone", atOnce: true) || d.at(.right, placed: "phone", shared: ["mac", "phone"]) == .pass(to: "phone", atOnce: false))
        #expect(d.at(.right, placed: "phone", shared: ["phone"]) == .home(atOnce: true))
    }
}
