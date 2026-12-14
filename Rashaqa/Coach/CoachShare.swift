import Foundation

/// The read-only progress file she sends to her coach («مشاركة مع المدرّبة»): a JSON file with
/// the `.rashaqa-share` extension. Profile basics, weights, measurements, the last 4 weeks of
/// food totals, workouts and check-ins. Never the food log itself, photos, the cycle or sleep.
/// Every field is read leniently, so files from newer or older versions still open.
struct CoachShare: Codable, Identifiable, Hashable {
    static let format = "rashaqa-share"
    static let fileExtension = "rashaqa-share"

    struct Weight: Codable, Hashable {
        var day: String
        var kg: Double
    }

    struct Measure: Codable, Hashable {
        var day: String
        var waist: Double? = nil
        var hips: Double? = nil
        var thigh: Double? = nil
        var arm: Double? = nil
        var neck: Double? = nil
    }

    /// One day of food: totals only.
    struct Day: Codable, Hashable {
        var day: String
        var kcal: Double
        var p: Double
        var c: Double
        var f: Double
        var water: Int? = nil
    }

    struct Session: Codable, Hashable {
        var day: String
        var title: String
    }

    struct Check: Codable, Hashable {
        var day: String
        var rate: Double? = nil
        var avgWeight: Double? = nil
        var oldKcal: Double
        var newKcal: Double
        var applied: Bool
        var note: String
    }

    var format = CoachShare.format
    var version = 1
    /// Stays the same on every export from her phone, so the coach's copy is replaced, not doubled.
    var id: String
    /// ISO 8601.
    var exported: String
    var name: String
    var sex: String
    var age: Int
    var height: Double
    var goal: String
    var goalTitle: String
    var goalWeight: Double
    var kcalTarget: Double
    var proteinTarget: Double
    var plannedPerWeek: Int
    var weights: [Weight] = []
    var measurements: [Measure] = []
    var days: [Day] = []
    var sessions: [Session] = []
    var checkIns: [Check] = []
    var bodyFat: Double? = nil

    enum CodingKeys: String, CodingKey {
        case format, version, id, exported, name, sex, age, height, goal, goalTitle, goalWeight
        case kcalTarget, proteinTarget, plannedPerWeek, weights, measurements, days, sessions, checkIns, bodyFat
    }

    init(id: String, exported: String, name: String, sex: String, age: Int, height: Double, goal: String,
         goalTitle: String, goalWeight: Double, kcalTarget: Double, proteinTarget: Double, plannedPerWeek: Int) {
        self.id = id
        self.exported = exported
        self.name = name
        self.sex = sex
        self.age = age
        self.height = height
        self.goal = goal
        self.goalTitle = goalTitle
        self.goalWeight = goalWeight
        self.kcalTarget = kcalTarget
        self.proteinTarget = proteinTarget
        self.plannedPerWeek = plannedPerWeek
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = (try? c.decodeIfPresent(String.self, forKey: .format)) ?? ""
        guard format == CoachShare.format else { throw CoachShareError.notAShare }
        version = (try? c.decodeIfPresent(Int.self, forKey: .version)) ?? 1
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString
        exported = (try? c.decodeIfPresent(String.self, forKey: .exported)) ?? ""
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        sex = (try? c.decodeIfPresent(String.self, forKey: .sex)) ?? Sex.female.rawValue
        age = (try? c.decodeIfPresent(Int.self, forKey: .age)) ?? 0
        height = (try? c.decodeIfPresent(Double.self, forKey: .height)) ?? 0
        goal = (try? c.decodeIfPresent(String.self, forKey: .goal)) ?? ""
        goalTitle = (try? c.decodeIfPresent(String.self, forKey: .goalTitle)) ?? ""
        goalWeight = (try? c.decodeIfPresent(Double.self, forKey: .goalWeight)) ?? 0
        kcalTarget = (try? c.decodeIfPresent(Double.self, forKey: .kcalTarget)) ?? 0
        proteinTarget = (try? c.decodeIfPresent(Double.self, forKey: .proteinTarget)) ?? 0
        plannedPerWeek = (try? c.decodeIfPresent(Int.self, forKey: .plannedPerWeek)) ?? 0
        weights = (try? c.decodeIfPresent([Weight].self, forKey: .weights)) ?? []
        measurements = (try? c.decodeIfPresent([Measure].self, forKey: .measurements)) ?? []
        days = (try? c.decodeIfPresent([Day].self, forKey: .days)) ?? []
        sessions = (try? c.decodeIfPresent([Session].self, forKey: .sessions)) ?? []
        checkIns = (try? c.decodeIfPresent([Check].self, forKey: .checkIns)) ?? []
        bodyFat = try? c.decodeIfPresent(Double.self, forKey: .bodyFat)
    }
}

enum CoachShareError: Error {
    case notAShare
    case unreadable
    case noProfile

