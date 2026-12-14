import Foundation

// MARK: - Saved check-ins

/// One weekly check-in she answered, kept in `AppData.checkIns` (oldest first).
struct CheckIn: Codable, Identifiable, Hashable {
    var id = UUID()
    /// The day she answered it ("2026-12-14").
    var day: String
    /// Weight trend in kg per week (positive = gaining); nil when there were too few weigh-ins.
    var rate: Double? = nil
    /// Average of that week's weigh-ins.
    var avgWeight: Double? = nil
    /// The day's calorie target before and after (the suggested one when she did not apply it).
    var oldKcal: Double
    var newKcal: Double
    /// True when she applied the change (or reset to the original calculation).
    var applied = false
    /// The explanation she saw.
    var note = ""
    /// A `CheckInKind` raw value.
    var kind = CheckInKind.keep.rawValue

    enum CodingKeys: String, CodingKey {
        case id, day, rate, avgWeight, oldKcal, newKcal, applied, note, kind
    }

    var kindValue: CheckInKind { CheckInKind(rawValue: kind) ?? .keep }
}

extension CheckIn {
    // Every field is optional on reading, so a check-in saved by another version still opens.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        day = (try? c.decodeIfPresent(String.self, forKey: .day)) ?? ""
        rate = try? c.decodeIfPresent(Double.self, forKey: .rate)
        avgWeight = try? c.decodeIfPresent(Double.self, forKey: .avgWeight)
        oldKcal = (try? c.decodeIfPresent(Double.self, forKey: .oldKcal)) ?? 0
        newKcal = (try? c.decodeIfPresent(Double.self, forKey: .newKcal)) ?? 0
        applied = (try? c.decodeIfPresent(Bool.self, forKey: .applied)) ?? false
        note = (try? c.decodeIfPresent(String.self, forKey: .note)) ?? ""
        kind = (try? c.decodeIfPresent(String.self, forKey: .kind)) ?? CheckInKind.keep.rawValue
    }
}

/// What a check-in found.
enum CheckInKind: String {
    /// A calorie change is suggested.
    case change
    /// On track: nothing to change.
    case keep
    /// Fewer than 3 weigh-ins in one of the two weeks.
    case weigh
    /// Food logged on fewer than 4 of the last 7 days.
    case log
    /// A change is wanted, but she eats more than 200 kcal under (or over) the target.
    case eat
    /// The adjustment is at ±500 kcal, or the calories are at the floor.
    case limit
    /// She went back to the original calculation (history only).
    case reset
}

// MARK: - The decision

/// Everything the decision needs; built by `Store.checkInResult`.
struct CheckInInput {
    var today: Date
    var weights: [WeightEntry]
    /// kcal logged on each of the 7 days before today, oldest first; 0 when nothing was logged.
    var eaten: [Double]
    var goal: Goal
    var goalWeight: Double
    /// The current adjustment in kcal.
    var adjust: Double
    /// The day's calorie target for a given adjustment (`Nutrition.targets(profile, adjust:)`).
    var kcalFor: (Double) -> Double
    /// The pace she chose (Profile.pace); sets the weekly change the check-ins aim for.
    var pace: GoalPace? = nil
    /// Her latest weigh-ins are in the ~5 days before her period or during it (Body/CycleModels.swift):
    /// a weight rise is then mostly water, so calories are not lowered for it.
    var cycleHold: Bool = false
}

struct CheckInResult {
    var kind: CheckInKind
    /// kg per week, positive = gaining; nil when there were too few weigh-ins.
    var rate: Double?
    /// Weigh-in averages, oldest first: two weeks ago, last week, this week (nil = no weigh-in).
    var weeks: [Double?]
    /// Weigh-ins in the same three weeks.
    var counts: [Int]
    /// Days of the last 7 (before today) with a real day of food logged, and their average kcal.
    var loggedDays: Int
    var avgEaten: Double
    /// The change of the adjustment the trend asks for (kcal, signed; 0 = none).
    var step: Double
    /// The adjustment now, and after applying.
    var adjust: Double
    var newAdjust: Double
    /// The day's target now, and after applying (the same unless `kind == .change`).
    var oldKcal: Double
    var newKcal: Double
    /// Within 0.5 kg of the goal weight (or past it): time to think about maintaining.
    var nearGoal: Bool
    var goal: Goal
    var goalWeight: Double
    var pace: GoalPace? = nil
    /// A lower-calorie suggestion was held back because the weigh-ins fell near her period.
    var cycleHold: Bool = false

