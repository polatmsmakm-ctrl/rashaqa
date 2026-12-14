import Foundation

// MARK: - Changes the assistant made

/// A change the assistant made, shown as a small chip under its reply.
struct AssistantAction: Identifiable {
    let id = UUID()
    var title: String
    var undo: AssistantUndo?
    var undone = false
}

/// How to take one change back.
enum AssistantUndo {
    case deleteLog(UUID)
    case restoreLog(LogEntry)
    case removeCustomFood(String)
    case restoreMeal(day: Int, mealId: String, items: [PlanItem])
    case restorePlan([PlanDay], kind: String?)
    case restoreScheduleDay(weekday: String, workoutId: String)
    case restorePlace(home: Bool)
    case restoreWater(day: String, ml: Int)
    case restoreWeights([WeightEntry], profileWeight: Double?)
    case restoreMeasurement(day: String, old: BodyMeasurement?)
    case unlogPlanMeal(mealId: String, day: String)
}

extension Store {
    func assistantUndo(_ u: AssistantUndo) {
        switch u {
        case .deleteLog(let id):
            delete(id)
        case .restoreLog(let e):
            if !d.log.contains(where: { $0.id == e.id }) { d.log.append(e) }
        case .removeCustomFood(let id):
            var data = d
            data.customFoods.removeAll { $0.id == id }
            data.recents.removeAll { $0 == id }
            data.favorites.removeAll { $0 == id }
            d = data
        case .restoreMeal(let day, let mealId, let items):
            updatePlanMeal(day: day, mealId: mealId) { $0.items = items }
        case .restorePlan(let plan, let kind):
            var data = d
            data.plan = plan
            data.planKind = kind
            d = data
        case .restoreScheduleDay(let weekday, let workoutId):
            d.schedule[weekday] = workoutId
        case .restorePlace(let home):
            setTrainsAtHome(home)
        case .restoreWater(let day, let ml):
            setWater(ml, day: day)
        case .restoreWeights(let weights, let profileWeight):
            var data = d
            data.weights = weights
            if let w = profileWeight, var p = data.profile {
                p.weight = w
                data.profile = p
            }
            d = data
        case .restoreMeasurement(let day, let old):
            var data = d
            data.measurements.removeAll { $0.day == day }
            if let m = old {
                data.measurements.append(m)
                data.measurements.sort { $0.day < $1.day }
            }
            d = data
        case .unlogPlanMeal(let mealId, let day):
            d.log.removeAll { $0.day == day && $0.source == mealId }
        }
    }
}

/// "250 مل", or "1 كوب (250 مل)" when the amount is a whole or half unit of the food.
func assistantAmountText(_ f: Food, _ grams: Double) -> String {
    let plain = Fmt.n(grams) + " " + f.amountUnit
    if f.hasUnit, let u = f.unit, let g = f.unitG, g > 0 {
        let count = grams / g
        let half = (count * 2).rounded() / 2
        if abs(count - half) < 0.05, half > 0 {
            return "\(Fmt.n(half, digits: 1)) \(u) (\(plain))"
        }
    }
    return plain
}

/// Foods found online (Open Food Facts) during the chat, so log_food can find them by id.
@MainActor
enum AssistantFoodCache {
    static var foods: [String: Food] = [:]
}

/// The arguments of one function call, read leniently.
struct ToolArgs {
    let raw: [String: JSONValue]

    func string(_ key: String) -> String? {
        guard let v = raw[key] else { return nil }
        switch v {
        case .string(let s):
            return s.trimmingCharacters(in: .whitespacesAndNewlines)
        case .number(let n):
            if n == n.rounded() && abs(n) < 1e15 { return String(format: "%.0f", n) }
            return String(n)
        case .bool(let b):
            return b ? "true" : "false"
        default:
            return nil
        }
    }

    func double(_ key: String) -> Double? { raw[key]?.doubleValue }
    func int(_ key: String) -> Int? { raw[key]?.intValue }
    func bool(_ key: String) -> Bool? { raw[key]?.boolValue }
}

// MARK: - Running the tools

/// The functions Gemini can call. Everything goes through the Store, so it is saved.
@MainActor
struct AssistantTools {
    let store: Store

    struct Outcome {
        var response: JSONValue
        var action: AssistantAction? = nil
    }

    func run(_ name: String, _ raw: [String: JSONValue]) async -> Outcome {
        let a = ToolArgs(raw: raw)
        switch name {
        case "search_foods": return await searchFoods(a)
        case "lookup_barcode": return await lookupBarcode(a)
        case "log_food": return await logFood(a)
        case "add_custom_food": return addCustomFood(a)
        case "delete_log_entry": return deleteLogEntry(a)
        case "get_day_summary": return daySummary(a)
        case "get_meal_plan": return mealPlan(a)
        case "update_meal_plan_item": return await updatePlanItem(a)
        case "switch_plan": return switchPlan(a)
        case "log_plan_meal": return logPlanMeal(a)
        case "shopping_list": return shoppingList(a)
        case "get_workout_schedule": return workoutSchedule()
        case "set_workout_day": return setWorkoutDay(a)
        case "set_training_place": return setTrainingPlace(a)
        case "get_workout": return workout(a)
        case "log_weight": return logWeight(a)
        case "set_water": return water(a, add: false)
        case "add_water": return water(a, add: true)
        case "add_measurement": return addMeasurement(a)
        case "get_progress": return progress()
        default: return fail("Unknown tool '" + name + "'.")
        }
    }

    // MARK: helpers

    private func fail(_ message: String) -> Outcome {
        Outcome(response: .object(["error": .string(message)]))
    }

    private var todayKey: String { Fmt.dayKey(Date()) }
    private var todayIndex: Int { Fmt.weekday(Date()) - 1 }

    /// "today" (or nothing), "yesterday", "tomorrow" or yyyy-MM-dd; nil when unreadable.
    private func dayKey(_ value: String?) -> String? {
        let now = Date()
        let s = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch s {
        case "", "today", "اليوم":
            return Fmt.dayKey(now)
        case "yesterday", "أمس", "امس", "البارحة":
            return Fmt.dayKey(Fmt.addDays(now, -1))
        case "tomorrow", "بكرة", "باجر":
            return Fmt.dayKey(Fmt.addDays(now, 1))
        default:
            guard let d = Fmt.date(s) else { return nil }
            return Fmt.dayKey(d)
        }
    }

    private func dayLabel(_ day: String) -> String {
        if day == todayKey { return "اليوم" }
        if day == Fmt.dayKey(Fmt.addDays(Date(), -1)) { return "أمس" }
        guard let d = Fmt.date(day) else { return day }
        return Fmt.shortDate(d)
    }

