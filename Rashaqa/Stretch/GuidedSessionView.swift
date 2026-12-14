import SwiftUI
import UIKit

/// One step of a guided session: one hold of a stretch, or one side of a Pilates exercise.
struct GuidedStep {
    /// The stretch or exercise id; steps with the same id belong to the same move.
    var group: String
    var title: String
    /// "الجهة اليمنى · الجولة 1 من 2", or nil.
    var detail: String?
    var tip: String
    var video: String
    /// Seconds for a timed step; nil when the step is counted in reps.
    var seconds: Int?
    /// Reps for a rep step: she does them at her own pace and taps «تم».
    var reps: Int?
    /// Seconds of «راحة» before this step when the session reaches it by itself.
    var restBefore: Int = 0

    var isTimed: Bool { seconds != nil || reps == nil }
    var workSeconds: Double { Double(max(seconds ?? 30, 1)) }

    /// "تكرار واحد", "تكراران", "10 تكرارات", "12 تكرارًا" without the number for 3 and up.
    static func repsWord(_ n: Int) -> String {
        switch n {
        case 1: return "تكرار"
        case 2: return "تكراران"
        case 3...10: return "تكرارات"
        default: return "تكرارًا"
        }
    }
}

enum GuidedPhase {
    case rest, prep, work, done
}

/// The guided mode shared by stretching and Pilates, shown as a full-screen cover.
/// Before each step: an optional «راحة», then a «استعدّي» pause. A timed step counts down on a
/// ring; a rep step shows the reps and a big «تم». A light buzz when a step starts and when a
/// timed step ends; the screen stays awake. The countdown runs from an end date, so it stays
/// right after the app was in the background.
struct GuidedSessionView: View {
    let title: String
    let steps: [GuidedStep]
    let color: Color
    /// Shown while a timed step runs ("اثبتي وتنفسي").
    let workLabel: String
    /// Lines under «أحسنتِ، انتهيتِ!».
    let summary: [String]
    let prepSeconds: Int

    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var phase: GuidedPhase = .prep
    /// When the current phase ends; nil while paused, during a rep step, or when done.
    @State private var end: Date? = nil
    /// Seconds left in the phase while paused; nil while running.
    @State private var pausedLeft: Double? = nil
    @State private var now = Date()
    @State private var started = false

    private let clock = Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()

    init(title: String, steps: [GuidedStep], color: Color, workLabel: String, summary: [String], prepSeconds: Int = 5) {
        self.title = title
        self.steps = steps
        self.color = color
        self.workLabel = workLabel
        self.summary = summary
        self.prepSeconds = max(prepSeconds, 1)
    }

