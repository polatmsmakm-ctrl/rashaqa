import Foundation

struct Targets {
    var bmr: Double
    var tdee: Double
    var kcal: Double
    var protein: Double
    var carbs: Double
    var fat: Double
    var water: Double
    var bmi: Double

    /// Expected change in kg per week (7700 kcal ≈ 1 kg).
    var weeklyChange: Double { (kcal - tdee) * 7 / 7700 }
}

enum Nutrition {
    /// Mifflin-St Jeor for the resting rate, times the activity factor, then
    /// the goal. Protein per kg (of a healthy reference weight when BMI is over
    /// 30): 1.8 g when losing, 2 g when building muscle, 1.6 g otherwise.
    /// Fat 28 % of calories, carbs the rest.
    static func targets(_ p: Profile) -> Targets {
        targets(p, adjust: 0)
    }

    /// The most the weekly check-ins may move the calculated calories, either way.
    static let maxAdjust = 500.0

    /// The lowest daily calories the app suggests.
    static func floorKcal(_ p: Profile) -> Double { p.sex == .female ? 1200 : 1500 }

    /// The coach's calories when she set a usable number; nil otherwise.
    static func coachKcal(_ p: Profile?) -> Double? {
        guard let c = p?.customKcal, c >= 800 else { return nil }
        return c
    }

    /// Same as `targets(_:)`, with `adjust` kcal from the weekly check-ins added to the
    /// calculated calories before the macro split (clamped to ±500, never under the floor).
    /// Protein stays per kg; fat and carbs take the change. Calories set by the coach
    /// are used as they are, without the adjustment.
    static func targets(_ p: Profile, adjust: Double) -> Targets {
        let s = p.sex == .female ? -161.0 : 5.0
        let bmr = 10 * p.weight + 6.25 * p.height - 5 * Double(p.age) + s
        let tdee = bmr * p.activity.factor
        var kcal = tdee * p.goal.factor
        // a chosen pace sets the daily surplus or deficit instead of the goal's percentage
        if let pace = GoalPace.of(p) { kcal = tdee + pace.dailyChange(p) }
        if adjust.isFinite { kcal += min(max(adjust, -maxAdjust), maxAdjust) }
        let floor = floorKcal(p)
        kcal = max(kcal, floor)
        if let c = coachKcal(p) { kcal = c }
        kcal = (kcal / 10).rounded() * 10

        let m = p.height / 100
        let bmi = m > 0 ? p.weight / (m * m) : 0
        let refWeight = bmi > 30 ? 27 * m * m : p.weight
        let perKg: Double
        switch p.goal {
        case .lose, .loseSlow: perKg = 1.8
        case .gain: perKg = 2.0
        case .maintain: perKg = 1.6
        }
        var protein = (refWeight * perKg).rounded()
        let fat = (kcal * 0.28 / 9).rounded()
        var carbs = ((kcal - protein * 4 - fat * 9) / 4).rounded()
        if carbs < 50 {
            carbs = 50
            protein = max(60, ((kcal - fat * 9 - carbs * 4) / 4).rounded())
        }
        let water = ((p.weight * 35) / 250).rounded() * 250
        return Targets(bmr: bmr, tdee: tdee, kcal: kcal, protein: protein, carbs: carbs,
                       fat: fat, water: max(1500, water), bmi: bmi)
    }

    static func bmiLabel(_ bmi: Double) -> String {
        if bmi < 18.5 { return "أقل من الطبيعي" }
        if bmi < 25 { return "وزن طبيعي" }
        if bmi < 30 { return "زيادة وزن" }
        return "سمنة"
    }
}
