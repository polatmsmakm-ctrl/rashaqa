import Foundation

/// The app's texts moved from Gulf dialect to Modern Standard Arabic. Her saved data keeps its
/// own copies of the meal plan and the workouts, so the old built-in texts in them are swapped
/// for the new ones when the data loads (Resources/textfix.json: old text → new text).
/// Only a text that is exactly an old built-in one changes; anything she wrote herself stays.
enum TextFixes {
    static let map: [String: String] = Defaults.load("textfix") ?? [:]

    static func apply(_ data: inout AppData) {
        guard !map.isEmpty else { return }
        for i in data.workouts.indices {
            fix(&data.workouts[i].title)
            fix(&data.workouts[i].subtitle)
            for j in data.workouts[i].exercises.indices {
                fix(&data.workouts[i].exercises[j].tip)
                fix(&data.workouts[i].exercises[j].name)
                fix(&data.workouts[i].exercises[j].muscle)
            }
        }
        for i in data.plan.indices {
            for j in data.plan[i].meals.indices {
                fix(&data.plan[i].meals[j].title)
            }
        }
    }

    private static func fix(_ text: inout String) {
        if let new = map[text] { text = new }
    }
}
