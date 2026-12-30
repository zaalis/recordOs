import SwiftUI

/// The plate behind each icon, as on the Home Screen. The glyph itself never changes.
enum IconStyle: String, CaseIterable {
    case auto, color, dark, clear, tint

    var title: String {
        switch self {
        case .auto: return localized("Automatique", "Automatic")
        case .color: return localized("Couleur", "Colour")
        case .dark: return localized("Sombre", "Dark")
        case .clear: return localized("Transparent", "Clear")
        case .tint: return localized("Teinté", "Tinted")
        }
    }

    /// iPadOS tells applications whether it is light or dark, not which icon style was picked.
    func resolved(systemDark: Bool) -> IconStyle {
        self == .auto ? (systemDark ? .dark : .color) : self
    }
}

/// The icon style in use here, also worn by the window on the PC.
@MainActor
final class Look: ObservableObject {
    static let shared = Look()
    static let changed = Notification.Name("lookChanged")
    /// Each one is dark enough for a white glyph.
    nonisolated static let tints: [UInt32] = [0x2f7bff, 0x9b5cf6, 0xe63577, 0xd26100, 0x00a156, 0xa28046]

    @Published var style: IconStyle {
        didSet {
            UserDefaults.standard.set(style.rawValue, forKey: "iconStyle")
            announce()
        }
    }
    @Published var tint: UInt32 {
        didSet {
            UserDefaults.standard.set(Int(tint), forKey: "iconTint")
            announce()
        }
    }
    @Published private(set) var systemDark = UIScreen.main.traitCollection.userInterfaceStyle == .dark

    private init() {
        let defaults = UserDefaults.standard
        style = IconStyle(rawValue: defaults.string(forKey: "iconStyle") ?? "") ?? .auto
        let stored = UInt32(clamping: defaults.integer(forKey: "iconTint"))
        tint = Self.tints.contains(stored) ? stored : Self.tints[0]
    }

    var icons: IconStyle { style.resolved(systemDark: systemDark) }
    var message: Message { Self.message(icons, tint) }

    nonisolated static func message(_ icons: IconStyle, _ tint: UInt32) -> Message {
        ["t": "look.save", "icons": icons.rawValue, "tint": String(format: "#%06x", tint)]
    }

    /// The application itself is always dark: only the screen still knows what the user chose.
    func refresh() {
        let dark = UIScreen.main.traitCollection.userInterfaceStyle == .dark
        guard dark != systemDark else { return }
        systemDark = dark
        announce()
    }

    private func announce() { NotificationCenter.default.post(name: Self.changed, object: nil) }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

struct IconTile: View {
    let symbol: String
    var color = Color(hex: 0x7c7c82)
    var size: CGFloat = 34
    @ObservedObject private var look = Look.shared

    var body: some View {
        let icons = look.icons
        let shape = RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
        Image(systemName: symbol)
            .font(.system(size: size * 0.52, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background {
                ZStack {
                    shape.fill(plate(icons))
                    shape.fill(LinearGradient(colors: [.white.opacity(0.19), .clear], startPoint: .top, endPoint: .bottom))
                }
            }
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(icons == .clear ? 0.65 : 0.3),
                                                           .white.opacity(icons == .clear ? 0.35 : 0.06)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing),
                                   lineWidth: icons == .clear ? 1 : 0.5)
            }
            .animation(.smooth, value: icons)
            .accessibilityHidden(true)
    }

    private func plate(_ icons: IconStyle) -> Color {
        switch icons {
        case .dark: return Color(hex: 0x18181a)
        case .clear: return .white.opacity(0.14)
        case .tint: return Color(hex: look.tint)
        case .auto, .color: return color
        }
    }
}

/// The PC and the iPad: once connected, both show the same picture.
struct Duo: View {
    let connected: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                screen(CGSize(width: 246, height: 148), radius: 13, lit: true)
                Rectangle().fill(LinearGradient(colors: [Color(white: 0.23), Color(white: 0.42)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 52, height: 24)
                Capsule().fill(Color(white: 0.53)).frame(width: 92, height: 4)
            }
            .offset(x: 20)
            screen(CGSize(width: 122, height: 90), radius: 12, lit: connected)
                .shadow(color: .black.opacity(0.7), radius: 16, y: 10)
                .offset(x: connected || reduced ? 208 : 234, y: 88)
        }
        .frame(width: 330, height: 178, alignment: .topLeading)
        .animation(.bouncy, value: connected)
        .accessibilityHidden(true)
    }

    private func screen(_ size: CGSize, radius: CGFloat, lit: Bool) -> some View {
        Wallpaper()
            .opacity(lit ? 1 : 0)
            .clipShape(RoundedRectangle(cornerRadius: radius - 5, style: .continuous))
            .padding(5)
            .frame(width: size.width, height: size.height)
            .background(Color(white: 0.02), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Color(white: 0.4), lineWidth: 1))
    }
}

private struct Wallpaper: View {
    var body: some View {
        ZStack {
            Color(hex: 0xc2508f)
            glow(0x14264f, 0.2, 0, 0.8)
            glow(0x2f8dff, 0.75, 0, 0.8)
            glow(0x7a5cff, 0.9, 0.95, 0.8)
            glow(0xff9e6b, 0.12, 1, 0.8)
        }
    }

    private func glow(_ hex: UInt32, _ x: CGFloat, _ y: CGFloat, _ reach: CGFloat) -> some View {
        EllipticalGradient(colors: [Color(hex: hex), Color(hex: hex).opacity(0)], center: UnitPoint(x: x, y: y),
                           startRadiusFraction: 0, endRadiusFraction: reach)
    }
}
