import Foundation

/// Seven days of her data, ready to show or share with her coach.
struct WeeklyReport {
    struct Day: Identifiable {
        let key: String
        let weekday: Int
        let kcal: Double
        let trained: Bool
        var id: String { key }
    }

    struct Measure: Identifiable {
        let title: String
        let first: Double?
        let latest: Double?
        let upIsGood: Bool
        var id: String { title }

        var change: Double? {
            guard let a = first, let b = latest else { return nil }
            return b - a
        }
    }

    struct Lift: Identifiable {
        let exerciseId: String
        let name: String
        let weight: Double
        let reps: Double
        /// Heavier than anything she did before this week.
        let record: Bool
        var id: String { exerciseId }

        var text: String {
            var s = Fmt.n(weight, digits: 1) + " كغ"
            if reps > 0 { s += " × " + Fmt.n(reps) }
            return s
        }
    }

    var start = Date()
    var end = Date()
    var name = ""
    var goal: Goal? = nil
    var days: [Day] = []
    var weightFrom: Double? = nil
    var weightTo: Double? = nil
    var weightFirst: Double? = nil
    var measures: [Measure] = []
    var measuredDay: String? = nil
    var workoutsDone = 0
    var workoutsPlanned = 0
    var daysLogged = 0
    var avgKcal = 0.0
    var avgProtein = 0.0
    var kcalTarget: Double? = nil
    var proteinTarget: Double? = nil
    var avgWater = 0.0
    var waterDays = 0
    var waterTarget: Double? = nil
    var lifts: [Lift] = []
}

// MARK: - Building

extension WeeklyReport {
    /// The 7 days ending today (offset 0), or the weeks before it (offset -1, -2, …).
    static func make(_ store: Store, weekOffset: Int, now: Date = Date()) -> WeeklyReport {
        var r = WeeklyReport()
        let endDate = Fmt.addDays(now, 7 * min(weekOffset, 0))
        let dates: [Date] = (0..<7).map { Fmt.addDays(endDate, $0 - 6) }
        let keys: [String] = dates.map { Fmt.dayKey($0) }
        let startKey = keys.first ?? ""
        let endKey = keys.last ?? ""
        r.start = dates.first ?? endDate
        r.end = endDate
        r.name = store.d.profile?.name.trimmingCharacters(in: .whitespaces) ?? ""
        r.goal = store.d.profile?.goal
        if let t = store.targets {
            r.kcalTarget = t.kcal
            r.proteinTarget = t.protein
            r.waterTarget = t.water
        }

        // Food: averages over the days she logged.
        var kcalByDay: [String: Double] = [:]
        var protein = 0.0
        for e in store.d.log where e.day >= startKey && e.day <= endKey {
            kcalByDay[e.day, default: 0] += e.kcal
            protein += e.p
        }
        r.daysLogged = kcalByDay.count
        if r.daysLogged > 0 {
            r.avgKcal = kcalByDay.values.reduce(0, +) / Double(r.daysLogged)
            r.avgProtein = protein / Double(r.daysLogged)
        }

        // Water: average over the days she logged water.
        var water = 0.0
        for k in keys {
            let ml = store.d.water[k] ?? 0
            if ml > 0 {
                r.waterDays += 1
                water += Double(ml)
            }
        }
        if r.waterDays > 0 { r.avgWater = water / Double(r.waterDays) }

        // Workouts: days with a finished workout, against the days planned in a week.
        let trainedDays = Set(store.d.sessions.filter { $0.day >= startKey && $0.day <= endKey }.map { $0.day })
        r.workoutsDone = trainedDays.count
        r.workoutsPlanned = store.plannedPerWeek

        for i in 0..<dates.count {
            r.days.append(Day(key: keys[i], weekday: Fmt.weekday(dates[i]), kcal: kcalByDay[keys[i]] ?? 0,
                              trained: trainedDays.contains(keys[i])))
        }

        r.addWeights(store.d.weights, startKey: startKey, endKey: endKey)
        r.addMeasures(store.d.measurements, endKey: endKey)
        r.lifts = bestLifts(store, keys: keys, startKey: startKey)
        return r
    }

    /// First and last weigh-in of the week; with one weigh-in, the one before the week is the start.
    private mutating func addWeights(_ all: [WeightEntry], startKey: String, endKey: String) {
        let weights = all.sorted { $0.day < $1.day }
        let inWeek = weights.filter { $0.day >= startKey && $0.day <= endKey }
        guard let last = inWeek.last else { return }
        weightTo = last.kg
        if inWeek.count >= 2, let first = inWeek.first {
            weightFrom = first.kg
        } else if let before = weights.last(where: { $0.day < startKey }) {
            weightFrom = before.kg
        }
        if let firstEver = weights.first, firstEver.day < last.day {
            weightFirst = firstEver.kg
        }
    }

