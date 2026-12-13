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

    @Test func aTakenEdgeSwapsInsteadOfSwallowing() {
        var m = ["mac": Placement(edge: .left), "phone": Placement(edge: .right)]
        #expect(Layout.place(&m, "mac", edge: .right, start: 0.2, end: 0.7, name: "Mac") == ["mac", "phone"])
        #expect(m["mac"]?.edge == .right && m["phone"]?.edge == .left)
        m = ["mac": Placement(edge: .bottom), "phone": Placement(edge: .left), "tab": Placement(edge: .right)]
        _ = Layout.place(&m, "mac", edge: .left, start: 0, end: 1, name: "Mac")
        #expect(Set(m.values.compactMap(\.edge)).count == 3)
        _ = Layout.place(&m, "mac", edge: nil, start: 0, end: 1, name: "Mac")
        #expect(m["mac"]?.edge == nil && m["phone"]?.edge != nil)
    }
}
