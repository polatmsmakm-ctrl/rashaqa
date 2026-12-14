import Combine
import SwiftUI
import UIKit

// MARK: - Saved data (AppData.activity)

/// One finished day of steps, kept so the history reaches past the 7 days the phone keeps.
struct StepDay: Codable, Equatable {
    var steps: Int
    /// Metres the phone measured; nil when it gave no distance.
    var metres: Double? = nil
}

/// One walk she started and stopped in «مشية جديدة», counted exactly from its start.
struct WalkRecord: Codable, Identifiable, Equatable {
    var id = UUID()
    var start: Date
    var end: Date
    var steps: Int
    /// Metres the phone measured; nil when it gave no distance.
    var metres: Double? = nil

    var seconds: TimeInterval { max(0, end.timeIntervalSince(start)) }
}

/// Steps history and finished walks. Its decoder accepts anything missing or unreadable, so a
/// change here can never stop her saved data from opening.
struct ActivityLog: Codable, Equatable {
    /// Fmt.dayKey → that day's steps; the last 60 days.
    var days: [String: StepDay] = [:]
    /// Finished walks, newest first; at most 30.
    var walks: [WalkRecord] = []

    static let keepDays = 60
    static let keepWalks = 30

    init() {}

    enum CodingKeys: String, CodingKey {
        case days, walks
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        days = (try? c.decodeIfPresent([String: StepDay].self, forKey: .days)) ?? [:]
        walks = (try? c.decodeIfPresent([WalkRecord].self, forKey: .walks)) ?? []
    }

    /// Drops days older than `keepDays` and walks past the newest `keepWalks`.
    mutating func prune(now: Date = Date()) {
        let oldest = Fmt.dayKey(Fmt.addDays(now, -ActivityLog.keepDays))
        days = days.filter { $0.key >= oldest }
        walks.sort { $0.start > $1.start }
        if walks.count > ActivityLog.keepWalks {
            walks = Array(walks.prefix(ActivityLog.keepWalks))
        }
    }
}

// MARK: - Writing to the store

/// Writes steps into the saved data only when they change: finished days when the phone's
/// 7-day reading answers, today when a steps view goes away or the app goes to the background.
/// Never in demo mode, and never on every live step.
enum ActivityRecorder {
    static func savePast(_ week: [StepCounter.Day], store: Store) {
        guard !store.demo else { return }
        var log = store.d.activity
        var changed = false
        let todayKey = Fmt.dayKey(Date())
        for day in week where day.known && day.steps > 0 {
            let key = Fmt.dayKey(day.date)
            if key == todayKey { continue }
            // the phone's number for a finished day is exact
            let value = StepDay(steps: day.steps, metres: day.metres)
            if log.days[key] != value {
                log.days[key] = value
                changed = true
            }
        }
        if changed { commit(log, store: store, flush: false) }
    }

    /// `flush`: save the file now (the app is going to the background).
    static func saveToday(_ counter: StepCounter, store: Store, flush: Bool = false) {
        guard !store.demo, counter.status == .ready, let day = counter.week.last, day.known,
              day.steps > 0, Fmt.calendar.isDateInToday(day.date) else { return }
        var log = store.d.activity
        let key = Fmt.dayKey(day.date)
        let old = log.days[key]
        // today only grows
        let value = StepDay(steps: max(day.steps, old?.steps ?? 0), metres: day.metres ?? old?.metres)
        guard old != value else { return }
        log.days[key] = value
        commit(log, store: store, flush: flush)
    }

    static func addWalk(_ walk: WalkRecord, store: Store) {
        guard !store.demo else { return }
        var log = store.d.activity
        log.walks.removeAll { $0.id == walk.id }
        log.walks.insert(walk, at: 0)
        commit(log, store: store, flush: false)
    }

    static func deleteWalk(_ id: UUID, store: Store) {
        guard !store.demo else { return }
        var log = store.d.activity
        log.walks.removeAll { $0.id == id }
        commit(log, store: store, flush: false)
    }