    /// The latest measurements up to the end of the week, against her first ones.
    private mutating func addMeasures(_ all: [BodyMeasurement], endKey: String) {
        let ms = all.filter { $0.day <= endKey }.sorted { $0.day < $1.day }
        guard !ms.isEmpty else { return }
        let gaining = goal == .gain
        let fields: [(String, KeyPath<BodyMeasurement, Double?>, Bool)] = [
            ("الخصر", \BodyMeasurement.waist, false),
            ("الأرداف", \BodyMeasurement.hips, gaining),
            ("الفخذ", \BodyMeasurement.thigh, gaining),
            ("الذراع", \BodyMeasurement.arm, gaining),
        ]
        var out: [Measure] = []
        for f in fields {
            let values: [Double] = ms.compactMap { $0[keyPath: f.1] }
            guard let latest = values.last else { continue }
            out.append(Measure(title: f.0, first: values.first, latest: latest, upIsGood: f.2))
        }
        measures = out
        measuredDay = ms.last?.day
    }

    private struct Best {
        var weight: Double
        var reps: Double
    }

    /// The heaviest finished set of each exercise this week, top 5.
    private static func bestLifts(_ store: Store, keys: [String], startKey: String) -> [Lift] {
        var best: [String: Best] = [:]
        for k in keys {
            guard let byExercise = store.d.setLogs[k] else { continue }
            for (exerciseId, sets) in byExercise {
                for s in sets where s.done {
                    let w = Fmt.parse(s.weight) ?? 0
                    guard w > 0 else { continue }
                    let reps = Fmt.parse(s.reps) ?? 0
                    if let b = best[exerciseId], b.weight > w || (b.weight == w && b.reps >= reps) { continue }
                    best[exerciseId] = Best(weight: w, reps: reps)
                }
            }
        }
        guard !best.isEmpty else { return [] }

        var before: [String: Double] = [:]
        for (k, byExercise) in store.d.setLogs where k < startKey {
            for (exerciseId, sets) in byExercise where best[exerciseId] != nil {
                for s in sets where s.done {
                    let w = Fmt.parse(s.weight) ?? 0
                    if w > (before[exerciseId] ?? 0) { before[exerciseId] = w }
                }
            }
        }

        var names: [String: String] = [:]
        for ex in store.library { names[ex.id] = ex.name }
        for w in store.d.workouts {
            for ex in w.exercises where !ex.name.isEmpty { names[ex.id] = ex.name }
        }

        var lifts: [Lift] = []
        for (exerciseId, b) in best {
            let wasLess: Bool = before[exerciseId].map { $0 > 0 && $0 < b.weight } ?? false
            lifts.append(Lift(exerciseId: exerciseId, name: names[exerciseId] ?? exerciseId,
                              weight: b.weight, reps: b.reps, record: wasLess))
        }
        lifts.sort { a, b in a.weight != b.weight ? a.weight > b.weight : a.name < b.name }
        return Array(lifts.prefix(5))
    }
}

// MARK: - Reading

extension WeeklyReport {
    var weightChange: Double? {
        guard let a = weightFrom, let b = weightTo else { return nil }
        return b - a
    }

    var sinceStart: Double? {
        guard let a = weightFirst, let b = weightTo else { return nil }
        return b - a
    }

    var hasData: Bool {
        daysLogged > 0 || workoutsDone > 0 || weightTo != nil || waterDays > 0 || !lifts.isEmpty
    }

    /// "7 – 13 ديسمبر" or "29 نوفمبر – 5 ديسمبر".
    var rangeText: String {
        let c = Fmt.calendar
        let a = c.dateComponents([.day, .month], from: start)
        let b = c.dateComponents([.day, .month], from: end)
        if a.month == b.month {
            return Fmt.int(a.day ?? 1) + " – " + Fmt.shortDate(end)
        }
        return Fmt.shortDate(start) + " – " + Fmt.shortDate(end)
    }

    /// True when a weight change goes the way her goal wants. nil when it is too small to tell.
    func weightGood(_ change: Double) -> Bool? {
        if abs(change) < 0.05 { return (goal ?? .maintain) == .maintain ? true : nil }
        switch goal ?? .maintain {
        case .gain: return change > 0
        case .lose, .loseSlow: return change < 0
        case .maintain: return abs(change) <= 0.5
        }
    }

