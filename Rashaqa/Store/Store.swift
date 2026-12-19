import SwiftUI

/// Everything the app keeps, saved as one JSON file in Application Support.
struct AppData: Codable {
    var profile: Profile? = nil
    var log: [LogEntry] = []
    var water: [String: Int] = [:]
    var weights: [WeightEntry] = []
    var workouts: [Workout] = []
    /// "1" (Sunday) … "7" (Saturday) → workout id, "" for a rest day.
    var schedule: [String: String] = [:]
    /// day → exercise id → sets
    var setLogs: [String: [String: [SetLog]]] = [:]
    var sessions: [WorkoutSession] = []
    /// Where she trains: "gym" or "home". Picks which program the schedule uses.
    var place = "gym"
    var plan: [PlanDay] = []
    /// Which bundled week the plan started from: "lose" or "gain". nil in data from older versions.
    var planKind: String? = nil
    var measurements: [BodyMeasurement] = []
    var customFoods: [Food] = []
    var favorites: [String] = []
    var recents: [String] = []
    var reminders = Reminders()
    /// kcal the weekly check-ins added to the calculated target (−500…+500). Not used while the coach sets the calories.
    var kcalAdjust: Double = 0
    /// The weekly check-ins she answered, oldest first.
    var checkIns: [CheckIn] = []
    /// Weekly check-ins that suggest a calorie change ("تعديل السعرات تلقائياً").
    var autoAdjust = true
    /// Progress photos (front/side/back). Only these details are kept here; the JPEGs are in Application Support/ProgressPhotos.
    var photos: [ProgressPhoto] = []
    /// Steps by day (past the 7 days the phone keeps) and finished walks (Activity/ActivityLog.swift).
    var activity = ActivityLog()
    /// Saved meals, the shopping list ticks and Ramadan mode (Food/FoodData.swift).
    var savedMeals: [SavedMeal] = []
    var shopping = ShoppingState()
    var ramadan = RamadanSettings()
    /// Deload week and record celebrations (Training/TrainingState.swift).
    var training = TrainingState()
    /// Menstrual cycle (Body/CycleModels.swift) and sleep log (Body/SleepModels.swift).
    var cycle = CycleLog()
    var sleep = SleepLog()
    /// Unlocked badges and measurement goals (Motivation/AwardsModel.swift).
    var awards = AwardsState()

    init() {}

    enum CodingKeys: String, CodingKey {
        case profile, log, water, weights, workouts, schedule, setLogs, sessions, place
        case plan, planKind, measurements, customFoods, favorites, recents, reminders
        case kcalAdjust, checkIns, autoAdjust
        case photos
        case activity
        case savedMeals, shopping, ramadan
        case training
        case cycle, sleep
        case awards
    }

