import Foundation

// MARK: - Person

enum Sex: String, Codable, CaseIterable, Identifiable {
    case female, male
    var id: String { rawValue }
    var title: String { self == .female ? "أنثى" : "ذكر" }
}

enum Activity: String, Codable, CaseIterable, Identifiable {
    case sedentary, light, moderate, active, athlete
    var id: String { rawValue }

    var factor: Double {
        switch self {
        case .sedentary: return 1.2
        case .light: return 1.375
        case .moderate: return 1.55
        case .active: return 1.725
        case .athlete: return 1.9
        }
    }

    var title: String {
        switch self {
        case .sedentary: return gw("قليلة الحركة", "قليل الحركة")
        case .light: return "نشاط خفيف"
        case .moderate: return "نشاط متوسط"
        case .active: return "نشاط عالٍ"
        case .athlete: return gw("رياضية جداً", "رياضي جداً")
        }
    }

    var detail: String {
        switch self {
        case .sedentary: return "عمل مكتبي دون تمارين"
        case .light: return "تمرين 1-3 أيام في الأسبوع"
        case .moderate: return "تمرين 3-5 أيام في الأسبوع"
        case .active: return "تمرين 6-7 أيام في الأسبوع"
        case .athlete: return "تمرين مرتين يوميًا أو عمل بدني"
        }
    }
}

enum Goal: String, Codable, CaseIterable, Identifiable {
    case lose, loseSlow, maintain, gain
    var id: String { rawValue }

    var factor: Double {
        switch self {
        case .lose: return 0.8
        case .loseSlow: return 0.9
        case .maintain: return 1.0
        case .gain: return 1.1
        }
    }

    var title: String {
        switch self {
        case .lose: return "إنقاص الوزن"
        case .loseSlow: return "إنقاص الوزن تدريجيًا"
        case .maintain: return "تثبيت الوزن"
        case .gain: return "زيادة الوزن والعضل"
        }
    }

    var detail: String {
        switch self {
        case .lose: return gw("عجز 20% من احتياجكِ، نتيجة أسرع", "عجز 20% من احتياجك، نتيجة أسرع")
        case .loseSlow: return "عجز 10%، أسهل في الالتزام"
        case .maintain: return gw("مساوٍ لاحتياجكِ اليومي", "مساوٍ لاحتياجك اليومي")
        case .gain: return "فائض 10% مع تمارين المقاومة"
        }
    }

    var icon: String {
        switch self {
        case .lose: return "arrow.down.circle.fill"
        case .loseSlow: return "arrow.down.right.circle.fill"
        case .maintain: return "equal.circle.fill"
        case .gain: return "arrow.up.circle.fill"
        }
    }
}

struct Profile: Codable, Equatable {
    var name = ""
    var sex = Sex.female
    var age = 28
    var height = 162.0
    var weight = 68.0
    var goalWeight = 60.0
    var activity = Activity.light
    var goal = Goal.lose
    /// Calories set by the coach; replaces the calculated target when set.
    var customKcal: Double? = nil
    /// GoalPace raw value ("recommended", "average", "fast"); nil uses the goal's percentage.
    var pace: String? = nil
}

// MARK: - Food

struct FoodCategory: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var icon: String
}

/// Values are per 100 g, or per 100 ml for drinks (`liquid`). For a drink every amount
/// (`unitG`, a log entry's `grams`, a plan item's `grams`) is in ml; a ml is taken as a gram.
struct Food: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var en: String = ""
    var cat: String = "custom"
    var kcal: Double
    var p: Double
    var c: Double
    var f: Double
    var unit: String? = nil
    var unitG: Double? = nil
    var syn: String? = nil
    var brand: String? = nil
    // New fields stay optional and last: saved data without them still opens, and the
    // memberwise `Food(id:name:…)` calls keep working.
    /// true for drinks: values per 100 ml, amounts in ml ("l" in the JSON).
    var liquid: Bool? = nil
    /// true when the values are typical values for that kind of food, not from its label ("x").
    var est: Bool? = nil

    enum CodingKeys: String, CodingKey {
        case id, name = "n", en = "e", cat = "c", kcal = "k", p, c = "cb", f
        case unit = "u", unitG = "g", syn = "s", brand = "b"
        case liquid = "l", est = "x"
    }

    var isLiquid: Bool { liquid == true }
    var isEstimate: Bool { est == true }
    /// The short unit of an amount: "مل" for drinks, "غ" for the rest.
    var amountUnit: String { isLiquid ? "مل" : "غ" }
    /// The unit as a word, for pickers and captions: "مل" or "غرام".
    var amountUnitWord: String { isLiquid ? "مل" : "غرام" }

    var hasUnit: Bool { (unitG ?? 0) > 0 && !(unit ?? "").isEmpty }

    func macros(grams: Double) -> Macros {
        let k = grams / 100
        return Macros(kcal: kcal * k, p: p * k, c: c * k, f: f * k)
    }

    /// The usual portion: one unit when the food has one, else 100 g (100 ml for drinks).
    var portionGrams: Double { hasUnit ? (unitG ?? 100) : 100 }

    /// "1 حبة · 60 غ", "1 كوب · 250 مل", "100 غ" or "100 مل".
    var portionLabel: String {
        if hasUnit, let u = unit, let g = unitG { return "1 \(u) · \(Fmt.n(g)) \(amountUnit)" }
        return "100 " + amountUnit
    }
}

struct Macros: Equatable {
    var kcal = 0.0
    var p = 0.0
    var c = 0.0
    var f = 0.0

    static let zero = Macros()

