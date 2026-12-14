import SwiftUI
import UIKit

// MARK: - The shared API

/// Something worth a little party: a new badge, a record, a streak or a goal reached.
/// Show it with `Celebrations.shared.show(...)` from the main thread, for real events only.
struct Celebration: Identifiable, Equatable {
    enum Kind: String { case achievement, record, streak, goal }

    let id: UUID
    var kind: Kind
    var title: String
    var subtitle: String
    /// SF Symbol name.
    var icon: String

    init(kind: Kind, title: String, subtitle: String, icon: String) {
        self.id = UUID()
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
    }
}

/// The queue of celebrations. `CelebrationOverlay` (on the root view) shows `current` above
/// everything, sheets included, for about 3 seconds or until a tap; the next one follows.
final class Celebrations: ObservableObject {
    static let shared = Celebrations()

    @Published private(set) var current: Celebration? = nil

    private var queue: [Celebration] = []
    private var timer: DispatchWorkItem? = nil
    /// Screenshots (`-demo YES`) show nothing unless the screen asks for it (`-screen celebrate`).
    private let demo = UserDefaults.standard.bool(forKey: "demo")

    /// How long one celebration stays on screen.
    private static let seconds: Double = 3.2

    /// Shows the celebration now, or after the ones already waiting. Main thread.
    func show(_ c: Celebration) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { self.show(c) }
            return
        }
        if demo && Screens.name != "celebrate" { return }
        if current == nil {
            present(c)
            return
        }
        // the same news twice in a row is shown once; at most 6 wait
        if current?.title == c.title && current?.subtitle == c.subtitle { return }
        if queue.contains(where: { $0.title == c.title && $0.subtitle == c.subtitle }) { return }
        if queue.count < 6 { queue.append(c) }
    }

    func dismiss() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { self.dismiss() }
            return
        }
        timer?.cancel()
        timer = nil
        guard current != nil else { return }
        current = nil
        guard !queue.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            guard let self = self, self.current == nil, !self.queue.isEmpty else { return }
            self.present(self.queue.removeFirst())
        }
    }

    private func present(_ c: Celebration) {
        timer?.cancel()
        timer = nil
        current = c
        // the screenshot keeps it on screen
        if demo { return }
        let id = c.id
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, self.current?.id == id else { return }
            self.dismiss()
        }
        timer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Celebrations.seconds, execute: work)
    }

    /// The sample for the screenshot `-screen celebrate`.
    static var sample: Celebration {
        Celebration(kind: .achievement,
                    title: gw("وسام جديد: 7 أيام متتالية", "وسام جديد: 7 أيام متتالية"),
                    subtitle: gw("سجّلتِ أكلكِ أسبوعًا كاملًا دون انقطاع. واصلي!",
                                 "سجّلت أكلك أسبوعًا كاملًا دون انقطاع. واصل!"),
                    icon: "medal.fill")
    }
}

// MARK: - The overlay for the root view

/// Attach once to the root view: `.overlay { CelebrationOverlay() }`. It puts the celebration in
/// its own window above the app, so it shows over sheets too; when that is not possible it
/// draws it right here. It also shows the sample for `-screen celebrate`.
struct CelebrationOverlay: View {
    @ObservedObject private var center = Celebrations.shared
    @State private var inline = false

    var body: some View {
        ZStack {
            if inline {
                CelebrationStage()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(inline && center.current != nil)
        .onChange(of: center.current) { c in
            update(c)
        }
        .onAppear {
            update(center.current)
            if Screens.take("celebrate") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    Celebrations.shared.show(Celebrations.sample)
                }
            }
        }
    }

    private func update(_ c: Celebration?) {
        if c != nil {
            if CelebrationWindow.shared.show() {
                inline = false
            } else {
                inline = true
            }
        } else {
            // let the stage fade out first
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 500_000_000)
                if Celebrations.shared.current == nil {
                    CelebrationWindow.shared.hide()
                }
            }
        }
    }
}

/// A transparent window above the app that holds the stage while a celebration shows.
@MainActor
final class CelebrationWindow {
    static let shared = CelebrationWindow()

    private var window: UIWindow? = nil

    /// False when there is no window scene to put it in.
    func show() -> Bool {
        if window == nil {
            let scenes: [UIWindowScene] = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            let active: UIWindowScene? = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
            guard let scene = active else { return false }
            let w = CelebrationPassWindow(windowScene: scene)
            w.windowLevel = UIWindow.Level.alert + 1
            w.backgroundColor = .clear
            let host = UIHostingController(rootView: AnyView(CelebrationStage()))
            host.view.backgroundColor = .clear
            w.rootViewController = host
            window = w
        }
        window?.isHidden = false
        return true
    }

