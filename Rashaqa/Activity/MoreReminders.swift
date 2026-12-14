import Foundation
import UserNotifications

// MARK: - Model

/// A reminder at a set time, every day or on chosen weekdays.
struct TimedReminder: Codable, Equatable {
    var on = false
    var hour: Int
    var minute: Int
    /// Weekdays it rings on, 1 = Sunday … 7 = Saturday. Only the weigh-in uses it.
    var days: [Int]? = nil
}

/// The reminders added after water and workouts. Each lives in an optional field of
/// `Reminders` (nil = off, at its usual time); read and write them as `reminders[.lunch]`.
enum ReminderKind: String, CaseIterable, Identifiable {
    case breakfast, lunch, dinner, weighIn, protein

    var id: String { rawValue }

    /// The plan meal a meal reminder names.
    var meal: Meal? {
        switch self {
        case .breakfast: return .breakfast
        case .lunch: return .lunch
        case .dinner: return .dinner
        case .weighIn, .protein: return nil
        }
    }

    var defaultValue: TimedReminder {
        switch self {
        case .breakfast: return TimedReminder(on: false, hour: 8, minute: 30)
        case .lunch: return TimedReminder(on: false, hour: 13, minute: 30)
        case .dinner: return TimedReminder(on: false, hour: 19, minute: 30)
        // Sunday, Wednesday and Friday: the weekly check-in needs three weigh-ins.
        case .weighIn: return TimedReminder(on: false, hour: 7, minute: 30, days: [1, 4, 6])
        // in the evening, with what is left of the day's protein (Food/ProteinNudge.swift)
        case .protein: return TimedReminder(on: false, hour: 18, minute: 0)
        }
    }

    var title: String {
        switch self {
        case .breakfast: return "تذكير الفطور"
        case .lunch: return "تذكير الغداء"
        case .dinner: return "تذكير العشاء"
        case .weighIn: return "تذكير الوزن"
        case .protein: return "تذكير البروتين مساءً"
        }
    }

    var detail: String {
        switch self {
        case .breakfast, .lunch, .dinner: return gw("يذكّركِ بوجبة جدولكِ لهذا اليوم", "يذكّرك بوجبة جدولك لهذا اليوم")
        case .weighIn: return "قبل الأكل، 3 مرات في الأسبوع للمتابعة"
        case .protein: return gw("يخبركِ بما تبقّى من بروتين اليوم، ولا يرنّ إذا أكملتِه",
                                 "يخبرك بما تبقّى من بروتين اليوم، ولا يرنّ إذا أكملته")
        }
    }

    var icon: String {
        switch self {
        case .breakfast: return "sunrise.fill"
        case .lunch: return "sun.max.fill"
        case .dinner: return "moon.stars.fill"
        case .weighIn: return "scalemass.fill"
        case .protein: return "bolt.heart.fill"
        }
    }
}

extension Reminders {
    subscript(kind: ReminderKind) -> TimedReminder {
        get {
            let saved: TimedReminder?
            switch kind {
            case .breakfast: saved = breakfast
            case .lunch: saved = lunch
            case .dinner: saved = dinner
            case .weighIn: saved = weighIn
            case .protein: saved = protein
            }
            return saved ?? kind.defaultValue
        }
        set {
            switch kind {
            case .breakfast: breakfast = newValue
            case .lunch: lunch = newValue
            case .dinner: dinner = newValue
            case .weighIn: weighIn = newValue
            case .protein: protein = newValue
            }
        }
    }

    /// The weekdays the weigh-in rings on, sorted, never empty.
    var weighInDays: [Int] {
        let days = (self[.weighIn].days ?? []).filter { $0 >= 1 && $0 <= 7 }
        let unique = Array(Set(days)).sorted()
        return unique.isEmpty ? (ReminderKind.weighIn.defaultValue.days ?? [1, 4, 6]) : unique
    }

    /// What the screenshots show: a few reminders on. Demo data is never scheduled.
    static var demo: Reminders {
        var r = Reminders()
        r.water = true
        r.workout = true
        r[.lunch].on = true
        r[.weighIn].on = true
        return r
    }
}

// MARK: - Scheduling

extension Notifier {
    /// Every identifier the newer reminders can use: one per meal and weekday (21, so each
    /// names that day's plan meal), up to 7 weigh-ins and one protein nudge. With water (6)
    /// and workouts (up to 7) that is at most 42 of the 64 notifications iOS keeps pending.
    static var moreIds: [String] {
        var ids: [String] = []
        for kind in ReminderKind.allCases {
            for weekday in 0...7 { ids.append(identifier(kind, weekday: weekday)) }
        }
        return ids
    }

    /// "lunch-3" for a weekly reminder, "protein" for a daily one (weekday 0).
    static func identifier(_ kind: ReminderKind, weekday: Int) -> String {
        weekday == 0 ? kind.rawValue : kind.rawValue + "-" + String(weekday)
    }