    var thisWeek: Double? { weeks.count > 2 ? weeks[2] : nil }
    var thisWeekCount: Int { counts.count > 2 ? counts[2] : 0 }
    var lastWeekCount: Int { counts.count > 1 ? counts[1] : 0 }
}

/// The weekly check-in rules, as pure functions of her data (no Store, no clock of its own).
enum CheckInEngine {
    static let minWeighIns = 3
    static let minLoggedDays = 4
    /// How far the logged average may be from the target before calories are not changed.
    static let tolerance = 200.0
    /// Days back that count: three weeks (today is day 0).
    static let window = 20
    /// Days between two check-ins, and of weigh-ins before the first one.
    static let every = 7
    static let firstAfter = 14

    // MARK: when

    /// The day the next check-in is due: a week after the last one, or two weeks after the
    /// first weigh-in. nil when she has never weighed herself.
    static func nextDue(weights: [WeightEntry], lastCheckIn: String?) -> Date? {
        if let last = lastCheckIn, let d = Fmt.date(last) { return Fmt.addDays(d, every) }
        guard let first = weights.map({ $0.day }).min(), let d = Fmt.date(first) else { return nil }
        return Fmt.addDays(d, firstAfter)
    }

    static func isDue(today: Date, weights: [WeightEntry], lastCheckIn: String?) -> Bool {
        guard let next = nextDue(weights: weights, lastCheckIn: lastCheckIn) else { return false }
        return Fmt.dayKey(next) <= Fmt.dayKey(today)
    }

    // MARK: what

    static func evaluate(_ input: CheckInInput) -> CheckInResult {
        var points: [(ago: Int, kg: Double)] = []
        for w in input.weights where w.kg > 0 {
            guard let ago = daysAgo(w.day, from: input.today), ago >= 0, ago <= window else { continue }
            points.append((ago: ago, kg: w.kg))
        }
        var weeks: [Double?] = []
        var counts: [Int] = []
        for week in [2, 1, 0] {
            let kgs: [Double] = points.filter { $0.ago / 7 == week }.map { $0.kg }
            counts.append(kgs.count)
            weeks.append(average(kgs))
        }

        let oldKcal = input.kcalFor(input.adjust)
        // A day counts as logged when it holds a real day of food, not one forgotten coffee.
        let threshold = max(400, oldKcal * 0.35)
        let logged: [Double] = input.eaten.filter { $0 >= threshold }

        var r = CheckInResult(kind: .keep, rate: nil, weeks: weeks, counts: counts,
                              loggedDays: logged.count, avgEaten: average(logged) ?? 0,
                              step: 0, adjust: input.adjust, newAdjust: input.adjust,
                              oldKcal: oldKcal, newKcal: oldKcal, nearGoal: false,
                              goal: input.goal, goalWeight: input.goalWeight, pace: input.pace)

        // Daily weight swings by water; two weeks of at least 3 weigh-ins each say more.
        guard counts[2] >= minWeighIns, counts[1] >= minWeighIns else {
            r.kind = .weigh
            return r
        }
        let recent = points.filter { $0.ago <= 13 }
        let rate = slope(recent) ?? averageRate(recent)
        r.rate = rate

        let current = weeks[2] ?? 0
        switch input.goal {
        case .gain: r.nearGoal = current >= input.goalWeight - 0.5
        case .lose, .loseSlow: r.nearGoal = current <= input.goalWeight + 0.5
        case .maintain: r.nearGoal = false
        }

        var step = stepFor(input.goal, rate: rate, weight: current, pace: input.pace)
        // At the goal, suggest maintaining instead of pushing further.
        if r.nearGoal {
            if input.goal == .gain && step > 0 { step = 0 }
            if (input.goal == .lose || input.goal == .loseSlow) && step < 0 { step = 0 }
        }
        // Before or during her period a rise is mostly water: never lower the calories for it.
        if step < 0 && input.cycleHold {
            step = 0
            r.cycleHold = true
        }
        r.step = step
        if step == 0 {
            r.kind = .keep
            return r
        }

        // Judge the calories only by days she ate them.
        if logged.count < minLoggedDays {
            r.kind = .log
            return r
        }
        if step > 0 && r.avgEaten < oldKcal - tolerance {
            r.kind = .eat
            return r
        }
        if step < 0 && r.avgEaten > oldKcal + tolerance {
            r.kind = .eat
            return r
        }

        let newAdjust = min(max(input.adjust + step, -Nutrition.maxAdjust), Nutrition.maxAdjust)
        let newKcal = input.kcalFor(newAdjust)
        if abs(newKcal - oldKcal) < 1 {
            r.kind = .limit
            return r
        }
        r.kind = .change
        r.newAdjust = newAdjust
        r.newKcal = newKcal
        return r
    }

