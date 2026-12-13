import SwiftUI
import UIKit

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}

extension Color {
    /// A colour with its own light and dark values.
    static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

enum Theme {
    static let primary = Color.dyn(0xD6406E, 0xF0668F)
    static let soft = Color.dyn(0xFCE8EE, 0x3A2029)
    static let protein = Color.dyn(0xD6406E, 0xF0668F)
    static let carbs = Color.dyn(0xE8962A, 0xF5B04F)
    static let fat = Color.dyn(0x2A9D8F, 0x4CC3B5)
    static let water = Color.dyn(0x2F80ED, 0x5BA0F5)
    static let good = Color.dyn(0x1F9D55, 0x3CCB7F)
    static let upper = Color.dyn(0x2A9D8F, 0x3DB5A8)
    static let bg = Color(UIColor.systemGroupedBackground)
    static let card = Color(UIColor.secondarySystemGroupedBackground)
    static let field = Color(UIColor.tertiarySystemFill)
    static let youtube = Color(red: 0.93, green: 0.11, blue: 0.11)
    static let hero = LinearGradient(colors: [Color.dyn(0xEE6688, 0xA8325A), Color.dyn(0xB8285A, 0x6A1736)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct Card: ViewModifier {
    var padding: CGFloat
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

extension View {
    func card(_ padding: CGFloat = 16) -> some View { modifier(Card(padding: padding)) }
}

struct FilledButton: ButtonStyle {
    var color: Color = Theme.primary
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(color.opacity(configuration.isPressed ? 0.8 : 1),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct SoftButton: ButtonStyle {
    var color: Color = Theme.primary
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(color.opacity(configuration.isPressed ? 0.22 : 0.12),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct Ring: View {
    var progress: Double
    var color: Color
    var track: Color = Color.primary.opacity(0.1)
    var width: CGFloat = 12

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: width)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(progress, 0), 1)))
                .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.5), value: progress)
        }
    }
}

/// A horizontal progress capsule. In right-to-left layout it fills from the right.
struct Bar: View {
    var progress: Double
    var color: Color
    var track: Color? = nil
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(track ?? color.opacity(0.15))
                Capsule().fill(color)
                    .frame(width: g.size.width * CGFloat(min(max(progress, 0), 1)))
            }
        }
        .frame(height: height)
    }
}

struct MacroRow: View {
    let title: String
    let value: Double
    let target: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                Text(Fmt.n(value) + " / " + Fmt.n(target) + " غ")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            Bar(progress: target > 0 ? value / target : 0, color: color)
        }
    }
}

struct Chip: View {
    let title: String
    var icon: String? = nil
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .foregroundStyle(selected ? Color.white : Color.primary)
            .background(selected ? Theme.primary : Theme.card, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct InfoPill: View {
    let icon: String
    let text: String
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(Theme.primary)
            Text(text)
        }
        .font(.subheadline.weight(.medium))
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Theme.field, in: Capsule())
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.title3.bold())
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 6)
    }
}

/// A text field for numbers that accepts Arabic or Western digits.
struct NumberField: View {
    var placeholder = ""
    @Binding var value: Double
    var digits = 1

    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField(placeholder, text: $text)
            .keyboardType(.decimalPad)
            .focused($focused)
            .onAppear { text = show(value) }
            .onChange(of: value) { v in
                if !focused { text = show(v) }
            }
            .onChange(of: text) { t in
                guard focused else { return }
                if let v = Fmt.parse(t) { value = v } else if t.isEmpty { value = 0 }
            }
            .onChange(of: focused) { f in
                if !f { text = show(value) }
            }
    }

    private func show(_ v: Double) -> String { v == 0 ? "" : Fmt.n(v, digits: digits) }
}
