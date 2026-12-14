import SwiftUI

// Small drawing parts used by the widget designs (WidgetDesigns.swift). Shared by the app and
// the widget extension.

/// A progress ring with a gradient stroke and something in the middle.
struct WRing<Center: View>: View {
    var progress: Double
    var colors: [Color]
    var track: Color
    var width: CGFloat
    let center: Center

    init(progress: Double, colors: [Color], track: Color, width: CGFloat, @ViewBuilder center: () -> Center) {
        self.progress = progress
        self.colors = colors
        self.track = track
        self.width = width
        self.center = center()
    }

    private var p: Double { min(max(progress.isFinite ? progress : 0, 0), 1) }

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: width)
            Circle()
                .trim(from: 0, to: CGFloat(max(p, 0.001)))
                .stroke(AngularGradient(gradient: Gradient(colors: colors), center: .center,
                                        startAngle: .degrees(0), endAngle: .degrees(360 * max(p, 0.05))),
                        style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(p > 0 ? 1 : 0)
            center
        }
        .padding(width / 2)
    }
}

/// A horizontal capsule that fills from the leading edge (the right in Arabic).
struct WBar: View {
    var progress: Double
    var color: Color
    var track: Color
    var height: CGFloat = 7

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(color)
                    .frame(width: max(height, g.size.width * CGFloat(min(max(progress.isFinite ? progress : 0, 0), 1))))
                    .opacity(progress > 0 ? 1 : 0)
            }
        }
        .frame(height: height)
    }
}

/// One row of the "today" widgets: icon, title, value and a bar.
struct WMetricRow: View {
    let icon: String
    let title: String
    let value: String
    let progress: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(wFont(10, .bold))
                    .foregroundStyle(color)
                Text(title)
                    .font(wFont(11, .bold))
                    .foregroundStyle(WPalette.ink)
                Spacer(minLength: 2)
                Text(value)
                    .font(wFont(10, .semibold))
                    .foregroundStyle(WPalette.inkSoft)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            WBar(progress: progress, color: color, track: color.opacity(0.16), height: 7)
        }
    }
}

/// The app's mark: a white disc with a figure, on any background.
struct WAppMark: View {
    var size: CGFloat = 34
    var tint: Color = WPalette.rose

    var body: some View {
        ZStack {
            Circle().fill(Color.white)
            Image(systemName: "figure.strengthtraining.functional")
                .font(.system(size: size * 0.5, weight: .semibold))
                .foregroundStyle(tint)
        }
        .frame(width: size, height: size)
        .shadow(color: Color.black.opacity(0.12), radius: 3, y: 1)
    }
}

/// A small pill on a coloured background.
struct WPill: View {
    let text: String
    var icon: String? = nil
    var fg: Color = .white
    var bg: Color = Color.white.opacity(0.22)

    var body: some View {
        HStack(spacing: 3) {
            if let icon = icon {
                Image(systemName: icon).font(wFont(9, .bold))
            }
            Text(text).font(wFont(10, .bold)).lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(bg, in: Capsule())
    }
}

// MARK: - Water

/// A glass: wide at the top, narrower with rounded corners at the bottom.
struct WGlassShape: Shape {
    func path(in r: CGRect) -> Path {
        let inset = r.width * 0.13
        let c = min(10, r.width * 0.18)
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - inset, y: r.maxY - c))
        p.addQuadCurve(to: CGPoint(x: r.maxX - inset - c, y: r.maxY),
                       control: CGPoint(x: r.maxX - inset, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + inset + c, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.minX + inset, y: r.maxY - c),
                       control: CGPoint(x: r.minX + inset, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// Water up to `level` (0…1) with a wavy surface.
struct WWaveShape: Shape {
    var level: Double
    var phase: Double
    var amplitude: CGFloat = 3.5
    var waves: Double = 1.3

    func path(in r: CGRect) -> Path {
        let l = CGFloat(min(max(level.isFinite ? level : 0, 0), 1))
        let y0 = r.maxY - r.height * l
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        let steps = 36
        for i in 0...steps {
            let t = Double(i) / Double(steps)
            let x = r.minX + r.width * CGFloat(t)
            let y = y0 + amplitude * CGFloat(sin(t * 2 * Double.pi * waves + phase))
            p.addLine(to: CGPoint(x: x, y: min(y, r.maxY)))
        }
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// A glass of water filled to `level`, with two waves and bubbles, and drops around it.
struct WWaterGlass: View {
    var level: Double
    var drops = true

    var body: some View {
        ZStack {
            WGlassShape().fill(Color.white.opacity(0.35))
            ZStack {
                WWaveShape(level: level, phase: 0.9, amplitude: 3.5)
                    .fill(WPalette.waterLight.opacity(0.55))
                WWaveShape(level: max(0, level - 0.03), phase: 2.6, amplitude: 3)
                    .fill(WPalette.waterFill)
                bubbles
            }
            .clipShape(WGlassShape())
            WGlassShape().stroke(WPalette.water.opacity(0.55), lineWidth: 2)
            // a glint on the glass
            Capsule()
                .fill(Color.white.opacity(0.55))
                .frame(width: 3, height: 26)
                .rotationEffect(.degrees(-8))
                .offset(x: -12, y: -14)
            if drops { dropsAround }
        }
    }

    private var bubbles: some View {
        GeometryReader { g in
            let w = g.size.width
            let h = g.size.height
            ZStack {
                Circle().fill(Color.white.opacity(0.55)).frame(width: 4, height: 4)
                    .position(x: w * 0.38, y: h * 0.82)
                Circle().fill(Color.white.opacity(0.45)).frame(width: 3, height: 3)
                    .position(x: w * 0.6, y: h * 0.7)
                Circle().fill(Color.white.opacity(0.4)).frame(width: 5, height: 5)
                    .position(x: w * 0.5, y: h * 0.9)
            }
            .opacity(level > 0.15 ? 1 : 0)
        }
    }

    private var dropsAround: some View {
        GeometryReader { g in
            let w = g.size.width
            let h = g.size.height
            ZStack {
                Image(systemName: "drop.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(WPalette.water.opacity(0.8))
                    .position(x: w * 1.02, y: -h * 0.04)
                Image(systemName: "drop.fill")
                    .font(.system(size: 7))
                    .foregroundStyle(WPalette.water.opacity(0.5))
                    .position(x: w * 0.9, y: -h * 0.16)
                Image(systemName: "drop.fill")
                    .font(.system(size: 8))
                    .foregroundStyle(WPalette.water.opacity(0.6))
                    .position(x: -w * 0.04, y: h * 0.06)
            }
        }
    }
}

// MARK: - Flame

/// A glowing flame for the streak.
struct WFlame: View {
    var size: CGFloat = 52

    var body: some View {
        ZStack {
            Image(systemName: "flame.fill")
                .font(.system(size: size))
                .foregroundStyle(WPalette.gold)
                .blur(radius: size * 0.22)
                .opacity(0.75)
            Image(systemName: "flame.fill")
                .font(.system(size: size))
                .foregroundStyle(WPalette.flame)
            Image(systemName: "flame.fill")
                .font(.system(size: size * 0.42))
                .foregroundStyle(Color.white.opacity(0.85))
                .offset(y: size * 0.2)
        }
    }
}

/// Seven dots: the last `filled` are lit (the days of the streak in this week).
struct WWeekDots: View {
    var filled: Int
    var on: Color = .white
    var off: Color = Color.white.opacity(0.3)

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<7, id: \.self) { i in
                Circle()
                    .fill(i >= 7 - min(max(filled, 0), 7) ? on : off)
                    .frame(width: 7, height: 7)
            }
        }
    }
}
