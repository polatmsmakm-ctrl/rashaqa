import SwiftUI

/// One choice of pace with what it means for her: calories, kg per week and the arrival date.
struct GoalPaceOption: Identifiable {
    /// nil: her current calories (the goal's own percentage), shown while she has not chosen.
    let pace: GoalPace?
    let kcal: Double
    let weeklyChange: Double
    let arrival: GoalArrival

    var id: String { pace?.rawValue ?? "current" }

    /// The options for a profile: the three paces, and her current calories first when she has
    /// not picked a pace yet. Empty when the goal is to keep her weight.
    static func all(for p: Profile, adjust: Double) -> [GoalPaceOption] {
        guard p.goal != .maintain else { return [] }
        let coach = Nutrition.coachKcal(p) != nil
        var out: [GoalPaceOption] = []
        if GoalPace.of(p) == nil {
            var q = p
            q.pace = nil
            let rate = Nutrition.targets(q, adjust: 0).weeklyChange
            out.append(GoalPaceOption(pace: nil, kcal: Nutrition.targets(q, adjust: adjust).kcal,
                                      weeklyChange: rate, arrival: GoalArrival(weeklyChange: rate, profile: q)))
        }
        for pace in GoalPace.allCases {
            var q = p
            q.pace = pace.rawValue
            // with the coach's calories the pace is only an estimate; otherwise the real target
            // (the lowest-calories floor can slow a fast loss)
            let nominal = pace.dailyChange(q) * 7 / 7700
            let rate = coach ? nominal : Nutrition.targets(q, adjust: 0).weeklyChange
            out.append(GoalPaceOption(pace: pace, kcal: Nutrition.targets(q, adjust: adjust).kcal,
                                      weeklyChange: rate, arrival: GoalArrival(weeklyChange: rate, profile: q)))
        }
        return out
    }
}

// MARK: - Profile section

/// "تاريخ الوصول إلى هدفك" in the profile: the arrival date at the recommended, average and
/// fast pace. Picking one sets her daily calories (and rescales the meal plan).
struct GoalPaceSection: View {
    @EnvironmentObject var store: Store

    var body: some View {
        if let p = store.d.profile {
            Section {
                GoalPaceSummary(profile: p)
                    .id("goal")
                if p.goal != .maintain && !GoalArrival(weeklyChange: 0, profile: p).reached && !mismatch(p) {
                    ForEach(GoalPaceOption.all(for: p, adjust: store.d.kcalAdjust)) { option in
                        Button { pick(option.pace, p) } label: {
                            GoalPaceRow(option: option, selected: GoalPace.of(p) == option.pace,
                                        gaining: p.goal == .gain)
                        }
                        .buttonStyle(.plain)
                        .disabled(Nutrition.coachKcal(p) != nil)
                    }
                }
            } header: {
                Text("تاريخ الوصول إلى هدفك")
            } footer: {
                Text(footer(p))
            }
        }
    }

    private func mismatch(_ p: Profile) -> Bool {
        GoalPaceSummary.mismatch(p)
    }

    private func pick(_ pace: GoalPace?, _ p: Profile) {
        guard GoalPace.of(p) != pace else { return }
        var q = p
        q.pace = pace?.rawValue
        withAnimation { store.updateProfile(q) }
    }

    private func footer(_ p: Profile) -> String {
        if Nutrition.coachKcal(p) != nil {
            return "سعراتك محددة من المدربة، لذلك تبقى كما هي. التواريخ تقديرية لكل سرعة."
        }
        if p.goal == .maintain { return gw("هدفكِ تثبيت الوزن، فلا يوجد تاريخ وصول.", "هدفك تثبيت الوزن، فلا يوجد تاريخ وصول.") }
        let picked = GoalPace.of(p)
        let detail = picked.map { $0.detail(gaining: p.goal == .gain) + " " } ?? ""
        return detail + gw("اختاري السرعة التي تناسبكِ، فتتغير سعراتكِ اليومية وكميات جدول الوجبات تلقائيًا. ", "اختر السرعة التي تناسبك، فتتغير سعراتك اليومية وكميات جدول الوجبات تلقائيًا. ")
            + gw("التاريخ تقديري ويتحسن كلما سجّلتِ وزنكِ أسبوعيًا.", "التاريخ تقديري ويتحسن كلما سجّلت وزنك أسبوعيًا.")
    }
}

/// Now → goal, and what is left.
struct GoalPaceSummary: View {
    let profile: Profile

    static func mismatch(_ p: Profile) -> Bool {
        let remaining = p.goalWeight - p.weight
        if abs(remaining) < 0.5 { return false }
        if p.goal == .gain { return remaining < 0 }
        if p.goal == .lose || p.goal == .loseSlow { return remaining > 0 }
        return false
    }

