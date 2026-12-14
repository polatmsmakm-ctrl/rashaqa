import Foundation

// MARK: - Saved data (AppData.awards)

/// The badges she has unlocked (id → when) and her measurement goals. Its decoder accepts
/// anything missing or unreadable, so a change here can never stop her saved data from opening.
struct AwardsState: Codable, Equatable {
    /// Badge or goal id → the moment it was unlocked. Each id celebrates once.
    var unlocked: [String: Date] = [:]
    /// False until the first check after installing this version, which marks what she has
    /// already earned without celebrating it.
    var seeded = false
    /// Goals for the waist, hips, thigh and arm, in cm.
    var measureGoals = MeasureGoals()

    init() {}

    enum CodingKeys: String, CodingKey {
        case unlocked, seeded, measureGoals
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        unlocked = (try? c.decodeIfPresent([String: Date].self, forKey: .unlocked)) ?? [:]
        seeded = (try? c.decodeIfPresent(Bool.self, forKey: .seeded)) ?? false
        measureGoals = (try? c.decodeIfPresent(MeasureGoals.self, forKey: .measureGoals)) ?? MeasureGoals()
    }
}

/// Measurement goals in cm; nil means no goal.
struct MeasureGoals: Codable, Equatable {
    var waist: Double? = nil
    var hips: Double? = nil
    var thigh: Double? = nil
    var arm: Double? = nil

    var isEmpty: Bool { waist == nil && hips == nil && thigh == nil && arm == nil }
}

enum MeasureField: String, CaseIterable, Identifiable {
    case waist, hips, thigh, arm

    var id: String { rawValue }

    var title: String {
        switch self {
        case .waist: return "الخصر"
        case .hips: return "الأرداف"
        case .thigh: return "الفخذ"
        case .arm: return "الذراع"
        }
    }

    func value(_ m: BodyMeasurement) -> Double? {
        switch self {
        case .waist: return m.waist
        case .hips: return m.hips
        case .thigh: return m.thigh
        case .arm: return m.arm
        }
    }

    func goal(_ g: MeasureGoals) -> Double? {
        switch self {
        case .waist: return g.waist
        case .hips: return g.hips
        case .thigh: return g.thigh
        case .arm: return g.arm
        }
    }

    func set(_ g: inout MeasureGoals, _ v: Double?) {
        switch self {
        case .waist: g.waist = v
        case .hips: g.hips = v
        case .thigh: g.thigh = v
        case .arm: g.arm = v
        }
    }
}

// MARK: - Counting

/// How far one habit has come. `days[k - 1]` is the day it first reached k (k events, or a run
/// of k days or weeks). `current` is the count now, or the length of the run still going.
struct AwardTrack {
    var days: [String] = []
    var current = 0

    var best: Int { days.count }

    func day(reaching target: Int) -> String? {
        guard target >= 1, days.count >= target else { return nil }
        return days[target - 1]
    }

    /// Every event counts once, in day order.
    static func count(_ sortedDays: [String]) -> AwardTrack {
        AwardTrack(days: sortedDays, current: sortedDays.count)
    }

    struct Step {
        /// Used to see whether two steps follow each other (a day, or the Sunday of a week).
        let key: String
        /// The day the step was done, kept as the day a run reached its length.
        let day: String
    }

    /// Runs of steps `stride` days apart (1 for days, 7 for weeks). `alive` holds the keys whose
    /// run still counts as going on (today and yesterday, or this week and last week).
    static func runs(_ steps: [Step], stride: Int, alive: Set<String>) -> AwardTrack {
        var t = AwardTrack()
        var run = 0
        var previous: String? = nil
        for s in steps {
            if let p = previous, let pd = Fmt.date(p), Fmt.dayKey(Fmt.addDays(pd, stride)) == s.key {
                run += 1
            } else {
                run = 1
            }
            if run > t.days.count { t.days.append(s.day) }
            previous = s.key
        }
        if let last = previous, alive.contains(last) { t.current = run }
        return t
    }
}

/// Her weight from the first weigh-in toward the goal weight.
struct WeightTrack {
    struct Point {
        let day: String
        let kg: Double
    }

    let start: Double
    let goal: Double
    /// +1 when the goal is above the start, −1 when below.
    let direction: Double
    let points: [Point]

    var total: Double { abs(goal - start) }

