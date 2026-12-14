import Foundation

/// Training settings kept in AppData.training: the deload week and which records were
/// already celebrated. Every field is read leniently, so it can grow later.
struct TrainingState: Codable, Equatable {
    /// Day key of the first day of the deload week she started; nil when none was started.
    var deloadStart: String? = nil
    /// Day key until which the deload suggestion stays hidden («ليس الآن»).
    var deloadSnoozeUntil: String? = nil
    /// Exercise id → the day a record was last celebrated, so it shows once per exercise per day.
    var recordDays: [String: String] = [:]

    init() {}

    enum CodingKeys: String, CodingKey {
        case deloadStart, deloadSnoozeUntil, recordDays
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        deloadStart = try? c.decodeIfPresent(String.self, forKey: .deloadStart)
        deloadSnoozeUntil = try? c.decodeIfPresent(String.self, forKey: .deloadSnoozeUntil)
        recordDays = (try? c.decodeIfPresent([String: String].self, forKey: .recordDays)) ?? [:]
    }
}

// MARK: - Deload week

extension Store {
    /// The day key `days` after the day key `key` (or after today when the key cannot be read).
    static func trainingDay(_ key: String, plus days: Int) -> String {
        Fmt.dayKey(Fmt.addDays(Fmt.date(key) ?? Date(), days))
    }

    /// True during the 7 days after she started a deload week.
    var deloadActive: Bool {
        guard let start = d.training.deloadStart else { return false }
        let today = Fmt.dayKey(Date())
        return today >= start && today < Store.trainingDay(start, plus: 7)
    }

    /// 1…7: which day of the deload week today is.
    var deloadDay: Int {
        guard let start = d.training.deloadStart, let s = Fmt.date(start), let t = Fmt.date(Fmt.dayKey(Date())) else { return 1 }
        let days = Fmt.calendar.dateComponents([.day], from: s, to: t).day ?? 0
        return min(max(days + 1, 1), 7)
    }

    /// Full weeks in a row, ending last week, in which she trained regularly, counted after
    /// her last deload week.
    var consistentWeeks: Int {
        TrainingStats.consistentWeeks(days: TrainingStats.trainedDays(d.sessions), planned: plannedPerWeek,
                                      today: Date(), lastDeload: d.training.deloadStart)
    }

    /// Suggest a deload week after 6 or more regular weeks without a lighter one.
    var deloadSuggested: Bool {
        guard !deloadActive else { return false }
        let today = Fmt.dayKey(Date())
        if let until = d.training.deloadSnoozeUntil, today < until { return false }
        return consistentWeeks >= 6
    }

    func startDeload() {
        d.training.deloadStart = Fmt.dayKey(Date())
        d.training.deloadSnoozeUntil = nil
    }

    /// Ends the deload week today: its start moves back so the 7 days are over, and the
    /// regular weeks are counted again from it.
    func endDeload() {
        guard d.training.deloadStart != nil else { return }
        d.training.deloadStart = Store.trainingDay(Fmt.dayKey(Date()), plus: -7)
    }

    /// «ليس الآن»: hide the suggestion for two weeks.
    func snoozeDeload() {
        d.training.deloadSnoozeUntil = Store.trainingDay(Fmt.dayKey(Date()), plus: 14)
    }
}

/// The lighter targets of a deload week.
enum DeloadPlan {
    /// About 60% of the sets, at least one.
    static func sets(_ n: Int) -> Int { max(1, Int((Double(n) * 0.6).rounded())) }

    /// About 10% lighter, rounded to 2.5 kg (to 0.5 kg under 10 kg).
    static func weight(_ w: Double) -> Double {
        let x = w * 0.9
        return x < 10 ? (x * 2).rounded() / 2 : TrainingMath.round(x)
    }
}
