import Foundation

// MARK: - Math

enum TrainingMath {
    /// Estimated one-rep max (Epley): weight × (1 + reps / 30); one rep is the weight itself.
    static func e1rm(_ weight: Double, _ reps: Double) -> Double {
        reps <= 1 ? weight : weight * (1 + reps / 30)
    }

    /// Rounded to the nearest `step` (2.5 kg by default).
    static func round(_ x: Double, step: Double = 2.5) -> Double {
        guard step > 0, x.isFinite else { return x }
        return (x / step).rounded() * step
    }

    /// Weight and reps of a finished set with a weight; reps are 0 when not written.
    static func values(_ s: SetLog) -> (weight: Double, reps: Double)? {
        guard s.done, let w = Fmt.parse(s.weight), w > 0 else { return nil }
        let r = Fmt.parse(s.reps) ?? 0
        return (w, r)
    }

    /// "47.5 كغ × 10"
    static func setText(_ weight: Double, _ reps: Double) -> String {
        var s = Fmt.n(weight, digits: 2) + " كغ"
        if reps > 0 { s += " × " + Fmt.n(reps) }
        return s
    }
}

/// The best of one exercise on one day.
struct DayBest: Identifiable, Hashable {
    let day: String
    let date: Date
    /// The heaviest finished set, and its reps.
    let topWeight: Double
    let topReps: Double
    /// The set with the best estimated 1RM.
    let bestWeight: Double
    let bestReps: Double
    let e1rm: Double
    let sets: Int
    /// Σ weight × reps of the finished sets.
    let volume: Double
    var id: String { day }
}

/// The best she had done before a day, to tell a new record.
struct PriorBest: Equatable {
    var weight: Double
    var e1rm: Double
}

/// All-time records of one exercise.
struct ExerciseRecords {
    var heaviest: DayBest?
    var bestE1RM: DayBest?
    var bestVolume: DayBest?
    var sessions = 0
}

// MARK: - Per exercise

extension Store {
    /// The best set of each day this exercise was done with a weight, oldest first.
    func exerciseHistory(_ exerciseId: String) -> [DayBest] {
        var out: [DayBest] = []
        for (day, byExercise) in d.setLogs {
            guard let sets = byExercise[exerciseId], let date = Fmt.date(day) else { continue }
            if let b = Store.dayBest(day: day, date: date, sets: sets) { out.append(b) }
        }
        return out.sorted { $0.day < $1.day }
    }

    static func dayBest(day: String, date: Date, sets: [SetLog]) -> DayBest? {
        let vals = sets.compactMap { TrainingMath.values($0) }
        guard !vals.isEmpty else { return nil }
        var topW = 0.0, topR = 0.0, bestW = 0.0, bestR = 0.0, best = 0.0, volume = 0.0
        for v in vals {
            if v.weight > topW || (v.weight == topW && v.reps > topR) {
                topW = v.weight
                topR = v.reps
            }
            let e = TrainingMath.e1rm(v.weight, v.reps)
            if e > best {
                best = e
                bestW = v.weight
                bestR = v.reps
            }
            volume += v.weight * v.reps
        }
        return DayBest(day: day, date: date, topWeight: topW, topReps: topR, bestWeight: bestW, bestReps: bestR,
                       e1rm: best, sets: vals.count, volume: volume)
    }

    /// Her best weight and estimated 1RM for this exercise on the days before `day`; nil when
    /// she never did it with a weight before.
    func priorBest(_ exerciseId: String, before day: String) -> PriorBest? {
        var best: PriorBest?
        for (k, byExercise) in d.setLogs where k < day {
            guard let sets = byExercise[exerciseId] else { continue }
            for s in sets {
                guard let v = TrainingMath.values(s) else { continue }
                let e = TrainingMath.e1rm(v.weight, v.reps)
                if var b = best {
                    b.weight = max(b.weight, v.weight)
                    b.e1rm = max(b.e1rm, e)
                    best = b
                } else {
                    best = PriorBest(weight: v.weight, e1rm: e)
                }
            }
        }
        return best
    }

