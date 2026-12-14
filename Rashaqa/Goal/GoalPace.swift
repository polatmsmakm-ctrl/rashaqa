import Foundation

/// How fast she wants to reach her goal weight. Kept in `Profile.pace` as its raw value;
/// nil means she has not chosen one and the goal's own percentage (Goal.factor) is used.
enum GoalPace: String, CaseIterable, Identifiable {
    case recommended, average, fast

    var id: String { rawValue }

    var title: String {
        switch self {
        case .recommended: return "الموصى به"
        case .average: return "المتوسط"
        case .fast: return "السريع"
        }
    }

    var icon: String {
        switch self {
        case .recommended: return "checkmark.seal.fill"
        case .average: return "speedometer"
        case .fast: return "bolt.fill"
        }
    }

    /// One line on what the pace means for her body.
    func detail(gaining: Bool) -> String {
        if gaining {
            switch self {
            case .recommended: return "أكثر الزيادة عضل، وأقل قدر من الدهون، والخصر يبقى صغيرًا."
            case .average: return "أسرع قليلًا، مع زيادة بسيطة في الدهون."
            case .fast: return "أسرع وصول، لكن نسبة أكبر من الزيادة تكون دهونًا."
            }
        }
        switch self {
        case .recommended: return gw("نزول ثابت تحافظين فيه على عضلك وطاقتك.", "نزول ثابت تحافظ فيه على عضلك وطاقتك.")
        case .average: return "أسرع قليلًا، ويحتاج إلى التزام أكبر بالأكل."
        case .fast: return "أسرع نزول، لكنه أصعب وقد يُفقد شيئًا من العضل."
        }
    }

    /// The pace she chose, or nil when she has none or the goal is to keep her weight.
    static func of(_ p: Profile) -> GoalPace? {
        guard p.goal != .maintain, let raw = p.pace else { return nil }
        return GoalPace(rawValue: raw)
    }

    /// Kilograms per week toward the goal. Gaining: 0.25 / 0.35 / 0.5 kg (lean gain for a
    /// woman who lifts). Losing: 0.5 / 0.75 / 1 % of her weight, at least 0.25 kg.
    func kgPerWeek(_ p: Profile) -> Double {
        if p.goal == .gain {
            switch self {
            case .recommended: return 0.25
            case .average: return 0.35
            case .fast: return 0.5
            }
        }
        let share: Double
        switch self {
        case .recommended: share = 0.005
        case .average: share = 0.0075
        case .fast: share = 0.01
        }
        return max(0.25, (p.weight * share * 20).rounded() / 20)
    }

    /// Daily calories above (gaining) or below (losing) what she burns, for this pace
    /// (7700 kcal ≈ 1 kg).
    func dailyChange(_ p: Profile) -> Double {
        let kcal = kgPerWeek(p) * 7700 / 7
        return p.goal == .gain ? kcal : -kcal
    }
}

/// When she reaches her goal weight at a given weekly change.
struct GoalArrival {
    /// Expected kg per week, positive when gaining.
    let weeklyChange: Double
    /// Kg left to the goal, positive when she has to gain.
    let remaining: Double

    init(weeklyChange: Double, profile p: Profile) {
        self.weeklyChange = weeklyChange
        self.remaining = p.goalWeight - p.weight
    }

    /// Within half a kilo of the goal.
    var reached: Bool { abs(remaining) < 0.5 }

    /// The weight moves toward the goal fast enough to get there.
    var heading: Bool {
        abs(weeklyChange) >= 0.05 && (remaining > 0) == (weeklyChange > 0)
    }

    var weeks: Int? {
        guard !reached, heading else { return nil }
        return Int((abs(remaining) / abs(weeklyChange)).rounded(.up))
    }

    func date(from start: Date = Date()) -> Date? {
        guard let w = weeks else { return nil }
        return Fmt.addDays(Fmt.calendar.startOfDay(for: start), w * 7)
    }
}

enum GoalText {
    /// "12 يونيو 2027"
    static func date(_ d: Date) -> String {
        let c = Fmt.calendar.dateComponents([.day, .month, .year], from: d)
        return "\(c.day ?? 1) \(Fmt.months[(c.month ?? 1) - 1]) \(c.year ?? 2000)"
    }

    /// Weeks with the Arabic counted-noun rules: أسبوع واحد، أسبوعان، 3 أسابيع، 11 أسبوعًا.
    static func weeks(_ n: Int) -> String {
        counted(n, one: "أسبوع واحد", two: "أسبوعان", few: "أسابيع", many: "أسبوعًا")
    }

    static func months(_ n: Int) -> String {
        counted(n, one: "شهر واحد", two: "شهران", few: "أشهر", many: "شهرًا")
    }

    /// "خلال 28 أسبوعًا (نحو 6 أشهر)"
    static func duration(weeks w: Int) -> String {
        var s = "خلال " + weeks(w)
        if w >= 9 {
            let m = Int((Double(w) * 7 / 30.44).rounded())
            s += " (نحو " + months(m) + ")"
        }
        return s
    }

    /// "0.25 كغ أسبوعيًا"
    static func rate(_ kg: Double) -> String {
        Fmt.n(abs(kg), digits: 2) + " كغ أسبوعيًا"
    }

    private static func counted(_ n: Int, one: String, two: String, few: String, many: String) -> String {
        if n <= 1 { return one }
        if n == 2 { return two }
        let lastTwo = n % 100
        if lastTwo >= 3 && lastTwo <= 10 { return "\(n) " + few }
        return "\(n) " + many
    }
}
