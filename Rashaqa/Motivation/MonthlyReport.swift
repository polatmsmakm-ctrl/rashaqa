import Foundation

/// One calendar month of her data on one page: weight, measurements, photos, training, logging
/// and the badges of the month.
struct MonthlyReport {
    struct Badge: Identifiable {
        let id: String
        let title: String
        let icon: String
        let date: Date
    }

    var year = 2026
    var month = 1
    var start = Date()
    var end = Date()
    /// Days of the month counted so far (all of them for a past month).
    var days = 30
    var name = ""
    var goal: Goal? = nil

    var weightFrom: Double? = nil
    var weightTo: Double? = nil
    var weighIns = 0
    var measures: [WeeklyReport.Measure] = []
    var photoBefore: ProgressPhoto? = nil
    var photoAfter: ProgressPhoto? = nil

    var workouts = 0
    var workoutsPlanned = 0
    var sets = 0
    var records = 0
    var fullWeeks = 0

    var loggedDays = 0
    var bestStreak = 0
    var avgKcal = 0.0
    var avgProtein = 0.0
    var kcalTarget: Double? = nil
    var proteinTarget: Double? = nil
    var waterGoalDays = 0
    var badges: [Badge] = []

    var weightChange: Double? {
        guard let a = weightFrom, let b = weightTo else { return nil }
        return b - a
    }

    var title: String {
        let m = Fmt.months.indices.contains(month - 1) ? Fmt.months[month - 1] : ""
        return m + " " + Fmt.int(year)
    }

    var hasData: Bool {
        loggedDays > 0 || workouts > 0 || weightTo != nil || !measures.isEmpty || photoAfter != nil
    }
}

// MARK: - Building

extension MonthlyReport {
    /// This month (offset 0) or the months before it (−1, −2, …).
    static func make(_ store: Store, monthOffset: Int, now: Date = Date()) -> MonthlyReport {
        var r = MonthlyReport()
        let cal = Fmt.calendar
        let nowParts = cal.dateComponents([.year, .month], from: now)
        let thisMonth = cal.date(from: DateComponents(year: nowParts.year, month: nowParts.month, day: 1, hour: 12)) ?? now
        let first = cal.date(byAdding: .month, value: min(monthOffset, 0), to: thisMonth) ?? thisMonth
        let parts = cal.dateComponents([.year, .month], from: first)
        r.year = parts.year ?? 2026
        r.month = parts.month ?? 1
        let length = cal.range(of: .day, in: .month, for: first)?.count ?? 30
        let lastDay = Fmt.addDays(first, length - 1)
        let todayKey = Fmt.dayKey(now)
        let startKey = Fmt.dayKey(first)
        var endKey = Fmt.dayKey(lastDay)
        if endKey > todayKey { endKey = todayKey }
        r.start = first
        r.end = Fmt.date(endKey) ?? lastDay
        r.days = max(1, (ProgressPhotoDates.between(startKey, endKey) ?? 0) + 1)
        r.name = store.d.profile?.name.trimmingCharacters(in: .whitespaces) ?? ""
        r.goal = store.d.profile?.goal
        func inMonth(_ day: String) -> Bool { day >= startKey && day <= endKey }

        r.addWeights(store.d.weights, startKey: startKey, inMonth: inMonth)
        r.addMeasures(store.d.measurements, startKey: startKey, inMonth: inMonth)
        r.addPhotos(store, startKey: startKey, inMonth: inMonth)

        // training
        let sessions = store.d.sessions.filter { inMonth($0.day) }
        r.workouts = sessions.count
        r.workoutsPlanned = Int((Double(store.plannedPerWeek) * Double(r.days) / 7).rounded())
        for (day, byExercise) in store.d.setLogs where inMonth(day) {
            for (_, sets) in byExercise {
                r.sets += sets.filter { $0.done }.count
            }
        }
        r.records = AwardStats.recordDays(store.d.setLogs).filter { inMonth($0) }.count
        let stats = AwardStats.make(store, now: now)
        r.fullWeeks = stats.fullWeeks.days.filter { inMonth($0) }.count

        // food and water
        var kcal: [String: Double] = [:]
        var protein = 0.0
        for e in store.d.log where inMonth(e.day) {
            kcal[e.day, default: 0] += e.kcal
            protein += e.p
        }
        r.loggedDays = kcal.count
        if r.loggedDays > 0 {
            r.avgKcal = kcal.values.reduce(0, +) / Double(r.loggedDays)
            r.avgProtein = protein / Double(r.loggedDays)
        }
        r.bestStreak = AwardTrack.runs(kcal.keys.sorted().map { AwardTrack.Step(key: $0, day: $0) },
                                       stride: 1, alive: []).best
        if let t = store.targets {
            r.kcalTarget = t.kcal
            r.proteinTarget = t.protein
            let need = Int(t.water)
            r.waterGoalDays = store.d.water.filter { inMonth($0.key) && $0.value >= need }.count
        }

        // badges unlocked this month
        let names = AwardsEngine.names(store, stats: stats)
        var badges: [Badge] = []
        for (id, date) in store.d.awards.unlocked {
            let key = Fmt.dayKey(date)
            guard inMonth(key), let n = names[id] else { continue }
            badges.append(Badge(id: id, title: n.title, icon: n.icon, date: date))
        }
        r.badges = badges.sorted { $0.date < $1.date }
        return r
    }

