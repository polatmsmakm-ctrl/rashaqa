import Foundation
import UserNotifications

/// One night: the day she woke up, the hours slept and how well (1-5).
struct SleepEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var day: String
    var hours: Double
    var quality: Int = 3

    init(day: String, hours: Double, quality: Int) {
        self.day = day
        self.hours = hours
        self.quality = quality
    }

    enum CodingKeys: String, CodingKey { case id, day, hours, quality }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        day = (try? c.decodeIfPresent(String.self, forKey: .day)) ?? ""
        hours = (try? c.decodeIfPresent(Double.self, forKey: .hours)) ?? 0
        quality = (try? c.decodeIfPresent(Int.self, forKey: .quality)) ?? 3
    }
}

/// The sleep log and the bedtime reminder, kept in `AppData.sleep`.
struct SleepLog: Codable, Equatable {
    /// Oldest first, one per day.
    var entries: [SleepEntry] = []
    var reminderOn = false
    var hour = 22
    var minute = 30

    init() {}

    enum CodingKeys: String, CodingKey { case entries, reminderOn, hour, minute }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        entries = (try? c.decodeIfPresent([SleepEntry].self, forKey: .entries)) ?? []
        reminderOn = (try? c.decodeIfPresent(Bool.self, forKey: .reminderOn)) ?? false
        hour = (try? c.decodeIfPresent(Int.self, forKey: .hour)) ?? 22
        minute = (try? c.decodeIfPresent(Int.self, forKey: .minute)) ?? 30
    }
}

enum SleepQuality {
    static func title(_ q: Int) -> String {
        switch q {
        case ...1: return "سيئ جدًا"
        case 2: return "سيئ"
        case 3: return "متوسط"
        case 4: return "جيد"
        default: return "ممتاز"
        }
    }
}

extension Store {
    func addSleep(_ hours: Double, quality: Int, day: String) {
        var log = d.sleep
        log.entries.removeAll { $0.day == day }
        log.entries.append(SleepEntry(day: day, hours: hours, quality: min(max(quality, 1), 5)))
        log.entries.sort { $0.day < $1.day }
        d.sleep = log
    }

    func deleteSleep(_ id: UUID) { d.sleep.entries.removeAll { $0.id == id } }

    /// The last 7 days, oldest first, with the night logged that morning (nil when none).
    func sleepWeek(today: Date = Date()) -> [(date: Date, entry: SleepEntry?)] {
        let byDay: [String: SleepEntry] = Dictionary(d.sleep.entries.map { ($0.day, $0) }, uniquingKeysWith: { _, b in b })
        return (0..<7).map { i -> (date: Date, entry: SleepEntry?) in
            let date = Fmt.addDays(today, i - 6)
            return (date: date, entry: byDay[Fmt.dayKey(date)])
        }
    }

    /// Average hours of the nights logged in the last 7 days; nil with none.
    func sleepAverage(today: Date = Date()) -> Double? {
        let hours: [Double] = sleepWeek(today: today).compactMap { $0.entry?.hours }
        guard !hours.isEmpty else { return nil }
        return hours.reduce(0, +) / Double(hours.count)
    }

    func sleepQualityAverage(today: Date = Date()) -> Double? {
        let q: [Double] = sleepWeek(today: today).compactMap { $0.entry.map { Double($0.quality) } }
        guard !q.isEmpty else { return nil }
        return q.reduce(0, +) / Double(q.count)
    }

    func sleepNights(today: Date = Date()) -> Int {
        sleepWeek(today: today).filter { $0.entry != nil }.count
    }
}

/// The optional bedtime reminder. Its own identifier, which Notifier.apply never removes
/// (Notifier only removes "water-…" and "workout-…", and applyMore only its meal ids).
enum SleepReminder {
    static let identifier = "sleep-bedtime"

    static func apply(_ log: SleepLog, demo: Bool) {
        guard !demo else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        guard log.reminderOn else { return }
        let c = UNMutableNotificationContent()
        c.title = "حان وقت الاستعداد للنوم"
        c.body = gw("ضعي الهاتف جانبًا وخفّفي الإضاءة. النوم 7 ساعات أو أكثر يساعد عضلاتكِ وشهيتكِ.",
                    "ضع الهاتف جانبًا وخفّف الإضاءة. النوم 7 ساعات أو أكثر يساعد عضلاتك وشهيتك.")
        c.sound = .default
        let t = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: log.hour, minute: log.minute), repeats: true)
        center.add(UNNotificationRequest(identifier: identifier, content: c, trigger: t))
    }
}