    private func weekdayName(of day: String) -> String {
        guard let d = Fmt.date(day) else { return "" }
        return Fmt.weekdays[Fmt.weekday(d) - 1]
    }

    /// The plan day asked for (0 = Sunday … 6 = Saturday); today when not given.
    private func planIndex(_ a: ToolArgs) -> Int? {
        let i = a.int("day_index") ?? todayIndex
        guard (0...6).contains(i), store.d.plan.indices.contains(i) else { return nil }
        return i
    }

    private func meal(_ value: String?) -> Meal {
        let t = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let m = Meal(rawValue: t) { return m }
        if t.contains("فطور") || t.contains("ريوق") || t.contains("breakfast") { return .breakfast }
        if t.contains("غدا") || t.contains("lunch") { return .lunch }
        if t.contains("عشا") || t.contains("dinner") { return .dinner }
        if t.contains("سناك") || t.contains("خفيف") || t.contains("snack") { return .snack }
        return Meal.current()
    }

    private func resolveFood(_ id: String) async -> Food? {
        if let f = store.food(id) { return f }
        if let f = AssistantFoodCache.foods[id] { return f }
        if ProductDB.shared.index == nil {
            // the product list may still be loading
            _ = await ProductDB.shared.search("", limit: 1)
            if let f = store.food(id) { return f }
        }
        if id.hasPrefix("off-") {
            return await ProductDB.shared.product(barcode: String(id.dropFirst(4)))
        }
        return nil
    }

    /// Foods found online are kept with her foods once they are used in the plan.
    private func keep(_ food: Food) {
        if store.food(food.id) == nil {
            store.d.customFoods.insert(food, at: 0)
        }
    }

    private func source(_ f: Food) -> String {
        if store.d.customFoods.contains(where: { $0.id == f.id }) { return "mine" }
        if f.cat == FoodDB.market { return "market" }
        return "app"
    }

    private func foodJSON(_ f: Food) -> JSONValue {
        var o: [String: JSONValue] = [
            "id": .string(f.id),
            "name": .string(f.name),
            "kcal": .num(f.kcal),
            "protein": .num(f.p, 1),
            "carbs": .num(f.c, 1),
            "fat": .num(f.f, 1),
            "source": .string(source(f)),
        ]
        if let b = f.brand, !b.isEmpty { o["brand"] = .string(b) }
        if f.hasUnit, let u = f.unit, let g = f.unitG {
            o["unit"] = .string(u)
            o["unit_amount"] = .num(g)
        }
        if f.isLiquid { o["liquid"] = .bool(true) }
        if f.isEstimate { o["estimate"] = .bool(true) }
        return .object(o)
    }

    private func macrosJSON(_ m: Macros) -> JSONValue {
        .object([
            "kcal": .num(m.kcal),
            "protein": .num(m.p),
            "carbs": .num(m.c),
            "fat": .num(m.f),
        ])
    }

    private func amountText(_ f: Food, _ grams: Double) -> String { assistantAmountText(f, grams) }

    private func totalText(_ f: Food?, _ grams: Double) -> String {
        let liquid = f?.isLiquid ?? false
        if grams >= 1000 {
            let unit = liquid ? "لتر" : "كغ"
            return "\(Fmt.n(grams / 1000, digits: 1)) \(unit)"
        }
        let unit = liquid ? "مل" : "غ"
        return "\(Fmt.n(grams)) \(unit)"
    }

    // MARK: foods

    private func searchFoods(_ a: ToolArgs) async -> Outcome {
        guard let q = a.string("query"), !q.isEmpty else { return fail("query is required.") }
        let limit = min(max(a.int("limit") ?? 8, 1), 20)
        let local = Array(FoodDB.search(q, in: store.allFoods, category: nil).prefix(limit))
        let market = await ProductDB.shared.search(q, limit: limit)
        var seen = Set(local.map { $0.id })
        var results: [JSONValue] = local.map { f -> JSONValue in foodJSON(f) }
        for f in market where !seen.contains(f.id) {
            seen.insert(f.id)
            results.append(foodJSON(f))
        }
        var o: [String: JSONValue] = [
            "query": .string(q),
            "results": .array(results),
            "note": .string("Nutrition is per 100 g, or per 100 ml when liquid is true. log_food takes grams (ml for liquids). source: app = built-in food, market = packaged product sold in Kuwait, mine = her own saved food."),
        ]
        if results.isEmpty {
            o["hint"] = .string("Nothing found. Try a shorter or different name (Arabic or English) or the brand. If it still isn't there, use add_custom_food with careful estimates (estimate=true).")
        }
        return Outcome(response: .object(o))
    }

    private func lookupBarcode(_ a: ToolArgs) async -> Outcome {
        let code = (a.string("barcode") ?? "").compactMap { $0.wholeNumberValue }.map { String($0) }.joined()
        guard code.count >= 6 else { return fail("barcode must be the digits printed under the barcode.") }
        if let f = store.d.customFoods.first(where: { $0.id == "off-" + code }) {
            return Outcome(response: .object(["found": .bool(true), "food": foodJSON(f)]))
        }
        if let f = await ProductDB.shared.product(barcode: code) {
            return Outcome(response: .object(["found": .bool(true), "food": foodJSON(f)]))
        }
        let online: Food? = try? await OFF.product(barcode: code)
        if let f = online {
            AssistantFoodCache.foods[f.id] = f
            return Outcome(response: .object([
                "found": .bool(true),
                "food": foodJSON(f),
                "note": .string("From Open Food Facts online; values come from the label."),
            ]))
        }
        return Outcome(response: .object([
            "found": .bool(false),
            "barcode": .string(code),
            "hint": .string("Not in the product lists. Ask her for a photo of the nutrition label, then add_custom_food."),
        ]))
    }

