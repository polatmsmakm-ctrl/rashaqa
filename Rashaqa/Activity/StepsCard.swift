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

/// Today's steps for the Today screen: a ring toward her goal, distance, the week's average
/// and the last 7 days. Steps are shown only; her calorie target already counts her activity.
struct StepsCard: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var counter = StepCounter.shared
    @AppStorage(StepGoal.key) private var goal = StepGoal.standard
    @State private var editingGoal = false

    var body: some View {
        Group {
            switch counter.status {
            case .denied:
                StepsBlockedCard(denied: true)
            case .unavailable:
                StepsBlockedCard(denied: false)
            case .waiting, .ready:
                StepsContent(counter: counter, target: StepGoal.clamp(goal)) { editingGoal = true }
            }
        }
        .onAppear { counter.begin(demo: store.demo) }
        .onDisappear { counter.end() }
        .sheet(isPresented: $editingGoal) { StepGoalSheet(goal: $goal) }
    }
}

private struct StepsContent: View {
    @ObservedObject var counter: StepCounter
    let target: Int
    let editGoal: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            StepsHeader(target: target, edit: editGoal)
            HStack(spacing: 18) {
                StepsRing(steps: counter.today, target: target, waiting: counter.status == .waiting)
                    .frame(width: 112, height: 112)
                StepsStats(steps: counter.today, target: target, distance: counter.distance,
                           average: counter.average, waiting: counter.status == .waiting)
                Spacer(minLength: 0)
            }
            StepsWeekBars(days: counter.week, target: target)
            Label("المشي زين لصحتك، بس الخطوات ما تنضاف لسعراتك: نشاطك محسوب بالهدف.",
                  systemImage: "info.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .card()
    }
}

private struct StepsHeader: View {
    let target: Int
    let edit: () -> Void

    var body: some View {
        HStack {
            Label("الخطوات", systemImage: "figure.walk")
                .font(.headline)
                .foregroundStyle(Theme.good)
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
    let distance: Double?
    let average: Int?
    let waiting: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if waiting {
                Text("نجيب خطواتك من الجوال…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if steps >= target {
                Text("وصلتِ هدفك اليوم، عاشت إيدك!")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.good)
            } else {
                stat("باقي لك", StepFmt.steps(target - steps) + " خطوة")
            }
            if let m = distance, m > 0 {
                stat("المسافة اليوم", Fmt.n(m / 1000, digits: 1) + " كم")
            }
            stat("معدل الأسبوع", average.map { StepFmt.steps($0) + " خطوة" } ?? "—")
        }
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
private struct StepsBlockedCard: View {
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

    static let deniedText = "عشان نحسب خطواتك، فعّلي «الحركة واللياقة» لرشاقة من الإعدادات. "
        + "لو ما لقيتيه، شغّلي «تتبّع اللياقة» من الخصوصية والأمان ← الحركة واللياقة."
    static let unavailableText = "جوالك ما يدعم عدّ الخطوات، فما نقدر نعرضها هنا."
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
                    Text("8,000 خطوة باليوم هدف زين للقلب والطاقة. لو أقل من كذا الحين، ارفعيه شوي شوي.")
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
