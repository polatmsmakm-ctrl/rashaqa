import Charts
import SwiftUI
import UserNotifications

// MARK: - Reminders

/// A walk after meals and a nudge after sitting, both local notifications and off by default.
enum WalkReminders {
    static let mealKey = "walk.afterMeal"
    static let sitKey = "walk.sitReminder"
    static let mealId = "walk-after-meal"
    static let sitIds: [String] = (0..<16).map { "walk-sit-" + String($0) }

    /// Called when she logs a main meal for today: one reminder 15 minutes later (a newer meal replaces it).
    static func afterMeal(now: Date = Date()) {
        guard UserDefaults.standard.bool(forKey: mealKey) else { return }
        let hour: Int = Fmt.calendar.component(.hour, from: now)
        guard hour >= 6, hour < 23 else { return }
        let c = UNMutableNotificationContent()
        c.title = "مشية بعد الأكل"
        c.body = gw("امشي 10 دقائق الحين: تخفّف ارتفاع السكر بعد الوجبة وتساعد الهضم وتحرق زيادة.",
                    "امشِ 10 دقائق الحين: تخفّف ارتفاع السكر بعد الوجبة وتساعد الهضم وتحرق زيادة.")
        c.sound = .default
        let t = UNTimeIntervalNotificationTrigger(timeInterval: 15 * 60, repeats: false)
        Notifier.center.removePendingNotificationRequests(withIdentifiers: [mealId])
        Notifier.center.add(UNNotificationRequest(identifier: mealId, content: c, trigger: t))
    }

    /// Rebuilt whenever the app opens or closes: one nudge per hour between 10 and 9 pm, starting an hour
    /// from now, so using the phone (opening the app) pushes the next one back.
    static func refreshSitting(now: Date = Date()) {
        Notifier.center.removePendingNotificationRequests(withIdentifiers: sitIds)
        guard UserDefaults.standard.bool(forKey: sitKey) else { return }
        let first: Date = now.addingTimeInterval(60 * 60)
        var slot: Date = Fmt.calendar.date(bySetting: .minute, value: 0, of: first) ?? first
        if slot < first { slot = slot.addingTimeInterval(60 * 60) }
        var index = 0
        let end: Date = now.addingTimeInterval(24 * 60 * 60)
        while slot < end && index < sitIds.count {
            let hour: Int = Fmt.calendar.component(.hour, from: slot)
            if hour >= 10 && hour <= 21 {
                add(sitIds[index], at: slot)
                index += 1
            }
            slot = slot.addingTimeInterval(60 * 60)
        }
    }

    private static func add(_ id: String, at date: Date) {
        let c = UNMutableNotificationContent()
        c.title = gw("قومي تحرّكي شوي", "قم تحرّك شوي")
        c.body = gw("صار لكِ فترة قاعدة؟ امشي 3 دقائق (حوالي 300 خطوة): تنشّط الدورة وتحرق أكثر من الجلوس.",
                    "صار لك فترة قاعد؟ امشِ 3 دقائق (حوالي 300 خطوة): تنشّط الدورة وتحرق أكثر من الجلوس.")
        c.sound = .default
        let parts = Fmt.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let t = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        Notifier.center.add(UNNotificationRequest(identifier: id, content: c, trigger: t))
    }

    static func turnOffMeal() {
        Notifier.center.removePendingNotificationRequests(withIdentifiers: [mealId])
    }
}

