import Foundation

/// The check-in's Arabic wording. Changes are written as words ("زيادة 100 سعرة") instead of
/// signs and ranges ("+100", "0.2–0.35"), which turn around in right-to-left text.
enum CheckInText {
    static func rate(_ r: Double) -> String {
        if abs(r) < 0.03 { return "وزن ثابت تقريبًا" }
        return (r > 0 ? "زيادة " : "نقص ") + Fmt.n(abs(r), digits: 2) + " كغ في الأسبوع"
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
        case 0: return "صفر مرات"
        case 1: return "مرة واحدة"
        case 2: return "مرتين"
        case 3...10: return String(n) + " مرات"
        default: return String(n) + " مرة"
        }
    }

    static func days(_ n: Int) -> String {
        switch n {
        case 0: return "صفر أيام"
        case 1: return "يومًا واحدًا"
        case 2: return "يومين"
        case 3...10: return String(n) + " أيام"
        default: return String(n) + " يومًا"
        }
    }

    /// "زيادة بين 0.2 و 0.35 كغ بالأسبوع"
    static func aim(_ goal: Goal, weight: Double, pace: GoalPace? = nil) -> String {
        let b = CheckInEngine.band(goal, weight: weight, pace: pace)
        switch goal {
        case .gain:
            return "زيادة بين \(Fmt.n(b.low, digits: 2)) و \(Fmt.n(b.high, digits: 2)) كغ في الأسبوع"
        case .lose, .loseSlow:
            return "نقص بين \(Fmt.n(-b.high, digits: 2)) و \(Fmt.n(-b.low, digits: 2)) كغ في الأسبوع"
        case .maintain:
            return "وزن ثابت، بتغيّر أقل من 0.2 كغ في الأسبوع"
        }
    }

    static func title(_ r: CheckInResult) -> String {
        switch r.kind {
        case .change:
            let up = r.newKcal > r.oldKcal
            switch r.goal {
            case .gain:
                if !up { return "زيادتكِ أسرع من اللازم" }
                return (r.rate ?? 0) < -0.03 ? "وزنكِ ينقص وهدفكِ الزيادة" : "زيادتكِ أبطأ من المطلوب"
            case .lose, .loseSlow:
                return up ? "نقص وزنكِ أسرع من اللازم" : "نقص وزنكِ أبطأ من المطلوب"
            case .maintain:
                return up ? "وزنكِ ينقص" : "وزنكِ يزيد"
            }
        case .keep:
            if r.cycleHold { return "ارتفاع مؤقت مرتبط بالدورة" }
            return r.nearGoal ? "اقتربتِ من هدفكِ!" : "أنتِ على الطريق الصحيح، استمري!"
        case .weigh: return "نحتاج إلى أوزان أكثر"
        case .log: return "سجّلي أكلكِ أكثر"
        case .eat: return r.step > 0 ? "أكلكِ أقل من هدفكِ" : "أكلكِ أعلى من هدفكِ"
        case .limit: return "بلغنا حد التعديل"
        case .reset: return "عدتِ إلى الحساب الأصلي"
        }
    }

    static func message(_ r: CheckInResult) -> String {
        let weight = r.thisWeek ?? 0
        switch r.kind {
        case .change:
            let change = kcalChange(r.newKcal - r.oldKcal)
            let goal = aim(r.goal, weight: weight, pace: r.pace)
            return "نقترح \(change)، ليصبح هدفكِ \(Fmt.n(r.newKcal)) سعرة بدلًا من \(Fmt.n(r.oldKcal)). المطلوب \(goal)."
        case .keep:
            if r.cycleHold {
                let head = (r.rate ?? 0) > 0.03 ? "ارتفاع الوزن الآن" : "ثبات الوزن الآن"
                return head + " غالبًا احتباس ماء مرتبط بالدورة، وليس دهونًا، لذا لن نُنقص السعرات هذا الأسبوع. استمري على "
                    + Fmt.n(r.oldKcal) + " سعرة في اليوم، وسنقارن الوزن بعد انتهاء الدورة."
            }
            let now = "معدّلكِ " + rate(r.rate ?? 0)
            if r.nearGoal && r.goal != .maintain {
                let kg = Fmt.n(weight, digits: 1)
                let target = Fmt.n(r.goalWeight, digits: 1)
                return "\(now). متوسط وزنكِ هذا الأسبوع \(kg) كغ وهدفكِ \(target) كغ، لذا لن نغيّر السعرات أكثر."
            }
            return "\(now)، وهذا ضمن المطلوب. استمري على \(Fmt.n(r.oldKcal)) سعرة في اليوم."
        case .weigh:
            let now = times(r.thisWeekCount)
            let before = times(r.lastWeekCount)
            return "سجّلتِ وزنكِ \(now) هذا الأسبوع و \(before) في الأسبوع الذي قبله. زني نفسكِ 3 مرات في الأسبوع صباحًا قبل الأكل لكي نتمكّن من التقييم."
        case .log:
            let start: String = r.loggedDays == 0 ? "لم تسجّلي أكلكِ في آخر 7 أيام. "
                : "سجّلتِ أكلكِ " + days(r.loggedDays) + " فقط من آخر 7 أيام. "
            return start + "سجّلي أكلكِ 4 أيام على الأقل لكي نعرف هل تحتاج السعرات إلى تعديل."
        case .eat:
            let gap = (abs(r.oldKcal - r.avgEaten) / 10).rounded() * 10
            if r.step > 0 {
                return "أكلكِ أقل من هدفكِ بـ " + Fmt.n(gap) + " سعرة، أكملي هدفكِ قبل أن نزيده."
            }
            return "أكلكِ أعلى من هدفكِ بـ " + Fmt.n(gap) + " سعرة، التزمي بهدفكِ قبل أن ننقصه."
        case .limit:
            if abs(r.adjust) >= Nutrition.maxAdjust - 1 {
                let change = kcalChange(r.adjust)
                return "تعديل سعراتكِ الآن \(change) عن الحساب، وهذا هو الحد. تحدّثي مع المدربة عن الخطوة التالية."
            }
            let kcal = Fmt.n(r.oldKcal)
            return "هدفكِ \(kcal) سعرة، وهذا أقل رقم ننصح به. زيدي المشي والحركة بدلًا من إنقاص الأكل."
        case .reset:
            return "عدتِ إلى الحساب الأصلي: " + Fmt.n(r.oldKcal) + " سعرة في اليوم."
        }
    }

    /// The suggestion to switch to maintaining, when she is at her goal.
    static func nearGoal(_ r: CheckInResult) -> String {
        let kg = Fmt.n(r.goalWeight, digits: 1)
        return "اقتربتِ من هدفكِ \(kg) كغ. حان الوقت لتحويل هدفكِ إلى تثبيت الوزن."
    }

    /// The headline of a saved check-in in the history.
    static func historyTitle(_ c: CheckIn) -> String {
        let change = c.newKcal - c.oldKcal
        switch c.kindValue {
        case .change:
            let text = kcalChange(change)
            return c.applied ? "طبّقتِ \(text)" : "اقتراح \(text)، أبقيتِ الهدف كما هو"
        case .keep: return "بدون تغيير"
        case .weigh: return "أوزان قليلة"
        case .log: return "سجل الأكل ناقص"
        case .eat: return "الأكل بعيد عن الهدف"
        case .limit: return "حد التعديل"
        case .reset: return "عدتِ إلى الحساب الأصلي"
        }
    }

    /// What the check-ins aim for, for the settings footer.
    static func footer(_ goal: Goal?, weight: Double, pace: GoalPace? = nil) -> String {
        let g = goal ?? .maintain
        let wanted = aim(g, weight: weight, pace: pace)
        return "كل أسبوع نقارن متوسط وزنكِ بالأسبوع الذي قبله، والمطلوب \(wanted). إذا لم يتغيّر الوزن كما ينبغي نقترح تعديلًا بسيطًا (100 سعرة)، ولا يتغيّر شيء إلا إذا وافقتِ. عندما توقفينه يبقى هدفكِ على آخر تعديل."
    }
}