    /// The last weigh-in of the month against the last one before it (or the month's first).
    private mutating func addWeights(_ all: [WeightEntry], startKey: String, inMonth: (String) -> Bool) {
        let weights = all.sorted { $0.day < $1.day }
        let month = weights.filter { inMonth($0.day) }
        weighIns = month.count
        guard let last = month.last else { return }
        weightTo = last.kg
        if let before = weights.last(where: { $0.day < startKey }) {
            weightFrom = before.kg
        } else if month.count >= 2, let firstOne = month.first {
            weightFrom = firstOne.kg
        }
    }

    private mutating func addMeasures(_ all: [BodyMeasurement], startKey: String, inMonth: (String) -> Bool) {
        let ms = all.sorted { $0.day < $1.day }
        let gaining = goal == .gain
        var out: [WeeklyReport.Measure] = []
        for f in MeasureField.allCases {
            let month: [Double] = ms.filter { inMonth($0.day) }.compactMap { f.value($0) }
            guard let latest = month.last else { continue }
            let before: Double? = ms.filter { $0.day < startKey }.compactMap { f.value($0) }.last
            let from: Double? = before ?? (month.count >= 2 ? month.first : nil)
            out.append(WeeklyReport.Measure(title: f.title, first: from, latest: latest,
                                            upIsGood: f == .waist ? false : gaining))
        }
        measures = out
    }

    /// The first and the last photo of one pose this month; with one day this month, the last
    /// photo before the month is the "before".
    private mutating func addPhotos(_ store: Store, startKey: String, inMonth: (String) -> Bool) {
        for pose in ProgressPose.allCases {
            let days = store.poseDays(pose)
            let month = days.filter { inMonth($0) }
            guard let last = month.last else { continue }
            var firstDay: String? = month.count >= 2 ? month.first : nil
            if firstDay == nil { firstDay = days.last(where: { $0 < startKey }) }
            guard let a = firstDay, let before = store.photo(pose, on: a), let after = store.photo(pose, on: last) else { continue }
            photoBefore = before
            photoAfter = after
            return
        }
    }
}

// MARK: - Reading

extension MonthlyReport {
    /// One line: «شهر ممتاز: 14 تمرينًا و26 يوم تسجيل».
    var summary: String {
        guard hasData else { return "لا توجد تسجيلات في هذا الشهر" }
        let logRatio = Double(loggedDays) / Double(max(days, 1))
        let trainRatio = workoutsPlanned > 0 ? Double(workouts) / Double(workoutsPlanned) : logRatio
        let score = (logRatio + min(trainRatio, 1)) / 2
        let opening: String
        if score >= 0.8 {
            opening = "شهر ممتاز"
        } else if score >= 0.5 {
            opening = "شهر جيد"
        } else {
            opening = "كل بداية تحتاج إلى صبر"
        }
        var parts: [String] = []
        if workouts > 0 { parts.append(WeeklyReport.workoutsText(workouts)) }
        if loggedDays > 0 { parts.append(WeeklyReport.daysText(loggedDays) + " من التسجيل") }
        if !badges.isEmpty { parts.append(AwardText.badges(badges.count)) }
        if parts.isEmpty { return opening }
        return opening + ": " + parts.joined(separator: " و")
    }

    func weightGood(_ change: Double) -> Bool? {
        if abs(change) < 0.05 { return (goal ?? .maintain) == .maintain ? true : nil }
        switch goal ?? .maintain {
        case .gain: return change > 0
        case .lose, .loseSlow: return change < 0
        case .maintain: return abs(change) <= 0.8
        }
    }

    /// The report as text, for WhatsApp.
    var shareText: String {
        var lines: [String] = []
        lines.append("تقريري الشهري من رشاقة" + (name.isEmpty ? "" : " · " + name))
        lines.append(title)
        lines.append(summary)
        lines.append("")
        if let to = weightTo {
            var s = "الوزن: " + Fmt.n(to, digits: 1) + " كغ"
            if let c = weightChange { s += " (" + WeeklyReport.kgText(c) + " هذا الشهر)" }
            lines.append(s)
        }
        if !measures.isEmpty {
            let parts: [String] = measures.map { (m: WeeklyReport.Measure) -> String in
                var s = m.title + " " + Fmt.n(m.latest ?? 0, digits: 1)
                if let c = m.change, abs(c) >= 0.1 {
                    s += " (" + (c > 0 ? "زاد " : "نقص ") + Fmt.n(abs(c), digits: 1) + ")"
                }
                return s
            }
            lines.append("القياسات بالسم: " + parts.joined(separator: " · "))
        }
        var training = "التمارين: " + WeeklyReport.workoutsText(workouts)
        if sets > 0 { training += " · " + Fmt.int(sets) + " مجموعة" }
        if records > 0 { training += " · أرقام قياسية: " + Fmt.int(records) }
        lines.append(training)
        var food = "التسجيل: " + Fmt.int(loggedDays) + " من " + Fmt.int(days) + " يومًا"
        if loggedDays > 0 {
            food += " · متوسط " + Fmt.n(avgKcal) + " سعرة · بروتين " + Fmt.n(avgProtein) + " غ"
        }
        lines.append(food)
        if waterGoalDays > 0 { lines.append("أيام هدف الماء: " + Fmt.int(waterGoalDays)) }
        if !badges.isEmpty {
            lines.append("الأوسمة: " + badges.map { $0.title }.joined(separator: "، "))
        }
        return lines.joined(separator: "\n")
    }
}
