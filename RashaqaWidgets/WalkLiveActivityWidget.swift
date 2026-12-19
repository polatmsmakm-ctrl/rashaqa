import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// The running walk on the Lock Screen and in the Dynamic Island.
@available(iOS 16.1, *)
struct WalkLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WalkActivityAttributes.self) { context in
            WalkLockScreenView(attributes: context.attributes, state: context.state)
                .activityBackgroundTint(Color(red: 0.12, green: 0.08, blue: 0.10))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.attributes.mode, systemImage: context.attributes.icon)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(WalkActivityColors.pink)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    WalkActivityClock(state: context.state)
                        .font(.title3.bold())
                        .monospacedDigit()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        WalkActivityNumbers(state: context.state)
                        if let phase = context.state.phase {
                            WalkActivityPhase(phase: phase, ends: context.state.phaseEnds)
                        }
                        WalkActivityButton(paused: context.state.paused)
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.paused ? "pause.fill" : "figure.walk")
                    .foregroundStyle(context.state.paused ? WalkActivityColors.orange : WalkActivityColors.pink)
            } compactTrailing: {
                WalkActivityClock(state: context.state)
                    .monospacedDigit()
                    .frame(maxWidth: 52)
            } minimal: {
                Image(systemName: context.state.paused ? "pause.fill" : "figure.walk")
                    .foregroundStyle(WalkActivityColors.pink)
            }
        }
    }
}

enum WalkActivityColors {
    static let pink = Color(red: 0.94, green: 0.40, blue: 0.56)
    static let orange = Color(red: 0.96, green: 0.69, blue: 0.31)
    static let green = Color(red: 0.24, green: 0.80, blue: 0.50)
}

/// Counts up by itself while walking; stands still during a rest.
@available(iOS 16.1, *)
struct WalkActivityClock: View {
    let state: WalkActivityAttributes.ContentState

    var body: some View {
        if let start = state.clockStart, !state.paused {
            Text(timerInterval: start...start.addingTimeInterval(6 * 3600), countsDown: false)
                .multilineTextAlignment(.trailing)
        } else {
            Text(WalkActivityClock.text(state.seconds))
                .foregroundStyle(WalkActivityColors.orange)
        }
    }

    static func text(_ seconds: Double) -> String {
        let s = max(0, Int(seconds))
        if s >= 3600 { return String(format: "%ld:%02ld:%02ld", s / 3600, (s % 3600) / 60, s % 60) }
        return String(format: "%ld:%02ld", s / 60, s % 60)
    }
}

@available(iOS 16.1, *)
struct WalkActivityNumbers: View {
    let state: WalkActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 0) {
            item(String(state.steps), "خطوة")
            item(String(format: "%.2f", state.km), "كم")
            item(String(state.kcal), "سعرة")
        }
    }

    private func item(_ value: String, _ unit: String) -> some View {
        VStack(spacing: 1) {
            Text(value)
                .font(.headline)
                .monospacedDigit()
                .foregroundStyle(.white)
            Text(unit)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
    }
}

@available(iOS 16.1, *)
struct WalkActivityPhase: View {
    let phase: String
    let ends: Date?

    var body: some View {
        let fast = phase.hasPrefix("سريع")
        HStack(spacing: 6) {
            Image(systemName: fast ? "hare.fill" : "tortoise.fill")
            Text(phase)
                .font(.subheadline.weight(.bold))
            Spacer(minLength: 4)
            if let e = ends, e > Date() {
                Text(timerInterval: Date()...e, countsDown: true)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 60)
            }
        }
        .foregroundStyle(fast ? WalkActivityColors.orange : WalkActivityColors.green)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background((fast ? WalkActivityColors.orange : WalkActivityColors.green).opacity(0.18),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// «إيقاف مؤقت» / «متابعة» on iOS 17+ (it runs in the app); before that, nothing.
@available(iOS 16.1, *)
struct WalkActivityButton: View {
    let paused: Bool

    var body: some View {
        if #available(iOS 17.0, *) {
            Button(intent: WalkPauseIntent()) {
                Label(paused ? "متابعة" : "إيقاف مؤقت", systemImage: paused ? "play.fill" : "pause.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .tint(paused ? WalkActivityColors.green : WalkActivityColors.orange)
        }
    }
}

@available(iOS 16.1, *)
struct WalkLockScreenView: View {
    let attributes: WalkActivityAttributes
    let state: WalkActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(attributes.mode, systemImage: attributes.icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(WalkActivityColors.pink)
                if state.paused {
                    Text("· استراحة")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(WalkActivityColors.orange)
                }
                Spacer()
                WalkActivityClock(state: state)
                    .font(.title2.bold())
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .frame(maxWidth: 120, alignment: .trailing)
            }
            WalkActivityNumbers(state: state)
            if let phase = state.phase {
                WalkActivityPhase(phase: phase, ends: state.phaseEnds)
            }
            if let g = state.goal {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: g)
                        .tint(WalkActivityColors.pink)
                    if let text = state.goalText {
                        Text(text + " · " + String(Int(g * 100)) + "%")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.75))
                    }
                }
            }
            WalkActivityButton(paused: state.paused)
        }
        .padding(14)
        .environment(\.layoutDirection, .rightToLeft)
    }
}