    private func logFood(_ a: ToolArgs) async -> Outcome {
        guard let id = a.string("food_id"), !id.isEmpty else {
            return fail("food_id is required (from search_foods, lookup_barcode or add_custom_food).")
        }
        guard let food = await resolveFood(id) else {
            return fail("Unknown food_id '" + id + "'. Use search_foods first, or add_custom_food.")
        }
        var grams = a.double("amount") ?? 0
        if grams <= 0, let n = a.double("units"), n > 0, food.hasUnit, let g = food.unitG {
            grams = n * g
        }
        var assumed = false
        if grams <= 0 {
            grams = food.portionGrams
            assumed = true
        }
        grams = (grams * 10).rounded() / 10
        guard grams > 0, grams <= 5000 else { return fail("amount must be between 1 and 5000 (grams, or ml for drinks).") }
        guard let day = dayKey(a.string("day")) else { return fail("day must be today, yesterday or yyyy-MM-dd.") }
        let m = meal(a.string("meal"))
        let e = store.log(food, grams: grams, meal: m, day: day)
        let totals = store.totals(day)
        var o: [String: JSONValue] = [
            "ok": .bool(true),
            "entry_id": .string(e.id.uuidString),
            "food": .string(food.name),
            "amount": .string(amountText(food, grams)),
            "meal": .string(m.rawValue),
            "day": .string(day),
            "logged": macrosJSON(e.macros),
            "day_total_kcal": .num(totals.kcal),
        ]
        if let t = store.targets {
            o["remaining_kcal"] = .num(t.kcal - totals.kcal)
            o["remaining_protein"] = .num(t.protein - totals.p)
        }
        if assumed { o["note"] = .string("No amount was given, so one usual portion was logged. Tell her the amount.") }
        if food.isEstimate { o["estimate"] = .bool(true) }
        var title = "تسجيل: \(food.name) \(amountText(food, grams)) · \(m.title) · \(Fmt.n(e.kcal)) سعرة"
        if day != todayKey { title += " · " + dayLabel(day) }
        return Outcome(response: .object(o), action: AssistantAction(title: title, undo: .deleteLog(e.id)))
    }

    private func addCustomFood(_ a: ToolArgs) -> Outcome {
        guard let name = a.string("name"), !name.isEmpty else { return fail("name is required.") }
        let p = a.double("protein") ?? 0
        let c = a.double("carbs") ?? 0
        let f = a.double("fat") ?? 0
        guard p >= 0, p <= 100, c >= 0, c <= 100, f >= 0, f <= 100 else {
            return fail("protein, carbs and fat must be grams per 100 g/ml (0-100).")
        }
        var kcal = a.double("kcal") ?? 0
        if kcal <= 0 { kcal = p * 4 + c * 4 + f * 9 }
        guard kcal >= 0, kcal <= 900 else { return fail("kcal must be per 100 g/ml (0-900). Convert per-serving values first.") }
        let id = "custom-" + UUID().uuidString
        var food = Food(id: id, name: name, en: "", cat: "custom",
                        kcal: (kcal * 10).rounded() / 10, p: (p * 10).rounded() / 10,
                        c: (c * 10).rounded() / 10, f: (f * 10).rounded() / 10,
                        unit: nil, unitG: nil)
        if let u = a.string("unit_name"), !u.isEmpty, let g = a.double("unit_amount"), g > 0, g <= 3000 {
            food.unit = u
            food.unitG = (g * 10).rounded() / 10
        }
        if let b = a.string("brand"), !b.isEmpty { food.brand = b }
        if a.bool("liquid") == true { food.liquid = true }
        if a.bool("estimate") == true { food.est = true }
        store.d.customFoods.insert(food, at: 0)
        var o: [String: JSONValue] = [
            "ok": .bool(true),
            "food_id": .string(id),
            "food": foodJSON(food),
            "note": .string("Saved to her foods. Use food_id with log_food if she wants to log it."),
        ]
        if food.isEstimate { o["estimate"] = .bool(true) }
        let title = "إضافة إلى أكلاتي: \(name) · \(Fmt.n(food.kcal)) سعرة لكل 100 \(food.amountUnit)"
        return Outcome(response: .object(o), action: AssistantAction(title: title, undo: .removeCustomFood(id)))
    }

    private func deleteLogEntry(_ a: ToolArgs) -> Outcome {
        guard let s = a.string("entry_id"), let uuid = UUID(uuidString: s) else {
            return fail("entry_id must be an id from get_day_summary or log_food.")
        }
        guard let e = store.d.log.first(where: { $0.id == uuid }) else {
            return fail("No diary entry with this id. Call get_day_summary to see the ids.")
        }
        store.delete(uuid)
        let totals = store.totals(e.day)
        let title = "حذف: \(e.name) · \(Fmt.n(e.kcal)) سعرة"
        return Outcome(response: .object([
            "ok": .bool(true),
            "deleted": .string(e.name),
            "day": .string(e.day),
            "day_total_kcal": .num(totals.kcal),
        ]), action: AssistantAction(title: title, undo: .restoreLog(e)))
    }

    // MARK: her day

    private func daySummary(_ a: ToolArgs) -> Outcome {
        guard let day = dayKey(a.string("day")) else { return fail("day must be today, yesterday or yyyy-MM-dd.") }
        let totals = store.totals(day)
        let entries = store.entries(day)
        var meals: [String: JSONValue] = [:]
        for m in Meal.allCases {
            let list: [JSONValue] = entries.filter { $0.meal == m }.map { e -> JSONValue in
                let amount = store.food(e.foodId).map { amountText($0, e.grams) } ?? e.amount
                return .object([
                    "entry_id": .string(e.id.uuidString),
                    "name": .string(e.name),
                    "amount": .string(amount),
                    "kcal": .num(e.kcal),
                    "protein": .num(e.p, 1),
                ])
            }
            meals[m.rawValue] = .array(list)
        }
        var o: [String: JSONValue] = [
            "day": .string(day),
            "weekday": .string(weekdayName(of: day)),
            "eaten": macrosJSON(totals),
            "diary": .object(meals),
            "water_ml": .int(store.water(day)),
            "trained": .bool(store.trained(on: day)),
        ]
        if let t = store.targets {
            o["targets"] = .object([
                "kcal": .num(t.kcal),
                "protein": .num(t.protein),
                "carbs": .num(t.carbs),
                "fat": .num(t.fat),
                "water_ml": .num(t.water),
            ])
            o["remaining"] = macrosJSON(Macros(kcal: t.kcal - totals.kcal, p: t.protein - totals.p,
                                               c: t.carbs - totals.c, f: t.fat - totals.f))
        }
        if let date = Fmt.date(day), let w = store.workout(on: date) {
            o["planned_workout"] = .object([
                "id": .string(w.id),
                "title": .string(w.title),
                "done": .bool(store.isFinished(w.id, day: day)),
            ])
        } else {
            o["planned_workout"] = .string("rest day")
        }
        return Outcome(response: .object(o))
    }

    // MARK: meal plan