    /// True when this finished set beats her heaviest weight or her best estimated 1RM from
    /// before today. Estimates from more than 15 reps do not count.
    static func isRecord(_ s: SetLog, prior: PriorBest?) -> Bool {
        guard let p = prior, let v = TrainingMath.values(s) else { return false }
        if v.weight > p.weight + 0.001 { return true }
        return v.reps > 0 && v.reps <= 15 && TrainingMath.e1rm(v.weight, v.reps) > p.e1rm + 0.05
    }

    /// Called right after she ticks a set: celebrates a new record once per exercise per day.
    @MainActor
    func checkRecord(_ ex: Exercise, day: String) {
        guard d.training.recordDays[ex.id] != day else { return }
        let prior = priorBest(ex.id, before: day)
        let sets = setLogs(day, ex.id, count: ex.sets)
        let records = sets.filter { Store.isRecord($0, prior: prior) }
        let best = records.compactMap { TrainingMath.values($0) }
            .max { TrainingMath.e1rm($0.weight, $0.reps) < TrainingMath.e1rm($1.weight, $1.reps) }
        guard let b = best else { return }
        d.training.recordDays[ex.id] = day
        let name = ex.name.isEmpty ? "التمرين" : ex.name
        var subtitle = name + ": " + Fmt.n(b.weight, digits: 2) + " كغ"
        if b.reps > 0 { subtitle += " × " + Fmt.n(b.reps) }
        Celebrations.shared.show(Celebration(kind: .record,
                                             title: gw("رقم قياسي جديد! 🎉", "رقم قياسي جديد! 🎉"),
                                             subtitle: subtitle,
                                             icon: "trophy.fill"))
    }

    func exerciseRecords(_ history: [DayBest]) -> ExerciseRecords {
        var r = ExerciseRecords()
        r.sessions = history.count
        r.heaviest = history.max { ($0.topWeight, $0.topReps) < ($1.topWeight, $1.topReps) }
        r.bestE1RM = history.max { $0.e1rm < $1.e1rm }
        r.bestVolume = history.max { $0.volume < $1.volume }
        return r
    }

    /// The top weight has not gone up in the sessions of the last 3 weeks (at least 3 of them).
    func isPlateau(_ history: [DayBest], today: String = Fmt.dayKey(Date())) -> Bool {
        let from = Store.trainingDay(today, plus: -21)
        let window = history.filter { $0.day > from && $0.day <= today }
        guard window.count >= 3 else { return false }
        let before = history.filter { $0.day <= from }
        let windowMax = window.map { $0.topWeight }.max() ?? 0
        if let baseline = before.map({ $0.topWeight }).max() {
            return windowMax <= baseline + 0.001
        }
        let first = window[0].topWeight
        let rest = window.dropFirst().map { $0.topWeight }.max() ?? 0
        return rest <= first + 0.001
    }

    /// The exercise with this id: from her workouts first, else from the library.
    func exerciseInfo(_ id: String) -> Exercise? {
        for w in d.workouts {
            if let e = w.exercises.first(where: { $0.id == id }) { return e }
        }
        return library.first { $0.id == id }
    }

    /// The library alternatives of an exercise, without those already in the workout.
    func exerciseAlternatives(_ ex: Exercise, in workout: Workout?) -> [Exercise] {
        let ids = library.first(where: { $0.id == ex.id })?.alt ?? ex.alt ?? []
        let have = Set(workout?.exercises.map { $0.id } ?? [])
        var out: [Exercise] = []
        for id in ids where !have.contains(id) {
            if let e = library.first(where: { $0.id == id }) { out.append(e) }
        }
        return out
    }

    /// Exercises she logged with a weight, the most recently done first.
    func loggedExercises() -> [(id: String, last: String)] {
        var latest: [String: String] = [:]
        for (day, byExercise) in d.setLogs {
            for (id, sets) in byExercise where sets.contains(where: { TrainingMath.values($0) != nil }) {
                if day > (latest[id] ?? "") { latest[id] = day }
            }
        }
        let list: [(id: String, last: String)] = latest.map { (id: $0.key, last: $0.value) }
        return list.sorted { $0.last > $1.last }
    }

