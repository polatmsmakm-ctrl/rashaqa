import Foundation

/// The check-in's Arabic wording. Changes are written as words ("زيادة 100 سعرة") instead of
/// signs and ranges ("+100", "0.2–0.35"), which turn around in right-to-left text.
enum CheckInText {
    static func rate(_ r: Double) -> String {
        if abs(r) < 0.03 { return "وزن ثابت تقريباً" }
        return (r > 0 ? "زيادة " : "نزول ") + Fmt.n(abs(r), digits: 2) + " كغ بالأسبوع"
    }

    static func kcalChange(_ x: Double) -> String {
        (x >= 0 ? "زيادة " : "نقص ") + Fmt.n(abs(x)) + " سعرة"
    }

    /// The current adjustment, for settings and history.
    static func adjustment(_ x: Double) -> String {
        abs(x) < 1 ? "بدون تعديل" : kcalChange(x)
    }

    static func times(_ n: Int) -> String {
        switch n {
        case 0: return "ولا مرة"
        case 1: return "مرة وحدة"
        case 2: return "مرتين"
        case 3...10: return String(n) + " مرات"
        default: return String(n) + " مرة"
        }
    }

    static func days(_ n: Int) -> String {
        switch n {
        case 0: return "ولا يوم"
        case 1: return "يوم واحد"
        case 2: return "يومين"
        case 3...10: return String(n) + " أيام"
        default: return String(n) + " يوم"
        }
    }

    /// "زيادة بين 0.2 و 0.35 كغ بالأسبوع"
    static func aim(_ goal: Goal, weight: Double) -> String {
        let b = CheckInEngine.band(goal, weight: weight)
        switch goal {
        case .gain:
            return "زيادة بين \(Fmt.n(b.low, digits: 2)) و \(Fmt.n(b.high, digits: 2)) كغ بالأسبوع"
        case .lose, .loseSlow:
            return "نزول بين \(Fmt.n(-b.high, digits: 2)) و \(Fmt.n(-b.low, digits: 2)) كغ بالأسبوع"
        case .maintain:
            return "وزن ثابت، أقل من 0.2 كغ تغيير بالأسبوع"
        }
    }

    static func title(_ r: CheckInResult) -> String {
        switch r.kind {
        case .change:
            let up = r.newKcal > r.oldKcal
            switch r.goal {
            case .gain:
                if !up { return "زيادتك أسرع من اللازم" }
                return (r.rate ?? 0) < -0.03 ? "وزنك نازل وهدفك زيادة" : "زيادتك أبطأ من المطلوب"
            case .lose, .loseSlow:
                return up ? "نزولك أسرع من اللازم" : "نزولك أبطأ من المطلوب"
            case .maintain:
                return up ? "وزنك ينزل" : "وزنك يزيد"
            }
        case .keep: return r.nearGoal ? "قرّبتِ من هدفك!" : "ماشية صح، كمّلي!"
        case .weigh: return "نحتاج أوزان أكثر"
        case .log: return "سجّلي أكلك أكثر"
        case .eat: return r.step > 0 ? "أكلك أقل من هدفك" : "أكلك أعلى من هدفك"
        case .limit: return "وصلنا لحد التعديل"
        case .reset: return "رجعتِ للحساب الأصلي"
        }
    }

    static func message(_ r: CheckInResult) -> String {
        let weight = r.thisWeek ?? 0
        switch r.kind {
        case .change:
            let change = kcalChange(r.newKcal - r.oldKcal)
            let goal = aim(r.goal, weight: weight)
            return "نقترح \(change)، يصير هدفك \(Fmt.n(r.newKcal)) سعرة بدل \(Fmt.n(r.oldKcal)). المطلوب \(goal)."
        case .keep:
            let now = "معدلك " + rate(r.rate ?? 0)
            if r.nearGoal && r.goal != .maintain {
                let kg = Fmt.n(weight, digits: 1)
                let target = Fmt.n(r.goalWeight, digits: 1)
                return "\(now). متوسط وزنك هالأسبوع \(kg) كغ وهدفك \(target) كغ، فما نغيّر السعرات أكثر."
            }
            return "\(now)، وهذا ضمن المطلوب. كمّلي على \(Fmt.n(r.oldKcal)) سعرة باليوم."
        case .weigh:
            let now = times(r.thisWeekCount)
            let before = times(r.lastWeekCount)
            return "سجّلتِ وزنك \(now) هالأسبوع و \(before) الأسبوع اللي قبله. وزني نفسك 3 مرات بالأسبوع الصبح قبل الأكل عشان نقدر نقيّم."
        case .log:
            let start: String = r.loggedDays == 0 ? "ما سجّلتِ أكلك آخر 7 أيام. "
                : "سجّلتِ أكلك " + days(r.loggedDays) + " بس من آخر 7 أيام. "
            return start + "سجّلي أكلك 4 أيام على الأقل عشان نعرف إذا السعرات تحتاج تعديل."
        case .eat:
            let gap = (abs(r.oldKcal - r.avgEaten) / 10).rounded() * 10
            if r.step > 0 {
                return "أكلك أقل من هدفك بـ " + Fmt.n(gap) + " سعرة، كمّلي هدفك قبل لا نزيد."
            }
            return "أكلك أعلى من هدفك بـ " + Fmt.n(gap) + " سعرة، التزمي بهدفك قبل لا ننقّص."
        case .limit:
            if abs(r.adjust) >= Nutrition.maxAdjust - 1 {
                let change = kcalChange(r.adjust)
                return "عدّلنا سعراتك \(change) عن الحساب، وهذا الحد. كلّمي المدربة عن الخطوة الجاية."
            }
            let kcal = Fmt.n(r.oldKcal)
            return "هدفك \(kcal) سعرة، وهذا أقل رقم ننصح فيه. زيدي المشي والحركة بدل ما ننقّص الأكل."
        case .reset:
            return "رجعتِ للحساب الأصلي: " + Fmt.n(r.oldKcal) + " سعرة باليوم."
        }
    }

    /// The suggestion to switch to maintaining, when she is at her goal.
    static func nearGoal(_ r: CheckInResult) -> String {
        let kg = Fmt.n(r.goalWeight, digits: 1)
        return "وصلتِ قريب من هدفك \(kg) كغ. وقت تحوّلين هدفك لتثبيت الوزن."
    }

    /// The headline of a saved check-in in the history.
    static func historyTitle(_ c: CheckIn) -> String {
        let change = c.newKcal - c.oldKcal
        switch c.kindValue {
        case .change:
            let text = kcalChange(change)
            return c.applied ? "طبّقتِ \(text)" : "اقتراح \(text)، خليتيه مثل ما هو"
        case .keep: return "بدون تغيير"
        case .weigh: return "أوزان قليلة"
        case .log: return "سجل الأكل ناقص"
        case .eat: return "الأكل بعيد عن الهدف"
        case .limit: return "حد التعديل"
        case .reset: return "رجعتِ للحساب الأصلي"
        }
    }

    /// What the check-ins aim for, for the settings footer.
    static func footer(_ goal: Goal?, weight: Double) -> String {
        let g = goal ?? .maintain
        let wanted = aim(g, weight: weight)
        return "كل أسبوع نقارن متوسط وزنك بالأسبوع اللي قبله، والمطلوب \(wanted). إذا الوزن ما مشى صح نقترح تعديل بسيط (100 سعرة)، وما يتغير شي إلا إذا وافقتي. لما تطفينه يبقى هدفك على آخر تعديل."
    }
}