    private func planMealJSON(_ m: PlanMeal, loggedOn day: String?) -> JSONValue {
        let items: [JSONValue] = m.items.map { it -> JSONValue in
            guard let f = store.food(it.food) else {
                return .object(["food_id": .string(it.food), "name": .string("(deleted food)"), "grams": .num(it.grams)])
            }
            let mm = f.macros(grams: it.grams)
            return .object([
                "food_id": .string(f.id),
                "name": .string(f.name),
                "amount": .string(amountText(f, it.grams)),
                "kcal": .num(mm.kcal),
                "protein": .num(mm.p, 1),
            ])
        }
        var o: [String: JSONValue] = [
            "meal_id": .string(m.id),
            "title": .string(m.title),
            "kind": .string(m.kind.rawValue),
            "items": .array(items),
            "total": macrosJSON(store.planMacros(m)),
        ]
        if let day { o["logged_today"] = .bool(store.isLogged(m, day: day)) }
        return .object(o)
    }

    private func mealPlan(_ a: ToolArgs) -> Outcome {
        guard let i = planIndex(a) else { return fail("day_index must be 0 (Sunday) to 6 (Saturday).") }
        let day = store.d.plan[i]
        let isToday = i == todayIndex
        let meals: [JSONValue] = day.meals.map { m -> JSONValue in planMealJSON(m, loggedOn: isToday ? todayKey : nil) }
        var o: [String: JSONValue] = [
            "day_index": .int(i),
            "weekday": .string(Fmt.weekdays[i]),
            "is_today": .bool(isToday),
            "plan": .string(store.plansForGain ? "gain" : "lose"),
            "meals": .array(meals),
            "day_total": macrosJSON(store.planMacros(day)),
        ]
        if let t = store.targets {
            o["target_kcal"] = .num(t.kcal)
            o["target_protein"] = .num(t.protein)
        }
        return Outcome(response: .object(o))
    }

    private func updatePlanItem(_ a: ToolArgs) async -> Outcome {
        guard let i = planIndex(a) else { return fail("day_index must be 0 (Sunday) to 6 (Saturday).") }
        guard let mealId = a.string("meal_id"),
              let meal = store.d.plan[i].meals.first(where: { $0.id == mealId }) else {
            return fail("Unknown meal_id for this day. Call get_meal_plan first.")
        }
        let oldItems = meal.items
        var items = meal.items
        let oldId = a.string("food_id_to_replace") ?? ""
        let newId = a.string("new_food_id") ?? ""
        let amount = a.double("amount")
        var title = ""

        if !oldId.isEmpty {
            guard let idx = items.firstIndex(where: { $0.food == oldId }) else {
                return fail("food_id_to_replace is not in this meal. Call get_meal_plan to see the food ids.")
            }
            let oldFood = store.food(oldId)
            let oldName = oldFood?.name ?? oldId
            if !newId.isEmpty {
                guard let nf = await resolveFood(newId) else {
                    return fail("Unknown new_food_id. Use search_foods first.")
                }
                var grams = amount ?? 0
                if grams <= 0 {
                    // about the same calories as the food it replaces
                    let oldKcal = (oldFood?.kcal ?? 0) * items[idx].grams / 100
                    grams = nf.kcal > 0 && oldKcal > 0 ? Store.roundPortion(nf, oldKcal / nf.kcal * 100) : items[idx].grams
                }
                guard grams > 0, grams <= 3000 else { return fail("amount must be 1-3000 grams (ml).") }
                keep(nf)
                items[idx] = PlanItem(food: nf.id, grams: grams)
                title = "الجدول: \(oldName) ← \(nf.name) \(amountText(nf, grams))"
            } else if let g = amount {
                if g <= 0 {
                    items.remove(at: idx)
                    title = "الجدول: أزلتُ " + oldName
                } else {
                    guard g <= 3000 else { return fail("amount must be 1-3000 grams (ml).") }
                    items[idx].grams = g
                    let amountLabel: String
                    if let of = oldFood { amountLabel = amountText(of, g) } else { amountLabel = "\(Fmt.n(g)) غ" }
                    title = "الجدول: \(oldName) \(amountLabel)"
                }
            } else {
                return fail("Give new_food_id to replace the item, or amount to change its portion (0 removes it).")
            }
        } else if !newId.isEmpty {
            guard let nf = await resolveFood(newId) else { return fail("Unknown new_food_id. Use search_foods first.") }
            let g = (amount ?? 0) > 0 ? (amount ?? 0) : nf.portionGrams
            guard g <= 3000 else { return fail("amount must be 1-3000 grams (ml).") }
            keep(nf)
            items.append(PlanItem(food: nf.id, grams: g))
            title = "الجدول: أضفت \(nf.name) \(amountText(nf, g))"
        } else {
            return fail("Nothing to change: give food_id_to_replace and/or new_food_id.")
        }

        let newItems = items
        store.updatePlanMeal(day: i, mealId: mealId) { $0.items = newItems }
        title += " (\(Fmt.weekdays[i]) · \(meal.title))"
        guard let updated = store.d.plan[i].meals.first(where: { $0.id == mealId }) else {
            return fail("The meal could not be updated.")
        }
        var o: [String: JSONValue] = [
            "ok": .bool(true),
            "meal": planMealJSON(updated, loggedOn: nil),
            "day_total": macrosJSON(store.planMacros(store.d.plan[i])),
        ]
        if let t = store.targets { o["target_kcal"] = .num(t.kcal) }
        return Outcome(response: .object(o),
                       action: AssistantAction(title: title, undo: .restoreMeal(day: i, mealId: mealId, items: oldItems)))
    }

    private func switchPlan(_ a: ToolArgs) -> Outcome {
        guard let kind = a.string("kind")?.lowercased(), kind == "gain" || kind == "lose" else {
            return fail("kind must be gain or lose.")
        }
        if (store.d.planKind ?? "lose") == kind {
            return Outcome(response: .object(["ok": .bool(true), "note": .string("She is already on this plan; nothing changed.")]))
        }
        let oldPlan = store.d.plan
        let oldKind = store.d.planKind
        store.usePlan(kind)
        let title = kind == "gain" ? "الجدول: أصبح جدول زيادة الوزن والعضل" : "الجدول: أصبح جدول إنقاص الوزن"
        return Outcome(response: .object([
            "ok": .bool(true),
            "plan": .string(kind),
            "note": .string("The whole week was replaced, portions fitted to her calories. Her edits to the old week are gone (she can undo)."),
        ]), action: AssistantAction(title: title, undo: .restorePlan(oldPlan, kind: oldKind)))
    }