    /// The weight she works with: the last weight before today, else the weight written today.
    func workingWeight(_ ex: Exercise, day: String) -> Double? {
        if let s = lastWeight(ex.id, before: day), let w = Fmt.parse(s), w > 0 { return w }
        let today = setLogs(day, ex.id, count: ex.sets).compactMap { Fmt.parse($0.weight) }.filter { $0 > 0 }
        return today.max()
    }
}

// MARK: - Calendar, streaks and totals

enum TrainingStats {
    static func trainedDays(_ sessions: [WorkoutSession]) -> Set<String> {
        Set(sessions.map { $0.day })
    }

    /// Days in a row with a workout, ending today (or yesterday when today has none yet).
    static func dayStreak(_ days: Set<String>, today: Date = Date()) -> Int {
        var date = today
        if !days.contains(Fmt.dayKey(date)) { date = Fmt.addDays(date, -1) }
        var n = 0
        while days.contains(Fmt.dayKey(date)) {
            n += 1
            date = Fmt.addDays(date, -1)
        }
        return n
    }

    static func bestDayStreak(_ days: Set<String>) -> Int {
        var best = 0
        var run = 0
        var prev: String?
        for k in days.sorted() {
            if let p = prev, let pd = Fmt.date(p), Fmt.dayKey(Fmt.addDays(pd, 1)) == k {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            prev = k
        }
        return best
    }

    /// Workout days in each week, by the week's Sunday.
    static func perWeek(_ days: Set<String>) -> [String: Int] {
        var out: [String: Int] = [:]
        for k in days {
            guard let date = Fmt.date(k) else { continue }
            out[Fmt.dayKey(Fmt.startOfWeek(date)), default: 0] += 1
        }
        return out
    }

    /// Weeks in a row that met the planned number of workouts: the current run (this week
    /// counts once it is met) and the best run ever.
    static func weekStreaks(_ days: Set<String>, planned: Int, today: Date = Date()) -> (current: Int, best: Int) {
        let target = max(1, planned)
        let counts = perWeek(days)
        guard let firstKey = counts.keys.min(), let first = Fmt.date(firstKey) else { return (0, 0) }
        let thisWeek = Fmt.startOfWeek(today)
        var weeks: [Bool] = []
        var w = Fmt.startOfWeek(first)
        var guardCount = 0
        while Fmt.dayKey(w) <= Fmt.dayKey(thisWeek) && guardCount < 1000 {
            weeks.append((counts[Fmt.dayKey(w)] ?? 0) >= target)
            w = Fmt.addDays(w, 7)
            guardCount += 1
        }
        var best = 0
        var run = 0
        for met in weeks {
            run = met ? run + 1 : 0
            best = max(best, run)
        }
        var current = 0
        var list = weeks
        if let last = list.last, !last { list.removeLast() }  // this week is not over yet
        for met in list.reversed() {
            if met { current += 1 } else { break }
        }
        return (current, best)
    }

    /// Full weeks in a row, ending last week, with regular training (at least 3/4 of the
    /// planned workouts, at least 2), counted after the week of the last deload.
    static func consistentWeeks(days: Set<String>, planned: Int, today: Date = Date(), lastDeload: String?) -> Int {
        let target = max(2, Int((Double(max(planned, 1)) * 0.75).rounded(.up)))
        let counts = perWeek(days)
        let deloadWeek: String? = lastDeload.flatMap { Fmt.date($0) }.map { Fmt.dayKey(Fmt.startOfWeek($0)) }
        var w = Fmt.addDays(Fmt.startOfWeek(today), -7)
        var n = 0
        while n < 104 {
            let key = Fmt.dayKey(w)
            if let dw = deloadWeek, key <= dw { break }
            if (counts[key] ?? 0) < target { break }
            n += 1
            w = Fmt.addDays(w, -7)
        }
        return n
    }

    struct MonthTotals {
        var sessions = 0
        var days = 0
        var sets = 0
        var volume = 0.0
    }

    /// Workouts, finished sets and lifted volume (kg × reps) in the month of `prefix` ("2026-12").
    static func monthTotals(_ d: AppData, prefix: String) -> MonthTotals {
        var t = MonthTotals()
        let inMonth = d.sessions.filter { $0.day.hasPrefix(prefix) }
        t.sessions = inMonth.count
        t.days = Set(inMonth.map { $0.day }).count
        for (day, byExercise) in d.setLogs where day.hasPrefix(prefix) {
            for (_, sets) in byExercise {
                for s in sets where s.done {
                    t.sets += 1
                    if let v = TrainingMath.values(s) { t.volume += v.weight * v.reps }
                }
            }
        }
        return t
    }

    /// "2026-12"
    static func monthPrefix(_ date: Date) -> String {
        let c = Fmt.calendar.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", c.year ?? 2000, c.month ?? 1)
    }

    /// Volume as "12,450 كغ" or "1.2 طن".
    static func volumeText(_ kg: Double) -> String {
        if kg >= 10_000 { return Fmt.n(kg / 1000, digits: 1) + " طن" }
        return Fmt.n(kg) + " كغ"
    }
}

// MARK: - Plates

enum PlateMath {
    static let sizes: [Double] = [25, 20, 15, 10, 5, 2.5, 1.25]