    func hide() {
        window?.isHidden = true
    }
}

/// Lets touches through to the app whenever no celebration is showing.
private final class CelebrationPassWindow: UIWindow {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard Celebrations.shared.current != nil else { return nil }
        return super.hitTest(point, with: event)
    }
}

// MARK: - The stage

/// Shows `Celebrations.shared.current`, fading between them.
struct CelebrationStage: View {
    @ObservedObject private var center = Celebrations.shared

    var body: some View {
        ZStack {
            if let c = center.current {
                CelebrationScene(celebration: c) { Celebrations.shared.dismiss() }
                    .id(c.id)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeInOut(duration: 0.3), value: center.current?.id)
        .environment(\.layoutDirection, .rightToLeft)
    }
}

/// Colours and particles for each kind: gold trophy, flame, medal, star.
struct CelebrationStyle {
    enum Piece { case confetti, embers, stars }

    let colors: [Color]
    let glow: Color
    let pieces: [Color]
    let piece: Piece

    init(_ kind: Celebration.Kind) {
        switch kind {
        case .record:
            colors = [Color(red: 1.0, green: 0.84, blue: 0.27), Color(red: 0.90, green: 0.55, blue: 0.04)]
            glow = Color(red: 1.0, green: 0.78, blue: 0.2)
            pieces = [Color(red: 1.0, green: 0.84, blue: 0.27), Color(red: 1.0, green: 0.95, blue: 0.7),
                      Color(red: 0.93, green: 0.62, blue: 0.1), Color.white]
            piece = .confetti
        case .streak:
            colors = [Color(red: 1.0, green: 0.66, blue: 0.16), Color(red: 0.92, green: 0.22, blue: 0.16)]
            glow = Color(red: 1.0, green: 0.45, blue: 0.1)
            pieces = [Color(red: 1.0, green: 0.85, blue: 0.3), Color(red: 1.0, green: 0.55, blue: 0.12),
                      Color(red: 0.95, green: 0.3, blue: 0.15)]
            piece = .embers
        case .achievement:
            colors = [Color(red: 0.95, green: 0.42, blue: 0.58), Color(red: 0.58, green: 0.28, blue: 0.86)]
            glow = Color(red: 0.95, green: 0.45, blue: 0.7)
            pieces = [Color(red: 0.95, green: 0.42, blue: 0.58), Color(red: 1.0, green: 0.8, blue: 0.3),
                      Color(red: 0.35, green: 0.75, blue: 0.95), Color(red: 0.45, green: 0.85, blue: 0.55),
                      Color(red: 0.7, green: 0.5, blue: 0.95)]
            piece = .confetti
        case .goal:
            colors = [Color(red: 0.36, green: 0.58, blue: 1.0), Color(red: 0.64, green: 0.33, blue: 0.95)]
            glow = Color(red: 0.55, green: 0.55, blue: 1.0)
            pieces = [Color(red: 1.0, green: 0.85, blue: 0.3), Color.white, Color(red: 0.75, green: 0.7, blue: 1.0)]
            piece = .stars
        }
    }
}

/// One celebration: dimmed background, the animated badge, the words and the particles.
private struct CelebrationScene: View {
    let celebration: Celebration
    let close: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var start = Date()