    /// Schedules the meal, weigh-in and protein reminders. Called at the end of `apply`.
    static func applyMore(_ r: Reminders, plan: [PlanDay], food: (String) -> Food?) {
        center.removePendingNotificationRequests(withIdentifiers: moreIds)

        for kind in [ReminderKind.breakfast, .lunch, .dinner] {
            let t = r[kind]
            guard t.on, let meal = kind.meal else { continue }
            // The text is fixed when it is scheduled, so each weekday gets its own,
            // naming that day's meal from the plan.
            for weekday in 1...7 {
                let dish = dishName(meal, weekday: weekday, plan: plan, food: food)
                let text = mealText(meal, dish: dish)
                add(kind, weekday: weekday, hour: t.hour, minute: t.minute,
                    content: content(text.title, text.body, thread: "meals"))
            }
        }

        let weigh = r[.weighIn]
        if weigh.on {
            for weekday in r.weighInDays {
                add(.weighIn, weekday: weekday, hour: weigh.hour, minute: weigh.minute,
                    content: content("وقت الوزن", gw("زني نفسكِ الآن قبل الأكل ⚖️ وسجّلي الرقم في رشاقة.", "زن نفسك الآن قبل الأكل ⚖️ وسجّل الرقم في رشاقة."), thread: "weight"))
            }
        }

        // The protein nudge says how much is left today, so Food/ProteinNudge.swift schedules it
        // from the log ("proteinNudge-N"); this also re-applies the Ramadan water reminders.
        // Until a view with `.foodNudges()` has appeared, the plain daily one stands in.
        let protein = r[.protein]
        if protein.on && !FoodNudges.isAttached {
            add(.protein, weekday: 0, hour: protein.hour, minute: protein.minute,
                content: content(gw("لا تنسي البروتين 💪", "لا تنسَ البروتين 💪"),
                                 gw("إذا تبقّى لكِ بروتين اليوم، فزبادي يوناني أو بيضتان أو علبة تونة تُكمل الهدف.",
                                    "إذا تبقّى لك بروتين اليوم، فزبادي يوناني أو بيضتان أو علبة تونة تُكمل الهدف."),
                                 thread: "protein"))
        }
        FoodNudges.refreshSoon()
    }

    /// Changes whenever these reminders would be scheduled differently, so the store
    /// re-schedules them: their settings, and the plan meals they name while one is on.
    static func moreSignature(_ r: Reminders, plan: [PlanDay]) -> String {
        var parts: [String] = []
        for kind in ReminderKind.allCases {
            let t = r[kind]
            let days = (t.days ?? []).map { String($0) }.joined(separator: ".")
            parts.append("\(kind.rawValue)=\(t.on):\(t.hour):\(t.minute):\(days)")
        }
        var meals: [Meal] = []
        for kind in ReminderKind.allCases {
            if r[kind].on, let m = kind.meal { meals.append(m) }
        }
        if !meals.isEmpty {
            for day in plan {
                for m in day.meals where meals.contains(m.kind) {
                    parts.append(m.items.map { $0.food }.joined(separator: ","))
                }
            }
        }
        return parts.joined(separator: "|")
    }

    /// "صدر دجاج مشوي مع رز بسمتي مطبوخ": the first two main foods of that day's plan meal,
    /// leaving out vegetables, salads and oils. nil when the plan has no such meal.
    static func dishName(_ meal: Meal, weekday: Int, plan: [PlanDay], food: (String) -> Food?) -> String? {
        let index = weekday - 1
        guard plan.indices.contains(index),
              let planMeal = plan[index].meals.first(where: { $0.kind == meal }) else { return nil }
        var names: [String] = []
        for item in planMeal.items {
            guard let f = food(item.food) else { continue }
            if f.kcal < 40 || f.kcal > 700 { continue }
            names.append(f.name)
            if names.count == 2 { break }
        }
        if names.isEmpty, let first = planMeal.items.first, let f = food(first.food) {
            names.append(f.name)
        }
        return names.isEmpty ? nil : names.joined(separator: " مع ")
    }

    static func mealText(_ meal: Meal, dish: String?) -> (title: String, body: String) {
        let title: String
        let today: String
        switch meal {
        case .breakfast:
            title = "وقت الفطور ☀️"
            today = "فطور اليوم"
        case .lunch:
            title = "وقت الغداء 🍽️"
            today = "غداء اليوم"
        case .dinner:
            title = "وقت العشاء 🌙"
            today = "عشاء اليوم"
        case .snack:
            title = "وقت الوجبة الخفيفة 🍎"
            today = "وجبة اليوم الخفيفة"
        }
        if let dish = dish, !dish.isEmpty {
            return (title, today + ": " + dish + gw(". لا تنسي تسجيل أكلكِ.", ". لا تنسَ تسجيل أكلك."))
        }
        return (title, gw("لا تنسي تسجيل أكلكِ في رشاقة.", "لا تنسَ تسجيل أكلك في رشاقة."))
    }

    private static func content(_ title: String, _ body: String, thread: String) -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = .default
        c.threadIdentifier = thread
        return c
    }

    /// A repeating reminder: weekly on `weekday` (1 = Sunday), or daily when it is 0.
    private static func add(_ kind: ReminderKind, weekday: Int, hour: Int, minute: Int,
                            content: UNMutableNotificationContent) {
        var comps = DateComponents()
        if weekday > 0 { comps.weekday = weekday }
        comps.hour = hour
        comps.minute = minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        center.add(UNNotificationRequest(identifier: identifier(kind, weekday: weekday),
                                         content: content, trigger: trigger))
    }
}
