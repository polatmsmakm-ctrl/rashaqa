import SwiftUI

/// The groups of the «الإنجازات» screen.
enum AwardGroup: String, CaseIterable, Identifiable {
    case logging, training, body, habits

    var id: String { rawValue }

    var title: String {
        switch self {
        case .logging: return "التسجيل"
        case .training: return "التمارين"
        case .body: return "الجسم والوزن"
        case .habits: return "العادات اليومية"
        }
    }

    var color: Color {
        switch self {
        case .logging: return Theme.carbs
        case .training: return Theme.good
        case .body: return Theme.primary
        case .habits: return Theme.water
        }
    }
}

/// One badge with how far she is from it. Badges are never unlocked by hand: they come from her data.
struct Award: Identifiable {
    let id: String
    let group: AwardGroup
    let title: String
    /// How to earn it, addressed to her.
    let how: String
    /// What she did, for the celebration.
    let done: String
    let icon: String
    let kind: Celebration.Kind
    let target: Double
    /// Progress shown under a locked badge.
    let value: Double
    /// The day she first reached it; nil while locked.
    let reachedDay: String?
    var unit: String = ""
    var digits: Int = 0

    var earned: Bool { reachedDay != nil }

    var progress: Double { target > 0 ? min(max(value / target, 0), 1) : 0 }

    /// "3 من 7", "2.4 من 3.5 كغ"
    var progressText: String {
        let v = min(value, target)
        var s = Fmt.n(v, digits: digits) + " من " + Fmt.n(target, digits: digits)
        if !unit.isEmpty { s += " " + unit }
        return s
    }

    var celebration: Celebration {
        Celebration(kind: kind, title: title, subtitle: done, icon: icon)
    }
}

enum AwardCatalog {
    /// Every badge, in the order of the screen.
    static func all(_ s: AwardStats) -> [Award] {
        var out: [Award] = []
        out += logging(s)
        out += training(s)
        out += body(s)
        out += habits(s)
        return out
    }

    /// A badge reached when a track gets to `target`.
    private static func make(_ id: String, _ group: AwardGroup, _ title: String, how: String, done: String,
                             icon: String, kind: Celebration.Kind = .achievement,
                             track: AwardTrack, target: Int, live: Int? = nil) -> Award {
        Award(id: id, group: group, title: title, how: how, done: done, icon: icon, kind: kind,
              target: Double(target), value: Double(live ?? track.best), reachedDay: track.day(reaching: target))
    }

    private static func logging(_ s: AwardStats) -> [Award] {
        var out: [Award] = []
        out.append(make("food-1", .logging, "البداية",
                        how: gw("سجّلي أول وجبة.", "سجّل أول وجبة."),
                        done: gw("سجّلتِ أول وجبة. هكذا تبدأ الرحلة!", "سجّلت أول وجبة. هكذا تبدأ الرحلة!"),
                        icon: "fork.knife", track: s.food, target: 1))
        let streaks: [(Int, String, String)] = [
            (3, "3 أيام متتالية", "flame"),
            (7, "7 أيام متتالية", "flame.fill"),
            (14, "14 يومًا متتاليًا", "flame.fill"),
            (30, "30 يومًا متتاليًا", "flame.circle.fill"),
            (100, "100 يوم متتالٍ", "crown.fill"),
        ]
        for x in streaks {
            let n = AwardText.days(x.0)
            out.append(make("food-streak-" + Fmt.int(x.0), .logging, x.1,
                            how: gw("سجّلي أكلكِ " + n + " متتالية دون انقطاع.", "سجّل أكلك " + n + " متتالية دون انقطاع."),
                            done: gw("سجّلتِ أكلكِ " + n + " متتالية. استمري!", "سجّلت أكلك " + n + " متتالية. استمر!"),
                            icon: x.2, kind: .streak, track: s.foodRun, target: x.0, live: s.foodRun.current))
        }
        return out
    }

