import SwiftUI

/// One measurement goal against her measurements: from the first one to the goal.
struct MeasureGoalStatus: Identifiable {
    let field: MeasureField
    let goal: Double
    let first: Double?
    let latest: Double?

    /// Changes with the goal, so a new goal can be celebrated again.
    var id: String { "mgoal-" + field.rawValue + "-" + Fmt.int(Int((goal * 10).rounded())) }

    var title: String { "هدف " + field.title + " " + Fmt.n(goal, digits: 1) + " سم" }

    /// +1 when the goal is above her first measurement, −1 below, 0 the same.
    var direction: Double {
        guard let f = first else { return 0 }
        if goal > f + 0.05 { return 1 }
        if goal < f - 0.05 { return -1 }
        return 0
    }

    var reached: Bool {
        guard let l = latest, first != nil else { return false }
        let dir = direction
        if dir == 0 { return abs(l - goal) < 0.25 }
        return (l - goal) * dir >= -0.001
    }

    /// 0…1 from the first measurement to the goal.
    var progress: Double {
        guard let f = first, let l = latest else { return 0 }
        let span = goal - f
        if abs(span) < 0.05 { return reached ? 1 : 0 }
        return min(max((l - f) / span, 0), 1)
    }

    /// Centimetres still to go; nil without a measurement.
    var remaining: Double? {
        guard let l = latest else { return nil }
        return reached ? 0 : abs(goal - l)
    }

    var celebration: Celebration {
        Celebration(kind: .goal,
                    title: gw("وصلتِ إلى هدف " + field.title + "!", "وصلت إلى هدف " + field.title + "!"),
                    subtitle: field.title + " الآن " + Fmt.n(latest ?? goal, digits: 1) + " سم. "
                        + gw("تعبكِ يظهر!", "تعبك يظهر!"),
                    icon: "star.fill")
    }

    static func all(_ d: AppData) -> [MeasureGoalStatus] {
        let ms = d.measurements.sorted { $0.day < $1.day }
        var out: [MeasureGoalStatus] = []
        for f in MeasureField.allCases {
            guard let g = f.goal(d.awards.measureGoals), g > 0 else { continue }
            let values: [Double] = ms.compactMap { f.value($0) }
            out.append(MeasureGoalStatus(field: f, goal: g, first: values.first, latest: values.last))
        }
        return out
    }
}

// MARK: - The profile section

/// «أهداف القياسات»: a Section for the profile's List, after «قياسات الجسم».
struct MeasureGoalsSection: View {
    @EnvironmentObject var store: Store
    @State private var editing = false

