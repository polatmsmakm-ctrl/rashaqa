import ActivityKit
import Foundation

/// Starts, updates and ends the walk's Live Activity (Lock Screen and Dynamic Island).
/// Nothing happens before iOS 16.1, when Live Activities are off, or in demo mode.
enum WalkLiveActivityBridge {
    static func connect() {
        // a walk left running when the app closed carries on (coach, route) from here
        _ = WalkTracker.shared
        WalkIntentBridge.toggle = {
            let t = WalkTracker.shared
            if t.isPaused { t.resumeWalk() } else { t.pauseWalk() }
        }
    }

    static func start(_ t: WalkTracker, numbers n: WalkCoach.Numbers) {
        guard #available(iOS 16.2, *), !t.isDemo else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        for a in ActivityKit.Activity<WalkActivityAttributes>.activities {
            Task { await a.end(nil, dismissalPolicy: .immediate) }
        }
        let attributes = WalkActivityAttributes(mode: t.plan.mode.title, icon: t.plan.mode.icon)
        let content = ActivityContent(state: state(t, n), staleDate: nil)
        _ = try? ActivityKit.Activity<WalkActivityAttributes>.request(attributes: attributes, content: content, pushType: nil)
    }

    static func update(_ t: WalkTracker, numbers n: WalkCoach.Numbers) {
        guard #available(iOS 16.2, *), !t.isDemo else { return }
        let s = state(t, n)
        for a in ActivityKit.Activity<WalkActivityAttributes>.activities {
            Task { await a.update(ActivityContent(state: s, staleDate: nil)) }
        }
    }

    static func end() {
        guard #available(iOS 16.2, *) else { return }
        for a in ActivityKit.Activity<WalkActivityAttributes>.activities {
            Task { await a.end(nil, dismissalPolicy: .immediate) }
        }
    }

    @available(iOS 16.1, *)
    private static func state(_ t: WalkTracker, _ n: WalkCoach.Numbers) -> WalkActivityAttributes.ContentState {
        let now = Date()
        var phase: String? = nil
        var phaseEnds: Date? = nil
        if t.plan.mode == .intervals {
            let p = WalkIntervalPhase.at(n.seconds, plan: t.plan)
            if !p.done {
                phase = (p.fast ? "سريع" : "بطيء") + " · " + String(p.set) + "/" + String(p.sets)
                phaseEnds = t.isPaused ? nil : now.addingTimeInterval(p.remaining)
            }
        }
        let progress = WalkCoach.shared.goalProgress(t, n)
        var goalText: String? = nil
        if let g = t.plan.goal {
            goalText = "الهدف " + g.kind.text(g.value) + " " + g.kind.unit
        }
        return WalkActivityAttributes.ContentState(
            steps: t.steps, km: n.metres / 1000, kcal: Int(n.kcal.rounded()), seconds: n.seconds,
            clockStart: t.isPaused ? nil : now.addingTimeInterval(-n.seconds), paused: t.isPaused,
            phase: phase, phaseEnds: phaseEnds, goal: progress.map { min(1, $0) }, goalText: goalText)
    }
}