    private func logPlanMeal(_ a: ToolArgs) -> Outcome {
        guard let mealId = a.string("meal_id"), !mealId.isEmpty else { return fail("meal_id is required (from get_meal_plan).") }
        guard let day = dayKey(a.string("day")) else { return fail("day must be today, yesterday or yyyy-MM-dd.") }
        var found: PlanMeal? = nil
        for d in store.d.plan {
            if let m = d.meals.first(where: { $0.id == mealId }) {
                found = m
                break
            }
        }
        guard let meal = found else { return fail("Unknown meal_id. Call get_meal_plan first.") }
        if store.isLogged(meal, day: day) { return fail("This plan meal is already logged for that day.") }
        store.logPlanMeal(meal, day: day)
        let m = store.planMacros(meal)
        let totals = store.totals(day)
        var o: [String: JSONValue] = [
            "ok": .bool(true),
            "meal": .string(meal.title),
            "logged": macrosJSON(m),
            "day_total_kcal": .num(totals.kcal),
        ]
        if let t = store.targets { o["remaining_kcal"] = .num(t.kcal - totals.kcal) }
        var title = "تسجيل وجبة الجدول: \(meal.title) · \(Fmt.n(m.kcal)) سعرة"
        if day != todayKey { title += " · " + dayLabel(day) }
        return Outcome(response: .object(o), action: AssistantAction(title: title, undo: .unlogPlanMeal(mealId: meal.id, day: day)))
    }

    private func shoppingList(_ a: ToolArgs) -> Outcome {
        let days = min(max(a.int("days") ?? 7, 1), 7)
        var start = todayIndex
        if let s = a.int("start_day_index"), (0...6).contains(s) { start = s }
        var grams: [String: Double] = [:]
        var order: [String] = []
        var dayNames: [String] = []
        for k in 0..<days {
            let i = (start + k) % 7
            guard store.d.plan.indices.contains(i) else { continue }
            dayNames.append(Fmt.weekdays[i])
            for m in store.d.plan[i].meals {
                for it in m.items {
                    if grams[it.food] == nil { order.append(it.food) }
                    grams[it.food, default: 0] += it.grams
                }
            }
        }
        var groups: [String: [JSONValue]] = [:]
        var aisles: [String] = []
        for id in order {
            guard let total = grams[id] else { continue }
            let f = store.food(id)
            var item: [String: JSONValue] = [
                "name": .string(f?.name ?? id),
                "total": .string(totalText(f, total)),
            ]
            if let f, f.hasUnit, let u = f.unit, let g = f.unitG, g > 0 {
                item["about"] = .string("≈ \(Fmt.n((total / g).rounded(.up))) \(u)")
            }
            if id.contains("cooked") { item["cooked_weight"] = .bool(true) }
            let aisle = f.map { FoodDB.shared.categoryName($0.cat) } ?? "أخرى"
            if groups[aisle] == nil { aisles.append(aisle) }
            groups[aisle, default: []].append(.object(item))
        }
        let list: [JSONValue] = aisles.map { name -> JSONValue in
            .object(["aisle": .string(name), "items": .array(groups[name] ?? [])])
        }
        return Outcome(response: .object([
            "days": JSONValue.list(dayNames),
            "list": .array(list),
            "note": .string("Totals are as eaten. Items with cooked_weight are cooked weights: buy about 1/3 of it dry for rice, about 1/2 for pasta or other grains. Round up to the pack sizes sold in Kuwait."),
        ]))
    }

    // MARK: training

    private func workoutSchedule() -> Outcome {
        let todayW = Fmt.weekday(Date())
        let weekStart = Fmt.startOfWeek(Date())
        var days: [JSONValue] = []
        for w in 1...7 {
            let id = store.d.schedule[String(w)] ?? ""
            var o: [String: JSONValue] = [
                "weekday": .int(w),
                "name": .string(Fmt.weekdays[w - 1]),
            ]
            if let wk = store.workout(id) {
                o["workout_id"] = .string(wk.id)
                o["title"] = .string(wk.title)
            } else {
                o["workout_id"] = .string("")
                o["title"] = .string("راحة")
            }
            if w == todayW { o["today"] = .bool(true) }
            if store.trained(on: Fmt.dayKey(Fmt.addDays(weekStart, w - 1))) { o["trained_this_week"] = .bool(true) }
            days.append(.object(o))
        }
        let programs: [JSONValue] = store.programs.map { w -> JSONValue in
            .object([
                "id": .string(w.id),
                "title": .string(w.title),
                "subtitle": .string(w.subtitle),
                "minutes": .int(w.minutes),
                "exercises": .int(w.exercises.count),
            ])
        }
        return Outcome(response: .object([
            "place": .string(store.trainsAtHome ? "home" : "gym"),
            "days": .array(days),
            "workouts": .array(programs),
            "sessions_this_week": .int(store.sessionsThisWeek()),
            "planned_per_week": .int(store.plannedPerWeek),
        ]))
    }

    private func setWorkoutDay(_ a: ToolArgs) -> Outcome {
        guard let w = a.int("weekday"), (1...7).contains(w) else { return fail("weekday must be 1 (Sunday) to 7 (Saturday).") }
        var id = a.string("workout_id") ?? ""
        if id.lowercased() == "rest" { id = "" }
        if !id.isEmpty {
            // keep to the program she follows now (gym or home)
            id = Store.schedule(["x": id], home: store.trainsAtHome, workouts: store.d.workouts)["x"] ?? id
            guard store.workout(id) != nil else { return fail("Unknown workout_id. See get_workout_schedule for the ids.") }
        }
        let key = String(w)
        let old = store.d.schedule[key] ?? ""
        if old == id {
            return Outcome(response: .object(["ok": .bool(true), "note": .string("That day already has this; nothing changed.")]))
        }
        store.d.schedule[key] = id
        let name = store.workout(id)?.title ?? "راحة"
        let title = "التمارين: \(Fmt.weekdays[w - 1]) ← \(name)"
        return Outcome(response: .object([
            "ok": .bool(true),
            "weekday": .int(w),
            "workout_id": .string(id),
            "title": .string(name),
            "planned_per_week": .int(store.plannedPerWeek),
        ]), action: AssistantAction(title: title, undo: .restoreScheduleDay(weekday: key, workoutId: old)))
    }

    private func setTrainingPlace(_ a: ToolArgs) -> Outcome {
        guard let p = a.string("place")?.lowercased(), p == "home" || p == "gym" else {
            return fail("place must be home or gym.")
        }
        let home = p == "home"
        if home == store.trainsAtHome {
            return Outcome(response: .object(["ok": .bool(true), "note": .string("Already set; nothing changed.")]))
        }
        store.setTrainsAtHome(home)
        let title = home ? "التمارين: أصبح برنامج البيت" : "التمارين: أصبح برنامج النادي"
        return Outcome(response: .object(["ok": .bool(true), "place": .string(p)]),
                       action: AssistantAction(title: title, undo: .restorePlace(home: !home)))
    }