    private static func training(_ s: AwardStats) -> [Award] {
        var out: [Award] = []
        let counts: [(Int, String, String)] = [
            (1, "أول تمرين", "figure.strengthtraining.traditional"),
            (10, "10 تمارين", "dumbbell.fill"),
            (25, "25 تمرينًا", "dumbbell.fill"),
            (50, "50 تمرينًا", "bolt.fill"),
            (100, "100 تمرين", "trophy.fill"),
        ]
        for x in counts {
            let how = x.0 == 1 ? gw("أنهي أول تمرين.", "أنهِ أول تمرين.")
                : gw("أنهي " + x.1 + ".", "أنهِ " + x.1 + ".")
            let done = x.0 == 1 ? gw("أنهيتِ أول تمرين. البداية أصعب خطوة!", "أنهيت أول تمرين. البداية أصعب خطوة!")
                : gw("أنهيتِ " + x.1 + ". قوّتكِ تكبر!", "أنهيت " + x.1 + ". قوّتك تكبر!")
            out.append(make("workout-" + Fmt.int(x.0), .training, x.1, how: how, done: done,
                            icon: x.2, track: s.workouts, target: x.0))
        }
        if s.plannedPerWeek > 0 || s.fullWeeks.best > 0 {
            out.append(make("week-full-1", .training, "أسبوع مكتمل",
                            how: gw("أنهي كل تمارين الأسبوع المخطط لها.", "أنهِ كل تمارين الأسبوع المخطط لها."),
                            done: gw("أنهيتِ كل تمارين الأسبوع. التزام رائع!", "أنهيت كل تمارين الأسبوع. التزام رائع!"),
                            icon: "checkmark.seal.fill", track: s.fullWeeks, target: 1))
            for n in [4, 8] {
                let w = AwardText.weeks(n)
                out.append(make("week-run-" + Fmt.int(n), .training, w + " متتالية",
                                how: gw("أنهي كل تمارين الأسبوع " + w + " متتالية.", "أنهِ كل تمارين الأسبوع " + w + " متتالية."),
                                done: gw("أكملتِ برنامجكِ " + w + " متتالية!", "أكملت برنامجك " + w + " متتالية!"),
                                icon: n == 4 ? "calendar" : "star.circle.fill", kind: .streak,
                                track: s.weekRun, target: n, live: s.weekRun.current))
            }
        }
        out.append(make("record-1", .training, "أول رقم قياسي",
                        how: gw("ارفعي في تمرين ما وزنًا أثقل من كل مرة سابقة.", "ارفع في تمرين ما وزنًا أثقل من كل مرة سابقة."),
                        done: gw("رفعتِ وزنًا أثقل من أي مرة سابقة!", "رفعت وزنًا أثقل من أي مرة سابقة!"),
                        icon: "trophy.fill", kind: .record, track: s.records, target: 1))
        out.append(make("record-10", .training, "10 أرقام قياسية",
                        how: gw("حطّمي أرقامكِ القياسية 10 مرات.", "حطّم أرقامك القياسية 10 مرات."),
                        done: gw("حطّمتِ أرقامكِ 10 مرات. أنتِ أقوى من قبل!", "حطّمت أرقامك 10 مرات. أنت أقوى من قبل!"),
                        icon: "crown.fill", kind: .record, track: s.records, target: 10))
        return out
    }

    private static func body(_ s: AwardStats) -> [Award] {
        var out: [Award] = []
        out.append(make("weigh-1", .body, "متابعة الوزن",
                        how: gw("سجّلي وزنكِ مرة بعد البداية.", "سجّل وزنك مرة بعد البداية."),
                        done: gw("سجّلتِ وزنكِ لتتابعي تقدّمكِ.", "سجّلت وزنك لتتابع تقدّمك."),
                        icon: "scalemass.fill", track: s.weighIns, target: 1))
        out.append(make("weigh-run-4", .body, "وزن كل أسبوع",
                        how: gw("سجّلي وزنكِ مرة كل أسبوع 4 أسابيع متتالية.", "سجّل وزنك مرة كل أسبوع 4 أسابيع متتالية."),
                        done: gw("سجّلتِ وزنكِ 4 أسابيع متتالية. متابعة منتظمة!", "سجّلت وزنك 4 أسابيع متتالية. متابعة منتظمة!"),
                        icon: "calendar.circle.fill", kind: .streak, track: s.weighRun, target: 4, live: s.weighRun.current))
        out.append(make("measure-1", .body, "أول قياس",
                        how: gw("سجّلي قياسات جسمكِ.", "سجّل قياسات جسمك."),
                        done: gw("سجّلتِ أول قياس. الآن سترين التغيّر بالأرقام.", "سجّلت أول قياس. الآن سترى التغيّر بالأرقام."),
                        icon: "ruler.fill", track: s.measures, target: 1))
        out.append(make("measure-5", .body, "5 قياسات",
                        how: gw("سجّلي قياساتكِ 5 مرات.", "سجّل قياساتك 5 مرات."),
                        done: gw("سجّلتِ قياساتكِ 5 مرات. متابعة دقيقة!", "سجّلت قياساتك 5 مرات. متابعة دقيقة!"),
                        icon: "ruler", track: s.measures, target: 5))
        out.append(make("photo-1", .body, "أول صور",
                        how: gw("التقطي أول صور للتقدّم.", "التقط أول صور للتقدّم."),
                        done: gw("التقطتِ أول صور. ستفرحين بالمقارنة لاحقًا!", "التقطت أول صور. ستفرح بالمقارنة لاحقًا!"),
                        icon: "camera.fill", track: s.photos, target: 1))
        out.append(make("photo-4", .body, "4 جلسات تصوير",
                        how: gw("صوّري تقدّمكِ في 4 أيام مختلفة.", "صوّر تقدّمك في 4 أيام مختلفة."),
                        done: gw("صوّرتِ تقدّمكِ 4 مرات. قارني الفرق!", "صوّرت تقدّمك 4 مرات. قارن الفرق!"),
                        icon: "photo.on.rectangle", track: s.photos, target: 4))
        if let w = s.weight { out += weight(w) }
        return out
    }

