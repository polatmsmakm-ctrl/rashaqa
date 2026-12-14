import SwiftUI
import UIKit

/// One hold of a guided session: a stretch, which side, which round.
struct StretchStep {
    let stretch: Stretch
    /// 0 when the stretch has no sides, 1 right, 2 left.
    let side: Int
    /// 1-based.
    let round: Int

    var sideText: String? {
        switch side {
        case 1: return "الجهة اليمنى"
        case 2: return "الجهة اليسرى"
        default: return nil
        }
    }

    var roundText: String? {
        stretch.rounds > 1 ? "الجولة " + Fmt.int(round) + " من " + Fmt.int(stretch.rounds) : nil
    }

    static func make(_ stretches: [Stretch]) -> [StretchStep] {
        var out: [StretchStep] = []
        for s in stretches {
            for r in 1...max(s.rounds, 1) {
                if s.sides {
                    out.append(StretchStep(stretch: s, side: 1, round: r))
                    out.append(StretchStep(stretch: s, side: 2, round: r))
                } else {
                    out.append(StretchStep(stretch: s, side: 0, round: r))
                }
            }
        }
        return out
    }
}

enum StretchPhase {
    case prep, hold, done
}

/// The guided mode, shown as a full-screen cover: a get-ready pause, then a countdown ring
/// for each hold, a light buzz at the end of every hold, and the screen kept awake.
/// The countdown runs from an end date, so it stays right after the app was in the background.
struct StretchSessionView: View {
    let title: String
    private let steps: [StretchStep]
    private let stretchCount: Int
    private let totalMinutes: Int

    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var phase: StretchPhase = .prep
    /// When the current phase ends; nil while paused or done.
    @State private var end: Date? = nil
    /// Seconds left in the phase while paused; nil while running.
    @State private var pausedLeft: Double? = nil
    @State private var now = Date()
    @State private var started = false

    private let clock = Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()

    init(title: String, stretches: [Stretch]) {
        self.title = title
        self.steps = StretchStep.make(stretches)
        self.stretchCount = stretches.count
        self.totalMinutes = StretchLibrary.minutes(stretches)
    }

