import Foundation

/// The weekly calorie check-in, on top of the Store. The rules live in `CheckInEngine`.
extension Store {
    /// True when the coach set the calories; the check-ins then stay out of it.
    var coachSetsKcal: Bool { Nutrition.coachKcal(d.profile) != nil }

    /// The targets of a profile being edited, with the current check-in adjustment.
    func adjustedTargets(_ p: Profile) -> Targets { Nutrition.targets(p, adjust: d.kcalAdjust) }

    /// The calories of the original calculation, without the check-in adjustment.
    var baseKcal: Double? { d.profile.map { Nutrition.targets($0, adjust: 0).kcal } }

    var nextCheckInDate: Date? {
        CheckInEngine.nextDue(weights: d.weights, lastCheckIn: d.checkIns.last?.day)
    }

    /// The check-in to show now: due and not answered yet. nil when there is none, the
    /// check-ins are off, or the coach sets the calories.
    var dueCheckIn: CheckInResult? {
        guard d.autoAdjust, let p = d.profile, Nutrition.coachKcal(p) == nil else { return nil }
        let today = Date()
        guard CheckInEngine.isDue(today: today, weights: d.weights, lastCheckIn: d.checkIns.last?.day) else { return nil }
        return checkInResult(p, today: today)
    }

    func checkInResult(_ p: Profile, today: Date) -> CheckInResult {
        let input = CheckInInput(today: today, weights: d.weights, eaten: eatenBefore(today, days: 7),
                                 goal: p.goal, goalWeight: p.goalWeight, adjust: d.kcalAdjust,
                                 kcalFor: { a in Nutrition.targets(p, adjust: a).kcal },
                                 pace: GoalPace.of(p), cycleHold: cycleHoldsCheckIn(today: today))
        return CheckInEngine.evaluate(input)
    }

    /// kcal logged on each of the `days` days before `today`, oldest first.
    func eatenBefore(_ today: Date, days: Int) -> [Double] {
        let keys: [String] = Array((1...max(days, 1)).map { Fmt.dayKey(Fmt.addDays(today, -$0)) }.reversed())
        let wanted = Set(keys)
        var sums: [String: Double] = [:]
        for e in d.log where wanted.contains(e.day) {
            sums[e.day, default: 0] += e.kcal
        }
        return keys.map { sums[$0] ?? 0 }
    }

    /// Saves her answer. With `apply` and a suggested change, the new adjustment is used
    /// from now on and the meal plan follows it when it was fitted to the old target.
    func answerCheckIn(_ r: CheckInResult, apply: Bool, note: String? = nil) {
        let applying = apply && r.kind == .change
        let oldTarget = targets?.kcal ?? r.oldKcal
        let entry = CheckIn(day: Fmt.dayKey(Date()), rate: r.rate, avgWeight: r.thisWeek,
                            oldKcal: r.oldKcal, newKcal: r.newKcal, applied: applying,
                            note: note ?? CheckInText.message(r), kind: r.kind.rawValue)
        var data = d
        data.checkIns.append(entry)
        if applying { data.kcalAdjust = r.newAdjust }
        d = data
        if applying, let t = targets { rescalePlanIfFollowing(from: oldTarget, to: t.kcal) }
    }

    /// Back to the calculated calories without any check-in change.
    func resetKcalAdjust() {
        guard d.kcalAdjust != 0 else { return }
        let old = targets?.kcal ?? 0
        var data = d
        data.kcalAdjust = 0
        d = data
        let new = targets?.kcal ?? 0
        if old > 0, new > 0, !coachSetsKcal {
            d.checkIns.append(CheckIn(day: Fmt.dayKey(Date()), oldKcal: old, newKcal: new, applied: true,
                                      note: gw("عدتِ إلى الحساب الأصلي: ", "عدت إلى الحساب الأصلي: ") + Fmt.n(new) + " سعرة في اليوم.",
                                      kind: CheckInKind.reset.rawValue))
            rescalePlanIfFollowing(from: old, to: new)
        }
    }

    /// Answers the check-in and makes "تثبيت الوزن" her goal.
    func switchGoalToMaintain(after r: CheckInResult) {
        answerCheckIn(r, apply: false, note: gw("اقتربتِ من هدفكِ وحوّلتِ الهدف إلى تثبيت الوزن.", "اقتربت من هدفك وحوّلت الهدف إلى تثبيت الوزن."))
        guard var p = d.profile, p.goal != .maintain else { return }
        p.goal = .maintain
        updateProfile(p)
    }

    /// True when the plan's days average within 12 % of `kcal`, so it was fitted to that target.
    func planFollowsTarget(_ kcal: Double) -> Bool {
        let totals: [Double] = d.plan.map { (day: PlanDay) -> Double in self.planMacros(day).kcal }.filter { $0 > 0 }
        guard !totals.isEmpty, kcal > 0 else { return false }
        let avg = totals.reduce(0, +) / Double(totals.count)
        return abs(avg - kcal) <= kcal * 0.12
    }

    func rescalePlanIfFollowing(from old: Double, to new: Double) {
        guard abs(old - new) >= 1, planFollowsTarget(old) else { return }
        scalePlan(to: new)
    }
}