    /// Kilograms moved toward the goal at the latest weigh-in.
    var now: Double {
        guard let last = points.last else { return 0 }
        return max(0, (last.kg - start) * direction)
    }

    /// The most she has ever moved toward the goal.
    var best: Double {
        points.map { ($0.kg - start) * direction }.max().map { max(0, $0) } ?? 0
    }

    /// The first day she had moved at least `kg` toward the goal.
    func day(reaching kg: Double) -> String? {
        points.first(where: { ($0.kg - start) * direction >= kg - 0.05 })?.day
    }
}

/// Everything the badges are counted from, worked out from the saved data.
struct AwardStats {
    var food = AwardTrack()
    var foodRun = AwardTrack()
    var water = AwardTrack()
    var protein = AwardTrack()
    var steps = AwardTrack()
    var workouts = AwardTrack()
    var fullWeeks = AwardTrack()
    var weekRun = AwardTrack()
    var weighIns = AwardTrack()
    var weighRun = AwardTrack()
    var measures = AwardTrack()
    var photos = AwardTrack()
    var records = AwardTrack()
    var weight: WeightTrack? = nil
    var loggedToday = false
    var plannedPerWeek = 0

    static func stepGoal() -> Int {
        let saved = UserDefaults.standard.object(forKey: StepGoal.key) as? Int
        return StepGoal.clamp(saved ?? StepGoal.standard)
    }

    static func make(_ store: Store, now: Date = Date()) -> AwardStats {
        make(store.d, targets: store.targets, stepGoal: stepGoal(), now: now)
    }

    static func make(_ d: AppData, targets: Targets?, stepGoal: Int, now: Date = Date()) -> AwardStats {
        var s = AwardStats()
        let today = Fmt.dayKey(now)
        let yesterday = Fmt.dayKey(Fmt.addDays(now, -1))

        // food: the days she logged something, and runs of them
        var kcal: [String: Double] = [:]
        var protein: [String: Double] = [:]
        for e in d.log where e.day <= today {
            kcal[e.day, default: 0] += e.kcal
            protein[e.day, default: 0] += e.p
        }
        let foodDays: [String] = kcal.keys.sorted()
        s.food = AwardTrack.count(foodDays)
        s.foodRun = AwardTrack.runs(foodDays.map { AwardTrack.Step(key: $0, day: $0) }, stride: 1,
                                    alive: [today, yesterday])
        s.loggedToday = kcal[today] != nil

        // water, protein and steps goal days
        let waterTarget = Int(targets?.water ?? 2000)
        s.water = AwardTrack.count(d.water.filter { $0.key <= today && $0.value >= waterTarget }.map { $0.key }.sorted())
        if let t = targets, t.protein > 0 {
            let need = t.protein * 0.95
            s.protein = AwardTrack.count(protein.filter { $0.value >= need }.map { $0.key }.sorted())
        }
        s.steps = AwardTrack.count(d.activity.days.filter { $0.key <= today && $0.value.steps >= stepGoal }
            .map { $0.key }.sorted())

        // workouts, full weeks and runs of them
        let sessions = d.sessions.filter { $0.day <= today }.sorted { $0.day < $1.day }
        s.workouts = AwardTrack.count(sessions.map { $0.day })
        s.plannedPerWeek = d.schedule.values.filter { !$0.isEmpty }.count
        if s.plannedPerWeek > 0 {
            var byWeek: [String: [String]] = [:]
            for x in sessions {
                guard let date = Fmt.date(x.day) else { continue }
                byWeek[Fmt.dayKey(Fmt.startOfWeek(date)), default: []].append(x.day)
            }
            var full: [AwardTrack.Step] = []
            for week in byWeek.keys.sorted() {
                let days = Array(Set(byWeek[week] ?? [])).sorted()
                if days.count >= s.plannedPerWeek {
                    full.append(AwardTrack.Step(key: week, day: days[s.plannedPerWeek - 1]))
                }
            }
            s.fullWeeks = AwardTrack.count(full.map { $0.day })
            s.weekRun = AwardTrack.runs(full, stride: 7, alive: weekKeys(now))
        }

        // weigh-ins: the ones after the first, and weeks in a row with one
        let weights = d.weights.filter { $0.day <= today }.sorted { $0.day < $1.day }
        s.weighIns = AwardTrack.count(weights.dropFirst().map { $0.day })
        var weighWeeks: [String: String] = [:]
        for w in weights {
            guard let date = Fmt.date(w.day) else { continue }
            let week = Fmt.dayKey(Fmt.startOfWeek(date))
            if weighWeeks[week] == nil { weighWeeks[week] = w.day }
        }
        let weighSteps: [AwardTrack.Step] = weighWeeks.keys.sorted().map { AwardTrack.Step(key: $0, day: weighWeeks[$0] ?? $0) }
        s.weighRun = AwardTrack.runs(weighSteps, stride: 7, alive: weekKeys(now))

        // measurements, photo sessions and records
        s.measures = AwardTrack.count(d.measurements.map { $0.day }.filter { $0 <= today }.sorted())
        s.photos = AwardTrack.count(Array(Set(d.photos.map { $0.day })).filter { $0 <= today }.sorted())
        s.records = AwardTrack.count(recordDays(d.setLogs).filter { $0 <= today })

        // weight toward the goal
        if let p = d.profile, p.goal != .maintain, let first = weights.first {
            let diff = p.goalWeight - first.kg
            if abs(diff) >= 1 {
                s.weight = WeightTrack(start: first.kg, goal: p.goalWeight, direction: diff > 0 ? 1 : -1,
                                       points: weights.map { WeightTrack.Point(day: $0.day, kg: $0.kg) })
            }
        }
        return s
    }