    // Every field is optional on reading, so files from older versions still open.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        profile = try? c.decodeIfPresent(Profile.self, forKey: .profile)
        log = (try? c.decodeIfPresent([LogEntry].self, forKey: .log)) ?? []
        water = (try? c.decodeIfPresent([String: Int].self, forKey: .water)) ?? [:]
        weights = (try? c.decodeIfPresent([WeightEntry].self, forKey: .weights)) ?? []
        workouts = (try? c.decodeIfPresent([Workout].self, forKey: .workouts)) ?? []
        schedule = (try? c.decodeIfPresent([String: String].self, forKey: .schedule)) ?? [:]
        setLogs = (try? c.decodeIfPresent([String: [String: [SetLog]]].self, forKey: .setLogs)) ?? [:]
        sessions = (try? c.decodeIfPresent([WorkoutSession].self, forKey: .sessions)) ?? []
        place = (try? c.decodeIfPresent(String.self, forKey: .place)) ?? "gym"
        plan = (try? c.decodeIfPresent([PlanDay].self, forKey: .plan)) ?? []
        planKind = try? c.decodeIfPresent(String.self, forKey: .planKind)
        measurements = (try? c.decodeIfPresent([BodyMeasurement].self, forKey: .measurements)) ?? []
        customFoods = (try? c.decodeIfPresent([Food].self, forKey: .customFoods)) ?? []
        favorites = (try? c.decodeIfPresent([String].self, forKey: .favorites)) ?? []
        recents = (try? c.decodeIfPresent([String].self, forKey: .recents)) ?? []
        reminders = (try? c.decodeIfPresent(Reminders.self, forKey: .reminders)) ?? Reminders()
        kcalAdjust = (try? c.decodeIfPresent(Double.self, forKey: .kcalAdjust)) ?? 0
        checkIns = (try? c.decodeIfPresent([CheckIn].self, forKey: .checkIns)) ?? []
        autoAdjust = (try? c.decodeIfPresent(Bool.self, forKey: .autoAdjust)) ?? true
        photos = (try? c.decodeIfPresent([ProgressPhoto].self, forKey: .photos)) ?? []
        activity = (try? c.decodeIfPresent(ActivityLog.self, forKey: .activity)) ?? ActivityLog()
        savedMeals = (try? c.decodeIfPresent([SavedMeal].self, forKey: .savedMeals)) ?? []
        shopping = (try? c.decodeIfPresent(ShoppingState.self, forKey: .shopping)) ?? ShoppingState()
        ramadan = (try? c.decodeIfPresent(RamadanSettings.self, forKey: .ramadan)) ?? RamadanSettings()
        training = (try? c.decodeIfPresent(TrainingState.self, forKey: .training)) ?? TrainingState()
        cycle = (try? c.decodeIfPresent(CycleLog.self, forKey: .cycle)) ?? CycleLog()
        sleep = (try? c.decodeIfPresent(SleepLog.self, forKey: .sleep)) ?? SleepLog()
        awards = (try? c.decodeIfPresent(AwardsState.self, forKey: .awards)) ?? AwardsState()
    }
}

final class Store: ObservableObject {
    @Published var d: AppData {
        didSet {
            Gender.isMale = d.profile?.sex == .male
            scheduleSave()
        }
    }

    let demo: Bool
    let library: [Exercise]
    private var pending: DispatchWorkItem?
    private var reminderKey = ""

    init(demo: Bool = false) {
        self.demo = demo
        library = Defaults.workouts.library
        var data = demo ? DemoData.make() : (Store.load() ?? AppData())
        if data.workouts.isEmpty {
            data.workouts = Defaults.workouts.workouts
            data.schedule = Defaults.workouts.schedule
        }
        // Data saved before the home program existed gets the new workouts added; her own edits stay.
        for w in Defaults.workouts.workouts where !data.workouts.contains(where: { $0.id == w.id }) {
            data.workouts.append(w)
        }
        // The plan follows her goal. Data from before the lean-gain week existed, with a gain
        // goal, moves to that week once; after that her own choice and edits stay.
        let wanted = Store.planKind(for: data.profile?.goal)
        if data.plan.isEmpty || (data.planKind == nil && wanted == "gain") {
            data.plan = Store.defaultPlan(wanted, for: data.profile, adjust: data.kcalAdjust)
        }
        if data.planKind == nil { data.planKind = wanted }
        // built-in texts saved before the move to Modern Standard Arabic
        TextFixes.apply(&data)
        Gender.isMale = data.profile?.sex == .male
        d = data
        reminderKey = Store.reminderSignature(data)
    }

    // MARK: saving