    private static func commit(_ input: ActivityLog, store: Store, flush: Bool) {
        var log = input
        log.prune()
        guard log != store.d.activity else { return }
        store.d.activity = log
        if flush { store.saveNow() }
    }
}

/// Keeps the saved steps up to date from any view that shows steps. Attach once per such view.
struct StepsRecorder: ViewModifier {
    @EnvironmentObject var store: Store
    @ObservedObject var counter: StepCounter

    func body(content: Content) -> some View {
        content
            .onChange(of: counter.week) { week in
                ActivityRecorder.savePast(week, store: store)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
                ActivityRecorder.saveToday(counter, store: store, flush: true)
            }
    }
}

// MARK: - Distance and calories

/// Her weight and height for the estimates: the latest weigh-in (else the profile), the
/// profile's height; 60 kg and 162 cm when there is none.
struct WalkBody {
    let kg: Double
    let cm: Double

    init(_ store: Store) {
        kg = WalkBody.sane(store.d.weights.last?.kg, 25, 300)
            ?? WalkBody.sane(store.d.profile?.weight, 25, 300)
            ?? 60
        cm = WalkBody.sane(store.d.profile?.height, 100, 230) ?? 162
    }

    private static func sane(_ x: Double?, _ low: Double, _ high: Double) -> Double? {
        guard let v = x, v >= low, v <= high else { return nil }
        return v
    }

    /// Metres per step: height × 0.413, the usual walking stride for women.
    var stride: Double { cm * 0.413 / 100 }

    /// The phone's distance when it measured one (it is calibrated by her GPS walks),
    /// otherwise steps × her stride, marked as an estimate.
    func distance(steps: Int, measured: Double?) -> WalkDistance {
        if let m = measured, m > 0 || steps == 0 {
            return WalkDistance(metres: m, estimated: false)
        }
        return WalkDistance(metres: Double(steps) * stride, estimated: true)
    }

    /// What the walking itself burned, above resting: the ACSM walking equation's net cost,
    /// 0.1 ml O₂ per kg per metre ≈ 0.5 kcal per kg per km.
    func kcal(metres: Double) -> Double {
        0.5 * kg * max(0, metres) / 1000
    }
}

struct WalkDistance: Equatable {
    let metres: Double
    let estimated: Bool
}

enum WalkFmt {
    /// "4.62": kilometres with two decimals.
    static func km(_ metres: Double) -> String {
        String(format: "%.2f", max(0, metres) / 1000)
    }

    static func kcal(_ k: Double) -> String { Fmt.n(max(0, k)) }

    /// "23:05", or "1:02:09" past an hour.
    static func clock(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        let h = s / 3600
        let m = (s % 3600) / 60
        let sec = s % 60
        if h > 0 { return String(format: "%ld:%02ld:%02ld", h, m, sec) }
        return String(format: "%02ld:%02ld", m, sec)
    }

    /// Minutes per kilometre, "8:12"; "—" before 50 m.
    static func pace(seconds: TimeInterval, metres: Double) -> String {
        guard metres >= 50, seconds > 0 else { return "—" }
        let perKm = Int((seconds / (metres / 1000)).rounded())
        guard perKm < 6000 else { return "—" }
        return String(format: "%ld:%02ld", perKm / 60, perKm % 60)
    }

    /// "23 دقيقة", "1 س 05 د".
    static func duration(_ seconds: TimeInterval) -> String {
        let minutes = Int((max(0, seconds) / 60).rounded())
        if minutes < 60 { return String(minutes) + " دقيقة" }
        return String(minutes / 60) + " س " + String(format: "%02ld", minutes % 60) + " د"
    }

    /// "6:10 م"
    static func time(_ d: Date) -> String {
        let c = Fmt.calendar.dateComponents([.hour, .minute], from: d)
        let h = c.hour ?? 0
        let m = c.minute ?? 0
        let h12 = h % 12 == 0 ? 12 : h % 12
        return String(h12) + ":" + String(format: "%02ld", m) + (h < 12 ? " ص" : " م")
    }