    var body: some View {
        VStack(spacing: 0) {
            StretchSessionTopBar(title: title, position: positionText, progress: overallProgress) {
                dismiss()
            }
            Spacer(minLength: 12)
            if phase == .done || steps.isEmpty {
                StretchSessionDone(count: stretchCount, minutes: totalMinutes)
            } else if let step = currentStep {
                StretchSessionNow(step: step, phase: phase, paused: pausedLeft != nil,
                                  remaining: remaining, length: phaseLength(phase, index),
                                  next: nextStretchName, onVideo: openVideo)
            }
            Spacer(minLength: 12)
            controls
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
        }
        .background(Theme.bg.ignoresSafeArea())
        .onReceive(clock) { t in tick(t) }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            if !started {
                started = true
                go(to: 0)
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    // MARK: views

    @ViewBuilder private var controls: some View {
        if phase == .done || steps.isEmpty {
            VStack(spacing: 12) {
                Button { dismiss() } label: { Text("تم") }
                    .buttonStyle(FilledButton(color: Theme.upper))
                if !steps.isEmpty {
                    Button { go(to: 0) } label: {
                        Label("من البداية", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(SoftButton(color: Theme.upper))
                }
            }
        } else {
            HStack(spacing: 28) {
                StretchRoundButton(icon: "chevron.backward", size: 60, filled: false) { go(to: index - 1) }
                    .accessibilityLabel("السابق")
                StretchRoundButton(icon: pausedLeft == nil ? "pause.fill" : "play.fill", size: 84, filled: true) {
                    togglePause()
                }
                .accessibilityLabel(pausedLeft == nil ? "إيقاف مؤقت" : "متابعة")
                StretchRoundButton(icon: "chevron.forward", size: 60, filled: false) { go(to: index + 1) }
                    .accessibilityLabel("التالي")
            }
        }
    }

    private var currentStep: StretchStep? {
        index >= 0 && index < steps.count ? steps[index] : nil
    }

    /// The next stretch's name while holding the last side and round of this one.
    private var nextStretchName: String? {
        guard phase == .hold, index + 1 < steps.count, let cur = currentStep else { return nil }
        let next = steps[index + 1].stretch
        return next.id == cur.stretch.id ? nil : next.name
    }

    private var positionText: String {
        if steps.isEmpty { return "" }
        return Fmt.int(min(index + 1, steps.count)) + " من " + Fmt.int(steps.count)
    }

    private var overallProgress: Double {
        if phase == .done || steps.isEmpty { return 1 }
        var done = Double(index)
        if phase == .hold {
            let len = phaseLength(.hold, index)
            done += len > 0 ? (1 - remaining / len) : 0
        }
        return done / Double(steps.count)
    }

    private var remaining: Double {
        if let left = pausedLeft { return left }
        guard let e = end else { return 0 }
        return max(0, e.timeIntervalSince(now))
    }

    private func phaseLength(_ p: StretchPhase, _ i: Int) -> Double {
        switch p {
        case .prep:
            return Double(StretchLibrary.prepSeconds)
        case .hold:
            guard i >= 0, i < steps.count else { return 1 }
            return Double(max(steps[i].stretch.hold, 1))
        case .done:
            return 0
        }
    }

    // MARK: timing

    /// Moves through every phase that ended by `t` (several after a while in the background),
    /// then writes the state once. Buzzes only for an end that just happened.
    private func tick(_ t: Date) {
        now = t
        guard pausedLeft == nil, phase != .done, var e = end else { return }
        var p = phase
        var i = index
        var buzz = 0   // 1 light (hold starts), 2 success (hold ended)
        var changed = false
        while t >= e && p != .done {
            changed = true
            let fresh = t.timeIntervalSince(e) < 1.5
            if p == .prep {
                p = .hold
                e = e.addingTimeInterval(phaseLength(.hold, i))
                if fresh { buzz = 1 }
            } else {
                if fresh { buzz = 2 }
                if i + 1 < steps.count {
                    i += 1
                    p = .prep
                    e = e.addingTimeInterval(phaseLength(.prep, i))
                } else {
                    p = .done
                }
            }
        }
        guard changed else { return }
        index = i
        phase = p
        end = p == .done ? nil : e
        if p == .done {
            UIApplication.shared.isIdleTimerDisabled = false
        }
        if buzz == 2 {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else if buzz == 1 {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    /// Starts step `i` with its get-ready pause; past the last step it ends the session.
    private func go(to i: Int) {
        guard !steps.isEmpty else {
            phase = .done
            return
        }
        let t = Date()
        now = t
        pausedLeft = nil
        if i >= steps.count {
            index = steps.count - 1
            phase = .done
            end = nil
            UIApplication.shared.isIdleTimerDisabled = false
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            return
        }
        let j = max(0, i)
        index = j
        phase = .prep
        end = t.addingTimeInterval(phaseLength(.prep, j))
        UIApplication.shared.isIdleTimerDisabled = true
    }

    private func togglePause() {
        let t = Date()
        tick(t)
        guard phase != .done else { return }
        if let left = pausedLeft {
            end = t.addingTimeInterval(left)
            pausedLeft = nil
        } else if let e = end {
            pausedLeft = max(0, e.timeIntervalSince(t))
            end = nil
        }
    }

    private func openVideo() {
        guard let step = currentStep else { return }
        if pausedLeft == nil { togglePause() }
        YouTube.open(step.stretch.video)
    }
}

// MARK: - Parts

private struct StretchSessionTopBar: View {
    let title: String
    let position: String
    let progress: Double
    var onClose: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.headline)
                        .foregroundStyle(Color.primary)
                        .frame(width: 40, height: 40)
                        .background(Theme.field, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("إغلاق")
                Spacer()
                Text(title).font(.headline).lineLimit(1)
                Spacer()
                Text(position)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .frame(minWidth: 40)
            }
            Bar(progress: progress, color: Theme.upper, height: 6)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}

private struct StretchSessionNow: View {
    let step: StretchStep
    let phase: StretchPhase
    let paused: Bool
    let remaining: Double
    let length: Double
    let next: String?
    var onVideo: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Text(statusText)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(statusColor)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(statusColor.opacity(0.14), in: Capsule())
            Text(step.stretch.name)
                .font(.title2.bold())
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
            if let detail = detailText {
                Text(detail)
                    .font(.headline)
                    .foregroundStyle(Theme.primary)
            }
            StretchCountdownRing(remaining: remaining, length: length,
                                 color: phase == .prep ? Theme.carbs : Theme.upper)
                .frame(width: 210, height: 210)
                .padding(.vertical, 4)
            if let next {
                Text("التالي: " + next)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if !step.stretch.tip.isEmpty {
                Text(step.stretch.tip)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
                    .padding(.horizontal, 24)
            }
            if YouTube.id(step.stretch.video) != nil {
                Button(action: onVideo) {
                    Label("شاهدي الفيديو", systemImage: "play.rectangle.fill")
                }
                .buttonStyle(SoftButton(color: Theme.youtube))
            }
        }
    }

    private var statusText: String {
        if paused { return "متوقف مؤقتًا" }
        return phase == .prep ? "استعدّي" : "اثبتي وتنفسي"
    }

    private var statusColor: Color {
        if paused { return Color.secondary }
        return phase == .prep ? Theme.carbs : Theme.upper
    }

    private var detailText: String? {
        let parts = [step.sideText, step.roundText].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

private struct StretchCountdownRing: View {
    let remaining: Double
    let length: Double
    let color: Color

    var body: some View {
        let secs = Int(remaining.rounded(.up))
        ZStack {
            Ring(progress: length > 0 ? remaining / length : 0, color: color, width: 16)
            VStack(spacing: 0) {
                Text(Fmt.int(secs))
                    .font(.system(size: 64, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text("ثانية")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct StretchSessionDone: View {
    let count: Int
    let minutes: Int

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 72))
                .foregroundStyle(Theme.good)
            Text("أحسنتِ، انتهيتِ! 👏")
                .font(.title.bold())
            if count > 0 {
                Text("أنهيتِ " + StretchLibrary.countText(count) + " في نحو " + StretchLibrary.minutesText(minutes) + ".")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Text("اشربي ماءً، وكرريها متى شعرتِ بالشد.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
    }
}

private struct StretchRoundButton: View {
    let icon: String
    let size: CGFloat
    let filled: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(filled ? Font.title.weight(.bold) : Font.title3.weight(.bold))
                .foregroundStyle(filled ? Color.white : Theme.upper)
                .frame(width: size, height: size)
                .background(filled ? Theme.upper : Theme.upper.opacity(0.14), in: Circle())
        }
        .buttonStyle(.plain)
    }
}