    private func workout(_ a: ToolArgs) -> Outcome {
        let today = todayKey
        let id = a.string("workout_id") ?? ""
        let found: Workout?
        if id.isEmpty || id.lowercased() == "today" {
            found = store.workout(on: Date())
            if found == nil {
                return Outcome(response: .object([
                    "rest_day": .bool(true),
                    "note": .string("No workout is planned today. Use get_workout_schedule for the week."),
                ]))
            }
        } else {
            found = store.workout(id)
        }
        guard let w = found else { return fail("Unknown workout_id. See get_workout_schedule for the ids.") }
        let exercises: [JSONValue] = w.exercises.map { ex -> JSONValue in
            var o: [String: JSONValue] = [
                "id": .string(ex.id),
                "name": .string(ex.name),
                "muscle": .string(ex.muscle),
                "sets": .int(ex.sets),
                "reps": .string(ex.reps),
                "rest_seconds": .int(ex.rest),
                "tip": .string(ex.tip),
            ]
            if let last = store.last(ex.id, before: today) { o["last_best_set"] = .string(last) }
            if store.readyToAddWeight(ex, before: today) { o["ready_to_add_weight"] = .bool(true) }
            let done = store.setLogs(today, ex.id, count: ex.sets).filter { $0.done }.count
            if done > 0 { o["sets_done_today"] = .int(done) }
            return .object(o)
        }
        var o: [String: JSONValue] = [
            "id": .string(w.id),
            "title": .string(w.title),
            "subtitle": .string(w.subtitle),
            "place": .string(w.isHome ? "home" : "gym"),
            "minutes": .int(w.minutes),
            "exercises": .array(exercises),
            "finished_today": .bool(store.isFinished(w.id, day: today)),
        ]
        if let g = w.gear, !g.isEmpty { o["gear"] = .string(g) }
        return Outcome(response: .object(o))
    }

    // MARK: body

    private func logWeight(_ a: ToolArgs) -> Outcome {
        guard let kg = a.double("kg"), kg >= 25, kg <= 250 else { return fail("kg must be 25-250.") }
        guard let day = dayKey(a.string("day")) else { return fail("day must be today, yesterday or yyyy-MM-dd.") }
        let oldWeights = store.d.weights
        let oldProfileWeight = store.d.profile?.weight
        let value = (kg * 10).rounded() / 10
        store.addWeight(value, day: day)
        var o: [String: JSONValue] = ["ok": .bool(true), "kg": .num(value, 1), "day": .string(day)]
        if let first = store.d.weights.first { o["change_since_first_kg"] = .num(value - first.kg, 1) }
        if let p = store.d.profile { o["goal_weight"] = .num(p.goalWeight, 1) }
        var title = "الوزن: " + Fmt.n(value, digits: 1) + " كغ"
        if day != todayKey { title += " · " + dayLabel(day) }
        return Outcome(response: .object(o),
                       action: AssistantAction(title: title, undo: .restoreWeights(oldWeights, profileWeight: oldProfileWeight)))
    }

    private func water(_ a: ToolArgs, add: Bool) -> Outcome {
        guard let ml = a.int("ml") else { return fail("ml is required.") }
        guard let day = dayKey(a.string("day")) else { return fail("day must be today, yesterday or yyyy-MM-dd.") }
        let old = store.water(day)
        let total = add ? old + ml : ml
        guard abs(ml) <= 10000, total >= 0, total <= 10000 else { return fail("ml must be 0-10000.") }
        store.setWater(total, day: day)
        var o: [String: JSONValue] = ["ok": .bool(true), "water_ml": .int(store.water(day)), "day": .string(day)]
        if let t = store.targets { o["target_ml"] = .num(t.water) }
        var title = "الماء: "
        if add {
            let sign = ml >= 0 ? "+" : ""
            title += "\(sign)\(ml) مل · المجموع "
        }
        title += "\(store.water(day)) مل"
        if day != todayKey { title += " · " + dayLabel(day) }
        return Outcome(response: .object(o),
                       action: AssistantAction(title: title, undo: .restoreWater(day: day, ml: old)))
    }

    private func addMeasurement(_ a: ToolArgs) -> Outcome {
        guard let day = dayKey(a.string("day")) else { return fail("day must be today, yesterday or yyyy-MM-dd.") }
        let waist = a.double("waist")
        let hips = a.double("hips")
        let thigh = a.double("thigh")
        let arm = a.double("arm")
        let given = [waist, hips, thigh, arm].compactMap { $0 }
        guard !given.isEmpty else { return fail("Give at least one of waist, hips, thigh, arm (cm).") }
        guard given.allSatisfy({ $0 >= 10 && $0 <= 250 }) else { return fail("Measurements are in cm (10-250).") }
        let old = store.d.measurements.first { $0.day == day }
        var m = old ?? BodyMeasurement(day: day)
        var parts: [String] = []
        if let v = waist { m.waist = v; parts.append("خصر " + Fmt.n(v, digits: 1)) }
        if let v = hips { m.hips = v; parts.append("ورك " + Fmt.n(v, digits: 1)) }
        if let v = thigh { m.thigh = v; parts.append("فخذ " + Fmt.n(v, digits: 1)) }
        if let v = arm { m.arm = v; parts.append("ذراع " + Fmt.n(v, digits: 1)) }
        store.addMeasurement(m)
        var o: [String: JSONValue] = ["ok": .bool(true), "saved": measurementJSON(m)]
        if let first = store.d.measurements.first, first.day != day { o["first"] = measurementJSON(first) }
        let title = "القياسات: \(parts.joined(separator: " · ")) سم"
        return Outcome(response: .object(o),
                       action: AssistantAction(title: title, undo: .restoreMeasurement(day: day, old: old)))
    }

    private func measurementJSON(_ m: BodyMeasurement) -> JSONValue {
        var o: [String: JSONValue] = ["day": .string(m.day)]
        if let v = m.waist { o["waist"] = .num(v, 1) }
        if let v = m.hips { o["hips"] = .num(v, 1) }
        if let v = m.thigh { o["thigh"] = .num(v, 1) }
        if let v = m.arm { o["arm"] = .num(v, 1) }
        if let r = m.waistToHip { o["waist_to_hip"] = .num(r, 2) }
        return .object(o)
    }