    /// The change in kcal for a weekly rate (kg/week). Gaining: aim for +0.2…+0.35 (lean gain);
    /// under +0.1 → +100 (losing more than 0.1 → +150), over +0.5 → −100. Losing: aim for
    /// −0.25…−0.6 and at most 1 % of body weight a week (slow loss: −0.15…−0.45); too slow → −100,
    /// too fast → +100. Maintaining: more than 0.2 either way → 100 the other way.
    static func stepFor(_ goal: Goal, rate: Double, weight: Double, pace: GoalPace? = nil) -> Double {
        switch goal {
        case .gain:
            let b = band(goal, weight: weight, pace: pace)
            if rate < -0.1 { return 150 }
            if rate < b.low - 0.1 { return 100 }
            if rate > b.high + 0.15 { return -100 }
            return 0
        case .lose, .loseSlow:
            let b = band(goal, weight: weight, pace: pace)
            let loss = -rate
            if loss < -b.high { return -100 }
            if loss > -b.low { return 100 }
            return 0
        case .maintain:
            if rate > 0.2 { return -100 }
            if rate < -0.2 { return 100 }
            return 0
        }
    }

    /// The weekly change she aims for in kg (negative = losing), lowest to highest.
    /// With a chosen pace the band is centred on its kg per week instead.
    static func band(_ goal: Goal, weight: Double, pace: GoalPace? = nil) -> (low: Double, high: Double) {
        let onePercent = weight > 0 ? weight * 0.01 : 0.6
        if let pace = pace, goal != .maintain {
            var p = Profile()
            p.goal = goal
            p.weight = weight > 0 ? weight : 60
            let t = pace.kgPerWeek(p)
            if goal == .gain { return (low: t - 0.05, high: t + 0.1) }
            return (low: -(t + 0.15), high: -max(0.1, t - 0.15))
        }
        switch goal {
        case .gain: return (low: 0.2, high: 0.35)
        case .lose: return (low: -min(0.6, onePercent), high: -0.25)
        case .loseSlow: return (low: -min(0.45, onePercent), high: -0.15)
        case .maintain: return (low: -0.2, high: 0.2)
        }
    }

    // MARK: helpers

    static func daysAgo(_ key: String, from today: Date) -> Int? {
        guard let d = Fmt.date(key), let t = Fmt.date(Fmt.dayKey(today)) else { return nil }
        return Fmt.calendar.dateComponents([.day], from: d, to: t).day
    }

    static func average(_ xs: [Double]) -> Double? {
        xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count)
    }

    /// Least-squares slope in kg per week; nil under 4 weigh-ins.
    static func slope(_ points: [(ago: Int, kg: Double)]) -> Double? {
        guard points.count >= 4 else { return nil }
        let xs: [Double] = points.map { -Double($0.ago) }
        let ys: [Double] = points.map { $0.kg }
        let n = Double(points.count)
        let mx = xs.reduce(0, +) / n
        let my = ys.reduce(0, +) / n
        var sxx = 0.0
        var sxy = 0.0
        for i in 0..<points.count {
            let dx = xs[i] - mx
            sxx += dx * dx
            sxy += dx * (ys[i] - my)
        }
        guard sxx > 0 else { return nil }
        return sxy / sxx * 7
    }

    /// This week's average against last week's, per 7 days between their middles.
    static func averageRate(_ points: [(ago: Int, kg: Double)]) -> Double {
        let a = points.filter { $0.ago <= 6 }
        let b = points.filter { $0.ago > 6 }
        guard let ka = average(a.map { $0.kg }), let kb = average(b.map { $0.kg }),
              let da = average(a.map { Double($0.ago) }), let db = average(b.map { Double($0.ago) })
        else { return 0 }
        return (ka - kb) / max(db - da, 1) * 7
    }
}