    /// This week's and last week's Sunday: a weekly run that reaches either is still going.
    private static func weekKeys(_ now: Date) -> Set<String> {
        let this = Fmt.startOfWeek(now)
        return [Fmt.dayKey(this), Fmt.dayKey(Fmt.addDays(this, -7))]
    }

    /// One entry per new record: a day whose heaviest finished set of an exercise beats every
    /// earlier day of that exercise. Oldest first.
    static func recordDays(_ setLogs: [String: [String: [SetLog]]]) -> [String] {
        var best: [String: Double] = [:]
        var out: [String] = []
        for day in setLogs.keys.sorted() {
            guard let byExercise = setLogs[day] else { continue }
            for exerciseId in byExercise.keys.sorted() {
                var top = 0.0
                for set in byExercise[exerciseId] ?? [] where set.done {
                    let w = Fmt.parse(set.weight) ?? 0
                    if w > top { top = w }
                }
                guard top > 0 else { continue }
                if let previous = best[exerciseId] {
                    if top > previous + 0.001 {
                        out.append(day)
                        best[exerciseId] = top
                    }
                } else {
                    best[exerciseId] = top
                }
            }
        }
        return out
    }
}

// MARK: - Words

enum AwardText {
    /// "يوم واحد", "يومان", "5 أيام", "14 يومًا"
    static func days(_ n: Int) -> String {
        switch n {
        case 0: return "0 يوم"
        case 1: return "يوم واحد"
        case 2: return "يومان"
        case 3...10: return Fmt.int(n) + " أيام"
        default: return Fmt.int(n) + " يومًا"
        }
    }

    /// "أسبوع واحد", "أسبوعان", "4 أسابيع", "12 أسبوعًا"
    static func weeks(_ n: Int) -> String {
        switch n {
        case 0: return "0 أسبوع"
        case 1: return "أسبوع واحد"
        case 2: return "أسبوعان"
        case 3...10: return Fmt.int(n) + " أسابيع"
        default: return Fmt.int(n) + " أسبوعًا"
        }
    }

    /// "وسام واحد", "وسامان", "5 أوسمة", "12 وسامًا"
    static func badges(_ n: Int) -> String {
        switch n {
        case 0: return "لا أوسمة"
        case 1: return "وسام واحد"
        case 2: return "وسامان"
        case 3...10: return Fmt.int(n) + " أوسمة"
        default: return Fmt.int(n) + " وسامًا"
        }
    }

    /// "كيلوغرام واحد", "كيلوغرامان", "3 كيلوغرامات", "15 كيلوغرامًا"
    static func kilos(_ n: Int) -> String {
        switch n {
        case 1: return "كيلوغرام واحد"
        case 2: return "كيلوغرامان"
        case 3...10: return Fmt.int(n) + " كيلوغرامات"
        default: return Fmt.int(n) + " كيلوغرامًا"
        }
    }

    /// "12 ديسمبر 2026"
    static func date(_ d: Date) -> String {
        Fmt.shortDate(d) + " " + Fmt.int(Fmt.calendar.component(.year, from: d))
    }
}