    var body: some View {
        let p = profile
        let remaining = p.goalWeight - p.weight
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                weight("الآن", p.weight)
                Image(systemName: "arrow.left")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                weight("الهدف", p.goalWeight)
                Spacer(minLength: 0)
                if abs(remaining) >= 0.5 {
                    Text("تبقّى " + Fmt.n(abs(remaining), digits: 1) + " كغ")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.primary)
                }
            }
            if abs(remaining) < 0.5 {
                Text(gw("وصلتِ إلى وزنكِ المستهدف، أحسنتِ! 🎉 يمكنكِ تغيير هدفكِ إلى تثبيت الوزن من «تعديل بياناتي».", "وصلت إلى وزنك المستهدف، أحسنت! 🎉 يمكنك تغيير هدفك إلى تثبيت الوزن من «تعديل بياناتي»."))
                    .font(.subheadline)
                    .foregroundStyle(Theme.good)
                    .fixedSize(horizontal: false, vertical: true)
            } else if GoalPaceSummary.mismatch(p) {
                Text(p.goal == .gain
                     ? gw("وزنكِ المستهدف أقل من وزنكِ الحالي، بينما هدفكِ زيادة الوزن. عدّلي الهدف من «تعديل بياناتي».", "وزنك المستهدف أقل من وزنك الحالي، بينما هدفك زيادة الوزن. عدّل الهدف من «تعديل بياناتي».")
                     : gw("وزنكِ المستهدف أعلى من وزنكِ الحالي، بينما هدفكِ إنقاص الوزن. عدّلي الهدف من «تعديل بياناتي».", "وزنك المستهدف أعلى من وزنك الحالي، بينما هدفك إنقاص الوزن. عدّل الهدف من «تعديل بياناتي»."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
    }

    private func weight(_ title: String, _ kg: Double) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(Fmt.n(kg, digits: 1) + " كغ")
                .font(.headline)
                .monospacedDigit()
        }
    }
}

/// One pace: name, kg per week and calories on one side, the arrival date on the other.
struct GoalPaceRow: View {
    let option: GoalPaceOption
    let selected: Bool
    let gaining: Bool

    private var color: Color {
        switch option.pace {
        case .some(.recommended): return Theme.good
        case .some(.average): return Theme.carbs
        case .some(.fast): return Theme.primary
        case .none: return Color.secondary
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: option.pace?.icon ?? "flame.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.white)
                .frame(width: 32, height: 32)
                .background(color, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(option.pace?.title ?? gw("سعراتكِ الحالية", "سعراتك الحالية"))
                        .font(.subheadline.weight(.bold))
                        .lineLimit(1)
                        .fixedSize()
                    if option.pace == .recommended {
                        Text(gw("الأفضل لكِ", "الأفضل لك"))
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Theme.good.opacity(0.15), in: Capsule())
                            .foregroundStyle(Theme.good)
                    }
                }
                Text(GoalText.rate(option.weeklyChange) + " · " + Fmt.n(option.kcal) + " سعرة يوميًا")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 3) {
                if let date = option.arrival.date(), let w = option.arrival.weeks {
                    Text(GoalText.date(date))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(GoalText.duration(weeks: w))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                } else {
                    Text(gw("لن تصلي بهذه السعرات", "لن تصل بهذه السعرات"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing)
                }
            }
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(selected ? Theme.primary : Color.secondary.opacity(0.5))
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

// MARK: - Card (onboarding result)

/// The same choice as a card, for the plan-ready step of the onboarding.
struct GoalPaceCard: View {
    @Binding var profile: Profile

    var body: some View {
        let p = profile
        let options = GoalPaceOption.all(for: p, adjust: 0)
        if p.goal != .maintain && !options.isEmpty && !GoalPaceSummary.mismatch(p)
            && !GoalArrival(weeklyChange: 0, profile: p).reached {
            VStack(alignment: .leading, spacing: 10) {
                Text(gw("متى تصلين إلى ", "متى تصل إلى ") + Fmt.n(p.goalWeight, digits: 1) + " كغ؟")
                    .font(.headline)
                ForEach(options) { option in
                    Button {
                        withAnimation { profile.pace = option.pace?.rawValue }
                    } label: {
                        GoalPaceRow(option: option, selected: GoalPace.of(p) == option.pace,
                                    gaining: p.goal == .gain)
                    }
                    .buttonStyle(.plain)
                    if option.id != options.last?.id { Divider() }
                }
                Text(gw("الموصى به هو الأنسب لجسمكِ، ويمكنكِ تغييره لاحقًا من «حسابي».", "الموصى به هو الأنسب لجسمك، ويمكنك تغييره لاحقًا من «حسابي»."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .card()
        }
    }
}