    /// One badge per kilogram toward the goal (every 5 past 10), halfway, and the goal itself.
    private static func weight(_ w: WeightTrack) -> [Award] {
        var out: [Award] = []
        let up = w.direction > 0
        var marks: [Int] = []
        var k = 1
        while Double(k) < w.total - 0.05 {
            marks.append(k)
            k += k < 10 ? 1 : 5
        }
        let goalText = Fmt.n(w.goal, digits: 1) + " كغ"
        for m in marks {
            let kilos = AwardText.kilos(m)
            let title = m == 1 ? (up ? "أول كيلوغرام" : "أول كيلوغرام أقل") : kilos + (up ? " زيادة" : " أقل")
            let how = up ? gw("زيدي " + kilos + " عن وزن البداية.", "زد " + kilos + " عن وزن البداية.")
                : gw("أنقصي " + kilos + " من وزن البداية.", "أنقص " + kilos + " من وزن البداية.")
            let done = up ? gw("زاد وزنكِ " + kilos + " نحو هدفكِ!", "زاد وزنك " + kilos + " نحو هدفك!")
                : gw("نقص وزنكِ " + kilos + " نحو هدفكِ!", "نقص وزنك " + kilos + " نحو هدفك!")
            var a = Award(id: "weight-" + (up ? "up-" : "down-") + Fmt.int(m), group: .body, title: title,
                          how: how, done: done, icon: up ? "arrow.up.circle.fill" : "arrow.down.circle.fill",
                          kind: .achievement, target: Double(m), value: w.best,
                          reachedDay: w.day(reaching: Double(m)))
            a.unit = "كغ"
            a.digits = 1
            out.append(a)
        }
        let tag = Fmt.int(Int((w.goal * 10).rounded()))
        if w.total >= 2 {
            var half = Award(id: "weight-half-" + tag, group: .body, title: "منتصف الطريق",
                             how: gw("اقطعي نصف المسافة إلى وزنكِ المستهدف " + goalText + ".",
                                     "اقطع نصف المسافة إلى وزنك المستهدف " + goalText + "."),
                             done: gw("قطعتِ نصف الطريق إلى هدفكِ. النصف الآخر أقرب مما تظنين!",
                                      "قطعت نصف الطريق إلى هدفك. النصف الآخر أقرب مما تظن!"),
                             icon: "flag.fill", kind: .goal, target: w.total / 2, value: w.best,
                             reachedDay: w.day(reaching: w.total / 2))
            half.unit = "كغ"
            half.digits = 1
            out.append(half)
        }
        var goal = Award(id: "weight-goal-" + tag, group: .body, title: "الوزن المستهدف",
                         how: gw("صِلي إلى وزنكِ المستهدف " + goalText + ".", "صِل إلى وزنك المستهدف " + goalText + "."),
                         done: gw("وصلتِ إلى وزنكِ المستهدف " + goalText + ". فخورون بكِ!",
                                  "وصلت إلى وزنك المستهدف " + goalText + ". فخورون بك!"),
                         icon: "star.fill", kind: .goal, target: w.total, value: w.best,
                         reachedDay: w.day(reaching: w.total))
        goal.unit = "كغ"
        goal.digits = 1
        out.append(goal)
        return out
    }

    private static func habits(_ s: AwardStats) -> [Award] {
        var out: [Award] = []
        for n in [7, 30] {
            let d = AwardText.days(n)
            out.append(make("water-" + Fmt.int(n), .habits, n == 7 ? "7 أيام ارتواء" : "30 يومًا من الارتواء",
                            how: gw("اشربي هدفكِ من الماء " + d + ".", "اشرب هدفك من الماء " + d + "."),
                            done: gw("شربتِ هدفكِ من الماء " + d + ". جسمكِ يشكركِ!", "شربت هدفك من الماء " + d + ". جسمك يشكرك!"),
                            icon: n == 7 ? "drop.fill" : "drop.circle.fill", track: s.water, target: n))
        }
        for n in [7, 30] {
            let d = AwardText.days(n)
            out.append(make("protein-" + Fmt.int(n), .habits, n == 7 ? "بروتين كافٍ 7 أيام" : "30 يومًا من البروتين",
                            how: gw("بلغي هدف البروتين " + d + ".", "ابلغ هدف البروتين " + d + "."),
                            done: gw("بلغتِ هدف البروتين " + d + ". عضلاتكِ تشكركِ!", "بلغت هدف البروتين " + d + ". عضلاتك تشكرك!"),
                            icon: "bolt.heart.fill", track: s.protein, target: n))
        }
        for n in [7, 30] {
            let d = AwardText.days(n)
            out.append(make("steps-" + Fmt.int(n), .habits, n == 7 ? "7 أيام نشاط" : "30 يومًا من المشي",
                            how: gw("حقّقي هدف الخطوات " + d + ".", "حقّق هدف الخطوات " + d + "."),
                            done: gw("حقّقتِ هدف الخطوات " + d + ". خطوة بخطوة!", "حقّقت هدف الخطوات " + d + ". خطوة بخطوة!"),
                            icon: "figure.walk", track: s.steps, target: n))
        }
        return out
    }
}