    /// The plates for one side of the bar, heaviest first, and the kg that cannot be made.
    static func perSide(target: Double, bar: Double) -> (plates: [Double], missing: Double) {
        var side = (target - bar) / 2
        guard side > 0.001 else { return ([], 0) }
        var out: [Double] = []
        for p in sizes {
            while side + 0.0001 >= p && out.count < 40 {
                out.append(p)
                side -= p
            }
        }
        return (out, max(0, side * 2))
    }
}

// MARK: - Warm-up

struct WarmUpSet: Identifiable, Hashable {
    let id: Int
    let weight: Double
    let reps: Int
    /// The empty bar.
    let barOnly: Bool
}

enum WarmUpPlan {
    /// The big compound lifts: hip thrust, squats, Romanian deadlift, leg press, presses,
    /// rows and pulldowns.
    static func isHeavyCompound(_ ex: Exercise) -> Bool {
        if ex.reps.contains("ثانية") { return false }
        let text = (ex.id + " " + ex.en).lowercased()
        let skip = ["kickback", "calf", "pushdown", "raise", "curl", "extension", "abduction", "walk", "swing", "bridge"]
        if skip.contains(where: { text.contains($0) }) { return false }
        let heavy = ["thrust", "squat", "deadlift", "leg press", "leg-press", "press", "row", "pulldown"]
        return heavy.contains { text.contains($0) }
    }

    static func usesBar(_ ex: Exercise) -> Bool {
        ex.en.lowercased().contains("barbell") || ex.name.contains("بالبار")
    }

    /// Plate-loaded lifts, where the plate calculator helps.
    static func usesPlates(_ ex: Exercise) -> Bool {
        let en = ex.en.lowercased()
        if usesBar(ex) || en.contains("leg press") || en.contains("smith") || ex.id == "hip-thrust" { return true }
        return ex.id.hasPrefix("custom-") && (ex.name.contains("بار") || en.contains("bar"))
    }

    /// Bar (or 40%) × 8, 60% × 5, 80% × 3 of the working weight, rounded to 2.5 kg.
    static func sets(working: Double, bar: Bool) -> [WarmUpSet] {
        let steps: [(Double, Int)] = [(0.4, 8), (0.6, 5), (0.8, 3)]
        var out: [WarmUpSet] = []
        var lastWeight = -1.0
        for (i, step) in steps.enumerated() {
            var w = TrainingMath.round(working * step.0)
            var barOnly = false
            if bar && w <= 20 {
                w = 20
                barOnly = true
            }
            if w >= working - 0.001 || w <= lastWeight + 0.001 { continue }
            out.append(WarmUpSet(id: i, weight: max(w, 0), reps: step.1, barOnly: barOnly))
            lastWeight = w
        }
        return out
    }
}
