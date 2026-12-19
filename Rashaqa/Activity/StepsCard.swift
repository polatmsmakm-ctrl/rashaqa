import SwiftUI

/// Her daily step goal, kept on the phone (UserDefaults), not in the saved app data.
enum StepGoal {
    static let key = "stepGoal"
    static let standard = 8000
    static let range: ClosedRange<Int> = 3000...20000

    static func clamp(_ value: Int) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }
}

enum StepFmt {
    /// "6,420": Western digits with a comma every three.
    static func steps(_ n: Int) -> String {
        let digits = Array(String(abs(n)))
        var out = ""
        for (i, ch) in digits.enumerated() {
            if i > 0 && (digits.count - i) % 3 == 0 { out.append(",") }
            out.append(ch)
        }
        return n < 0 ? "-" + out : out
    }
}

// MARK: - Today card

/// Today's steps for the Today screen: a ring toward her goal, distance and calories, the week's
/// average and the last 7 days. A tap anywhere (but the goal) opens the steps screen (StepsView).
/// Steps are shown only; her calorie target already counts her activity.
struct StepsCard: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var counter = StepCounter.shared
    @ObservedObject private var walk = WalkTracker.shared
    @AppStorage(StepGoal.key) private var goal = StepGoal.standard
    @State private var editingGoal = false
    @State private var showDetails = false

    var body: some View {
        Group {
            switch counter.status {
            case .denied:
                StepsBlockedCard(denied: true)
            case .unavailable:
                StepsBlockedCard(denied: false)
            case .waiting, .ready:
                StepsContent(counter: counter, target: StepGoal.clamp(goal), person: WalkBody(store),
                             walking: walk.isRunning) { editingGoal = true }
                    .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    // the goal button inside keeps its own taps
                    .onTapGesture { showDetails = true }
                    .accessibilityAddTraits(.isButton)
            }
        }
        .onAppear {
            counter.begin(demo: store.demo)
            // CI screenshots: `-screen steps` opens the steps screen, `-screen walk` too (it starts a demo walk there)
            if Screens.take("steps") || (["walk", "walkpause", "walklog", "walkreport", "walksetup", "walkreal", "walkextras", "walkkuwait"].contains(Screens.name) && !Screens.shown) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { showDetails = true }
            }
        }
        .onDisappear {
            counter.end()
            ActivityRecorder.saveToday(counter, store: store)
        }
        .modifier(StepsRecorder(counter: counter))
        .sheet(isPresented: $editingGoal) { StepGoalSheet(goal: $goal) }
        .background(Color.clear.sheet(isPresented: $showDetails) { StepsView() })
    }
}

private struct StepsContent: View {
    @ObservedObject var counter: StepCounter
    let target: Int
    let person: WalkBody
    let walking: Bool
    let editGoal: () -> Void

    var body: some View {
        let waiting = counter.status == .waiting
        VStack(alignment: .leading, spacing: 14) {
            StepsHeader(target: target, walking: walking, edit: editGoal)
            HStack(spacing: 18) {
                StepsRing(steps: counter.today, target: target, waiting: waiting)
                    .frame(width: 112, height: 112)
                StepsStats(steps: counter.today, target: target,
                           distance: person.distance(steps: counter.today, measured: counter.distance),
                           person: person, average: counter.average, waiting: waiting,
                           kmh: counter.todayKmh)
                Spacer(minLength: 0)
            }
            StepsWeekBars(days: counter.week, target: target)
            HStack(alignment: .center, spacing: 10) {
                Label("الخطوات لا تُضاف إلى سعراتك؛ نشاطك محسوب ضمن الهدف.", systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                StepsDetailsHint()
            }
        }
        .card()
    }
}

/// «التفاصيل ‹»: tells her the card opens the steps screen.
struct StepsDetailsHint: View {
    var body: some View {
        HStack(spacing: 3) {
            Text("التفاصيل")
            Image(systemName: "chevron.forward")
                .font(.caption.weight(.bold))
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Theme.good)
        .fixedSize()
    }
}

/// A small green capsule shown while a walk («مشية جديدة») is running.
struct WalkRunningBadge: View {
    var body: some View {
        Label("مشية جارية", systemImage: "figure.walk.motion")
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Theme.good, in: Capsule())
            .lineLimit(1)
            .fixedSize()
    }
}

private struct StepsHeader: View {
    let target: Int
    let walking: Bool
    let edit: () -> Void

    var body: some View {
        HStack {
            Label("الخطوات", systemImage: "figure.walk")
                .font(.headline)
                .foregroundStyle(Theme.good)
            if walking { WalkRunningBadge() }
            Spacer()
            Button(action: edit) {
                Label("الهدف " + StepFmt.steps(target), systemImage: "pencil")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
        }
    }
}

private struct StepsRing: View {
    let steps: Int
    let target: Int
    let waiting: Bool