    private func progress() -> Outcome {
        var o: [String: JSONValue] = [:]
        let weights = store.d.weights
        if let first = weights.first, let last = weights.last {
            let recent: [JSONValue] = weights.suffix(8).map { w -> JSONValue in
                .object(["day": .string(w.day), "kg": .num(w.kg, 1)])
            }
            o["weight"] = .object([
                "first": .object(["day": .string(first.day), "kg": .num(first.kg, 1)]),
                "latest": .object(["day": .string(last.day), "kg": .num(last.kg, 1)]),
                "change_kg": .num(last.kg - first.kg, 1),
                "recent": .array(recent),
            ])
        }
        if let p = store.d.profile {
            o["goal_weight"] = .num(p.goalWeight, 1)
            o["goal"] = .string(p.goal.title)
        }
        let ms = store.d.measurements
        if let first = ms.first, let last = ms.last {
            o["measurements_cm"] = .object([
                "first": measurementJSON(first),
                "latest": measurementJSON(last),
                "count": .int(ms.count),
            ])
        }
        let recentSessions: [JSONValue] = store.d.sessions.suffix(5).map { s -> JSONValue in
            .object(["day": .string(s.day), "title": .string(s.title)])
        }
        o["training"] = .object([
            "sessions_this_week": .int(store.sessionsThisWeek()),
            "planned_per_week": .int(store.plannedPerWeek),
            "total_sessions": .int(store.d.sessions.count),
            "recent": .array(recentSessions),
        ])
        var kcals: [Double] = []
        for k in 0..<7 {
            let t = store.totals(Fmt.dayKey(Fmt.addDays(Date(), -k))).kcal
            if t > 0 { kcals.append(t) }
        }
        if !kcals.isEmpty {
            var food: [String: JSONValue] = [
                "days_logged": .int(kcals.count),
                "average_kcal": .num(kcals.reduce(0, +) / Double(kcals.count)),
            ]
            if let t = store.targets { food["target_kcal"] = .num(t.kcal) }
            o["food_last_7_days"] = .object(food)
        }
        return Outcome(response: .object(o))
    }
}

// MARK: - Declarations for Gemini

/// OpenAPI-subset schemas, as the Gemini API takes them.
private enum ToolSchema {
    static func obj(_ props: [String: JSONValue], required: [String] = []) -> JSONValue {
        var o: [String: JSONValue] = ["type": .string("OBJECT"), "properties": .object(props)]
        if !required.isEmpty { o["required"] = JSONValue.list(required) }
        return .object(o)
    }

    static func str(_ d: String) -> JSONValue {
        .object(["type": .string("STRING"), "description": .string(d)])
    }

    static func oneOf(_ d: String, _ values: [String]) -> JSONValue {
        .object([
            "type": .string("STRING"),
            "format": .string("enum"),
            "description": .string(d),
            "enum": JSONValue.list(values),
        ])
    }

    static func num(_ d: String) -> JSONValue {
        .object(["type": .string("NUMBER"), "description": .string(d)])
    }

    static func int(_ d: String) -> JSONValue {
        .object(["type": .string("INTEGER"), "description": .string(d)])
    }

    static func bool(_ d: String) -> JSONValue {
        .object(["type": .string("BOOLEAN"), "description": .string(d)])
    }

    static func fn(_ name: String, _ d: String, _ params: JSONValue? = nil) -> JSONValue {
        var o: [String: JSONValue] = ["name": .string(name), "description": .string(d)]
        if let p = params { o["parameters"] = p }
        return .object(o)
    }
}

enum AssistantToolSpec {
    private static let dayParam = ToolSchema.str("\"today\" (default), \"yesterday\" or yyyy-MM-dd.")

    static let declarations: [JSONValue] = foodTools + planTools + trainingTools + bodyTools

    private static let foodTools: [JSONValue] = [
        ToolSchema.fn("search_foods",
                      "Search the app's foods: built-in Gulf/Arabic foods and dishes, her own saved foods, and about 15,000 packaged products sold in Kuwait supermarkets (Sultan Center, Lulu, co-ops, Al Faysal bakery…). Search in Arabic or English, by name or brand. Returns food ids and nutrition per 100 g (or 100 ml for liquids).",
                      ToolSchema.obj([
                          "query": ToolSchema.str("Food or product name, or brand."),
                          "limit": ToolSchema.int("Max results per source, 1-20 (default 8)."),
                      ], required: ["query"])),
        ToolSchema.fn("lookup_barcode",
                      "Find a packaged product by the digits of its barcode (the bundled Kuwait products, then Open Food Facts online).",
                      ToolSchema.obj(["barcode": ToolSchema.str("The barcode digits.")], required: ["barcode"])),
        ToolSchema.fn("log_food",
                      "Log a food or drink into her food diary. food_id comes from search_foods, lookup_barcode or add_custom_food.",
                      ToolSchema.obj([
                          "food_id": ToolSchema.str("The food id."),
                          "amount": ToolSchema.num("Amount in grams, or ml for drinks/liquids."),
                          "units": ToolSchema.num("Instead of amount: how many of the food's unit (e.g. 2 pieces)."),
                          "meal": ToolSchema.oneOf("The meal; default by the time of day.", ["breakfast", "lunch", "dinner", "snack"]),
                          "day": dayParam,
                      ], required: ["food_id"])),
        ToolSchema.fn("add_custom_food",
                      "Save a new food to her foods (أكلاتي), e.g. from a nutrition-label photo or when search finds nothing. All values per 100 g, or per 100 ml if liquid: convert per-serving label values first. Returns food_id for log_food.",
                      ToolSchema.obj([
                          "name": ToolSchema.str("Name in Arabic as she would say it, with the product name if known."),
                          "kcal": ToolSchema.num("kcal per 100 g (or 100 ml)."),
                          "protein": ToolSchema.num("Protein g per 100 g (or 100 ml)."),
                          "carbs": ToolSchema.num("Carbohydrate g per 100 g (or 100 ml)."),
                          "fat": ToolSchema.num("Fat g per 100 g (or 100 ml)."),
                          "liquid": ToolSchema.bool("True for drinks and other liquids measured in ml."),
                          "unit_name": ToolSchema.str("Serving name, e.g. حبة, علبة, كوب, قطعة."),
                          "unit_amount": ToolSchema.num("Grams (or ml) in one serving."),
                          "brand": ToolSchema.str("Brand, if known."),
                          "estimate": ToolSchema.bool("True when the values are your estimate, not read from a label."),
                      ], required: ["name", "kcal", "protein", "carbs", "fat"])),
        ToolSchema.fn("delete_log_entry",
                      "Delete one entry from her food diary.",
                      ToolSchema.obj(["entry_id": ToolSchema.str("entry_id from get_day_summary or log_food.")], required: ["entry_id"])),
        ToolSchema.fn("get_day_summary",
                      "Her day: calorie and macro targets, what she ate (diary entries with entry_id, by meal), totals, what remains, water, the planned workout and whether she trained.",
                      ToolSchema.obj(["day": dayParam])),
    ]