struct WalkRemindersCard: View {
    @EnvironmentObject var store: Store
    @AppStorage(WalkReminders.mealKey) private var afterMeal = false
    @AppStorage(WalkReminders.sitKey) private var sitting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("تذكيرات المشي", systemImage: "bell.badge.fill")
                .font(.headline)
                .foregroundStyle(Theme.primary)
            Toggle(isOn: mealBinding) {
                WalkReminderLabel(title: "مشية بعد الأكل",
                                  detail: "بعد 15 دقيقة من تسجيل الفطور أو الغداء أو العشاء: 10 دقائق مشي تخفّف سكر الدم.")
            }
            Divider()
            Toggle(isOn: sitBinding) {
                WalkReminderLabel(title: "تذكير الجلوس",
                                  detail: gw("تنبيه كل ساعة من 10 الصبح إلى 9 بالليل لمشية 3 دقائق، يتأجّل كل ما فتحتي التطبيق.", "تنبيه كل ساعة من 10 الصبح إلى 9 بالليل لمشية 3 دقائق، يتأجّل كل ما فتحت التطبيق."))
            }
        }
        .tint(Theme.good)
        .card()
    }

    private var mealBinding: Binding<Bool> {
        Binding(get: { afterMeal }, set: { on in
            afterMeal = on
            if on { Notifier.requestAuth { _ in } } else { WalkReminders.turnOffMeal() }
        })
    }

    private var sitBinding: Binding<Bool> {
        Binding(get: { sitting }, set: { on in
            sitting = on
            if store.demo { return }
            if on {
                Notifier.requestAuth { _ in WalkReminders.refreshSitting() }
            } else {
                WalkReminders.refreshSitting()
            }
        })
    }
}

private struct WalkReminderLabel: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.subheadline.weight(.semibold))
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Walking against weight

struct WalkWeekPoint: Identifiable {
    let start: Date
    let label: String
    let steps: Int
    let kg: Double?
    var id: Date { start }
}

enum WalkWeightMath {
    /// The last 8 weeks (Sunday to Saturday), oldest first: average daily steps and her last weight that week.
    static func weeks(_ days: [StepHistoryDay], weights: [WeightEntry], now: Date = Date()) -> [WalkWeekPoint] {
        let thisWeek: Date = Fmt.startOfWeek(now)
        var out: [WalkWeekPoint] = []
        for back in stride(from: 7, through: 0, by: -1) {
            let start: Date = Fmt.addDays(thisWeek, -7 * back)
            let end: Date = Fmt.addDays(start, 7)
            let inWeek: [StepHistoryDay] = days.filter { $0.date >= start && $0.date < end && $0.steps > 0 }
            let total: Int = inWeek.reduce(0) { $0 + $1.steps }
            let average: Int = inWeek.isEmpty ? 0 : total / inWeek.count
            let startKey: String = Fmt.dayKey(start)
            let endKey: String = Fmt.dayKey(end)
            let kg: Double? = weights.filter { $0.day >= startKey && $0.day < endKey }.sorted { $0.day < $1.day }.last?.kg
            out.append(WalkWeekPoint(start: start, label: Fmt.shortDate(start), steps: average, kg: kg))
        }
        return out
    }

    /// A short reading of the two lines, or nil with too little data.
    static func reading(_ weeks: [WalkWeekPoint]) -> String? {
        let withKg: [WalkWeekPoint] = weeks.filter { $0.kg != nil }
        guard withKg.count >= 2, let first = withKg.first?.kg, let last = withKg.last?.kg else { return nil }
        let recent: [WalkWeekPoint] = Array(weeks.suffix(4)).filter { $0.steps > 0 }
        let earlier: [WalkWeekPoint] = Array(weeks.prefix(4)).filter { $0.steps > 0 }
        let change: Double = last - first
        var text: String
        if abs(change) < 0.2 {
            text = "وزنك ثابت تقريباً خلال هالفترة"
        } else if change < 0 {
            text = "نزل وزنك " + Fmt.n(-change, digits: 1) + " كغ خلال هالفترة"
        } else {
            text = "زاد وزنك " + Fmt.n(change, digits: 1) + " كغ خلال هالفترة"
        }
        if !recent.isEmpty && !earlier.isEmpty {
            let a: Int = recent.reduce(0) { $0 + $1.steps } / recent.count
            let b: Int = earlier.reduce(0) { $0 + $1.steps } / earlier.count
            text += "، ومتوسط خطواتك آخر 4 أسابيع " + StepFmt.steps(a) + " مقابل " + StepFmt.steps(b) + " قبلها."
        } else {
            text += "."
        }
        return text
    }
}

struct WalkWeightChartCard: View {
    @EnvironmentObject var store: Store
    @ObservedObject var counter: StepCounter

