import SwiftUI

/// AirBridge's charcoal look, as on the Mac (Design/Charcoal.swift): neutral zinc greys, a page and a slightly lifted
/// card surface, hairline borders, white text with two quieter levels. Colour only comes from content.
enum Ink {
    private static func hex(_ v: UInt32) -> Color {
        Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
    static let page = hex(0x0B0B0D)
    static let surface = hex(0x18181B)
    static let raised = hex(0x202024)
    static let hairline = hex(0x2A2A2F)
    static let text = hex(0xF4F4F5)
    static let secondary = hex(0xA1A1AA)
    static let tertiary = hex(0x71717A)
    static let pill = Color.white
    static let onPill = Color.black
    static let live = hex(0xE4E4E7)
    /// A switched-on toggle's track: light enough to read as "on", dark enough for the white thumb.
    static let toggleOn = hex(0x6E6E76)
    static let radius: CGFloat = 18
}

/// The page behind everything: charcoal with a faint glow at the top, so glass cards have something to frost.
struct PageBackground: View {
    var body: some View {
        ZStack {
            Ink.page
            RadialGradient(colors: [Color.white.opacity(0.07), .clear], center: .top, startRadius: 10, endRadius: 520)
        }
        .ignoresSafeArea()
    }
}

/// Small spaced capitals above a group.
struct Eyebrow: View {
    let text: String
    var body: some View {
        Text(text.uppercased()).font(.system(size: 11, weight: .semibold)).tracking(1.1).foregroundStyle(Ink.tertiary)
    }
}

/// A frosted card with one hairline.
struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: Ink.radius, style: .continuous))
            .background(Ink.surface.opacity(0.55), in: RoundedRectangle(cornerRadius: Ink.radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Ink.radius, style: .continuous).strokeBorder(Ink.hairline, lineWidth: 1))
    }
}

/// The main action: a white pill with black text.
struct PillButtonStyle: ButtonStyle {
    var filled = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .foregroundStyle(filled ? Ink.onPill : Ink.text)
            .background(filled ? AnyShapeStyle(Ink.pill) : AnyShapeStyle(.ultraThinMaterial), in: Capsule())
            .overlay(Capsule().strokeBorder(filled ? Color.clear : Ink.hairline, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// A square tile with an icon and a label (quick actions on the home screen).
struct TileLabel: View {
    let title: String
    let symbol: String
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 20, weight: .medium))
            Text(title).font(.system(size: 13, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(Ink.text)
        .frame(maxWidth: .infinity, minHeight: 76)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Ink.hairline, lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

enum Platform {
    static func symbol(_ plat: String) -> String {
        switch plat {
        case "macos": "laptopcomputer"
        case "windows": "pc"
        case "linux": "desktopcomputer"
        case "android": "smartphone"
        case "ios": "iphone"
        default: "display"
        }
    }

    static func label(_ plat: String) -> String {
        switch plat {
        case "macos": "Mac"
        case "windows": "Windows"
        case "linux": "Linux"
        case "android": "Android"
        case "ios": "iPhone"
        default: tr("Device")
        }
    }
}

/// The short message at the bottom of the screen.
struct ToastView: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Ink.text)
            .padding(.horizontal, 16).padding(.vertical, 11)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Ink.hairline, lineWidth: 1))
            .shadow(color: .black.opacity(0.4), radius: 16, y: 6)
            .padding(.horizontal, 24)
    }
}
