import Foundation

// Compiled into both the app (Rashaqa) and the widget extension (RashaqaWidgets).
// Keep this file free of app-only types (Store, Theme, Fmt, gw) and of UIApplication.

/// What the widgets show: a small summary of today that the app writes to the App Group
/// container (WidgetPublisher) and the widget extension reads (WidgetStore.load()).
struct WidgetSnapshot: Codable, Equatable {
    /// When the app wrote it.
    var date = Date()
    /// The day the numbers belong to, "yyyy-MM-dd" (WFmt.dayKey).
    var day = ""
    var kcalEaten: Double = 0
    var kcalTarget: Double = 0
    var proteinEaten: Double = 0
    var proteinTarget: Double = 0
    var waterMl = 0
    var waterTarget = 2000
    var steps = 0
    var stepGoal = 8000
    var distanceKm: Double = 0
    /// The next workout: today's when it is not done yet, else the next training day. "" when none is planned.
    var workoutTitle = ""
    var workoutSubtitle = ""
    var workoutMinutes = 0
    /// Noon of the day of `workoutTitle`; nil when none is planned.
    var workoutDate: Date? = nil
    /// True when today's workout is already finished.
    var workoutDoneToday = false
    /// Days in a row (up to today or yesterday) with food logged or a workout finished.
    var streakDays = 0
    var isMale = false
    var name = ""
    /// False for the empty snapshot shown when the app has written nothing (or cannot share data):
    /// the widgets then show their quick-launch design.
    var hasData = false

    init() {}

    enum CodingKeys: String, CodingKey {
        case date, day, kcalEaten, kcalTarget, proteinEaten, proteinTarget, waterMl, waterTarget
        case steps, stepGoal, distanceKm, workoutTitle, workoutSubtitle, workoutMinutes, workoutDate
        case workoutDoneToday, streakDays, isMale, name, hasData
    }