    var message: String {
        switch self {
        case .notAShare: return "هذا الملف ليس ملف مشاركة من رشاقة."
        case .unreadable: return "تعذّرت قراءة الملف."
        case .noProfile: return gw("أكملي بياناتكِ أولًا.", "أكمل بياناتك أولًا.")
        }
    }

    static func text(_ error: Error) -> String {
        if let e = error as? CoachShareError { return e.message }
        if error is DecodingError { return CoachShareError.notAShare.message }
        return CoachShareError.unreadable.message
    }
}

// MARK: - Reading a share

extension CoachShare {
    var isMale: Bool { sex == Sex.male.rawValue }
    var displayName: String {
        let n = name.trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? (isMale ? "متدرّب" : "متدرّبة") : n
    }

    var exportedDate: Date? {
        let f = ISO8601DateFormatter()
        return f.date(from: exported)
    }

    var sortedWeights: [Weight] { weights.sorted { $0.day < $1.day } }
    var latestWeight: Double? { sortedWeights.last?.kg }
    var firstWeight: Double? { sortedWeights.first?.kg }

    /// Days in the last 28 (before the export) with a real day of food logged.
    var loggedDays: Int {
        let threshold = max(400, kcalTarget * 0.35)
        return days.filter { $0.kcal >= threshold }.count
    }

    var avgKcal: Double? {
        let threshold = max(400, kcalTarget * 0.35)
        let logged = days.filter { $0.kcal >= threshold }
        guard !logged.isEmpty else { return nil }
        return logged.reduce(0) { $0 + $1.kcal } / Double(logged.count)
    }

    var avgProtein: Double? {
        let threshold = max(400, kcalTarget * 0.35)
        let logged = days.filter { $0.kcal >= threshold }
        guard !logged.isEmpty else { return nil }
        return logged.reduce(0) { $0 + $1.p } / Double(logged.count)
    }

    /// Workouts in the last 28 days.
    var recentSessions: Int {
        guard let end = exportedDate ?? Fmt.date(days.last?.day ?? "") else { return sessions.count }
        let from = Fmt.dayKey(Fmt.addDays(end, -27))
        return Set(sessions.filter { $0.day >= from }.map { $0.day }).count
    }

    /// Logged days and workouts against the plan, 0…1.
    var adherence: Double {
        let food = Double(loggedDays) / 28
        let planned = Double(max(plannedPerWeek, 1) * 4)
        let training = min(Double(recentSessions) / planned, 1)
        return min(max((food + training) / 2, 0), 1)
    }
}

// MARK: - Making a share

extension Store {
    static let shareIdKey = "coachShare.id"

    /// Her progress as a share file's content, regenerated on demand.
    func makeCoachShare(now: Date = Date()) throws -> CoachShare {
        guard let p = d.profile, let t = targets else { throw CoachShareError.noProfile }
        var id = UserDefaults.standard.string(forKey: Store.shareIdKey) ?? ""
        if id.isEmpty {
            id = UUID().uuidString
            if !demo { UserDefaults.standard.set(id, forKey: Store.shareIdKey) }
        }
        let iso = ISO8601DateFormatter()
        var s = CoachShare(id: id, exported: iso.string(from: now), name: p.name, sex: p.sex.rawValue, age: p.age,
                           height: p.height, goal: p.goal.rawValue, goalTitle: p.goal.title, goalWeight: p.goalWeight,
                           kcalTarget: t.kcal, proteinTarget: t.protein, plannedPerWeek: plannedPerWeek)
        s.weights = d.weights.map { CoachShare.Weight(day: $0.day, kg: $0.kg) }
        s.measurements = d.measurements.map { m in
            CoachShare.Measure(day: m.day, waist: m.waist, hips: m.hips, thigh: m.thigh, arm: m.arm, neck: m.neck)
        }
        var days: [CoachShare.Day] = []
        for back in (1...28).reversed() {
            let key = Fmt.dayKey(Fmt.addDays(now, -back + 1))
            let m = totals(key)
            let w = water(key)
            days.append(CoachShare.Day(day: key, kcal: m.kcal.rounded(), p: m.p.rounded(), c: m.c.rounded(),
                                       f: m.f.rounded(), water: w > 0 ? w : nil))
        }
        s.days = days
        let from = Fmt.dayKey(Fmt.addDays(now, -90))
        s.sessions = d.sessions.filter { $0.day >= from }.map { CoachShare.Session(day: $0.day, title: $0.title) }
        s.checkIns = d.checkIns.suffix(8).map { c in
            CoachShare.Check(day: c.day, rate: c.rate, avgWeight: c.avgWeight, oldKcal: c.oldKcal,
                             newKcal: c.newKcal, applied: c.applied, note: c.note)
        }
        s.bodyFat = bodyFatSeries().last.map { ($0.percent * 10).rounded() / 10 }
        return s
    }
}