    private static let planTools: [JSONValue] = [
        ToolSchema.fn("get_meal_plan",
                      "One day of her weekly meal plan: meals (meal_id), items (food_id, amount, kcal, protein) and the day's totals against her target.",
                      ToolSchema.obj(["day_index": ToolSchema.int("0 = Sunday … 6 = Saturday. Omit for today.")])),
        ToolSchema.fn("update_meal_plan_item",
                      "Change one item of a meal in her plan. Replace: food_id_to_replace + new_food_id (amount optional; by default the new portion has about the same calories). Change the portion: food_id_to_replace + amount (0 removes the item). Add: new_food_id + amount, without food_id_to_replace.",
                      ToolSchema.obj([
                          "day_index": ToolSchema.int("0 = Sunday … 6 = Saturday."),
                          "meal_id": ToolSchema.str("meal_id from get_meal_plan."),
                          "food_id_to_replace": ToolSchema.str("food_id of the item to change or remove."),
                          "new_food_id": ToolSchema.str("food_id of the new food (from search_foods)."),
                          "amount": ToolSchema.num("Grams (ml for liquids)."),
                      ], required: ["day_index", "meal_id"])),
        ToolSchema.fn("switch_plan",
                      "Replace the whole weekly meal plan with the app's lean-gain week (gain) or weight-loss week (lose), portions fitted to her calories. Her edits to the current week are lost, so ask her first.",
                      ToolSchema.obj(["kind": ToolSchema.oneOf("Which week.", ["gain", "lose"])], required: ["kind"])),
        ToolSchema.fn("log_plan_meal",
                      "Log a whole meal of her plan into her diary, when she says she ate it as planned.",
                      ToolSchema.obj([
                          "meal_id": ToolSchema.str("meal_id from get_meal_plan."),
                          "day": dayParam,
                      ], required: ["meal_id"])),
        ToolSchema.fn("shopping_list",
                      "A grocery list from her meal plan: the total of each food over the coming days, grouped by aisle.",
                      ToolSchema.obj([
                          "days": ToolSchema.int("How many days, 1-7 (default 7)."),
                          "start_day_index": ToolSchema.int("First day, 0 = Sunday … 6 = Saturday (default today)."),
                      ])),
    ]

    private static let trainingTools: [JSONValue] = [
        ToolSchema.fn("get_workout_schedule",
                      "Her weekly training schedule (weekday 1 = Sunday … 7 = Saturday), where she trains (gym or home), the workouts of her program and the sessions done this week."),
        ToolSchema.fn("set_workout_day",
                      "Set the workout of one weekday, or make it a rest day.",
                      ToolSchema.obj([
                          "weekday": ToolSchema.int("1 = Sunday … 7 = Saturday."),
                          "workout_id": ToolSchema.str("Workout id from get_workout_schedule, or \"\" for a rest day."),
                      ], required: ["weekday", "workout_id"])),
        ToolSchema.fn("set_training_place",
                      "Switch her program between the gym and home. Each day keeps the matching workout.",
                      ToolSchema.obj(["place": ToolSchema.oneOf("Where she trains.", ["home", "gym"])], required: ["place"])),
        ToolSchema.fn("get_workout",
                      "A workout's exercises: sets, reps, rest, a form tip, her best last set, whether she is ready to add weight, and sets done today.",
                      ToolSchema.obj(["workout_id": ToolSchema.str("Workout id. Omit for today's workout.")])),
    ]

    private static let bodyTools: [JSONValue] = [
        ToolSchema.fn("log_weight",
                      "Save her body weight.",
                      ToolSchema.obj([
                          "kg": ToolSchema.num("Weight in kg."),
                          "day": dayParam,
                      ], required: ["kg"])),
        ToolSchema.fn("set_water",
                      "Set the total water she drank in a day, in ml.",
                      ToolSchema.obj([
                          "ml": ToolSchema.int("Total ml."),
                          "day": dayParam,
                      ], required: ["ml"])),
        ToolSchema.fn("add_water",
                      "Add water she just drank (a glass ≈ 250 ml, a small bottle ≈ 330 ml, a big bottle ≈ 600 ml). Negative to take some off.",
                      ToolSchema.obj([
                          "ml": ToolSchema.int("ml to add."),
                          "day": dayParam,
                      ], required: ["ml"])),
        ToolSchema.fn("add_measurement",
                      "Save body measurements in cm. Only the ones given change; the others of that day stay.",
                      ToolSchema.obj([
                          "waist": ToolSchema.num("Waist, cm."),
                          "hips": ToolSchema.num("Hips around the widest part of the glutes, cm."),
                          "thigh": ToolSchema.num("Thigh, cm."),
                          "arm": ToolSchema.num("Upper arm, cm."),
                          "day": dayParam,
                      ])),
        ToolSchema.fn("get_progress",
                      "Her progress: weight history and change, goal weight, first and latest body measurements, training sessions this week against plan, and average calories over the last 7 days."),
    ]

    /// A few words for the typing indicator while a tool runs.
    static func status(_ name: String) -> String {
        switch name {
        case "search_foods": return "أبحث عن الطعام…"
        case "lookup_barcode": return "أبحث عن الباركود…"
        case "log_food", "log_plan_meal": return "أسجّل…"
        case "add_custom_food": return "أضيف الأكلة…"
        case "delete_log_entry": return "أحذف…"
        case "get_day_summary": return gw("أراجع يومكِ…", "أراجع يومك…")
        case "get_meal_plan": return gw("أراجع جدولكِ…", "أراجع جدولك…")
        case "update_meal_plan_item", "switch_plan": return "أعدّل الجدول…"
        case "shopping_list": return "أُعدّ قائمة المشتريات…"
        case "get_workout_schedule", "get_workout": return gw("أراجع تمارينكِ…", "أراجع تمارينك…")
        case "set_workout_day", "set_training_place": return "أعدّل التمارين…"
        case "log_weight": return "أسجّل الوزن…"
        case "set_water", "add_water": return "أسجّل الماء…"
        case "add_measurement": return "أسجّل القياسات…"
        case "get_progress": return gw("أراجع تقدّمكِ…", "أراجع تقدّمك…")
        default: return "أفكر…"
        }
    }
}
