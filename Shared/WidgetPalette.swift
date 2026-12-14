import SwiftUI
import UIKit

// Compiled into both the app and the widget extension. The app's Theme lives in the app target
// only, so the widgets carry the same rose palette here (same hex values as Theme.swift).

enum WPalette {
    static func ui(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1)
    }

    static func hex(_ h: UInt32) -> Color { Color(ui(h)) }

    /// A colour with its own light and dark values.
    static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { t in t.userInterfaceStyle == .dark ? WPalette.ui(dark) : WPalette.ui(light) })
    }

    static let rose = dyn(0xD6406E, 0xF0668F)
    static let roseBright = hex(0xF0668F)
    static let pink = hex(0xEE6688)
    static let roseDeep = hex(0xB8285A)
    static let plum = hex(0x6A1736)
    static let blush = dyn(0xFCE8EE, 0x3A2029)
    static let water = dyn(0x2F80ED, 0x5BA0F5)
    static let waterLight = hex(0x8EC5FF)
    static let steps = dyn(0x2A9D8F, 0x4CC3B5)
    static let stepsBright = hex(0x3CCB7F)
    static let carbs = dyn(0xE8962A, 0xF5B04F)
    static let gold = hex(0xFFC857)
    static let ember = hex(0xFF8A5B)
    static let ink = dyn(0x2B1520, 0xFBEFF3)
    static let inkSoft = dyn(0x7A5A66, 0xC9A9B5)
    static let track = dyn(0xF3D3DD, 0x4A2B36)
    static let tile = dyn(0xFFFFFF, 0x2A1A21)

    static let hero = LinearGradient(colors: [hex(0xEE6688), hex(0xB8285A)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing)
    static let light = LinearGradient(colors: [dyn(0xFFFFFF, 0x21141A), dyn(0xFCE8EE, 0x3A2029)],
                                      startPoint: .top, endPoint: .bottom)
    static let workout = LinearGradient(colors: [hex(0xF0668F), hex(0xB8285A), hex(0x6A1736)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing)
    static let rest = LinearGradient(colors: [hex(0xB9A2E8), hex(0x7B5CC4), hex(0x4A2E8A)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing)
    static let waterBG = LinearGradient(colors: [dyn(0xF2F8FF, 0x0E1B2E), dyn(0xD9EAFF, 0x163052)],
                                        startPoint: .top, endPoint: .bottom)
    static let waterFill = LinearGradient(colors: [hex(0x8EC5FF), hex(0x2F80ED)],
                                          startPoint: .top, endPoint: .bottom)
    static let stepsBG = LinearGradient(colors: [dyn(0xFFFFFF, 0x0F201D), dyn(0xDDF4EE, 0x18403A)],
                                        startPoint: .top, endPoint: .bottom)
    static let streakBG = LinearGradient(colors: [hex(0xFF9A5B), hex(0xE2457A), hex(0x7E1C4A)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing)
    static let flame = LinearGradient(colors: [hex(0xFFE08A), hex(0xFFB347), hex(0xFF6A3D)],
                                      startPoint: .top, endPoint: .bottom)
    static let lockWallpaper = LinearGradient(colors: [hex(0x3A1027), hex(0x8E2A55), hex(0xE07A9A)],
                                              startPoint: .top, endPoint: .bottom)
}

/// The look behind a home-screen widget. The extension puts it in `containerBackground`
/// (iOS 17+) or behind the padded content (iOS 16); the in-app gallery draws it in a rounded tile.
enum WStyle {
    case hero, light, water, steps, workout, rest, streak

    @ViewBuilder
    var background: some View {
        switch self {
        case .hero: WPalette.hero
        case .light: WPalette.light
        case .water: WPalette.waterBG
        case .steps: WPalette.stepsBG
        case .workout: WPalette.workout
        case .rest: WPalette.rest
        case .streak: WPalette.streakBG
        }
    }
}

/// Rounded system font.
func wFont(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
    .system(size: size, weight: weight, design: .rounded)
}

// MARK: - Links inside medium and large widgets

private struct WLinksEnabledKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True inside the widget extension: parts of medium and large widgets become links.
    /// False in the app's gallery, where the designs are only shown.
    var wLinksEnabled: Bool {
        get { self[WLinksEnabledKey.self] }
        set { self[WLinksEnabledKey.self] = newValue }
    }
}

/// Wraps a part of a medium or large widget in a Link to a rashaqa:// action (widget only).
struct WTap<Content: View>: View {
    let action: String
    let content: Content
    @Environment(\.wLinksEnabled) private var enabled

    init(_ action: String, @ViewBuilder content: () -> Content) {
        self.action = action
        self.content = content()
    }

    var body: some View {
        if enabled {
            Link(destination: WLink.url(action)) { content }
        } else {
            content
        }
    }
}