    var body: some View {
        let goals = MeasureGoalStatus.all(store.d)
        Section {
            if goals.isEmpty {
                Text(gw("حدّدي هدفًا للخصر أو الأرداف أو الفخذ أو الذراع، وتابعي تقدّمكِ نحوه من أول قياس.",
                        "حدّد هدفًا للخصر أو الأرداف أو الفخذ أو الذراع، وتابع تقدّمك نحوه من أول قياس."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
            } else {
                ForEach(goals) { g in
                    MeasureGoalRow(status: g)
                }
            }
            Button { editing = true } label: {
                Label(goals.isEmpty ? gw("حدّدي أهدافكِ", "حدّد أهدافك") : "تعديل الأهداف", systemImage: "target")
            }
            .sheet(isPresented: $editing) { MeasureGoalsEditor() }
        } header: {
            Text("أهداف القياسات")
        } footer: {
            Text(gw("عند وصولكِ إلى هدف يحتفل التطبيق معكِ.", "عند وصولك إلى هدف يحتفل التطبيق معك."))
        }
    }
}

/// One goal: the bar from the first measurement to the goal, and what is left.
struct MeasureGoalRow: View {
    let status: MeasureGoalStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(status.field.title).font(.subheadline.weight(.semibold))
                Spacer()
                Text(range)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Bar(progress: status.progress, color: status.reached ? Theme.good : Theme.primary, height: 9)
            HStack(spacing: 6) {
                if status.reached {
                    Image(systemName: "star.fill").foregroundStyle(Theme.carbs)
                    Text(gw("وصلتِ إلى الهدف", "وصلت إلى الهدف"))
                        .foregroundStyle(Theme.good)
                } else if let r = status.remaining {
                    Text("الآن " + Fmt.n(status.latest ?? 0, digits: 1) + " سم · تبقّى " + Fmt.n(r, digits: 1) + " سم")
                        .foregroundStyle(.secondary)
                } else {
                    Text(gw("سجّلي قياسًا لتري تقدّمكِ.", "سجّل قياسًا لترى تقدّمك."))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(Fmt.int(Int((status.progress * 100).rounded())) + "%")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .font(.caption.weight(.medium))
        }
        .padding(.vertical, 4)
    }

    private var range: String {
        let goal = Fmt.n(status.goal, digits: 1) + " سم"
        guard let f = status.first else { return "الهدف " + goal }
        return Fmt.n(f, digits: 1) + " ← " + goal
    }
}

// MARK: - Editor

struct MeasureGoalsEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var waist = 0.0
    @State private var hips = 0.0
    @State private var thigh = 0.0
    @State private var arm = 0.0
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    row(.waist, $waist)
                    row(.hips, $hips)
                    row(.thigh, $thigh)
                    row(.arm, $arm)
                } footer: {
                    Text(footer)
                }
            }
            .navigationTitle("أهداف القياسات")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        save()
                        dismiss()
                    }
                }
            }
            .onAppear(perform: load)
        }
        .presentationDetents([.medium, .large])
    }

    private var footer: String {
        let gaining = store.d.profile?.goal == .gain
        let tip = gaining
            ? gw("مع زيادة العضل يناسبكِ خصر ثابت أو أصغر قليلًا، وأرداف وفخذ أكبر.",
                 "مع زيادة العضل يناسبك خصر ثابت أو أصغر قليلًا، وأكتاف وذراع أكبر.")
            : gw("مع إنقاص الوزن يصغر الخصر أولًا عادةً، فاجعلي هدفه واقعيًا: 2 إلى 4 سم كل شهرين.",
                 "مع إنقاص الوزن يصغر الخصر أولًا عادةً، فاجعل هدفه واقعيًا: 2 إلى 4 سم كل شهرين.")
        return gw("بالسنتيمتر. اتركي الخانة فارغة إن لم يكن لها هدف. ",
                  "بالسنتيمتر. اترك الخانة فارغة إن لم يكن لها هدف. ") + tip
    }

    private func row(_ field: MeasureField, _ value: Binding<Double>) -> some View {
        let latest = store.latestMeasurement({ field.value($0) })
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(field.title)
                Text(latest.map { "الآن " + Fmt.n($0, digits: 1) + " سم" } ?? "لا يوجد قياس بعد")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            NumberField(placeholder: "الهدف", value: value)
                .multilineTextAlignment(.center)
                .frame(width: 80)
                .padding(.vertical, 6)
                .background(Theme.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        let g = store.d.awards.measureGoals
        waist = g.waist ?? 0
        hips = g.hips ?? 0
        thigh = g.thigh ?? 0
        arm = g.arm ?? 0
    }

    /// Anything outside a body's range means no goal.
    private func clean(_ v: Double) -> Double? { v >= 10 && v <= 250 ? (v * 10).rounded() / 10 : nil }

    private func save() {
        var data = store.d
        data.awards.measureGoals = MeasureGoals(waist: clean(waist), hips: clean(hips), thigh: clean(thigh), arm: clean(arm))
        // a goal that is already met is not celebrated
        AwardsEngine.markReachedGoals(&data)
        if data.awards != store.d.awards { store.d.awards = data.awards }
    }
}

/// The goals on their own screen (the screenshot `-screen measuregoals`).
struct MeasureGoalsScreen: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                MeasureGoalsSection()
            }
            .navigationTitle("أهداف القياسات")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } }
            }
        }
    }
}
