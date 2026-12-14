import Foundation

/// Demo data for the "checkin" and "checkins" screenshots: her lean-gain profile, four weeks of
/// weigh-ins (55.0 → 55.2 kg, slower than the aim), a week of food logged from the plan, a
/// +100 kcal change two weeks ago and an on-track check-in last week. Today a check-in is due
/// and suggests another +100 kcal (2250 → 2350).
enum CheckInDemo {
    static func fill(_ d: inout AppData) {
        let now = Date()
        func key(_ back: Int) -> String { Fmt.dayKey(Fmt.addDays(now, -back)) }

        var p = d.profile ?? Profile()
        p.age = 28
        p.height = 162
        p.weight = 55.2
        p.goalWeight = 62
        p.activity = .moderate
        p.goal = .gain
        p.customKcal = nil
        d.profile = p
        d.autoAdjust = true
        d.kcalAdjust = 100
        d.planKind = "gain"
        d.plan = Store.defaultPlan("gain", for: p, adjust: 100)

        // Every other morning; days back → kg.
        let series: [(Int, Double)] = [
            (28, 54.9), (26, 55.0), (24, 54.8), (22, 55.0),
            (20, 54.9), (18, 55.1), (16, 55.0), (14, 55.2),
            (12, 55.1), (10, 55.2), (8, 55.0),
            (6, 55.3), (4, 55.1), (2, 55.2), (0, 55.2),
        ]
        d.weights = series.map { item in WeightEntry(day: key(item.0), kg: item.1) }

        let base = Nutrition.targets(p, adjust: 0).kcal
        let raised = Nutrition.targets(p, adjust: 100).kcal
        let firstNote = "نقترح زيادة 100 سعرة، ليصبح هدفكِ \(Fmt.n(raised)) سعرة بدلًا من \(Fmt.n(base))."
        d.checkIns = [
            CheckIn(day: key(14), rate: 0.02, avgWeight: 55.0, oldKcal: base, newKcal: raised, applied: true,
                    note: firstNote,
                    kind: CheckInKind.change.rawValue),
            CheckIn(day: key(7), rate: 0.16, avgWeight: 55.1, oldKcal: raised, newKcal: raised, applied: false,
                    note: "معدّلكِ زيادة 0.16 كغ في الأسبوع، وهذا ضمن المطلوب.",
                    kind: CheckInKind.keep.rawValue),
        ]

        // The plan's meals logged on six of the last seven days.
        for back in 1...7 where back != 4 {
            let date = Fmt.addDays(now, -back)
            let day = Fmt.dayKey(date)
            let index = Fmt.weekday(date) - 1
            guard d.plan.indices.contains(index) else { continue }
            for meal in d.plan[index].meals {
                for it in meal.items {
                    guard let food = FoodDB.shared.byId[it.food] else { continue }
                    let m = food.macros(grams: it.grams)
                    d.log.append(LogEntry(day: day, meal: meal.kind, foodId: food.id, name: food.name, grams: it.grams,
                                          amount: Store.amountLabel(food, it.grams), kcal: m.kcal, p: m.p, c: m.c, f: m.f,
                                          source: meal.id))
                }
            }
        }
    }
}
