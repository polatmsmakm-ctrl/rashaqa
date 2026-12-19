import SwiftUI

// MARK: - What kind of walk

/// «نوع المشية»: chosen before the walk starts.
enum WalkMode: String, Codable, CaseIterable, Identifiable {
    /// Outdoors or anywhere: the phone measures distance and speed.
    case free
    /// On a treadmill: speed and incline come from the machine (12-3-30 and the like).
    case treadmill
    /// Interval walking: fast and slow minutes in turn.
    case intervals
    /// Stairs: the floors climbed and gone down count.
    case stairs

    var id: String { rawValue }

    var title: String {
        switch self {
        case .free: return "مشي حر"
        case .treadmill: return "مشاية بالميلان"
        case .intervals: return "مشي متقطع"
        case .stairs: return "درج"
        }
    }

    var icon: String {
        switch self {
        case .free: return "figure.walk"
        case .treadmill: return "figure.walk.treadmill"
        case .intervals: return "repeat.circle.fill"
        case .stairs: return "figure.stairs"
        }
    }

    var color: Color {
        switch self {
        case .free: return Theme.good
        case .treadmill: return Theme.primary
        case .intervals: return Theme.carbs
        case .stairs: return Theme.water
        }
    }

    var detail: String {
        switch self {
        case .free: return "في الشارع أو الممشى أو المول، والهاتف يقيس المسافة والسرعة"
        case .treadmill: return "على جهاز المشي: السرعة والميلان من الجهاز، وأفضله للأرداف"
        case .intervals: return "دقائق سريعة ودقائق بطيئة بالتناوب، مع تنبيه عند كل تبديل"
        case .stairs: return "صعود ونزول الدرج، ويحسب الطوابق وحرقها"
        }
    }
}

/// A goal for this one walk.
enum WalkGoalKind: String, Codable, CaseIterable, Identifiable {
    case minutes, km, kcal, steps

    var id: String { rawValue }

    var title: String {
        switch self {
        case .minutes: return "وقت"
        case .km: return "مسافة"
        case .kcal: return "سعرات"
        case .steps: return "خطوات"
        }
    }

    var unit: String {
        switch self {
        case .minutes: return "دقيقة"
        case .km: return "كم"
        case .kcal: return "سعرة"
        case .steps: return "خطوة"
        }
    }

    var standard: Double {
        switch self {
        case .minutes: return 30
        case .km: return 3
        case .kcal: return 150
        case .steps: return 4000
        }
    }

    var step: Double {
        switch self {
        case .minutes: return 5
        case .km: return 0.5
        case .kcal: return 25
        case .steps: return 500
        }
    }

    var range: ClosedRange<Double> {
        switch self {
        case .minutes: return 5...180
        case .km: return 0.5...30
        case .kcal: return 25...1500
        case .steps: return 500...40000
        }
    }

    func text(_ v: Double) -> String {
        switch self {
        case .km: return Fmt.n(v, digits: 1)
        case .steps: return StepFmt.steps(Int(v))
        default: return Fmt.n(v)
        }
    }
}

struct WalkGoal: Codable, Equatable {
    var kind: WalkGoalKind
    var value: Double
}

/// How often the voice coach speaks.
enum WalkVoiceEvery: String, Codable, CaseIterable, Identifiable {
    case fiveMinutes, tenMinutes, kilometre

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fiveMinutes: return "كل 5 دقائق"
        case .tenMinutes: return "كل 10 دقائق"
        case .kilometre: return "كل كيلو"
        }
    }
}

/// Everything chosen before a walk; the last one is kept as the next walk's starting point.
struct WalkPlan: Codable, Equatable {
    var mode: WalkMode = .free
    // treadmill
    var incline: Double = 12
    var treadmillKmh: Double = 4.8
    // intervals: fast minutes, then slow minutes, `sets` times
    var fastMinutes: Int = 3
    var slowMinutes: Int = 3
    var sets: Int = 5
    /// Extra weight carried (a bag, a weighted vest), kg.
    var loadKg: Double = 0
    var goal: WalkGoal? = nil
    var voice = false
    var voiceEvery: WalkVoiceEvery = .fiveMinutes
    var metronome = false
    var cadence: Int = 120
    /// Records the route on the map (outdoors).
    var route = true

    static let key = "walkPlan"
    static let lastKey = "walkPlanLast"

    /// The 12-3-30 workout: 12% incline, 3 miles an hour (4.8 km/h), 30 minutes.
    static var twelveThreeThirty: WalkPlan {
        var p = WalkPlan()
        p.mode = .treadmill
        p.incline = 12
        p.treadmillKmh = 4.8
        p.goal = WalkGoal(kind: .minutes, value: 30)
        p.route = false
        return p
    }

    /// Interval walking as studied in Japan: 3 fast minutes, 3 slow, 5 times (30 minutes).
    static var japaneseIntervals: WalkPlan {
        var p = WalkPlan()
        p.mode = .intervals
        p.fastMinutes = 3
        p.slowMinutes = 3
        p.sets = 5
        p.voice = true
        return p
    }

    var intervalSeconds: TimeInterval { Double((fastMinutes + slowMinutes) * sets * 60) }