    var body: some View {
        ZStack {
            Ring(progress: Double(steps) / Double(max(target, 1)), color: Theme.good, width: 11)
            VStack(spacing: 1) {
                Text(waiting ? "—" : StepFmt.steps(steps))
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text("خطوة")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
        }
    }
}

private struct StepsStats: View {
    let steps: Int
    let target: Int
    let distance: WalkDistance
    let person: WalkBody
    let average: Int?
    let waiting: Bool
    var kmh: Double? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if waiting {
                Text("نقرأ خطواتك من الهاتف…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if steps >= target {
                Text(gw("وصلتِ إلى هدفك اليوم، أحسنتِ!", "وصلت إلى هدفك اليوم، أحسنت!"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.good)
            } else {
                stat(gw("تبقّى لكِ", "تبقّى لك"), StepFmt.steps(target - steps) + " خطوة")
            }
            if !waiting && distance.metres > 0 {
                stat("المسافة والحرق اليوم", distanceText)
            }
            stat("متوسط الأسبوع", average.map { StepFmt.steps($0) + " خطوة" } ?? "—")
        }
    }

    /// "4.62 كم · 127 سعرة"; "≈" when the distance is estimated from her stride.
    private var distanceText: String {
        let prefix: String = distance.estimated ? "≈ " : ""
        let km: String = WalkFmt.km(distance.metres)
        let kcal: String = WalkFmt.kcal(person.kcal(metres: distance.metres, kmh: kmh))
        let pace: String = kmh.map { " · " + WalkPace.of(kmh: $0).short } ?? ""
        return prefix + km + " كم · " + kcal + " سعرة" + pace
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
        }
    }
}

/// Seven small bars, oldest first (on the right in right-to-left), like the week card.
private struct StepsWeekBars: View {
    let days: [StepCounter.Day]
    let target: Int

    var body: some View {
        let most = days.map { $0.steps }.max() ?? 0
        let top = Double(max(target, most, 1))
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(days) { day in
                StepsBar(day: day, ratio: Double(day.steps) / top, reached: day.steps >= target)
            }
        }
    }
}

private struct StepsBar: View {
    let day: StepCounter.Day
    let ratio: Double
    let reached: Bool

    private let height: CGFloat = 56

    var body: some View {
        let isToday = Fmt.calendar.isDateInToday(day.date)
        let filled: CGFloat = day.steps > 0 ? max(3, height * CGFloat(min(max(ratio, 0), 1))) : 0
        VStack(spacing: 4) {
            Text(day.steps > 0 ? StepFmt.steps(day.steps) : "")
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 5).fill(Theme.field)
                RoundedRectangle(cornerRadius: 5)
                    .fill(reached ? Theme.good : Theme.good.opacity(0.45))
                    .frame(height: filled)
            }
            .frame(height: height)
            Text(Fmt.weekdaysShort[Fmt.weekday(day.date) - 1])
                .font(.system(size: 10, weight: isToday ? .bold : .regular))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Not available

/// Shown instead of the steps when she has not allowed Motion & Fitness, or the phone
/// cannot count steps.
struct StepsBlockedCard: View {
    let denied: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "figure.walk")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Theme.good, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text("عدّاد الخطوات").font(.headline)
                    Text(denied ? StepsBlockedCard.deniedText : StepsBlockedCard.unavailableText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if denied {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Label("فتح الإعدادات", systemImage: "gear")
                }
                .buttonStyle(SoftButton(color: Theme.good))
            }
        }
        .card()
    }

    static var deniedText: String {
        gw("لكي نحسب خطواتك، فعّلي «الحركة واللياقة» لتطبيق رشاقة من الإعدادات. ", "لكي نحسب خطواتك، فعّل «الحركة واللياقة» لتطبيق رشاقة من الإعدادات. ")
        + gw("وإن لم تجديه، فشغّلي «تتبّع اللياقة» من «الخصوصية والأمن» ← «الحركة واللياقة».", "وإن لم تجده، فشغّل «تتبّع اللياقة» من «الخصوصية والأمن» ← «الحركة واللياقة».")
    }
    static let unavailableText = "هاتفك لا يدعم عدّ الخطوات، لذا لا يمكننا عرضها هنا."
}

// MARK: - Goal

struct StepGoalSheet: View {
    @Binding var goal: Int
    @Environment(\.dismiss) private var dismiss
    @State private var value = StepGoal.standard

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(value: $value, in: StepGoal.range, step: 500) {
                        Text(StepFmt.steps(value) + " خطوة")
                            .font(.title2.bold())
                            .monospacedDigit()
                    }
                    StepGoalPresets(value: $value)
                } footer: {
                    Text(gw("8,000 خطوة في اليوم هدف جيد لصحة القلب وللطاقة. وإن كنتِ تمشين أقل من ذلك الآن، فارفعيه تدريجياً.", "8,000 خطوة في اليوم هدف جيد لصحة القلب وللطاقة. وإن كنت تمشي أقل من ذلك الآن، فارفعه تدريجياً."))
                }
            }
            .navigationTitle("هدف الخطوات")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        goal = StepGoal.clamp(value)
                        dismiss()
                    }
                }
            }
            .onAppear { value = StepGoal.clamp(goal) }
        }
        .presentationDetents([.medium])
    }
}

private struct StepGoalPresets: View {
    @Binding var value: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach([6000, 8000, 10000, 12000], id: \.self) { n in
                Button {
                    value = n
                } label: {
                    Text(StepFmt.steps(n))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(value == n ? Color.white : Color.primary)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(value == n ? Theme.good : Theme.field, in: Capsule())
                }
                // each button takes its own taps inside a form row
                .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 4)
    }
}
