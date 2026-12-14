import Foundation

// The saved data of the Food section. Each type reads leniently (every field optional on
// reading), so files from older or newer versions still open.

// MARK: - Saved meals («وجباتي المعتادة»)

/// One food of a saved meal, with its values at the saved amount (used when the food is gone).
struct SavedMealItem: Codable, Hashable, Identifiable {
    var id = UUID()
    var foodId: String
    var name: String
    var grams: Double
    var liquid = false
    var kcal: Double
    var p: Double
    var c: Double
    var f: Double

    init(foodId: String, name: String, grams: Double, liquid: Bool, kcal: Double, p: Double, c: Double, f: Double) {
        self.foodId = foodId
        self.name = name
        self.grams = grams
        self.liquid = liquid
        self.kcal = kcal
        self.p = p
        self.c = c
        self.f = f
    }

    init(entry e: LogEntry, liquid: Bool) {
        self.init(foodId: e.foodId, name: e.name, grams: e.grams, liquid: liquid,
                  kcal: e.kcal, p: e.p, c: e.c, f: e.f)
    }

    enum CodingKeys: String, CodingKey { case id, foodId, name, grams, liquid, kcal, p, c, f }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        foodId = (try? c.decodeIfPresent(String.self, forKey: .foodId)) ?? ""
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        grams = (try? c.decodeIfPresent(Double.self, forKey: .grams)) ?? 0
        liquid = (try? c.decodeIfPresent(Bool.self, forKey: .liquid)) ?? false
        kcal = (try? c.decodeIfPresent(Double.self, forKey: .kcal)) ?? 0
        p = (try? c.decodeIfPresent(Double.self, forKey: .p)) ?? 0
        self.c = (try? c.decodeIfPresent(Double.self, forKey: .c)) ?? 0
        f = (try? c.decodeIfPresent(Double.self, forKey: .f)) ?? 0
    }

    var macros: Macros { Macros(kcal: kcal, p: p, c: c, f: f) }
}

/// A named group of foods she eats often, logged with one tap.
struct SavedMeal: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    /// The meal it is usually eaten at; nil when any.
    var meal: Meal? = nil
    var items: [SavedMealItem]
    var created = Date()

    init(name: String, meal: Meal?, items: [SavedMealItem]) {
        self.name = name
        self.meal = meal
        self.items = items
    }

    enum CodingKeys: String, CodingKey { case id, name, meal, items, created }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        meal = try? c.decodeIfPresent(Meal.self, forKey: .meal)
        items = (try? c.decodeIfPresent([SavedMealItem].self, forKey: .items)) ?? []
        created = (try? c.decodeIfPresent(Date.self, forKey: .created)) ?? Date()
    }

    var macros: Macros { items.reduce(Macros.zero) { $0 + $1.macros } }
}

// MARK: - Shopping list

struct ShoppingExtra: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var checked = false

    init(name: String) { self.name = name }

    enum CodingKeys: String, CodingKey { case id, name, checked }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        checked = (try? c.decodeIfPresent(Bool.self, forKey: .checked)) ?? false
    }
}

/// What she ticked on the shopping list made from the meal plan.
struct ShoppingState: Codable, Equatable {
    /// Keys (food ids) of the plan items she ticked.
    var checked: [String] = []
    /// Keys she cleared with «مسح المحدد»; they stay off the list until it starts over.
    var hidden: [String] = []
    /// Things she added by hand.
    var extras: [ShoppingExtra] = []
    /// How many days ahead the list covers (3 or 7).
    var days = 7
    /// The day the current list started (yyyy-MM-dd); after a week the ticks start over.
    var since: String? = nil

    init() {}

    enum CodingKeys: String, CodingKey { case checked, hidden, extras, days, since }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        checked = (try? c.decodeIfPresent([String].self, forKey: .checked)) ?? []
        hidden = (try? c.decodeIfPresent([String].self, forKey: .hidden)) ?? []
        extras = (try? c.decodeIfPresent([ShoppingExtra].self, forKey: .extras)) ?? []
        days = (try? c.decodeIfPresent(Int.self, forKey: .days)) ?? 7
        since = try? c.decodeIfPresent(String.self, forKey: .since)
    }
}

// MARK: - Ramadan

/// Ramadan mode: meal names, the calorie split, water reminders between iftar and suhoor.
struct RamadanSettings: Codable, Equatable {
    var on = false
    /// First and last day of Ramadan (yyyy-MM-dd); nil uses the next Ramadan from the Umm al-Qura calendar.
    var start: String? = nil
    var end: String? = nil
    var iftarHour = 17
    var iftarMinute = 40
    var suhoorHour = 4
    var suhoorMinute = 15
    /// Moves the water reminders to the hours between iftar and suhoor.
    var moveWater = true

    init() {}

    enum CodingKeys: String, CodingKey {
        case on, start, end, iftarHour, iftarMinute, suhoorHour, suhoorMinute, moveWater
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        on = (try? c.decodeIfPresent(Bool.self, forKey: .on)) ?? false
        start = try? c.decodeIfPresent(String.self, forKey: .start)
        end = try? c.decodeIfPresent(String.self, forKey: .end)
        iftarHour = (try? c.decodeIfPresent(Int.self, forKey: .iftarHour)) ?? 17
        iftarMinute = (try? c.decodeIfPresent(Int.self, forKey: .iftarMinute)) ?? 40
        suhoorHour = (try? c.decodeIfPresent(Int.self, forKey: .suhoorHour)) ?? 4
        suhoorMinute = (try? c.decodeIfPresent(Int.self, forKey: .suhoorMinute)) ?? 15
        moveWater = (try? c.decodeIfPresent(Bool.self, forKey: .moveWater)) ?? true
    }