    var body: some View {
        let log: ActivityLog = store.demo ? ActivityDemo.log : store.d.activity
        let days: [StepHistoryDay] = StepHistory.days(56, counter: counter, log: log)
        let weeks: [WalkWeekPoint] = WalkWeightMath.weeks(days, weights: store.d.weights)
        let reading: String? = WalkWeightMath.reading(weeks)
        return VStack(alignment: .leading, spacing: 12) {
            Label("المشي مقابل الوزن", systemImage: "chart.xyaxis.line")
                .font(.headline)
                .foregroundStyle(Theme.primary)
            Text("متوسط الخطوات اليومي لكل أسبوع")
                .font(.caption)
                .foregroundStyle(.secondary)
            WalkStepsBars(weeks: weeks)
            Text("الوزن آخر كل أسبوع (كغ)")
                .font(.caption)
                .foregroundStyle(.secondary)
            WalkWeightLine(weeks: weeks)
            if let r = reading {
                Text(r)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(gw("سجّلي وزنك كل أسبوع عشان تشوفين أثر المشي على وزنك.",
                        "سجّل وزنك كل أسبوع عشان تشوف أثر المشي على وزنك."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .card()
    }
}

private struct WalkStepsBars: View {
    let weeks: [WalkWeekPoint]

    var body: some View {
        Chart {
            ForEach(weeks) { w in
                BarMark(x: .value("الأسبوع", w.label), y: .value("خطوات", w.steps))
                    .foregroundStyle(Theme.good.gradient)
                    .cornerRadius(4)
            }
        }
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel().font(.system(size: 8))
            }
        }
        .frame(height: 110)
        .environment(\.layoutDirection, .leftToRight)
    }
}

private struct WalkWeightLine: View {
    let weeks: [WalkWeekPoint]

    var body: some View {
        let known: [WalkWeekPoint] = weeks.filter { $0.kg != nil }
        let values: [Double] = known.compactMap { $0.kg }
        let lo: Double = (values.min() ?? 50) - 1
        let hi: Double = (values.max() ?? 70) + 1
        return Chart {
            ForEach(known) { w in
                LineMark(x: .value("الأسبوع", w.label), y: .value("الوزن", w.kg ?? 0))
                    .foregroundStyle(Theme.primary)
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2.5))
                PointMark(x: .value("الأسبوع", w.label), y: .value("الوزن", w.kg ?? 0))
                    .foregroundStyle(Theme.primary)
            }
        }
        .chartXScale(domain: weeks.map { $0.label })
        .chartYScale(domain: lo...hi)
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel().font(.system(size: 8))
            }
        }
        .frame(height: 100)
        .environment(\.layoutDirection, .leftToRight)
    }
}

// MARK: - Kuwait: weather times and places

enum KuwaitSun {
    /// Sunrise and sunset in Kuwait City for the day of `date` (NOAA's short formula, within a couple of minutes).
    static func times(_ date: Date) -> (rise: Date, set: Date)? {
        let lat: Double = 29.3759
        let lon: Double = 47.9774
        var kuwait = Calendar(identifier: .gregorian)
        kuwait.timeZone = TimeZone(identifier: "Asia/Kuwait") ?? TimeZone(secondsFromGMT: 3 * 3600)!
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? TimeZone(secondsFromGMT: 0)!
        let ymd = kuwait.dateComponents([.year, .month, .day], from: date)
        guard let midnight = utc.date(from: DateComponents(year: ymd.year, month: ymd.month, day: ymd.day)) else { return nil }
        let dayOfYear: Double = Double(kuwait.ordinality(of: .day, in: .year, for: date) ?? 1)
        let g: Double = 2 * Double.pi / 365 * (dayOfYear - 1)
        let e1: Double = 0.001868 * cos(g) - 0.032077 * sin(g)
        let e2: Double = 0.014615 * cos(2 * g) + 0.040849 * sin(2 * g)
        let eqTime: Double = 229.18 * (0.000075 + e1 - e2)
        let d1: Double = 0.006918 - 0.399912 * cos(g) + 0.070257 * sin(g)
        let d2: Double = -0.006758 * cos(2 * g) + 0.000907 * sin(2 * g)
        let d3: Double = -0.002697 * cos(3 * g) + 0.00148 * sin(3 * g)
        let decl: Double = d1 + d2 + d3
        let latR: Double = lat * Double.pi / 180
        let zenith: Double = 90.833 * Double.pi / 180
        let cosH: Double = cos(zenith) / (cos(latR) * cos(decl)) - tan(latR) * tan(decl)
        guard abs(cosH) <= 1 else { return nil }
        let ha: Double = acos(cosH) * 180 / Double.pi
        let riseMinutes: Double = 720 - 4 * (lon + ha) - eqTime
        let setMinutes: Double = 720 - 4 * (lon - ha) - eqTime
        return (midnight.addingTimeInterval(riseMinutes * 60), midnight.addingTimeInterval(setMinutes * 60))
    }
}