    // Lenient: a file written by an older or newer build still opens.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = (try? c.decodeIfPresent(Date.self, forKey: .date)) ?? Date()
        day = (try? c.decodeIfPresent(String.self, forKey: .day)) ?? ""
        kcalEaten = (try? c.decodeIfPresent(Double.self, forKey: .kcalEaten)) ?? 0
        kcalTarget = (try? c.decodeIfPresent(Double.self, forKey: .kcalTarget)) ?? 0
        proteinEaten = (try? c.decodeIfPresent(Double.self, forKey: .proteinEaten)) ?? 0
        proteinTarget = (try? c.decodeIfPresent(Double.self, forKey: .proteinTarget)) ?? 0
        waterMl = (try? c.decodeIfPresent(Int.self, forKey: .waterMl)) ?? 0
        waterTarget = (try? c.decodeIfPresent(Int.self, forKey: .waterTarget)) ?? 2000
        steps = (try? c.decodeIfPresent(Int.self, forKey: .steps)) ?? 0
        stepGoal = (try? c.decodeIfPresent(Int.self, forKey: .stepGoal)) ?? 8000
        distanceKm = (try? c.decodeIfPresent(Double.self, forKey: .distanceKm)) ?? 0
        workoutTitle = (try? c.decodeIfPresent(String.self, forKey: .workoutTitle)) ?? ""
        workoutSubtitle = (try? c.decodeIfPresent(String.self, forKey: .workoutSubtitle)) ?? ""
        workoutMinutes = (try? c.decodeIfPresent(Int.self, forKey: .workoutMinutes)) ?? 0
        workoutDate = try? c.decodeIfPresent(Date.self, forKey: .workoutDate)
        workoutDoneToday = (try? c.decodeIfPresent(Bool.self, forKey: .workoutDoneToday)) ?? false
        streakDays = (try? c.decodeIfPresent(Int.self, forKey: .streakDays)) ?? 0
        isMale = (try? c.decodeIfPresent(Bool.self, forKey: .isMale)) ?? false
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        hasData = (try? c.decodeIfPresent(Bool.self, forKey: .hasData)) ?? false
    }

    // MARK: wording

    /// The feminine or the masculine text, after the profile's sex.
    func g(_ female: String, _ male: String) -> String { isMale ? male : female }

    // MARK: derived values

    var kcalLeft: Double { max(0, kcalTarget - kcalEaten) }
    var kcalOver: Double { max(0, kcalEaten - kcalTarget) }
    var kcalProgress: Double { ratio(kcalEaten, kcalTarget) }
    var proteinProgress: Double { ratio(proteinEaten, proteinTarget) }
    var waterProgress: Double { ratio(Double(waterMl), Double(waterTarget)) }
    var stepsProgress: Double { ratio(Double(steps), Double(stepGoal)) }
    var hasWorkout: Bool { !workoutTitle.isEmpty }

    private func ratio(_ a: Double, _ b: Double) -> Double {
        guard b > 0, a.isFinite, b.isFinite else { return 0 }
        return min(max(a / b, 0), 1)
    }

    /// "اليوم", "غدًا" or the weekday of the next workout, seen from `now`.
    func workoutDayLabel(at now: Date) -> String {
        guard let d = workoutDate else { return "" }
        let cal = WFmt.calendar
        let from = cal.startOfDay(for: now)
        let to = cal.startOfDay(for: d)
        let days = cal.dateComponents([.day], from: from, to: to).day ?? 0
        if days <= 0 { return "اليوم" }
        if days == 1 { return "غدًا" }
        return WFmt.weekday(d)
    }

    /// The snapshot as it should read at `now`: after midnight the day's counts start from zero.
    func current(at now: Date) -> WidgetSnapshot {
        guard hasData, !day.isEmpty, day != WFmt.dayKey(now) else { return self }
        var s = self
        s.day = WFmt.dayKey(now)
        s.kcalEaten = 0
        s.proteinEaten = 0
        s.waterMl = 0
        s.steps = 0
        s.distanceKm = 0
        s.workoutDoneToday = false
        // a streak that ended before yesterday is over
        if let written = WFmt.date(day) {
            let gap = WFmt.calendar.dateComponents([.day], from: WFmt.calendar.startOfDay(for: written),
                                                   to: WFmt.calendar.startOfDay(for: now)).day ?? 0
            if gap > 1 { s.streakDays = 0 }
        }
        // a workout planned for a day that has passed is no longer "next"
        if let w = workoutDate, WFmt.calendar.startOfDay(for: w) < WFmt.calendar.startOfDay(for: now) {
            s.workoutTitle = ""
            s.workoutSubtitle = ""
            s.workoutDate = nil
        }
        return s
    }

    // MARK: samples

    /// Sample numbers for the screenshots, the in-app gallery in demo mode and the widget picker.
    static var demo: WidgetSnapshot {
        var s = WidgetSnapshot()
        let now = Date()
        s.date = now
        s.day = WFmt.dayKey(now)
        s.kcalEaten = 1380
        s.kcalTarget = 2200
        s.proteinEaten = 72
        s.proteinTarget = 110
        s.waterMl = 1500
        s.waterTarget = 2500
        s.steps = 6420
        s.stepGoal = 8000
        s.distanceKm = 4.6
        s.workoutTitle = "سفلي أ"
        s.workoutSubtitle = "أرداف وفخذ أمامي"
        s.workoutMinutes = 55
        s.workoutDate = WFmt.calendar.date(bySettingHour: 12, minute: 0, second: 0, of: now) ?? now
        s.workoutDoneToday = false
        s.streakDays = 12
        s.isMale = false
        s.name = "نورة"
        s.hasData = true
        return s
    }

    /// Nothing written yet: the quick-launch design.
    static var empty: WidgetSnapshot {
        var s = WidgetSnapshot()
        s.day = WFmt.dayKey(Date())
        return s
    }
}

// MARK: - Deep links

/// The rashaqa:// links the widgets and controls open. The action names are shared with the
/// app's DeepLinks handler and its home-screen quick actions; keep them exactly these strings.
enum WLink {
    static let scheme = "rashaqa"
    static let today = "today"
    static let water = "water"
    static let barcode = "barcode"
    static let walk = "walk"
    static let weight = "weight"
    static let workout = "workout"
    static let food = "food"

    static let all: [String] = [today, water, barcode, walk, weight, workout, food]

    /// rashaqa://<action>; today's link for an unknown action.
    static func url(_ action: String) -> URL {
        if let u = URL(string: scheme + "://" + action) { return u }
        if let u = URL(string: scheme + "://" + today) { return u }
        return URL(fileURLWithPath: "/")
    }
}

// MARK: - Formatting (Western digits)

