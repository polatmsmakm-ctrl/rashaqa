import Foundation

/// Eight weeks of training history for the CI screenshots, in memory only: sessions on the
/// scheduled days, with weights that rise (hip thrust) or stall (goblet squat).
enum TrainingDemo {
    /// The screens that get the history (called from DemoData.make()).
    static let screens: Set<String> = ["records", "calendar", "plates", "alternatives",
                                       "workouts", "workout", "home", "homeworkout"]

    /// Weights per session, oldest first, for the exercises the screenshots show.
    private static let series: [String: [(Double, Int)]] = [
        "hip-thrust": [(30, 12), (32.5, 10), (32.5, 12), (35, 10), (37.5, 10), (37.5, 12), (40, 10), (42.5, 10)],
        "goblet-squat": [(10, 12), (10, 12), (12, 10), (12, 12), (14, 10), (14, 10), (14, 10), (14, 10)],
    ]

    /// Starting weight and step for the other exercises.
    private static let start: [String: (Double, Double)] = [
        "bulgarian-split-squat": (6, 1), "leg-press": (60, 5), "leg-extension": (20, 2.5),
        "standing-calf-raise": (20, 2.5), "romanian-deadlift": (12, 1), "cable-kickback": (5, 1.25),
        "walking-lunge": (6, 1), "lying-leg-curl": (15, 2.5), "hip-abduction": (30, 5),
        "lat-pulldown": (25, 2.5), "dumbbell-shoulder-press": (6, 1), "seated-cable-row": (25, 2.5),
        "incline-dumbbell-press": (8, 1), "lateral-raise": (3, 0.5), "rope-pushdown": (10, 1.25),
        "single-arm-row": (10, 1), "machine-chest-press": (15, 2.5), "face-pull": (10, 1.25),
        "dumbbell-curl": (5, 1), "hammer-curl": (5, 1), "overhead-triceps": (6, 1),
    ]

    static func fill(_ d: inout AppData) {
        let today = Date()
        let todayKey = Fmt.dayKey(today)
        // the scheduled days of the last 8 weeks, oldest first, one missed day 6 weeks ago
        var days: [(key: String, workout: Workout)] = []
        var skipped = false
        for back in stride(from: 56, through: 1, by: -1) {
            let date = Fmt.addDays(today, -back)
            guard let id = d.schedule[String(Fmt.weekday(date))], !id.isEmpty,
                  let w = d.workouts.first(where: { $0.id == id }) else { continue }
            if !skipped && back <= 44 && back >= 38 {
                skipped = true
                continue
            }
            days.append((key: Fmt.dayKey(date), workout: w))
        }
        var count: [String: Int] = [:]
        for (key, w) in days where key < todayKey {
            if !d.sessions.contains(where: { $0.day == key && $0.workoutId == w.id }) {
                var s = WorkoutSession(day: key, workoutId: w.id, title: w.title)
                s.finished = Fmt.date(key) ?? today
                d.sessions.append(s)
            }
            for ex in w.exercises {
                let i = count[ex.id, default: 0]
                count[ex.id] = i + 1
                guard d.setLogs[key]?[ex.id] == nil else { continue }
                d.setLogs[key, default: [:]][ex.id] = sets(ex, index: i)
            }
        }
        d.sessions.sort { $0.day < $1.day }
    }

    private static func sets(_ ex: Exercise, index i: Int) -> [SetLog] {
        let reps = Int(ex.defaultReps) ?? 10
        if ex.reps.contains("ثانية") {
            return Array(repeating: SetLog(weight: "", reps: Fmt.int(reps), done: true), count: ex.sets)
        }
        let weight: Double
        let top: Int
        if let list = series[ex.id] {
            let v = list[min(i, list.count - 1)]
            weight = v.0
            top = v.1
        } else {
            let s = start[ex.id] ?? (8, 1)
            weight = s.0 + s.1 * Double(i / 2)
            top = reps + (i % 2 == 0 ? 0 : 2)
        }
        var out: [SetLog] = []
        for n in 0..<ex.sets {
            // the last set loses a rep or two, like real sets do
            let r = n == ex.sets - 1 ? max(top - 2, 1) : top
            out.append(SetLog(weight: Fmt.n(weight, digits: 2), reps: Fmt.int(r), done: true))
        }
        return out
    }
}