    /// "12 ص", "6 ص", "12 م", "5 م"
    static func hour(_ h: Int) -> String {
        let h12 = h % 12 == 0 ? 12 : h % 12
        return String(h12) + (h < 12 ? " ص" : " م")
    }

    /// "يوم واحد", "يومين", "7 أيام", "30 يوماً".
    static func dayCount(_ n: Int) -> String {
        switch n {
        case 1: return "يوم واحد"
        case 2: return "يومين"
        case 3...10: return String(n) + " أيام"
        default: return String(n) + " يوماً"
        }
    }

    /// "اليوم", "أمس" or "الأحد 13 ديسمبر".
    static func dayName(_ d: Date) -> String {
        if Fmt.calendar.isDateInToday(d) { return "اليوم" }
        if Fmt.calendar.isDateInYesterday(d) { return "أمس" }
        return Fmt.weekdays[Fmt.weekday(d) - 1] + " " + Fmt.shortDate(d)
    }
}

// MARK: - History

/// One day of the history screen, from the phone (the last 7 days) or the saved days.
struct StepHistoryDay: Identifiable, Equatable {
    let date: Date
    let steps: Int
    let metres: Double?
    var id: Date { date }
}

enum StepHistory {
    /// The last `count` days, oldest first, today last. The phone's numbers win for its 7 days;
    /// older days come from the saved log.
    static func days(_ count: Int, counter: StepCounter, log: ActivityLog, now: Date = Date()) -> [StepHistoryDay] {
        let start = Fmt.calendar.startOfDay(for: now)
        var phone: [String: StepCounter.Day] = [:]
        for day in counter.week where day.known {
            phone[Fmt.dayKey(day.date)] = day
        }
        var out: [StepHistoryDay] = []
        for back in stride(from: count - 1, through: 0, by: -1) {
            let date = Fmt.addDays(start, -back)
            let key = Fmt.dayKey(date)
            let saved = log.days[key]
            if back == 0 {
                let steps = max(counter.today, saved?.steps ?? 0)
                out.append(StepHistoryDay(date: date, steps: steps, metres: counter.distance ?? saved?.metres))
            } else if let day = phone[key] {
                out.append(StepHistoryDay(date: date, steps: day.steps, metres: day.metres))
            } else {
                out.append(StepHistoryDay(date: date, steps: saved?.steps ?? 0, metres: saved?.metres))
            }
        }
        return out
    }
}

// MARK: - Demo

/// Made-up history and walks for the screenshots; kept in memory only, never saved.
enum ActivityDemo {
    static let log: ActivityLog = ActivityDemo.make(now: Date())

    static func make(now: Date) -> ActivityLog {
        var log = ActivityLog()
        let values = [6230, 8410, 7020, 9860, 5480, 8120, 10450, 7310, 6890, 9240, 4970, 8560,
                      7740, 11230, 6650, 8030, 9510, 5920, 7480, 8890, 10120, 6340, 7960]
        let start = Fmt.calendar.startOfDay(for: now)
        // the 7 most recent days come from the demo step counter
        for (i, steps) in values.enumerated() {
            let date = Fmt.addDays(start, -(29 - i))
            log.days[Fmt.dayKey(date)] = StepDay(steps: steps, metres: Double(steps) * 0.72)
        }
        let yesterday = Fmt.addDays(start, -1)
        let earlier = Fmt.addDays(start, -3)
        let walkA = yesterday.addingTimeInterval(18 * 3600 + 10 * 60)
        let walkB = earlier.addingTimeInterval(7 * 3600 + 30 * 60)
        log.walks = [
            WalkRecord(start: walkA, end: walkA.addingTimeInterval(34 * 60), steps: 4120, metres: 2950),
            WalkRecord(start: walkB, end: walkB.addingTimeInterval(26 * 60), steps: 3050, metres: 2200),
        ]
        return log
    }
}