    var body: some View {
        VStack(spacing: 0) {
            GuidedTopBar(title: title, position: positionText, progress: overallProgress, color: color) {
                dismiss()
            }
            Spacer(minLength: 12)
            if phase == .done || steps.isEmpty {
                GuidedDone(summary: summary)
            } else if let step = currentStep {
                GuidedNow(step: step, phase: phase, paused: pausedLeft != nil, remaining: remaining,
                          length: phaseLength(phase, index), color: color, workLabel: workLabel,
                          next: nextName, onVideo: openVideo)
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
                start(0, rest: false)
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
                    .buttonStyle(FilledButton(color: color))
                if !steps.isEmpty {
                    Button { start(0, rest: false) } label: {
                        Label("من البداية", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(SoftButton(color: color))
                }
            }
        } else {
            HStack(spacing: 28) {
                GuidedRoundButton(icon: "chevron.backward", size: 60, filled: false, color: color) {
                    start(index - 1, rest: false)
                }
                .accessibilityLabel("السابق")
                middleButton
                GuidedRoundButton(icon: "chevron.forward", size: 60, filled: false, color: color) {
                    skip()
                }
                .accessibilityLabel("التالي")
            }
        }
    }

    @ViewBuilder private var middleButton: some View {
        if isWaitingForReps {
            GuidedRoundButton(icon: "checkmark", size: 84, filled: true, color: color) { completeReps() }
                .accessibilityLabel("تم")
        } else {
            GuidedRoundButton(icon: pausedLeft == nil ? "pause.fill" : "play.fill", size: 84, filled: true, color: color) {
                togglePause()
            }
            .accessibilityLabel(pausedLeft == nil ? "إيقاف مؤقت" : "متابعة")
        }
    }

    private var currentStep: GuidedStep? {
        index >= 0 && index < steps.count ? steps[index] : nil
    }

    private var isWaitingForReps: Bool {
        phase == .work && !(currentStep?.isTimed ?? true)
    }

    /// The next move's name while doing the last part of this one.
    private var nextName: String? {
        guard phase == .work, index + 1 < steps.count, let cur = currentStep else { return nil }
        let next = steps[index + 1]
        return next.group == cur.group ? nil : next.title
    }

    private var positionText: String {
        if steps.isEmpty { return "" }
        return Fmt.int(min(index + 1, steps.count)) + " من " + Fmt.int(steps.count)
    }

    private var overallProgress: Double {
        if phase == .done || steps.isEmpty { return 1 }
        var done = Double(index)
        if phase == .work, let step = currentStep, step.isTimed {
            let len = step.workSeconds
            done += len > 0 ? (1 - remaining / len) : 0
        }
        return done / Double(steps.count)
    }

    private var remaining: Double {
        if let left = pausedLeft { return left }
        guard let e = end else { return 0 }
        return max(0, e.timeIntervalSince(now))
    }

    private func phaseLength(_ p: GuidedPhase, _ i: Int) -> Double {
        guard i >= 0, i < steps.count else { return 1 }
        switch p {
        case .rest: return Double(max(steps[i].restBefore, 1))
        case .prep: return Double(prepSeconds)
        case .work: return steps[i].workSeconds
        case .done: return 1
        }
    }

    // MARK: timing

    /// Moves through every phase that ended by `t` (several after a while in the background),
    /// then writes the state once. Stops at a rep step, which waits for «تم».
    /// Buzzes only for an end that just happened.
    private func tick(_ t: Date) {
        now = t
        guard pausedLeft == nil, phase != .done, var e = end, !steps.isEmpty else { return }
        var p = phase
        var i = index
        var buzz = 0   // 1 light (a step starts), 2 success (a timed step ended)
        var changed = false
        var waiting = false
        while t >= e && p != .done && !waiting {
            changed = true
            let fresh = t.timeIntervalSince(e) < 1.5
            switch p {
            case .rest:
                p = .prep
                e = e.addingTimeInterval(Double(prepSeconds))
            case .prep:
                p = .work
                if fresh { buzz = 1 }
                if steps[i].isTimed {
                    e = e.addingTimeInterval(steps[i].workSeconds)
                } else {
                    waiting = true
                }
            case .work:
                if fresh { buzz = 2 }
                if i + 1 < steps.count {
                    i += 1
                    let r = steps[i].restBefore
                    if r > 0 {
                        p = .rest
                        e = e.addingTimeInterval(Double(r))
                    } else {
                        p = .prep
                        e = e.addingTimeInterval(Double(prepSeconds))
                    }
                } else {
                    p = .done
                }
            case .done:
                waiting = true
            }
        }
        guard changed else { return }
        index = i
        phase = p
        end = (p == .done || waiting) ? nil : e
        if p == .done {
            UIApplication.shared.isIdleTimerDisabled = false
        }
        if buzz == 2 {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else if buzz == 1 {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    /// Starts step `i`: its «راحة» first when `rest` is true and it has one, then «استعدّي».
    /// Past the last step it ends the session.
    private func start(_ i: Int, rest: Bool) {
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
        let r = rest ? steps[j].restBefore : 0
        if r > 0 {
            phase = .rest
            end = t.addingTimeInterval(Double(r))
        } else {
            phase = .prep
            end = t.addingTimeInterval(Double(prepSeconds))
        }
        UIApplication.shared.isIdleTimerDisabled = true
    }

    /// «التالي»: skips the rest, or moves on to the next step.
    private func skip() {
        if phase == .rest {
            start(index, rest: false)
        } else {
            start(index + 1, rest: false)
        }
    }

    /// «تم» on a rep step: on to the next step, with its rest.
    private func completeReps() {
        guard isWaitingForReps else { return }
        if index + 1 < steps.count {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        start(index + 1, rest: true)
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
        if pausedLeft == nil && end != nil { togglePause() }
        YouTube.open(step.video)
    }
}

// MARK: - Parts

private struct GuidedTopBar: View {
    let title: String
    let position: String
    let progress: Double
    let color: Color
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
            Bar(progress: progress, color: color, height: 6)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}

private struct GuidedNow: View {
    let step: GuidedStep
    let phase: GuidedPhase
    let paused: Bool
    let remaining: Double
    let length: Double
    let color: Color
    let workLabel: String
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
            Text(step.title)
                .font(.title2.bold())
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
            if let detail = step.detail {
                Text(detail)
                    .font(.headline)
                    .foregroundStyle(Theme.primary)
            }
            center
                .frame(width: 210, height: 210)
                .padding(.vertical, 4)
            if let next {
                Text("التالي: " + next)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if !step.tip.isEmpty {
                Text(step.tip)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
                    .padding(.horizontal, 24)
            }
            if YouTube.id(step.video) != nil {
                Button(action: onVideo) {
                    Label(gw("شاهدي الفيديو", "شاهد الفيديو"), systemImage: "play.rectangle.fill")
                }
                .buttonStyle(SoftButton(color: Theme.youtube))
            }
        }
    }

    @ViewBuilder private var center: some View {
        if phase == .work, !step.isTimed, let reps = step.reps {
            GuidedRepsBadge(reps: reps, color: color)
        } else {
            GuidedCountdownRing(remaining: remaining, length: length, color: ringColor)
        }
    }

    private var statusText: String {
        if paused { return "متوقف مؤقتًا" }
        switch phase {
        case .rest: return "راحة"
        case .prep: return gw("استعدّي", "استعدّ")
        case .work: return step.isTimed ? workLabel : gw("بإيقاعك، ثم اضغطي «تم»", "بإيقاعك، ثم اضغط «تم»")
        case .done: return ""
        }
    }

    private var statusColor: Color {
        if paused { return Color.secondary }
        switch phase {
        case .rest: return Theme.water
        case .prep: return Theme.carbs
        default: return color
        }
    }

    private var ringColor: Color {
        switch phase {
        case .rest: return Theme.water
        case .prep: return Theme.carbs
        default: return color
        }
    }
}

private struct GuidedCountdownRing: View {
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

private struct GuidedRepsBadge: View {
    let reps: Int
    let color: Color

    var body: some View {
        ZStack {
            Circle().fill(color.opacity(0.12))
            Circle().stroke(color, lineWidth: 16)
            VStack(spacing: 0) {
                Text(Fmt.int(reps))
                    .font(.system(size: 64, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text(GuidedStep.repsWord(reps))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct GuidedDone: View {
    let summary: [String]

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 72))
                .foregroundStyle(Theme.good)
            Text(gw("أحسنتِ، انتهيتِ! 👏", "أحسنت، انتهيت! 👏"))
                .font(.title.bold())
            ForEach(Array(summary.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
    }
}

private struct GuidedRoundButton: View {
    let icon: String
    let size: CGFloat
    let filled: Bool
    let color: Color
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(filled ? Font.title.weight(.bold) : Font.title3.weight(.bold))
                .foregroundStyle(filled ? Color.white : color)
                .frame(width: size, height: size)
                .background(filled ? color : color.opacity(0.14), in: Circle())
        }
        .buttonStyle(.plain)
    }
}