    static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("rashaqa-data.json")
    }

    static func load() -> AppData? {
        let url = fileURL
        guard let data = try? Data(contentsOf: url) else { return nil }
        do {
            return try JSONDecoder().decode(AppData.self, from: data)
        } catch {
            // keep the unreadable file instead of writing over it
            let backup = url.deletingLastPathComponent()
                .appendingPathComponent("rashaqa-data-\(Int(Date().timeIntervalSince1970)).bak")
            try? FileManager.default.copyItem(at: url, to: backup)
            print("Could not read saved data: \(error)")
            return nil
        }
    }

    private func scheduleSave() {
        guard !demo else { return }
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    func saveNow() {
        pending?.cancel()
        pending = nil
        guard !demo else { return }
        do {
            let data = try JSONEncoder().encode(d)
            try data.write(to: Store.fileURL, options: .atomic)
        } catch {
            print("Save failed: \(error)")
        }
        let key = Store.reminderSignature(d)
        if key != reminderKey {
            reminderKey = key
            Notifier.apply(d.reminders, schedule: d.schedule, workouts: d.workouts,
                           plan: d.plan, food: { self.food($0) })
        }
    }

    private static func reminderSignature(_ d: AppData) -> String {
        let days = (1...7).map { d.schedule[String($0)] ?? "" }.joined(separator: ",")
        let names = d.workouts.map { "\($0.id)=\($0.title)" }.joined(separator: ",")
        return "\(d.reminders.water)|\(d.reminders.workout)|\(d.reminders.hour):\(d.reminders.minute)|\(days)|\(names)"
            + "|" + Notifier.moreSignature(d.reminders, plan: d.plan)
    }

    // MARK: profile

    var targets: Targets? { d.profile.map { Nutrition.targets($0, adjust: d.kcalAdjust) } }

    func complete(_ p: Profile) {
        var data = d
        data.profile = p
        if data.weights.isEmpty {
            data.weights = [WeightEntry(day: Fmt.dayKey(Date()), kg: p.weight)]
        }
        let kind = Store.planKind(for: p.goal)
        if kind != data.planKind {
            data.plan = Defaults.plan(kind)
            data.planKind = kind
        }
        d = data
        scalePlan(to: Nutrition.targets(p, adjust: d.kcalAdjust).kcal)
    }

    func updateProfile(_ p: Profile) {
        let old = targets?.kcal
        let oldKind = Store.planKind(for: d.profile?.goal)
        d.profile = p
        let kind = Store.planKind(for: p.goal)
        if kind != oldKind {
            usePlan(kind)  // a new goal brings the week made for it
            return
        }
        let new = Nutrition.targets(p, adjust: d.kcalAdjust).kcal
        if old != new { scalePlan(to: new) }
    }

    func resetAll() {
        var fresh = AppData()
        fresh.workouts = Defaults.workouts.workouts
        fresh.schedule = Defaults.workouts.schedule
        fresh.plan = Defaults.plan
        fresh.planKind = "lose"
        for photo in d.photos { ProgressPhotoFiles.delete(photo.file, demo: demo) }
        d = fresh
    }

    // MARK: body measurements

    func addMeasurement(_ m: BodyMeasurement) {
        var data = d
        data.measurements.removeAll { $0.day == m.day }
        data.measurements.append(m)
        data.measurements.sort { $0.day < $1.day }
        d = data
    }

    /// The first value of a measurement she ever wrote down, to show the change since.
    func firstMeasurement(_ value: (BodyMeasurement) -> Double?) -> Double? {
        d.measurements.compactMap(value).first
    }

    func latestMeasurement(_ value: (BodyMeasurement) -> Double?) -> Double? {
        d.measurements.reversed().compactMap(value).first
    }

    // MARK: foods and the log

    var allFoods: [Food] { d.customFoods + FoodDB.shared.foods }

    func food(_ id: String) -> Food? {
        d.customFoods.first { $0.id == id } ?? FoodDB.shared.byId[id] ?? ProductDB.shared.food(id)
            ?? FoodExtras.shared.food(id)
    }

    /// The food behind a log entry, rebuilt from the entry if it is gone.
    func food(for e: LogEntry) -> Food {
        if let f = food(e.foodId) { return f }
        let k = e.grams > 0 ? 100 / e.grams : 0
        return Food(id: e.foodId, name: e.name, kcal: e.kcal * k, p: e.p * k, c: e.c * k, f: e.f * k,
                    liquid: e.amount.hasSuffix(" مل") ? true : nil)
    }

    func entries(_ day: String) -> [LogEntry] { d.log.filter { $0.day == day } }

    func totals(_ day: String) -> Macros {
        d.log.reduce(Macros.zero) { $1.day == day ? $0 + $1.macros : $0 }
    }

    static func amountLabel(_ food: Food, _ grams: Double) -> String {
        if food.hasUnit, let u = food.unit, let g = food.unitG {
            let count = grams / g
            let half = (count * 2).rounded() / 2
            if abs(count - half) < 0.05, half > 0 { return "\(Fmt.n(half, digits: 1)) \(u)" }
        }
        return "\(Fmt.n(grams)) \(food.amountUnit)"
    }

    /// A log entry's amount as text. Drinks logged before their amounts were in ml
    /// were saved as "250 غ"; those read "250 مل".
    func entryAmount(_ e: LogEntry) -> String {
        guard e.amount.hasSuffix(" غ"), let f = food(e.foodId), f.isLiquid else { return e.amount }
        return String(e.amount.dropLast(2)) + " " + f.amountUnit
    }

    @discardableResult
    func log(_ food: Food, grams: Double, meal: Meal, day: String, source: String? = nil) -> LogEntry {
        let m = food.macros(grams: grams)
        let e = LogEntry(day: day, meal: meal, foodId: food.id, name: food.name, grams: grams,
                         amount: Store.amountLabel(food, grams), kcal: m.kcal, p: m.p, c: m.c, f: m.f,
                         source: source)
        d.log.append(e)
        remember(food)
        if !demo && day == Fmt.dayKey(Date()) && meal != .snack { WalkReminders.afterMeal() }
        return e
    }

    func update(_ entry: LogEntry, food: Food, grams: Double, meal: Meal) {
        guard let i = d.log.firstIndex(where: { $0.id == entry.id }) else { return }
        let m = food.macros(grams: grams)
        var e = d.log[i]
        e.grams = grams
        e.meal = meal
        e.amount = Store.amountLabel(food, grams)
        e.kcal = m.kcal
        e.p = m.p
        e.c = m.c
        e.f = m.f
        d.log[i] = e
    }

    func delete(_ id: UUID) { d.log.removeAll { $0.id == id } }

    /// Keeps foods from the internet or typed in, and the recent list.
    func remember(_ food: Food) {
        if FoodDB.shared.byId[food.id] == nil, ProductDB.shared.food(food.id) == nil,
           FoodExtras.shared.food(food.id) == nil,
           !d.customFoods.contains(where: { $0.id == food.id }) {
            d.customFoods.insert(food, at: 0)
        }
        var r = d.recents.filter { $0 != food.id }
        r.insert(food.id, at: 0)
        d.recents = Array(r.prefix(30))
    }

    func isFavorite(_ id: String) -> Bool { d.favorites.contains(id) }

    func toggleFavorite(_ id: String) {
        if isFavorite(id) { d.favorites.removeAll { $0 == id } } else { d.favorites.insert(id, at: 0) }
    }

    // MARK: water and weight

    func water(_ day: String) -> Int { d.water[day] ?? 0 }

    func setWater(_ ml: Int, day: String) { d.water[day] = max(0, ml) }

    func addWeight(_ kg: Double, day: String) {
        d.weights.removeAll { $0.day == day }
        d.weights.append(WeightEntry(day: day, kg: kg))
        d.weights.sort { $0.day < $1.day }
        if d.weights.last?.day == day, var p = d.profile {
            p.weight = kg
            d.profile = p
        }
    }

    // MARK: training

    func workout(_ id: String) -> Workout? {
        guard !id.isEmpty else { return nil }
        return d.workouts.first { $0.id == id }
    }

    func workout(on date: Date) -> Workout? {
        workout(d.schedule[String(Fmt.weekday(date))] ?? "")
    }

    func updateWorkout(_ id: String, _ change: (inout Workout) -> Void) {
        guard let i = d.workouts.firstIndex(where: { $0.id == id }) else { return }
        var w = d.workouts[i]
        change(&w)
        d.workouts[i] = w
    }

    func resetWorkout(_ id: String) {
        guard let original = Defaults.workouts.workouts.first(where: { $0.id == id }) else { return }
        updateWorkout(id) { $0 = original }
    }

    func resetWorkouts() {
        var data = d
        data.workouts = Defaults.workouts.workouts
        data.schedule = Store.schedule(Defaults.workouts.schedule, home: d.place == "home", workouts: data.workouts)
        d = data
    }

    var trainsAtHome: Bool { d.place == "home" }

    /// The workouts of the program she follows now (gym or home).
    var programs: [Workout] { d.workouts.filter { $0.isHome == trainsAtHome } }

    /// Switches between the gym and the home program. Each day keeps its workout:
    /// "lower-a" becomes "home-lower-a" and back.
    func setTrainsAtHome(_ home: Bool) {
        guard home != trainsAtHome else { return }
        var data = d
        data.place = home ? "home" : "gym"
        data.schedule = Store.schedule(d.schedule, home: home, workouts: d.workouts)
        d = data
    }

    static func schedule(_ s: [String: String], home: Bool, workouts: [Workout]) -> [String: String] {
        s.mapValues { id in
            guard !id.isEmpty else { return id }
            let other = home ? (id.hasPrefix("home-") ? id : "home-" + id)
                             : (id.hasPrefix("home-") ? String(id.dropFirst(5)) : id)
            return workouts.contains { $0.id == other } ? other : id
        }
    }

    func setLogs(_ day: String, _ exerciseId: String, count: Int) -> [SetLog] {
        var a = d.setLogs[day]?[exerciseId] ?? []
        if a.count < count { a += Array(repeating: SetLog(), count: count - a.count) }
        return Array(a.prefix(count))
    }

    func updateSet(_ day: String, _ exerciseId: String, index: Int, count: Int, _ change: (inout SetLog) -> Void) {
        var a = setLogs(day, exerciseId, count: count)
        guard a.indices.contains(index) else { return }
        change(&a[index])
        d.setLogs[day, default: [:]][exerciseId] = a
    }

    /// The heaviest finished set of this exercise before `day`, as text.
    func last(_ exerciseId: String, before day: String) -> String? {
        for k in d.setLogs.keys.filter({ $0 < day }).sorted(by: >) {
            guard let sets = d.setLogs[k]?[exerciseId] else { continue }
            let done = sets.filter { $0.done }
            guard let best = done.max(by: { (Fmt.parse($0.weight) ?? 0) < (Fmt.parse($1.weight) ?? 0) }) else { continue }
            var s = ""
            if let w = Fmt.parse(best.weight), w > 0 { s = Fmt.n(w, digits: 1) + " كغ" }
            if let r = Fmt.parse(best.reps), r > 0 { s += s.isEmpty ? Fmt.n(r) + " تكرار" : " × " + Fmt.n(r) }
            if !s.isEmpty { return s }
        }
        return nil
    }

    /// True when, the last time she did this exercise with a weight, every set was done
    /// at the top of its rep range: time to add a little weight.
    func readyToAddWeight(_ ex: Exercise, before day: String) -> Bool {
        guard ex.sets > 0, !ex.reps.contains("ثانية"), let top = Store.topReps(ex.reps) else { return false }
        for k in d.setLogs.keys.filter({ $0 < day }).sorted(by: >) {
            guard let sets = d.setLogs[k]?[ex.id], sets.contains(where: { $0.done }) else { continue }
            let done = sets.prefix(ex.sets).filter { $0.done }
            guard done.count >= ex.sets else { return false }
            return done.allSatisfy { s in
                (Fmt.parse(s.weight) ?? 0) > 0 && (Fmt.parse(s.reps) ?? 0) >= top
            }
        }
        return false
    }

    /// The top of a rep range such as "8-12" or "10 لكل رجل"; nil when there is no number.
    static func topReps(_ reps: String) -> Double? {
        let numbers = reps.split(whereSeparator: { !$0.isNumber }).compactMap { Fmt.parse(String($0)) }
        return numbers.max()
    }

    func lastWeight(_ exerciseId: String, before day: String) -> String? {
        for k in d.setLogs.keys.filter({ $0 < day }).sorted(by: >) {
            if let w = d.setLogs[k]?[exerciseId]?.last(where: { $0.done && !$0.weight.isEmpty })?.weight { return w }
        }
        return nil
    }

    func doneSets(_ w: Workout, day: String) -> Int {
        w.exercises.reduce(0) { sum, ex in
            sum + setLogs(day, ex.id, count: ex.sets).filter { $0.done }.count
        }
    }

    func finish(_ w: Workout, day: String) {
        d.sessions.removeAll { $0.day == day && $0.workoutId == w.id }
        d.sessions.append(WorkoutSession(day: day, workoutId: w.id, title: w.title))
    }

    func isFinished(_ workoutId: String, day: String) -> Bool {
        d.sessions.contains { $0.day == day && $0.workoutId == workoutId }
    }

    func trained(on day: String) -> Bool { d.sessions.contains { $0.day == day } }

    func sessionsThisWeek() -> Int {
        let start = Fmt.dayKey(Fmt.startOfWeek(Date()))
        return Set(d.sessions.filter { $0.day >= start }.map { $0.day }).count
    }

    var plannedPerWeek: Int { d.schedule.values.filter { !$0.isEmpty }.count }

    // MARK: meal plan

    func planMacros(_ meal: PlanMeal) -> Macros {
        meal.items.reduce(Macros.zero) { acc, it in acc + (food(it.food)?.macros(grams: it.grams) ?? .zero) }
    }

    func planMacros(_ day: PlanDay) -> Macros {
        day.meals.reduce(Macros.zero) { $0 + planMacros($1) }
    }

    func updatePlanMeal(day: Int, mealId: String, _ change: (inout PlanMeal) -> Void) {
        guard d.plan.indices.contains(day),
              let i = d.plan[day].meals.firstIndex(where: { $0.id == mealId }) else { return }
        var m = d.plan[day].meals[i]
        change(&m)
        d.plan[day].meals[i] = m
    }

    func scalePlan(to kcal: Double) {
        d.plan = d.plan.map { day in Store.scaled(day, to: kcal, lookup: { id in self.food(id) }) }
    }

    static func planKind(for goal: Goal?) -> String { goal == .gain ? "gain" : "lose" }

    /// The bundled week of this kind, with portions fitted to the profile's calories.
    static func defaultPlan(_ kind: String, for profile: Profile?, adjust: Double = 0) -> [PlanDay] {
        let days = Defaults.plan(kind)
        guard let p = profile else { return days }
        let kcal = Nutrition.targets(p, adjust: adjust).kcal
        return days.map { scaled($0, to: kcal, lookup: { FoodDB.shared.byId[$0] }) }
    }

    /// Replaces the plan with the bundled week of this kind ("lose" or "gain").
    func usePlan(_ kind: String) {
        var data = d
        data.plan = Store.defaultPlan(kind, for: d.profile, adjust: d.kcalAdjust)
        data.planKind = kind
        d = data
    }

    var plansForGain: Bool { (d.planKind ?? "lose") == "gain" }

    func resetPlan() {
        d.plan = Defaults.plan(d.planKind ?? "lose")
        if let t = targets { scalePlan(to: t.kcal) }
    }

    /// Changes every portion in proportion so the day reaches `kcal`.
    /// Vegetables and other foods under 40 kcal per 100 g stay as they are.
    static func scaled(_ day: PlanDay, to kcal: Double, lookup: (String) -> Food?) -> PlanDay {
        var fixed = 0.0
        var scalable = 0.0
        for m in day.meals {
            for it in m.items {
                guard let f = lookup(it.food) else { continue }
                let k = f.kcal * it.grams / 100
                if f.kcal < 40 { fixed += k } else { scalable += k }
            }
        }
        guard scalable > 0 else { return day }
        let factor = min(max((kcal - fixed) / scalable, 0.5), 2.5)
        var out = day
        for mi in out.meals.indices {
            for ii in out.meals[mi].items.indices {
                let it = out.meals[mi].items[ii]
                guard let f = lookup(it.food), f.kcal >= 40 else { continue }
                out.meals[mi].items[ii].grams = roundPortion(f, it.grams * factor)
            }
        }
        return out
    }

    static func roundPortion(_ f: Food, _ g: Double) -> Double {
        if f.hasUnit, let ug = f.unitG, ug <= 70 {
            let count = max(0.5, (g / ug * 2).rounded() / 2)
            return count * ug
        }
        if f.kcal > 500 { return max(5, (g / 5).rounded() * 5) }
        return max(10, (g / 10).rounded() * 10)
    }

    func isLogged(_ meal: PlanMeal, day: String) -> Bool {
        d.log.contains { $0.day == day && $0.source == meal.id }
    }

    func logPlanMeal(_ meal: PlanMeal, day: String) {
        for it in meal.items {
            if let f = food(it.food) { log(f, grams: it.grams, meal: meal.kind, day: day, source: meal.id) }
        }
    }

    func unlogPlanMeal(_ meal: PlanMeal, day: String) {
        d.log.removeAll { $0.day == day && $0.source == meal.id }
    }
}
