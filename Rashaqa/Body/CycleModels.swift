import Foundation

// MARK: - Saved data

/// One period: its first day and, once she marks it, its last day ("2026-12-03").
struct CyclePeriod: Codable, Identifiable, Hashable {
    var id = UUID()
    var start: String
    var end: String? = nil

    init(start: String, end: String? = nil) {
        self.start = start
        self.end = end
    }

    enum CodingKeys: String, CodingKey { case id, start, end }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        start = (try? c.decodeIfPresent(String.self, forKey: .start)) ?? ""
        end = try? c.decodeIfPresent(String.self, forKey: .end)
    }
}

/// The menstrual cycle log, kept in `AppData.cycle`. Only shown when the profile is female.
/// It stays on the phone (and in her own backups); the coach share file leaves it out.
struct CycleLog: Codable, Equatable {
    /// Oldest first.
    var periods: [CyclePeriod] = []
    /// Average cycle length in days (first day to first day). Updated from her logged periods.
    var cycleLength = 28
    /// Average period length in days.
    var periodLength = 5
    /// day → `CycleSymptom` raw values.
    var symptoms: [String: [String]] = [:]
    /// day → a short note.
    var notes: [String: String] = [:]

    init() {}

    enum CodingKeys: String, CodingKey { case periods, cycleLength, periodLength, symptoms, notes }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        periods = (try? c.decodeIfPresent([CyclePeriod].self, forKey: .periods)) ?? []
        cycleLength = (try? c.decodeIfPresent(Int.self, forKey: .cycleLength)) ?? 28
        periodLength = (try? c.decodeIfPresent(Int.self, forKey: .periodLength)) ?? 5
        symptoms = (try? c.decodeIfPresent([String: [String]].self, forKey: .symptoms)) ?? [:]
        notes = (try? c.decodeIfPresent([String: String].self, forKey: .notes)) ?? [:]
    }
}

enum CycleSymptom: String, CaseIterable, Identifiable {
    case cramps, bloating, headache, appetite, fatigue

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cramps: return "تقلصات"
        case .bloating: return "انتفاخ"
        case .headache: return "صداع"
        case .appetite: return "شهية عالية"
        case .fatigue: return "تعب"
        }
    }

    var icon: String {
        switch self {
        case .cramps: return "bolt.heart"
        case .bloating: return "drop.circle"
        case .headache: return "brain.head.profile"
        case .appetite: return "fork.knife"
        case .fatigue: return "battery.25"
        }
    }
}

// MARK: - Phases

enum CyclePhase {
    case period, follicular, ovulation, luteal, premenstrual, late

    var title: String {
        switch self {
        case .period: return "أيام الدورة"
        case .follicular: return "المرحلة الجُريبية"
        case .ovulation: return "الإباضة (تقديرية)"
        case .luteal: return "المرحلة الأصفرية"
        case .premenstrual: return "ما قبل الدورة"
        case .late: return "الدورة متأخرة"
        }
    }

    var icon: String {
        switch self {
        case .period: return "drop.fill"
        case .follicular: return "leaf.fill"
        case .ovulation: return "circle.hexagongrid.fill"
        case .luteal: return "moon.fill"
        case .premenstrual: return "cloud.drizzle.fill"
        case .late: return "clock.badge.exclamationmark"
        }
    }

    /// A short tip, consistent with the guide («الدورة الشهرية» in أساسيات مشتركة).
    var tip: String {
        switch self {
        case .period:
            return "خفّفي الأوزان إن شعرتِ بالتعب، واهتمي بالحديد والماء. ارتفاع الميزان هذه الأيام ماء غالبًا وليس دهونًا."
        case .follicular:
            return "الطاقة أعلى عند كثير من النساء في هذه الأيام، ووقت مناسب لمحاولة رفع الأوزان."
        case .ovulation:
            return "تقدير حسابي فقط، وليس وسيلة لمنع الحمل أو لتحديد أيام الخصوبة."
        case .luteal:
            return "قد تزيد الشهية قليلًا. خطّطي لوجبات خفيفة غنية بالبروتين والألياف بدل المنع التام."
        case .premenstrual:
            return "قد يرتفع الوزن بين نصف كيلوغرام و2 كيلوغرام بسبب احتباس الماء، ثم ينزل بعد الدورة. هذا ليس دهونًا."
        case .late:
            return "التأخر البسيط شائع مع التوتر وقلة النوم والسفر. إذا تكرر عدم الانتظام أو انقطعت الدورة، فراجعي الطبيبة."
        }
    }
}

/// Where she is in her cycle today.
struct CycleInfo {
    /// Day of the cycle, 1 = the first day of the last period.
    var day: Int
    var phase: CyclePhase
    /// The predicted first day of the next period.
    var nextStart: Date
    /// Days until then; 0 = today, negative = late by that many days.
    var daysUntil: Int
    var length: Int
    var periodLength: Int
    /// The open (not yet ended) period, if she is in one.
    var openPeriod: CyclePeriod?

    var isLate: Bool { daysUntil < 0 }
}

// MARK: - Calculations