extension KuwaitSun {
    /// "6:37 ص" in Kuwait time, whatever the phone's time zone.
    static func time(_ d: Date) -> String {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Kuwait") ?? TimeZone(secondsFromGMT: 3 * 3600)!
        let parts = c.dateComponents([.hour, .minute], from: d)
        let h: Int = parts.hour ?? 0
        let m: Int = parts.minute ?? 0
        let h12: Int = h % 12 == 0 ? 12 : h % 12
        return String(h12) + ":" + String(format: "%02ld", m) + (h < 12 ? " ص" : " م")
    }
}

struct KuwaitPlace: Identifiable {
    let name: String
    let detail: String
    let icon: String
    let indoor: Bool
    let query: String
    var id: String { name }

    static let all: [KuwaitPlace] = [
        KuwaitPlace(name: "حديقة الشهيد", detail: "ممشى مظلّل وسط العاصمة، حلو الصبح والعصر", icon: "tree.fill", indoor: false,
                    query: "حديقة الشهيد الكويت"),
        KuwaitPlace(name: "الواجهة البحرية – شارع الخليج", detail: "ممشى طويل على البحر من الشرق إلى السالمية", icon: "water.waves", indoor: false,
                    query: "الواجهة البحرية الكويت"),
        KuwaitPlace(name: "ممشى البدع", detail: "على البحر، هادي بالليل", icon: "moon.stars.fill", indoor: false,
                    query: "البدع الكويت"),
        KuwaitPlace(name: "الأفنيوز", detail: "ممشى داخلي طويل ومكيّف، مثالي للصيف", icon: "building.2.fill", indoor: true,
                    query: "The Avenues Kuwait"),
        KuwaitPlace(name: "360 مول", detail: "داخلي ومكيّف، لفّتين أو ثلاث تكفي", icon: "bag.fill", indoor: true,
                    query: "360 Mall Kuwait"),
        KuwaitPlace(name: "ممشى منطقتك", detail: "أقرب ممشى حولك على الخريطة", icon: "location.fill", indoor: false,
                    query: "ممشى"),
    ]
}

