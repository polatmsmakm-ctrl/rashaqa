import Foundation

/// Demo content of the Food section for the CI screenshots (in memory only).
enum FoodDemo {
    static func fill(_ d: inout AppData) {
        func item(_ id: String, _ grams: Double) -> SavedMealItem? {
            guard let f = FoodDB.shared.byId[id] else { return nil }
            let m = f.macros(grams: grams)
            return SavedMealItem(foodId: id, name: f.name, grams: grams, liquid: f.isLiquid,
                                 kcal: m.kcal, p: m.p, c: m.c, f: m.f)
        }
        let breakfast = [item("boiled-egg", 100), item("whole-wheat-toast", 30), item("low-fat-labneh", 40),
                         item("cucumber", 100)].compactMap { $0 }
        let work = [item("grilled-chicken-breast", 150), item("basmati-rice-cooked", 150),
                    item("green-salad-no-dressing", 150)].compactMap { $0 }
        let snack = [item("greek-yogurt-nonfat", 170), item("blueberries", 75), item("almonds", 15)].compactMap { $0 }
        d.savedMeals = [
            SavedMeal(name: "فطوري المعتاد", meal: .breakfast, items: breakfast),
            SavedMeal(name: "غداء الدوام", meal: .lunch, items: work),
            SavedMeal(name: "سناك البروتين", meal: .snack, items: snack),
        ].filter { !$0.items.isEmpty }

        d.shopping.checked = ["cucumber", "boiled-egg", "tomato"]
        d.shopping.extras = [ShoppingExtra(name: "قهوة مختصة"), ShoppingExtra(name: "ليمون")]
        d.shopping.since = Fmt.dayKey(Date())

        d.reminders[.protein].on = true
        if Screens.name.hasPrefix("ramadan") {
            d.ramadan.on = true
            d.ramadan.start = Fmt.dayKey(Fmt.addDays(Date(), -4))
            d.ramadan.end = Fmt.dayKey(Fmt.addDays(Date(), 25))
        }
    }
}