// MARK: - Unlocking

enum AwardsEngine {
    /// Unlocks what her data has earned and celebrates the new ones. The first check (after
    /// installing this version, or on a new phone) marks everything already earned without a
    /// celebration. In demo mode nothing is celebrated.
    static func check(_ store: Store, now: Date = Date()) {
        guard store.d.profile != nil else { return }
        let stats = AwardStats.make(store, now: now)
        var state = store.d.awards
        let quiet = !state.seeded || store.demo
        var fresh: [Celebration] = []
        for a in AwardCatalog.all(stats) {
            guard let day = a.reachedDay, state.unlocked[a.id] == nil else { continue }
            if quiet {
                state.unlocked[a.id] = Fmt.date(day) ?? now
            } else {
                state.unlocked[a.id] = now
                fresh.append(a.celebration)
            }
        }
        for g in MeasureGoalStatus.all(store.d) where g.reached && state.unlocked[g.id] == nil {
            state.unlocked[g.id] = now
            if !quiet { fresh.append(g.celebration) }
        }
        state.seeded = true
        guard state != store.d.awards else { return }
        store.d.awards = state
        celebrate(fresh)
    }

    /// Marks reached measurement goals as done without a celebration (a goal she set that is
    /// already met).
    static func markReachedGoals(_ d: inout AppData, now: Date = Date()) {
        for g in MeasureGoalStatus.all(d) where g.reached && d.awards.unlocked[g.id] == nil {
            d.awards.unlocked[g.id] = now
        }
    }

    /// One or two at a time; more at once (a restored backup) become one summary.
    private static func celebrate(_ list: [Celebration]) {
        guard !list.isEmpty else { return }
        if list.count <= 2 {
            for c in list { Celebrations.shared.show(c) }
            return
        }
        let n = AwardText.badges(list.count)
        Celebrations.shared.show(Celebration(kind: .achievement,
                                             title: n + " جديدة!",
                                             subtitle: gw("أحسنتِ! افتحي «الإنجازات» لتريها كلها.",
                                                          "أحسنت! افتح «الإنجازات» لتراها كلها."),
                                             icon: "medal.fill"))
    }

    /// Title and icon of an unlocked id, for lists such as the monthly report.
    static func names(_ store: Store, stats: AwardStats) -> [String: (title: String, icon: String)] {
        var out: [String: (title: String, icon: String)] = [:]
        for a in AwardCatalog.all(stats) { out[a.id] = (a.title, a.icon) }
        for g in MeasureGoalStatus.all(store.d) { out[g.id] = (g.title, "target") }
        return out
    }
}

/// A badge with its unlock date, for the screens.
struct AwardItem: Identifiable {
    let award: Award
    let date: Date?

    var id: String { award.id }
    var unlocked: Bool { date != nil || award.earned }
}

/// The badges as the screens show them: from her data, with the saved unlock dates.
struct AwardBoard {
    let stats: AwardStats
    let items: [AwardItem]

    init(_ store: Store) {
        self.init(store, stats: AwardStats.make(store))
    }

    init(_ store: Store, stats: AwardStats) {
        self.stats = stats
        let unlocked = store.d.awards.unlocked
        items = AwardCatalog.all(stats).map { a in
            AwardItem(award: a, date: unlocked[a.id] ?? a.reachedDay.flatMap { Fmt.date($0) })
        }
    }

    var unlockedCount: Int { items.filter { $0.unlocked }.count }

    func items(in group: AwardGroup) -> [AwardItem] { items.filter { $0.award.group == group } }

    /// The locked badge she is closest to.
    var next: AwardItem? {
        let locked = items.filter { !$0.unlocked }
        return locked.max { a, b in
            if a.award.progress != b.award.progress { return a.award.progress < b.award.progress }
            return a.award.target > b.award.target
        }
    }

    /// The newest unlocked badge.
    var latest: AwardItem? {
        items.filter { $0.date != nil }.max { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }
    }
}