struct WalkKuwaitCard: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        let now = Date()
        let month: Int = Fmt.calendar.component(.month, from: now)
        let summer: Bool = (5...9).contains(month)
        let sun = KuwaitSun.times(now)
        let places: [KuwaitPlace] = summer ? KuwaitPlace.all.sorted { $0.indoor && !$1.indoor } : KuwaitPlace.all
        return VStack(alignment: .leading, spacing: 12) {
            Label(gw("وين ومتى تمشين بالكويت", "وين ومتى تمشي بالكويت"), systemImage: "sun.max.fill")
                .font(.headline)
                .foregroundStyle(Theme.carbs)
            if let s = sun {
                WalkSunRow(rise: s.rise, set: s.set, summer: summer)
            }
            Text(WalkKuwaitCard.advice(month: month))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 8) {
                ForEach(places) { p in
                    Button {
                        open(p)
                    } label: {
                        WalkPlaceRow(place: p)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .card()
    }

    private func open(_ p: KuwaitPlace) {
        let q: String = p.query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? p.query
        if let url = URL(string: "http://maps.apple.com/?q=" + q) { openURL(url) }
    }

    static func advice(month: Int) -> String {
        switch month {
        case 5...9:
            return gw("الصيف حار: امشي قبل 6:30 الصبح أو بعد المغرب بساعة، أو داخل المولات. تجنّبي من 11 الظهر إلى 5 العصر، واشربي كوب ماء قبل المشي وبعده.",
                      "الصيف حار: امشِ قبل 6:30 الصبح أو بعد المغرب بساعة، أو داخل المولات. تجنّب من 11 الظهر إلى 5 العصر، واشرب كوب ماء قبل المشي وبعده.")
        case 12, 1, 2:
            return gw("الجو حلو: الظهر والعصر ممتازين للمشي برّا. البسي طبقات خفيفة تنشالها إذا دفيتي.",
                      "الجو حلو: الظهر والعصر ممتازين للمشي برّا. البس طبقات خفيفة تنشال إذا دفيت.")
        default:
            return gw("الجو معتدل: أحلى وقت قبل المغرب بساعة أو الصبح بدري. إذا فيه غبار (طوز) امشي داخل مول أو على السير.",
                      "الجو معتدل: أحلى وقت قبل المغرب بساعة أو الصبح بدري. إذا فيه غبار (طوز) امشِ داخل مول أو على السير.")
        }
    }
}

private struct WalkSunRow: View {
    let rise: Date
    let set: Date
    let summer: Bool

    var body: some View {
        let best: String = summer
            ? "أفضل وقت: " + KuwaitSun.time(rise) + " – " + KuwaitSun.time(rise.addingTimeInterval(75 * 60))
                + "، أو بعد " + KuwaitSun.time(set.addingTimeInterval(60 * 60))
            : "أفضل وقت: " + KuwaitSun.time(set.addingTimeInterval(-90 * 60)) + " – " + KuwaitSun.time(set)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 14) {
                Label("الشروق " + KuwaitSun.time(rise), systemImage: "sunrise.fill")
                Label("الغروب " + KuwaitSun.time(set), systemImage: "sunset.fill")
            }
            .font(.subheadline.weight(.semibold))
            Text(best)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.good)
        }
    }
}