enum CycleMath {
    /// Whole days from `a` to `b` (both day keys or dates at noon).
    static func days(_ a: Date, _ b: Date) -> Int {
        let s = Fmt.calendar.startOfDay(for: a)
        let e = Fmt.calendar.startOfDay(for: b)
        return Fmt.calendar.dateComponents([.day], from: s, to: e).day ?? 0
    }

    static func days(_ a: String, _ b: String) -> Int? {
        guard let x = Fmt.date(a), let y = Fmt.date(b) else { return nil }
        return days(x, y)
    }

    /// "بعد يوم واحد", "بعد يومين", "بعد 5 أيام", "بعد 16 يومًا".
    static func after(_ n: Int) -> String {
        switch n {
        case ...0: return "اليوم"
        case 1: return "بعد يوم واحد"
        case 2: return "بعد يومين"
        case 3...10: return "بعد " + String(n) + " أيام"
        default: return "بعد " + String(n) + " يومًا"
        }
    }

    /// "يوم واحد", "يومان", "5 أيام", "12 يومًا" (a count on its own).
    static func count(_ n: Int) -> String {
        switch n {
        case 1: return "يوم واحد"
        case 2: return "يومان"
        case 3...10: return String(n) + " أيام"
        default: return String(n) + " يومًا"
        }
    }
}

extension CycleLog {
    var sortedPeriods: [CyclePeriod] {
        periods.filter { Fmt.date($0.start) != nil }.sorted { $0.start < $1.start }
    }

    /// The average of the last six gaps between period starts, when there are any normal ones.
    var averageInterval: Double? {
        let starts: [String] = sortedPeriods.map { $0.start }
        guard starts.count >= 2 else { return nil }
        var gaps: [Int] = []
        for i in 1..<starts.count {
            if let g = CycleMath.days(starts[i - 1], starts[i]), g >= 18, g <= 60 { gaps.append(g) }
        }
        let recent = Array(gaps.suffix(6))
        guard !recent.isEmpty else { return nil }
        return Double(recent.reduce(0, +)) / Double(recent.count)
    }

    /// The average length of the periods she marked as ended.
    var averagePeriod: Double? {
        let lengths: [Int] = sortedPeriods.compactMap { p in
            guard let e = p.end, let n = CycleMath.days(p.start, e) else { return nil }
            return n >= 0 && n <= 14 ? n + 1 : nil
        }
        let recent = Array(lengths.suffix(6))
        guard !recent.isEmpty else { return nil }
        return Double(recent.reduce(0, +)) / Double(recent.count)
    }

    var safeCycleLength: Int { min(max(cycleLength, 18), 60) }
    var safePeriodLength: Int { min(max(periodLength, 1), 12) }

    /// The last day of a period: the one she marked, or the usual length after its start.
    func lastDay(of p: CyclePeriod) -> String {
        if let e = p.end, e >= p.start { return e }
        guard let s = Fmt.date(p.start) else { return p.start }
        return Fmt.dayKey(Fmt.addDays(s, safePeriodLength - 1))
    }

    func info(today: Date = Date()) -> CycleInfo? {
        let todayKey = Fmt.dayKey(today)
        guard let last = sortedPeriods.last(where: { $0.start <= todayKey }),
              let start = Fmt.date(last.start) else { return nil }
        let length = safeCycleLength
        let day = CycleMath.days(start, today) + 1
        let next = Fmt.addDays(start, length)
        let until = CycleMath.days(today, next)
        let current: CyclePeriod? = (last.end == nil && day <= 12) ? last : nil

        let inPeriod: Bool
        if let e = last.end { inPeriod = todayKey <= e } else { inPeriod = day <= safePeriodLength }
        let ovulation = max(length - 14, 8)

        let phase: CyclePhase
        if until < 0 {
            phase = .late
        } else if inPeriod {
            phase = .period
        } else if until <= 5 {
            phase = .premenstrual
        } else if day >= ovulation - 2 && day <= ovulation + 1 {
            phase = .ovulation
        } else if day < ovulation - 2 {
            phase = .follicular
        } else {
            phase = .luteal
        }
        return CycleInfo(day: day, phase: phase, nextStart: next, daysUntil: until, length: length,
                         periodLength: safePeriodLength, openPeriod: current)
    }

    /// True for a day in the ~5 days before a period or during it, when the scale often shows
    /// water. Uses the logged periods, and the predicted next one for days up to today.
    func isWaterDay(_ key: String, today: Date = Date()) -> Bool {
        let todayKey = Fmt.dayKey(today)
        guard key <= todayKey, Fmt.date(key) != nil else { return false }
        for p in sortedPeriods {
            guard let s = Fmt.date(p.start) else { continue }
            let from = Fmt.dayKey(Fmt.addDays(s, -5))
            if key >= from && key <= lastDay(of: p) { return true }
        }
        if let i = info(today: today) {
            let from = Fmt.dayKey(Fmt.addDays(i.nextStart, -5))
            let to = Fmt.dayKey(Fmt.addDays(i.nextStart, i.periodLength - 1))
            if key >= from && key <= to { return true }
        }
        return false
    }