    var body: some View {
        let style = CelebrationStyle(celebration.kind)
        ZStack {
            Color.black.opacity(0.6)
                .ignoresSafeArea()
            if !reduceMotion {
                ConfettiLayer(style: style, start: start)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
            VStack(spacing: 22) {
                CelebrationBadge(celebration: celebration, style: style, appeared: appeared,
                                 reduceMotion: reduceMotion, start: start)
                    .frame(width: 260, height: 260)
                CelebrationWords(celebration: celebration, appeared: appeared)
            }
            .padding(28)
        }
        .contentShape(Rectangle())
        .onTapGesture { close() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .onAppear {
            start = Date()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            if reduceMotion {
                withAnimation(.easeOut(duration: 0.3)) { appeared = true }
            } else {
                withAnimation(.spring(response: 0.6, dampingFraction: 0.55)) { appeared = true }
            }
        }
    }
}

private struct CelebrationWords: View {
    let celebration: Celebration
    let appeared: Bool

    var body: some View {
        VStack(spacing: 10) {
            Text(celebration.title)
                .font(.title.bold())
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if !celebration.subtitle.isEmpty {
                Text(celebration.subtitle)
                    .font(.body.weight(.medium))
                    .multilineTextAlignment(.center)
                    .opacity(0.9)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(gw("اضغطي للمتابعة", "اضغط للمتابعة"))
                .font(.caption)
                .opacity(0.6)
                .padding(.top, 6)
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.3), radius: 4)
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 24)
    }
}

/// The big round badge: a pulsing glow, a moving decoration for each kind, and the icon.
private struct CelebrationBadge: View {
    let celebration: Celebration
    let style: CelebrationStyle
    let appeared: Bool
    let reduceMotion: Bool
    let start: Date

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: reduceMotion)) { context in
            let t: Double = reduceMotion ? 0 : context.date.timeIntervalSince(start)
            badge(t)
        }
        .scaleEffect(appeared ? 1 : (reduceMotion ? 1 : 0.2))
        .rotationEffect(.degrees(celebration.kind == .goal && !appeared && !reduceMotion ? -200 : 0))
        .offset(y: celebration.kind == .record && !appeared && !reduceMotion ? -220 : 0)
        .opacity(appeared ? 1 : 0)
    }

    private func badge(_ t: Double) -> some View {
        let pulse: CGFloat = CGFloat(1 + 0.07 * sin(t * 3.2))
        return ZStack {
            Circle()
                .fill(style.glow)
                .frame(width: 190, height: 190)
                .blur(radius: 34)
                .opacity(0.85)
                .scaleEffect(pulse)
            decoration(t)
            Circle()
                .fill(LinearGradient(colors: style.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 132, height: 132)
                .overlay(Circle().stroke(Color.white.opacity(0.65), lineWidth: 4))
                .shadow(color: style.glow.opacity(0.8), radius: 18)
            icon(t)
        }
    }

    @ViewBuilder
    private func decoration(_ t: Double) -> some View {
        switch celebration.kind {
        case .record:
            CelebrationRays(color: style.glow, angle: t * 0.35)
                .frame(width: 260, height: 260)
        case .achievement:
            Circle()
                .stroke(Color.white.opacity(0.7), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [2, 12]))
                .frame(width: 170, height: 170)
                .rotationEffect(.radians(t * 0.8))
        case .goal:
            CelebrationStarRing(angle: t * 0.6)
                .frame(width: 210, height: 210)
        case .streak:
            Circle()
                .stroke(style.glow.opacity(0.5), lineWidth: 2)
                .frame(width: 160, height: 160)
                .scaleEffect(1 + 0.25 * ripple(t))
                .opacity(Double(1 - ripple(t)))
        }
    }

    /// 0…1 sawtooth for the streak ripple.
    private func ripple(_ t: Double) -> CGFloat {
        let x: Double = t * 0.8
        return CGFloat(x - x.rounded(.down))
    }

    private func icon(_ t: Double) -> some View {
        let streak: Bool = celebration.kind == .streak
        let fx: Double = 1 + 0.04 * sin(t * 11)
        let fy: Double = 1 + 0.08 * sin(t * 8.3) + 0.03 * sin(t * 17)
        let flickerX: CGFloat = streak ? CGFloat(fx) : 1
        let flickerY: CGFloat = streak ? CGFloat(fy) : 1
        return Image(systemName: celebration.icon)
            .font(.system(size: 60, weight: .bold))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.2), radius: 3, y: 2)
            .scaleEffect(x: flickerX, y: flickerY, anchor: .bottom)
    }
}

/// Soft rays turning behind the trophy.
private struct CelebrationRays: View {
    let color: Color
    let angle: Double

    var body: some View {
        Canvas { gc, size in
            let cx: CGFloat = size.width / 2
            let cy: CGFloat = size.height / 2
            let r: CGFloat = min(size.width, size.height) / 2
            for i in 0..<14 {
                let a: Double = Double(i) / 14 * 2 * Double.pi + angle
                var p = Path()
                p.move(to: CGPoint(x: cx, y: cy))
                p.addLine(to: CGPoint(x: cx + r * CGFloat(cos(a - 0.08)), y: cy + r * CGFloat(sin(a - 0.08))))
                p.addLine(to: CGPoint(x: cx + r * CGFloat(cos(a + 0.08)), y: cy + r * CGFloat(sin(a + 0.08))))
                p.closeSubpath()
                gc.fill(p, with: .color(color.opacity(0.35)))
            }
        }
    }
}

/// Small stars circling the goal badge.
private struct CelebrationStarRing: View {
    let angle: Double

    var body: some View {
        Canvas { gc, size in
            let cx: CGFloat = size.width / 2
            let cy: CGFloat = size.height / 2
            let r: CGFloat = min(size.width, size.height) / 2 - 10
            for i in 0..<8 {
                let a: Double = Double(i) / 8 * 2 * Double.pi + angle
                var g = gc
                g.translateBy(x: cx + r * CGFloat(cos(a)), y: cy + r * CGFloat(sin(a)))
                g.rotate(by: .radians(angle * 2))
                g.fill(ConfettiPainter.star(i % 2 == 0 ? 8 : 5), with: .color(Color(red: 1.0, green: 0.88, blue: 0.4)))
            }
        }
    }
}