    /// The first and last day in effect: hers, or the next Ramadan.
    var range: (start: String, end: String) {
        if let s = start, let e = end { return (s, e) }
        let next = RamadanCalendar.next()
        return (start ?? Fmt.dayKey(next.start), end ?? Fmt.dayKey(next.end))
    }

    /// On, and `date` falls within the dates.
    func isActive(_ date: Date = Date()) -> Bool {
        guard on else { return false }
        let r = range
        let day = Fmt.dayKey(date)
        return day >= r.start && day <= r.end
    }

    /// Days until it starts; nil when it is not on, already started or more than 30 days away.
    func daysUntilStart(_ date: Date = Date()) -> Int? {
        guard on, let s = Fmt.date(range.start) else { return nil }
        let today = Fmt.calendar.startOfDay(for: date)
        let start = Fmt.calendar.startOfDay(for: s)
        guard let n = Fmt.calendar.dateComponents([.day], from: today, to: start).day, n > 0, n <= 30 else { return nil }
        return n
    }
}

// MARK: - Store helpers

extension Store {
    /// Ramadan mode is on and today is within its dates.
    var ramadanActive: Bool { d.ramadan.isActive(Date()) }

    /// The meal's name; in Ramadan the Ramadan names («الإفطار»، «السحور»…).
    func mealTitle(_ m: Meal) -> String {
        ramadanActive ? m.ramadanTitle : m.title
    }

    /// A plan meal's title, or its Ramadan name while Ramadan mode is active.
    func planMealTitle(_ m: PlanMeal) -> String {
        ramadanActive ? m.kind.ramadanTitle : m.title
    }

    /// The order the meals are shown in: the day's order, or the night's in Ramadan.
    var mealOrder: [Meal] {
        ramadanActive ? [.breakfast, .lunch, .snack, .dinner] : Meal.allCases
    }

    /// The meal to add to now; in Ramadan by the time of night.
    func currentMeal(_ date: Date = Date()) -> Meal {
        guard ramadanActive else { return Meal.current(date) }
        let h = Fmt.calendar.component(.hour, from: date)
        if h >= 1 && h < 12 { return .dinner }        // suhoor
        if h >= 21 || h < 1 { return .snack }        // after taraweeh
        let iftar = d.ramadan.iftarHour * 60 + d.ramadan.iftarMinute
        let now = h * 60 + Fmt.calendar.component(.minute, from: date)
        return now < iftar + 45 ? .breakfast : .lunch
    }

    /// Adds an entry that has no food behind it in the app (a meal photo, a saved meal whose
    /// food is gone). Nothing is added to "أكلاتي".
    @discardableResult
    func logDirect(name: String, foodId: String, grams: Double, liquid: Bool, macros m: Macros,
                   meal: Meal, day: String, source: String? = nil) -> LogEntry {
        let unit = liquid ? "مل" : "غ"
        let e = LogEntry(day: day, meal: meal, foodId: foodId, name: name, grams: grams,
                         amount: Fmt.n(grams) + " " + unit, kcal: m.kcal, p: m.p, c: m.c, f: m.f,
                         source: source)
        d.log.append(e)
        return e
    }

    /// Logs every food of a saved meal at `scale` times its amounts.
    func logSavedMeal(_ s: SavedMeal, scale: Double, meal: Meal, day: String) {
        let k = scale > 0 ? scale : 1
        for it in s.items {
            let grams = (it.grams * k * 10).rounded() / 10
            if let f = food(it.foodId) {
                log(f, grams: grams, meal: meal, day: day, source: "saved-" + s.id.uuidString)
            } else {
                let m = Macros(kcal: it.kcal * k, p: it.p * k, c: it.c * k, f: it.f * k)
                logDirect(name: it.name, foodId: it.foodId, grams: grams, liquid: it.liquid, macros: m,
                          meal: meal, day: day, source: "saved-" + s.id.uuidString)
            }
        }
    }

    /// A saved meal made from log entries.
    func savedMeal(name: String, meal: Meal?, entries: [LogEntry]) -> SavedMeal {
        let items = entries.map { e in
            SavedMealItem(entry: e, liquid: food(for: e).isLiquid)
        }
        return SavedMeal(name: name, meal: meal, items: items)
    }
}

extension Meal {
    /// The name in Ramadan mode. Only the label changes; the saved value stays the same.
    var ramadanTitle: String {
        switch self {
        case .breakfast: return "الإفطار"
        case .lunch: return "بعد صلاة المغرب"
        case .snack: return "وجبة خفيفة بعد التراويح"
        case .dinner: return "السحور"
        }
    }

    var ramadanIcon: String {
        switch self {
        case .breakfast: return "moon.haze.fill"
        case .lunch: return "fork.knife"
        case .snack: return "sparkles"
        case .dinner: return "moon.stars.fill"
        }
    }

    /// The share of the day's calories and protein for this meal in Ramadan.
    var ramadanShare: (kcal: Double, protein: Double) {
        switch self {
        case .breakfast: return (0.15, 0.10)
        case .lunch: return (0.35, 0.35)
        case .snack: return (0.15, 0.20)
        case .dinner: return (0.35, 0.35)
        }
    }
}