private struct WalkPlaceRow: View {
    let place: KuwaitPlace

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: place.icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(place.indoor ? Theme.water : Theme.good)
                .frame(width: 34, height: 34)
                .background((place.indoor ? Theme.water : Theme.good).opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(place.name).font(.subheadline.weight(.semibold))
                Text(place.detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "map")
                .foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Challenges and journeys

struct WalkJourney: Identifiable {
    let place: String
    let km: Double
    var id: String { place }

    static let all: [WalkJourney] = [
        WalkJourney(place: "الجهراء", km: 32),
        WalkJourney(place: "الخيران", km: 100),
        WalkJourney(place: "البصرة", km: 160),
        WalkJourney(place: "الدمام", km: 400),
        WalkJourney(place: "الرياض", km: 680),
        WalkJourney(place: "مكة المكرمة", km: 1450),
    ]
}

/// Every day's kilometres kept on the phone for good (the saved log keeps 60 days), so the journeys add up.
enum WalkJourneyStore {
    static let key = "walkJourneyDays"
    static let doneKey = "walkJourneyDone"

    static func merge(_ days: [StepHistoryDay], person: WalkBody) -> Double {
        var saved: [String: Double] = (UserDefaults.standard.dictionary(forKey: key) as? [String: Double]) ?? [:]
        for d in days where d.steps > 0 {
            let km: Double = person.distance(steps: d.steps, measured: d.metres).metres / 1000
            let k: String = Fmt.dayKey(d.date)
            saved[k] = max(saved[k] ?? 0, km)
        }
        UserDefaults.standard.set(saved, forKey: key)
        return saved.values.reduce(0, +)
    }

    static func total(_ days: [StepHistoryDay], person: WalkBody) -> Double {
        days.reduce(0) { $0 + person.distance(steps: $1.steps, measured: $1.metres).metres / 1000 }
    }

    /// Celebrates a journey she has just finished (once each).
    static func celebrate(total: Double) {
        let done: Int = UserDefaults.standard.integer(forKey: doneKey)
        let reached: Int = WalkJourney.all.filter { $0.km <= total }.count
        guard reached > done else { return }
        UserDefaults.standard.set(reached, forKey: doneKey)
        let j = WalkJourney.all[reached - 1]
        Celebrations.shared.show(Celebration(kind: .goal, title: gw("وصلتي ", "وصلت ") + j.place + "!",
                                             subtitle: gw("مشيتي ", "مشيت ") + Fmt.n(j.km) + " كم من الكويت إلى " + j.place,
                                             icon: "map.fill"))
    }
}

struct WalkChallengesCard: View {
    @EnvironmentObject var store: Store
    @ObservedObject var counter: StepCounter
    @ObservedObject var walk: WalkTracker
    let person: WalkBody
    @State private var journeyKm: Double = 0
    static let monthGoalKm: Double = 100

    var body: some View {
        let log: ActivityLog = store.demo ? ActivityDemo.log : store.d.activity
        let walks: [WalkRecord] = store.demo ? walk.demoWalks + log.walks : log.walks
        let records = WalkRecords.make(walks: walks, log: log, person: person)
        let month: Double = WalkChallengesCard.monthKm(counter: counter, log: log, person: person)
        let next: WalkJourney? = WalkJourney.all.first { $0.km > journeyKm }
        let done: [WalkJourney] = WalkJourney.all.filter { $0.km <= journeyKm }
        return VStack(alignment: .leading, spacing: 14) {
            Label("التحديات والرحلات", systemImage: "trophy.fill")
                .font(.headline)
                .foregroundStyle(Theme.carbs)
            WalkStreakRow(streak: records.streak, best: records.bestStreak, goal: WalkRecords.stepGoal)
            WalkProgressRow(icon: "calendar", color: Theme.primary,
                            title: "تحدي الشهر: 100 كم",
                            value: Fmt.n(month, digits: 1) + " / 100 كم",
                            progress: month / WalkChallengesCard.monthGoalKm)
            if let j = next {
                WalkProgressRow(icon: "map.fill", color: Theme.good,
                                title: "رحلة: من الكويت إلى " + j.place,
                                value: Fmt.n(journeyKm, digits: 1) + " / " + Fmt.n(j.km) + " كم",
                                progress: journeyKm / j.km)
            } else {
                Text(gw("خلّصتي كل الرحلات ووصلتي مكة المكرمة مشياً!", "خلّصت كل الرحلات ووصلت مكة المكرمة مشياً!"))
                    .font(.subheadline.weight(.semibold))
            }
            if !done.isEmpty {
                Text(gw("وصلتي: ", "وصلت: ") + done.map { $0.place }.joined(separator: "، "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("المسافات تقريبية بالطريق من مدينة الكويت، وكل خطواتك تنحسب فيها.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .card()
        .onAppear(perform: refresh)
        .onChange(of: counter.today) { _ in refresh() }
    }

    private func refresh() {
        let log: ActivityLog = store.demo ? ActivityDemo.log : store.d.activity
        let days: [StepHistoryDay] = StepHistory.days(60, counter: counter, log: log)
        if store.demo {
            journeyKm = WalkJourneyStore.total(days, person: person)
        } else {
            journeyKm = WalkJourneyStore.merge(days, person: person)
            WalkJourneyStore.celebrate(total: journeyKm)
        }
    }

    static func monthKm(counter: StepCounter, log: ActivityLog, person: WalkBody, now: Date = Date()) -> Double {
        let day: Int = Fmt.calendar.component(.day, from: now)
        let days: [StepHistoryDay] = StepHistory.days(day, counter: counter, log: log, now: now)
        return WalkJourneyStore.total(days, person: person)
    }
}

private struct WalkStreakRow: View {
    let streak: Int
    let best: Int
    let goal: Int

    var body: some View {
        let title: String = streak > 0 ? WalkFmt.dayCount(streak) + " متتالية" : gw("ابدئي سلسلتك اليوم", "ابدأ سلسلتك اليوم")
        let detail: String = gw("أيام وصلتي فيها ", "أيام وصلت فيها ") + StepFmt.steps(goal) + " خطوة · أفضل سلسلة " + WalkFmt.dayCount(max(best, streak))
        return HStack(spacing: 12) {
            Image(systemName: "flame.fill")
                .font(.title3)
                .foregroundStyle(Theme.carbs)
                .frame(width: 40, height: 40)
                .background(Theme.carbs.opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.bold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }
}

private struct WalkProgressRow: View {
    let icon: String
    let color: Color
    let title: String
    let value: String
    let progress: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(title, systemImage: icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(color)
                Spacer(minLength: 4)
                Text(value)
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
            }
            ProgressView(value: min(max(progress, 0), 1))
                .tint(color)
        }
    }
}