    var kcalOnTrack: Bool? {
        guard daysLogged > 0, let t = kcalTarget, t > 0 else { return nil }
        let ratio = avgKcal / t
        switch goal ?? .maintain {
        case .gain: return ratio >= 0.9
        case .lose, .loseSlow: return ratio <= 1.05
        case .maintain: return abs(ratio - 1) <= 0.1
        }
    }

    var proteinOnTrack: Bool? {
        guard daysLogged > 0, let t = proteinTarget, t > 0 else { return nil }
        return avgProtein >= t * 0.9
    }

    var waterOnTrack: Bool? {
        guard waterDays > 0, let t = waterTarget, t > 0 else { return nil }
        return avgWater >= t * 0.85
    }

    var workoutsOnTrack: Bool? {
        workoutsPlanned > 0 ? workoutsDone >= workoutsPlanned : nil
    }

    static func kgText(_ change: Double) -> String {
        if abs(change) < 0.05 { return "ثابت" }
        return (change > 0 ? "زاد " : "نقص ") + Fmt.n(abs(change), digits: 1) + " كغ"
    }

    static func workoutsText(_ n: Int) -> String {
        switch n {
        case 0: return "لا تمارين"
        case 1: return "تمرين واحد"
        case 2: return "تمرينان"
        case 3...10: return Fmt.int(n) + " تمارين"
        default: return Fmt.int(n) + " تمرينًا"
        }
    }

    static func daysText(_ n: Int) -> String {
        switch n {
        case 1: return "يومًا واحدًا"
        case 2: return "يومين"
        case 3...10: return Fmt.int(n) + " أيام"
        default: return Fmt.int(n) + " يومًا"
        }
    }

    var workoutsLine: String {
        Self.workoutsText(workoutsDone) + (workoutsPlanned > 0 ? " من " + Fmt.int(workoutsPlanned) : "")
    }

    var proteinLine: String? {
        guard daysLogged > 0, let t = proteinTarget, t > 0 else { return nil }
        if avgProtein >= t { return "البروتين فوق الهدف" }
        if avgProtein >= t * 0.9 { return "البروتين قريب من الهدف" }
        return "البروتين أقل من الهدف"
    }

    /// One line in Arabic: «أسبوع ممتاز: 4 تمارين من 4 والبروتين فوق الهدف».
    var summary: String {
        guard hasData else { return "لا توجد تسجيلات في هذا الأسبوع" }
        var weightCheck: Bool? = nil
        if let c = weightChange { weightCheck = weightGood(c) }
        let logged: Bool = daysLogged >= 5
        let checks: [Bool?] = [workoutsOnTrack, proteinOnTrack, kcalOnTrack, waterOnTrack, weightCheck, logged]
        let known: [Bool] = checks.compactMap { $0 }
        let good = known.filter { $0 }.count
        let ratio = known.isEmpty ? 0 : Double(good) / Double(known.count)
        let opening: String
        if ratio >= 0.8 {
            opening = "أسبوع ممتاز"
        } else if ratio >= 0.5 {
            opening = "أسبوع جيد"
        } else {
            opening = "أسبوع يحتاج إلى مزيد من الجهد"
        }
        var parts: [String] = []
        if workoutsPlanned > 0 || workoutsDone > 0 { parts.append(workoutsLine) }
        if let p = proteinLine { parts.append(p) }
        if parts.count < 2, let c = weightChange { parts.append("الوزن " + Self.kgText(c)) }
        if parts.isEmpty { return opening }
        return opening + ": " + parts.joined(separator: " و")
    }

