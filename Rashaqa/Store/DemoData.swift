import Foundation

/// Sample data for the CI screenshots (launched with `-demo YES`); never saved.
enum DemoData {
    static func make() -> AppData {
        var d = AppData()
        d.workouts = Defaults.workouts.workouts
        d.schedule = Defaults.workouts.schedule
        if Screens.name.hasPrefix("home") {
            d.place = "home"
            d.schedule = Store.schedule(d.schedule, home: true, workouts: d.workouts)
        }
        d.plan = Defaults.plan
        if Screens.name == "onboarding" || Screens.name == "result" { return d }

        var p = Profile()
        p.name = "نورة"
        p.age = 29
        p.height = 163
        p.weight = 69.4
        p.goalWeight = 60
        p.activity = .light
        p.goal = .lose
        if Screens.name == "gain" || Screens.name == "body" {
            p.age = 28
            p.height = 162
            p.weight = 55
            p.goalWeight = 62
            p.activity = .moderate
            p.goal = .gain
        }
        d.profile = p
        d.planKind = Store.planKind(for: p.goal)
        d.plan = Store.defaultPlan(Store.planKind(for: p.goal), for: p)
        let sizes: [(Double, Double, Double, Double)] = [(66, 90, 52, 25), (66, 91.5, 53, 25.5), (65.5, 93, 54, 26)]
        for (i, s) in sizes.enumerated() {
            let day = Fmt.dayKey(Fmt.addDays(Date(), -14 * (sizes.count - 1 - i)))
            d.measurements.append(BodyMeasurement(day: day, waist: s.0, hips: s.1, thigh: s.2, arm: s.3))
        }

        let today = Fmt.dayKey(Date())
        func add(_ id: String, _ grams: Double, _ meal: Meal) {
            guard let food = FoodDB.shared.byId[id] else { return }
            let m = food.macros(grams: grams)
            d.log.append(LogEntry(day: today, meal: meal, foodId: id, name: food.name, grams: grams,
                                  amount: Store.amountLabel(food, grams), kcal: m.kcal, p: m.p, c: m.c, f: m.f))
        }
        add("boiled-egg", 100, .breakfast)
        add("whole-wheat-toast", 30, .breakfast)
        add("cucumber", 100, .breakfast)
        add("spanish-latte", 350, .breakfast)
        add("greek-yogurt-nonfat", 170, .snack)
        add("sukkari-dates", 30, .snack)
        add("chicken-kabsa", 300, .lunch)
        add("green-salad-no-dressing", 150, .lunch)
        d.water[today] = 1250

        let weights = [72.6, 72.1, 71.5, 71.2, 70.6, 70.3, 69.8, 69.4]
        for (i, kg) in weights.enumerated() {
            let day = Fmt.dayKey(Fmt.addDays(Date(), -7 * (weights.count - 1 - i)))
            d.weights.append(WeightEntry(day: day, kg: kg))
        }
        // Progress photos: drawn in memory for the screenshots, never written to disk.
        d.photos = ProgressPhotoDemo.photos(weights: d.weights)

        let lastWeek = Fmt.dayKey(Fmt.addDays(Date(), -7))
        d.setLogs[lastWeek] = [
            "hip-thrust": Array(repeating: SetLog(weight: "40", reps: "12", done: true), count: 4),
            "goblet-squat": [SetLog(weight: "12", reps: "12", done: true)],
        ]
        d.setLogs[today] = [
            "hip-thrust": [SetLog(weight: "45", reps: "12", done: true), SetLog(weight: "50", reps: "10", done: true)],
        ]
        for back in [1, 2] {
            let day = Fmt.addDays(Date(), -back)
            if let id = d.schedule[String(Fmt.weekday(day))], !id.isEmpty,
               let w = d.workouts.first(where: { $0.id == id }) {
                d.sessions.append(WorkoutSession(day: Fmt.dayKey(day), workoutId: id, title: w.title))
            }
        }
        if TrainingDemo.screens.contains(Screens.name) { TrainingDemo.fill(&d) }  // 8 weeks of training (Training/TrainingDemo.swift)
        d.favorites = ["chicken-kabsa", "greek-yogurt-nonfat", "sukkari-dates"]
        d.recents = ["spanish-latte", "boiled-egg", "whole-wheat-toast", "chicken-kabsa"]
        d.reminders = Reminders.demo  // a few reminders on (Activity/MoreReminders.swift); never scheduled
        FoodDemo.fill(&d)  // saved meals, shopping ticks, Ramadan mode for "ramadan" (Food/FoodDemo.swift)
        if Screens.name == "report" { WeeklyReportDemo.fill(&d) }  // a full week (Backup/WeeklyReport.swift)
        if Screens.name == "checkin" || Screens.name == "checkins" { CheckInDemo.fill(&d) }  // lean gain + a due check-in (Progress/CheckInDemo.swift)
        BodyDemo.fill(&d)  // cycle (day 12), a week of sleep, the neck on the measurements (Body/BodyDemo.swift)
        MotivationDemo.fill(&d)  // measurement goals; badge history for awards/monthly/celebrate (Motivation/MotivationHooks.swift)
        return d
    }
}
