import Foundation

/// One mat Pilates exercise of the optional Pilates section ("pilates" in workouts.json, made
/// by tools/gen_data.py). It is counted either in reps or in seconds. Nothing is saved in AppData.
struct PilatesExercise: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var en: String
    /// The body area, used to group the list ("الأرداف", "البطن والخصر"…).
    var area: String
    /// Reps (for each side when `sides`); nil for a timed exercise.
    var reps: Int? = nil
    /// Seconds (for each side when `sides`); nil for a rep exercise.
    var seconds: Int? = nil
    /// True when it is done on the right and then on the left.
    var sides: Bool
    var video: String
    var tip: String

    enum CodingKeys: String, CodingKey {
        case id, name, en, area, reps, seconds, sides, video, tip
    }

    var isTimed: Bool { seconds != nil || reps == nil }

    /// "10 تكرارات لكل جهة", "40 ثانية".
    var amountText: String {
        let each = sides ? " لكل جهة" : ""
        if let r = reps, seconds == nil {
            return Fmt.int(r) + " " + GuidedStep.repsWord(r) + each
        }
        return Fmt.int(seconds ?? 30) + " ثانية" + each
    }

    /// Estimated seconds of work for one side.
    var workSeconds: Int {
        if let s = seconds { return max(s, 1) }
        return max(reps ?? 10, 1) * PilatesLibrary.repSeconds
    }
}

extension PilatesExercise {
    /// Reads each field on its own, so one odd entry can never stop workouts.json from loading.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        en = (try? c.decodeIfPresent(String.self, forKey: .en)) ?? ""
        area = (try? c.decodeIfPresent(String.self, forKey: .area)) ?? ""
        reps = try? c.decodeIfPresent(Int.self, forKey: .reps)
        seconds = try? c.decodeIfPresent(Int.self, forKey: .seconds)
        sides = (try? c.decodeIfPresent(Bool.self, forKey: .sides)) ?? false
        video = (try? c.decodeIfPresent(String.self, forKey: .video)) ?? ""
        tip = (try? c.decodeIfPresent(String.self, forKey: .tip)) ?? ""
    }
}

/// The Pilates exercises of one body area, for the grouped list.
struct PilatesGroup: Identifiable {
    let area: String
    let exercises: [PilatesExercise]
    var id: String { area }
}

/// The bundled Pilates exercises and routines, read from `Defaults.workouts`.
/// Routines have the same shape as stretching routines, so they reuse StretchRoutine.
enum PilatesLibrary {
    /// Estimated seconds per rep, for the routine length (tools/gen_data.py uses the same numbers).
    static let repSeconds = 4
    /// The «استعدّي» pause before each exercise and each side.
    static let prepSeconds = 5
    /// The «راحة» between two exercises.
    static let restSeconds = 10

    static let all: [PilatesExercise] = Defaults.workouts.pilates ?? []
    static let routines: [StretchRoutine] = (Defaults.workouts.pilatesRoutines ?? []).filter { !$0.ids.isEmpty }

    static let byId: [String: PilatesExercise] = {
        var out: [String: PilatesExercise] = [:]
        for p in all where out[p.id] == nil { out[p.id] = p }
        return out
    }()

    /// Areas in the order the file lists them.
    static let groups: [PilatesGroup] = {
        var order: [String] = []
        var by: [String: [PilatesExercise]] = [:]
        for p in all {
            let area = p.area.isEmpty ? "أخرى" : p.area
            if by[area] == nil { order.append(area) }
            by[area, default: []].append(p)
        }
        return order.map { PilatesGroup(area: $0, exercises: by[$0] ?? []) }
    }()

    static func exercises(in routine: StretchRoutine) -> [PilatesExercise] {
        routine.ids.compactMap { byId[$0] }
    }

    /// The guided steps: each side of each exercise, with a rest before every new exercise.
    static func steps(_ exercises: [PilatesExercise]) -> [GuidedStep] {
        var out: [GuidedStep] = []
        for (n, p) in exercises.enumerated() {
            let sides: [String?] = p.sides ? ["الجهة اليمنى", "الجهة اليسرى"] : [nil]
            for (k, side) in sides.enumerated() {
                let rest = (n > 0 && k == 0) ? restSeconds : 0
                out.append(GuidedStep(group: p.id, title: p.name, detail: side, tip: p.tip, video: p.video,
                                      seconds: p.isTimed ? p.workSeconds : nil,
                                      reps: p.isTimed ? nil : p.reps, restBefore: rest))
            }
        }
        return out
    }

    /// Estimated seconds of a guided session: work, get-ready pauses and rests.
    static func seconds(_ exercises: [PilatesExercise]) -> Int {
        var total = 0
        for (n, p) in exercises.enumerated() {
            total += (p.sides ? 2 : 1) * (p.workSeconds + prepSeconds) + (n > 0 ? restSeconds : 0)
        }
        return total
    }

    static func minutes(_ exercises: [PilatesExercise]) -> Int {
        max(1, (seconds(exercises) + 59) / 60)
    }

    static func minutes(_ routine: StretchRoutine) -> Int {
        minutes(exercises(in: routine))
    }

    /// "تمرين واحد", "تمرينان", "7 تمارين", "12 تمرينًا".
    static func countText(_ n: Int) -> String {
        switch n {
        case 1: return "تمرين واحد"
        case 2: return "تمرينان"
        case 3...10: return Fmt.int(n) + " تمارين"
        default: return Fmt.int(n) + " تمرينًا"
        }
    }

    /// The icon and colour of each routine.
    static func icon(_ id: String) -> String {
        switch id {
        case "glutes": return "figure.strengthtraining.functional"
        case "core": return "figure.core.training"
        case "beginner": return "figure.pilates"
        case "quick": return "timer"
        default: return "figure.pilates"
        }
    }
}