    /// The report as text, for WhatsApp.
    var shareText: String {
        var lines: [String] = []
        lines.append("تقريري الأسبوعي من رشاقة" + (name.isEmpty ? "" : " · " + name))
        lines.append(rangeText + " " + Fmt.int(Fmt.calendar.component(.year, from: end)))
        lines.append(summary)
        lines.append("")
        if let to = weightTo {
            var s = "الوزن: " + Fmt.n(to, digits: 1) + " كغ"
            if let from = weightFrom, let c = weightChange {
                s += " (من " + Fmt.n(from, digits: 1) + "، " + Self.kgText(c) + ")"
            }
            if let all = sinceStart { s += " · من البداية " + Self.kgText(all) }
            lines.append(s)
        }
        lines.append("التمارين: " + workoutsLine)
        if daysLogged > 0 {
            var s = "الأكل: سجّلتُ " + Self.daysText(daysLogged) + " من 7 · متوسط " + Fmt.n(avgKcal) + " سعرة"
            if let t = kcalTarget { s += " من " + Fmt.n(t) }
            s += " · بروتين " + Fmt.n(avgProtein) + " غ"
            if let t = proteinTarget { s += " من " + Fmt.n(t) }
            lines.append(s)
        } else {
            lines.append("الأكل: لم أسجّل شيئًا هذا الأسبوع")
        }
        if waterDays > 0 {
            var s = "الماء: متوسط " + Fmt.n(avgWater / 1000, digits: 1) + " لتر"
            if let t = waterTarget { s += " من " + Fmt.n(t / 1000, digits: 1) }
            lines.append(s)
        }
        if !measures.isEmpty {
            let parts: [String] = measures.map { (m: Measure) -> String in
                var s = m.title + " " + Fmt.n(m.latest ?? 0, digits: 1)
                if let c = m.change, abs(c) >= 0.1 {
                    s += " (" + (c > 0 ? "زاد " : "نقص ") + Fmt.n(abs(c), digits: 1) + ")"
                }
                return s
            }
            lines.append("القياسات بالسم مقارنةً بأول قياس: " + parts.joined(separator: " · "))
        }
        if !lifts.isEmpty {
            let parts: [String] = lifts.map { (l: Lift) -> String in
                let mark = l.record ? " (رقم جديد)" : ""
                return l.name + " " + l.text + mark
            }
            lines.append("أفضل الأوزان: " + parts.joined(separator: "، "))
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Demo

/// A full week for the report screenshot (`-screen report`). Her real goal is a lean gain,
/// so the demo shows that: weight going up, waist steady, hips up.
enum WeeklyReportDemo {
    static func fill(_ d: inout AppData) {
        let now = Date()
        var p = d.profile ?? Profile()
        p.age = 28
        p.height = 162
        p.weight = 55
        p.goalWeight = 62
        p.activity = .moderate
        p.goal = .gain
        d.profile = p
        d.planKind = "gain"
        d.plan = Store.defaultPlan("gain", for: p)

        let kgs: [Double] = [53.2, 53.5, 53.7, 54.0, 54.2, 54.5, 54.7, 55.0]
        d.weights = []
        for (i, kg) in kgs.enumerated() {
            d.weights.append(WeightEntry(day: Fmt.dayKey(Fmt.addDays(now, -7 * (kgs.count - 1 - i))), kg: kg))
        }

        // The plan's meals on the five days before today (one afternoon snack skipped).
        if !d.plan.isEmpty {
            for back in 1...5 {
                let key = Fmt.dayKey(Fmt.addDays(now, -back))
                let day = d.plan[back % d.plan.count]
                for meal in day.meals {
                    if back == 3 && meal.kind == .snack { continue }
                    for it in meal.items {
                        guard let food = FoodDB.shared.byId[it.food] else { continue }
                        let m = food.macros(grams: it.grams)
                        d.log.append(LogEntry(day: key, meal: meal.kind, foodId: food.id, name: food.name,
                                              grams: it.grams, amount: Store.amountLabel(food, it.grams),
                                              kcal: m.kcal, p: m.p, c: m.c, f: m.f, source: meal.id))
                    }
                }
            }
        }
        let water = [2250, 1750, 2000, 2500, 1500, 2000]
        for (i, ml) in water.enumerated() {
            d.water[Fmt.dayKey(Fmt.addDays(now, -(i + 1)))] = ml
        }

        // Every workout of the week done, with her sets.
        let sets: [String: (String, String)] = [
            "hip-thrust": ("50", "10"), "goblet-squat": ("14", "12"), "bulgarian-split-squat": ("8", "10"),
            "leg-press": ("70", "12"), "romanian-deadlift": ("30", "10"), "cable-kickback": ("10", "12"),
            "lying-leg-curl": ("20", "12"), "hip-abduction": ("35", "15"), "lat-pulldown": ("30", "10"),
            "dumbbell-shoulder-press": ("6", "10"), "seated-cable-row": ("27.5", "10"),
            "single-arm-row": ("10", "10"), "machine-chest-press": ("20", "10"),
        ]
        for back in 0...6 {
            let date = Fmt.addDays(now, -back)
            let key = Fmt.dayKey(date)
            guard let id = d.schedule[String(Fmt.weekday(date))], !id.isEmpty,
                  let w = d.workouts.first(where: { $0.id == id }) else { continue }
            if !d.sessions.contains(where: { $0.day == key && $0.workoutId == id }) {
                d.sessions.append(WorkoutSession(day: key, workoutId: id, title: w.title))
            }
            for ex in w.exercises {
                guard d.setLogs[key]?[ex.id] == nil, let s = sets[ex.id] else { continue }
                d.setLogs[key, default: [:]][ex.id] =
                    Array(repeating: SetLog(weight: s.0, reps: s.1, done: true), count: max(ex.sets, 1))
            }
        }
        d.sessions.sort { $0.day < $1.day }
    }
}