    static func + (a: Macros, b: Macros) -> Macros {
        Macros(kcal: a.kcal + b.kcal, p: a.p + b.p, c: a.c + b.c, f: a.f + b.f)
    }
}

enum Meal: String, Codable, CaseIterable, Identifiable {
    case breakfast, lunch, dinner, snack
    var id: String { rawValue }

    var title: String {
        switch self {
        case .breakfast: return "الفطور"
        case .lunch: return "الغداء"
        case .dinner: return "العشاء"
        case .snack: return "وجبة خفيفة"
        }
    }

    var icon: String {
        switch self {
        case .breakfast: return "sunrise.fill"
        case .lunch: return "sun.max.fill"
        case .dinner: return "moon.stars.fill"
        case .snack: return "leaf.fill"
        }
    }

    static func current(_ d: Date = Date()) -> Meal {
        let h = Fmt.calendar.component(.hour, from: d)
        if h < 11 { return .breakfast }
        if h < 16 { return .lunch }
        if h < 19 { return .snack }
        return .dinner
    }
}

struct LogEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var day: String
    var meal: Meal
    var foodId: String
    var name: String
    var grams: Double
    var amount: String
    var kcal: Double
    var p: Double
    var c: Double
    var f: Double
    var time = Date()
    /// The plan meal this entry came from, if any.
    var source: String? = nil

    var macros: Macros { Macros(kcal: kcal, p: p, c: c, f: f) }
}

struct WeightEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var day: String
    var kg: Double
}

// MARK: - Training

struct Exercise: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var en: String
    var muscle: String
    var sets: Int
    var reps: String
    var rest: Int
    var video: String
    var tip: String
    /// Ids of library exercises that can replace this one (AlternativesSheet, Training/WorkoutExtras.swift).
    /// Optional and last: saved workouts without it still open.
    var alt: [String]? = nil

    /// The first number of the reps text ("8-12" gives 8).
    var defaultReps: String {
        let digits = reps.drop(while: { !$0.isNumber }).prefix(while: { $0.isNumber })
        return String(digits)
    }

    static func blank() -> Exercise {
        Exercise(id: "custom-" + UUID().uuidString, name: "", en: "", muscle: "",
                 sets: 3, reps: "12", rest: 60, video: "", tip: "")
    }
}

struct Workout: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var subtitle: String
    var kind: String
    /// "home" for the home-gym program; nil (older data) or "gym" for the gym.
    var place: String? = nil
    /// The equipment a home workout needs, as a short list.
    var gear: String? = nil
    var exercises: [Exercise]

    var isLower: Bool { kind == "lower" }
    var isHome: Bool { place == "home" }
    var totalSets: Int { exercises.reduce(0) { $0 + $1.sets } }

    /// Sets × (about 40 s of work + rest), plus a 5 minute warm-up.
    var minutes: Int {
        let secs = exercises.reduce(0) { $0 + $1.sets * (40 + $1.rest) }
        return secs / 60 + 5
    }
}

struct WorkoutBundle: Codable {
    var workouts: [Workout]
    var schedule: [String: String]
    var library: [Exercise]
    /// The optional stretching section (Stretch/StretchModels.swift); optional and last so the
    /// memberwise `WorkoutBundle(workouts:schedule:library:)` call keeps working.
    var stretches: [Stretch]? = nil
    var stretchRoutines: [StretchRoutine]? = nil
    /// The optional Pilates section (Pilates/PilatesModels.swift); routines share StretchRoutine's shape.
    var pilates: [PilatesExercise]? = nil
    var pilatesRoutines: [StretchRoutine]? = nil
}

struct SetLog: Codable, Hashable {
    var weight = ""
    var reps = ""
    var done = false
}

struct WorkoutSession: Codable, Identifiable, Hashable {
    var id = UUID()
    var day: String
    var workoutId: String
    var title: String
    var finished = Date()
}

// MARK: - Meal plan

struct PlanItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var food: String
    var grams: Double

    init(food: String, grams: Double) {
        self.food = food
        self.grams = grams
    }

    enum CodingKeys: String, CodingKey { case id, food, grams }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        food = try c.decode(String.self, forKey: .food)
        grams = try c.decode(Double.self, forKey: .grams)
    }
}

struct PlanMeal: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var kind: Meal
    var items: [PlanItem]
}

struct PlanDay: Codable, Identifiable, Hashable {
    var day: Int
    var meals: [PlanMeal]
    var id: Int { day }
}

struct PlanBundle: Codable {
    /// The weight-loss week.
    var days: [PlanDay]
    /// The lean-gain week, for the "gain weight and muscle" goal.
    var gain: [PlanDay]? = nil
}

/// Body measurements in cm; any of them can be left out.
struct BodyMeasurement: Codable, Identifiable, Hashable {
    var id = UUID()
    var day: String
    var waist: Double? = nil
    var hips: Double? = nil
    var thigh: Double? = nil
    var arm: Double? = nil
    /// Neck circumference in cm, for the body-fat estimate (Body/BodyFat.swift); added later.
    var neck: Double? = nil

    /// Waist divided by hips; smaller means a more defined waist.
    var waistToHip: Double? {
        guard let w = waist, let h = hips, w > 0, h > 0 else { return nil }
        return w / h
    }
}

struct Reminders: Codable, Equatable {
    var water = false
    var workout = false
    var hour = 17
    var minute = 0
    // Added later, optional so reminders saved by older versions still open. nil means off at
    // the usual time; read and write them as `reminders[.lunch]` (Activity/MoreReminders.swift).
    var breakfast: TimedReminder? = nil
    var lunch: TimedReminder? = nil
    var dinner: TimedReminder? = nil
    var weighIn: TimedReminder? = nil
    var protein: TimedReminder? = nil
}
