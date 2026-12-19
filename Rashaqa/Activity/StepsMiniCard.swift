import SwiftUI

/// A compact steps card: today's steps, km and calories around a small ring toward her goal.
/// A tap opens the steps screen (StepsView). Made for the top of the Workouts tab.
struct StepsMiniCard: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var counter = StepCounter.shared
    @ObservedObject private var walk = WalkTracker.shared
    @AppStorage(StepGoal.key) private var goal = StepGoal.standard
    @State private var open = false

    var body: some View {
        Button {
            open = true
        } label: {
            StepsMiniContent(counter: counter, target: StepGoal.clamp(goal), person: WalkBody(store),
                             walking: walk.isRunning)
        }
        .buttonStyle(.plain)
        .onAppear { counter.begin(demo: store.demo) }
        .onDisappear {
            counter.end()
            ActivityRecorder.saveToday(counter, store: store)
        }
        .modifier(StepsRecorder(counter: counter))
        .sheet(isPresented: $open) { StepsView() }
    }
}

private struct StepsMiniContent: View {
    @ObservedObject var counter: StepCounter
    let target: Int
    let person: WalkBody
    let walking: Bool

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Ring(progress: Double(counter.today) / Double(max(target, 1)), color: Theme.good, width: 7)
                Image(systemName: "figure.walk")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.good)
            }
            .frame(width: 54, height: 54)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("خطوات اليوم")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    if walking { WalkRunningBadge() }
                }
                Text(value)
                    .font(.title2.bold())
                    .monospacedDigit()
                    .lineLimit(1)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward")
                .foregroundStyle(.tertiary)
        }
        .card(14)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var value: String {
        switch counter.status {
        case .ready: return StepFmt.steps(counter.today)
        case .waiting, .denied, .unavailable: return "—"
        }
    }

    private var detail: String {
        switch counter.status {
        case .denied: return gw("فعّلي «الحركة واللياقة» لعرض خطواتك", "فعّل «الحركة واللياقة» لعرض خطواتك")
        case .unavailable: return "هاتفك لا يدعم عدّ الخطوات"
        case .waiting: return "نقرأ خطواتك من الهاتف…"
        case .ready:
            let distance = person.distance(steps: counter.today, measured: counter.distance)
            let km: String = WalkFmt.km(distance.metres)
            let kcal: String = WalkFmt.kcal(person.kcal(metres: distance.metres, kmh: counter.todayKmh))
            let goalText: String = "الهدف " + StepFmt.steps(target)
            return km + " كم · " + kcal + " سعرة · " + goalText
        }
    }
}