    static func load(_ key: String) -> WalkPlan? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WalkPlan.self, from: data)
    }

    func save(_ key: String) {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: key) }
    }

    static func remove(_ key: String) {
        UserDefaults.standard.removeObject(forKey: key)
    }
}

// MARK: - Interval phases

/// Where an interval walk is at a moment of walking time.
struct WalkIntervalPhase: Equatable {
    let fast: Bool
    /// 1-based set number.
    let set: Int
    let sets: Int
    /// Seconds left in this phase.
    let remaining: TimeInterval
    let done: Bool

    static func at(_ seconds: TimeInterval, plan: WalkPlan) -> WalkIntervalPhase {
        let fast = Double(max(1, plan.fastMinutes) * 60)
        let slow = Double(max(1, plan.slowMinutes) * 60)
        let cycle = fast + slow
        let total = cycle * Double(max(1, plan.sets))
        guard seconds < total else {
            return WalkIntervalPhase(fast: false, set: plan.sets, sets: plan.sets, remaining: 0, done: true)
        }
        let n = Int(seconds / cycle)
        let inCycle = seconds - Double(n) * cycle
        if inCycle < fast {
            return WalkIntervalPhase(fast: true, set: n + 1, sets: plan.sets, remaining: fast - inCycle, done: false)
        }
        return WalkIntervalPhase(fast: false, set: n + 1, sets: plan.sets, remaining: cycle - inCycle, done: false)
    }

    /// Walking times at which a phase changes, after `seconds`.
    static func changes(after seconds: TimeInterval, plan: WalkPlan) -> [TimeInterval] {
        let fast = Double(max(1, plan.fastMinutes) * 60)
        let slow = Double(max(1, plan.slowMinutes) * 60)
        var out: [TimeInterval] = []
        var t: TimeInterval = 0
        for _ in 0..<max(1, plan.sets) {
            t += fast
            if t > seconds { out.append(t) }
            t += slow
            if t > seconds { out.append(t) }
        }
        return out
    }
}

// MARK: - Distance and calories for each kind of walk

/// One walk's numbers, worked out the same way live, in the history and in the reports.
enum WalkSessionMath {
    /// Distance: the treadmill's speed × time on a treadmill (the phone cannot measure it there),
    /// otherwise the phone's distance or steps × stride.
    static func distance(person: WalkBody, plan: WalkPlan?, steps: Int, measured: Double?,
                         seconds: TimeInterval) -> WalkDistance {
        if let p = plan, p.mode == .treadmill {
            return WalkDistance(metres: p.treadmillKmh / 3.6 * max(0, seconds), estimated: false)
        }
        return person.distance(steps: steps, measured: measured)
    }

    /// Speed during the walk, km/h.
    static func kmh(plan: WalkPlan?, metres: Double, seconds: TimeInterval) -> Double? {
        if let p = plan, p.mode == .treadmill { return p.treadmillKmh }
        return WalkEnergy.kmh(metres: metres, seconds: seconds)
    }

    /// Calories above resting.
    /// Treadmill: the ACSM walking equation, VO2 = 0.1·S + 1.8·S·grade (ml/kg/min, S in m/min),
    /// 5 kcal per litre of oxygen. Stairs: walking plus about 0.035 kcal per kg per floor up
    /// (3 m at 20% efficiency) and a third of that down. Extra weight counts with the body's.
    static func kcal(person: WalkBody, plan: WalkPlan?, metres: Double, seconds: TimeInterval,
                     floorsUp: Int = 0, floorsDown: Int = 0) -> Double {
        let load = max(0, plan?.loadKg ?? 0)
        let mass = person.kg + load
        switch plan?.mode ?? .free {
        case .treadmill:
            let s = (plan?.treadmillKmh ?? 4.8) * 1000 / 60
            let grade = max(0, plan?.incline ?? 0) / 100
            let vo2 = 0.1 * s + 1.8 * s * grade
            return vo2 * mass / 1000 * 5 * max(0, seconds) / 60
        case .stairs:
            let v = WalkEnergy.kmh(metres: metres, seconds: seconds)
            let walk = WalkEnergy.netPerKgKm(kmh: v) * mass * max(0, metres) / 1000
            return walk + Double(max(0, floorsUp)) * mass * 0.035 + Double(max(0, floorsDown)) * mass * 0.012
        case .free, .intervals:
            let v = WalkEnergy.kmh(metres: metres, seconds: seconds)
            return WalkEnergy.netPerKgKm(kmh: v) * mass * max(0, metres) / 1000
        }
    }

    /// A finished walk's numbers.
    static func record(_ w: WalkRecord, person: WalkBody) -> (metres: Double, estimated: Bool, kmh: Double?, kcal: Double) {
        let plan = w.plan
        let d = distance(person: person, plan: plan, steps: w.steps, measured: w.metres, seconds: w.seconds)
        let v = kmh(plan: plan, metres: d.metres, seconds: w.seconds)
        let k = kcal(person: person, plan: plan, metres: d.metres, seconds: w.seconds,
                     floorsUp: w.floorsUp ?? 0, floorsDown: w.floorsDown ?? 0)
        return (d.metres, d.estimated, v, k)
    }
}