    /// What a day of the calendar strip shows.
    enum Mark { case period, predicted, premenstrual, ovulation, none }

    func mark(_ date: Date, today: Date = Date()) -> Mark {
        let key = Fmt.dayKey(date)
        for p in sortedPeriods where key >= p.start && key <= lastDay(of: p) {
            // an open period shows only up to today; later days are a prediction
            if p.end == nil && key > Fmt.dayKey(today) { return .predicted }
            return .period
        }
        guard let i = info(today: today) else { return .none }
        let todayKey = Fmt.dayKey(today)
        let nextKey = Fmt.dayKey(i.nextStart)
        let nextEnd = Fmt.dayKey(Fmt.addDays(i.nextStart, i.periodLength - 1))
        if key > todayKey && key >= nextKey && key <= nextEnd { return .predicted }
        // the cycle after the next one, for a strip that reaches past it
        let second = Fmt.addDays(i.nextStart, i.length)
        if key > todayKey && key >= Fmt.dayKey(second)
            && key <= Fmt.dayKey(Fmt.addDays(second, i.periodLength - 1)) { return .predicted }
        let pre = Fmt.dayKey(Fmt.addDays(i.nextStart, -5))
        if key >= pre && key < nextKey && key >= todayKey { return .premenstrual }
        let ovulationDay = Fmt.addDays(i.nextStart, -14)
        let d = CycleMath.days(ovulationDay, date)
        if d >= -2 && d <= 1 && key >= todayKey { return .ovulation }
        return .none
    }
}

// MARK: - Store

extension Store {
    /// The cycle features show only for a female profile.
    var showsCycle: Bool {
        guard let p = d.profile else { return false }
        return p.sex != .male
    }

    func cycleInfo(today: Date = Date()) -> CycleInfo? {
        showsCycle ? d.cycle.info(today: today) : nil
    }

    /// True when this weigh-in day is in the ~5 days before her period or during it.
    func isCycleWaterDay(_ day: String) -> Bool {
        showsCycle && d.cycle.isWaterDay(day)
    }

    /// True when her latest weigh-ins (this week's) sit in the water days of her cycle,
    /// so a weight rise should not lower her calories (Progress/CheckInStore.swift).
    func cycleHoldsCheckIn(today: Date = Date()) -> Bool {
        guard showsCycle, !d.cycle.periods.isEmpty else { return false }
        let todayKey = Fmt.dayKey(today)
        let from = Fmt.dayKey(Fmt.addDays(today, -6))
        let recent: [WeightEntry] = d.weights.filter { $0.day >= from && $0.day <= todayKey }.sorted { $0.day < $1.day }
        guard let latest = recent.last else { return false }
        if d.cycle.isWaterDay(latest.day, today: today) { return true }
        let inWindow = recent.filter { d.cycle.isWaterDay($0.day, today: today) }.count
        return inWindow * 2 >= recent.count
    }

    func startPeriod(on day: String) {
        guard Fmt.date(day) != nil else { return }
        var c = d.cycle
        // a day inside a logged period is not a new one
        if c.periods.contains(where: { day >= $0.start && day <= c.lastDay(of: $0) }) { return }
        // the period that starts within the next few days moves to this earlier day
        if let i = c.periods.firstIndex(where: { p in
            guard let gap = CycleMath.days(day, p.start) else { return false }
            return gap > 0 && gap <= 7
        }) {
            c.periods[i].start = day
        } else {
            c.periods.append(CyclePeriod(start: day))
        }
        c.periods.sort { $0.start < $1.start }
        CycleLog.relearn(&c)
        d.cycle = c
    }

    /// Marks the last day of the period that holds (or started just before) `day`.
    func endPeriod(on day: String) {
        var c = d.cycle
        guard let i = c.periods.lastIndex(where: { p in
            guard let n = CycleMath.days(p.start, day) else { return false }
            return n >= 0 && n <= 14
        }) else { return }
        c.periods[i].end = day
        CycleLog.relearn(&c)
        d.cycle = c
    }

    func deletePeriod(_ id: UUID) {
        var c = d.cycle
        c.periods.removeAll { $0.id == id }
        CycleLog.relearn(&c)
        d.cycle = c
    }

    func cycleSymptoms(_ day: String) -> Set<String> { Set(d.cycle.symptoms[day] ?? []) }

    func toggleSymptom(_ s: CycleSymptom, day: String) {
        var list = d.cycle.symptoms[day] ?? []
        if list.contains(s.rawValue) { list.removeAll { $0 == s.rawValue } } else { list.append(s.rawValue) }
        d.cycle.symptoms[day] = list.isEmpty ? nil : list
    }
}

extension CycleLog {
    /// The averages follow her logged periods once there are any.
    static func relearn(_ c: inout CycleLog) {
        if let avg = c.averageInterval { c.cycleLength = min(max(Int(avg.rounded()), 21), 45) }
        if let avg = c.averagePeriod { c.periodLength = min(max(Int(avg.rounded()), 2), 10) }
    }
}