// MARK: - Particles

/// Confetti (or rising embers, or stars) drawn in one Canvas, driven by the clock.
private struct ConfettiLayer: View {
    let style: CelebrationStyle
    let start: Date

    var body: some View {
        TimelineView(.animation) { context in
            Canvas { gc, size in
                let t: Double = context.date.timeIntervalSince(start)
                ConfettiPainter.draw(&gc, size: size, t: t, style: style)
            }
        }
    }
}

enum ConfettiPainter {
    /// A fixed pseudo-random number in 0..<1 for particle `i`, property `k`.
    static func rnd(_ i: Int, _ k: Int) -> Double {
        let x: Double = sin(Double(i) * 12.9898 + Double(k) * 78.233) * 43758.5453
        return x - x.rounded(.down)
    }

    static func star(_ r: CGFloat) -> Path {
        var p = Path()
        for k in 0..<10 {
            let radius: CGFloat = k % 2 == 0 ? r : r * 0.45
            let a: Double = Double(k) * Double.pi / 5 - Double.pi / 2
            let pt = CGPoint(x: radius * CGFloat(cos(a)), y: radius * CGFloat(sin(a)))
            if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }

    static func draw(_ gc: inout GraphicsContext, size: CGSize, t: Double, style: CelebrationStyle) {
        let w = Double(size.width)
        let h = Double(size.height)
        guard w > 0, h > 0, t >= 0 else { return }
        let rising = style.piece == .embers

        // a burst out of the badge in the first two seconds
        let burst = 2.2
        if t < burst {
            let cx = w / 2
            let cy = h * 0.42
            for i in 0..<44 {
                let angle = rnd(i, 1) * 2 * Double.pi
                let speed = 180 + rnd(i, 2) * 420
                let gravity: Double = rising ? -260 : 700
                let x = cx + cos(angle) * speed * t * (1 - t / (burst * 2))
                let y = cy + sin(angle) * speed * t * (1 - t / (burst * 2)) + 0.5 * gravity * t * t
                let alpha = max(0, 1 - t / burst)
                piece(&gc, i: i, x: x, y: y, t: t, alpha: alpha, style: style)
            }
        }

        // then a steady fall (or rise, for embers)
        for i in 0..<70 {
            let j = i + 100
            let delay = 0.2 + rnd(j, 3) * 1.4
            let local = t - delay
            if local < 0 { continue }
            let period = 2.8 + rnd(j, 4) * 2.2
            let phase = local.truncatingRemainder(dividingBy: period) / period
            let travel = h + 60
            let y = rising ? h + 30 - phase * travel : -30 + phase * travel
            let sway = sin(local * (1.2 + rnd(j, 6) * 1.8) + rnd(j, 7) * 6) * (rising ? 14 : 26)
            let x = rnd(j, 5) * w + sway
            let fade = rising ? max(0, 1 - phase) : 1
            piece(&gc, i: j, x: x, y: y, t: local, alpha: min(1, local * 3) * fade, style: style)
        }
    }

    private static func piece(_ gc: inout GraphicsContext, i: Int, x: Double, y: Double, t: Double,
                              alpha: Double, style: CelebrationStyle) {
        guard alpha > 0.01, !style.pieces.isEmpty else { return }
        var g = gc
        g.opacity = alpha
        g.translateBy(x: CGFloat(x), y: CGFloat(y))
        let color = style.pieces[i % style.pieces.count]
        let s = CGFloat(5 + rnd(i, 10) * 6)
        switch style.piece {
        case .confetti:
            g.rotate(by: .radians(t * (2 + rnd(i, 8) * 4) + rnd(i, 9) * 6))
            if i % 4 == 0 {
                g.fill(Path(ellipseIn: CGRect(x: -s / 2, y: -s / 2, width: s, height: s)), with: .color(color))
            } else {
                let flip = CGFloat(cos(t * (4 + rnd(i, 11) * 5) + Double(i)))
                g.scaleBy(x: abs(flip) < 0.05 ? 0.05 : flip, y: 1)
                g.fill(Path(roundedRect: CGRect(x: -s / 2, y: -s * 0.3, width: s, height: s * 0.6), cornerRadius: 1),
                       with: .color(color))
            }
        case .embers:
            let r = s * 0.6
            g.fill(Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2)), with: .color(color))
            g.opacity = alpha * 0.3
            g.fill(Path(ellipseIn: CGRect(x: -r * 2, y: -r * 2, width: r * 4, height: r * 4)), with: .color(color))
        case .stars:
            g.rotate(by: .radians(t * (1 + rnd(i, 8) * 2)))
            g.fill(star(s * 0.9), with: .color(color))
        }
    }
}