enum WFmt {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "ar")
        c.firstWeekday = 1
        return c
    }()

    static let weekdays = ["الأحد", "الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت"]
    static let months = ["يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو",
                         "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر"]

    static func dayKey(_ d: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 2000, c.month ?? 1, c.day ?? 1)
    }

    static func date(_ key: String) -> Date? {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12))
    }

    static func weekday(_ d: Date) -> String {
        let i = calendar.component(.weekday, from: d) - 1
        return weekdays.indices.contains(i) ? weekdays[i] : ""
    }

    /// "الاثنين 14 ديسمبر"
    static func longDate(_ d: Date) -> String {
        let c = calendar.dateComponents([.day, .month], from: d)
        let m = (c.month ?? 1) - 1
        return weekday(d) + " " + String(c.day ?? 1) + " " + (months.indices.contains(m) ? months[m] : "")
    }

    /// "6,420": Western digits with a comma every three.
    static func int(_ n: Int) -> String {
        let digits = Array(String(abs(n)))
        var out = ""
        for (i, ch) in digits.enumerated() {
            if i > 0 && (digits.count - i) % 3 == 0 { out.append(",") }
            out.append(ch)
        }
        return n < 0 ? "-" + out : out
    }

    static func int(_ x: Double) -> String {
        guard x.isFinite else { return "0" }
        return int(Int(x.rounded()))
    }

    /// One decimal at most: "4.6", "2".
    static func dec(_ x: Double) -> String {
        guard x.isFinite else { return "0" }
        let r = (x * 10).rounded() / 10
        if r == r.rounded() { return String(Int(r)) }
        return String(format: "%.1f", r)
    }

    /// Litres from millilitres: "1.5".
    static func litres(_ ml: Int) -> String { dec(Double(ml) / 1000) }

    /// "يوم", "يومان", "أيام", "يومًا" for a count of days.
    static func daysWord(_ n: Int) -> String {
        if n == 1 { return "يوم" }
        if n == 2 { return "يومان" }
        if n >= 3 && n <= 10 { return "أيام" }
        return "يومًا"
    }
}

// MARK: - The shared file

/// Reads and writes the snapshot in the App Group container shared by the app and its widgets.
/// When the signer did not grant the group, the container is nil: nothing is written and the
/// widgets show their quick-launch design. Never throws, never crashes.
enum WidgetStore {
    static let groupID = "group.com.rashaqa.app"
    static let fileName = "widget-snapshot.json"

    /// The group to use: ours, or the one the provisioning profile grants (some signers rename
    /// app groups when they re-sign; the app and its widgets then both get the renamed one).
    static let resolvedGroupID: String? = {
        if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetStore.groupID) != nil {
            return WidgetStore.groupID
        }
        for g in WidgetStore.profileGroups() where g.lowercased().contains("rashaqa") {
            if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: g) != nil { return g }
        }
        for g in WidgetStore.profileGroups() {
            if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: g) != nil { return g }
        }
        return nil
    }()

    static var containerURL: URL? {
        guard let g = resolvedGroupID else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: g)
    }

    /// True when the app and its widgets can share data on this install.
    static var isAvailable: Bool { containerURL != nil }

    static var fileURL: URL? { containerURL?.appendingPathComponent(fileName) }

    static func load() -> WidgetSnapshot? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        guard let s = try? decoder.decode(WidgetSnapshot.self, from: data), s.hasData else { return nil }
        return s
    }

    /// Writes the snapshot; returns false when there is no shared container or the write failed.
    @discardableResult
    static func save(_ s: WidgetSnapshot) -> Bool {
        guard let url = fileURL else { return false }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        guard let data = try? encoder.encode(s) else { return false }
        do {
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    /// The app groups listed in this bundle's embedded provisioning profile (empty when unsigned
    /// or ad-hoc signed). The profile is a signed blob with an XML plist inside.
    private static func profileGroups() -> [String] {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let raw = try? Data(contentsOf: url) else { return [] }
        let text = String(decoding: raw, as: UTF8.self)
        guard let start = text.range(of: "<?xml"),
              let end = text.range(of: "</plist>", range: start.upperBound..<text.endIndex) else { return [] }
        let xml = String(text[start.lowerBound..<end.upperBound])
        guard let data = xml.data(using: .utf8),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = plist as? [String: Any],
              let ents = dict["Entitlements"] as? [String: Any],
              let groups = ents["com.apple.security.application-groups"] as? [String] else { return [] }
        return groups.filter { !$0.contains("*") }
    }
}
