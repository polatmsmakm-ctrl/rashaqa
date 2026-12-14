import Foundation

/// One stretch of the optional stretching section ("stretches" in workouts.json, made by
/// tools/gen_data.py). Nothing about stretching is saved in AppData.
struct Stretch: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var en: String
    /// The body area, used to group the list ("الأرداف", "الظهر"…).
    var area: String
    /// Seconds to hold, for each side when `sides` is true.
    var hold: Int
    /// True when it is held on the right and then on the left.
    var sides: Bool
    var rounds: Int
    var video: String
    var tip: String

    enum CodingKeys: String, CodingKey {
        case id, name, en, area, hold, sides, rounds, video, tip
    }

    /// How many times it is held: rounds, times two when done on each side.
    var holds: Int { max(rounds, 1) * (sides ? 2 : 1) }

    /// Seconds spent holding it, all sides and rounds together.
    var totalSeconds: Int { holds * max(hold, 1) }

    /// "30 ثانية لكل جهة" or "30 ثانية".
    var holdText: String {
        Fmt.int(hold) + " ثانية" + (sides ? " لكل جهة" : "")
    }

    /// "مرة واحدة", "مرتان" or "3 مرات".
    var roundsText: String {
        switch max(rounds, 1) {
        case 1: return "مرة واحدة"
        case 2: return "مرتان"
        default: return Fmt.int(rounds) + " مرات"
        }
    }
}

extension Stretch {
    /// Reads each field on its own, so one odd entry can never stop workouts.json from loading.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        en = (try? c.decodeIfPresent(String.self, forKey: .en)) ?? ""
        area = (try? c.decodeIfPresent(String.self, forKey: .area)) ?? ""
        hold = (try? c.decodeIfPresent(Int.self, forKey: .hold)) ?? 30
        sides = (try? c.decodeIfPresent(Bool.self, forKey: .sides)) ?? false
        rounds = (try? c.decodeIfPresent(Int.self, forKey: .rounds)) ?? 1
        video = (try? c.decodeIfPresent(String.self, forKey: .video)) ?? ""
        tip = (try? c.decodeIfPresent(String.self, forKey: .tip)) ?? ""
    }
}

/// A ready set of stretches ("stretchRoutines" in workouts.json).
struct StretchRoutine: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var subtitle: String
    /// Stretch ids, in order.
    var ids: [String]

    enum CodingKeys: String, CodingKey {
        case id, title, subtitle, ids
    }
}

extension StretchRoutine {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        subtitle = (try? c.decodeIfPresent(String.self, forKey: .subtitle)) ?? ""
        ids = (try? c.decodeIfPresent([String].self, forKey: .ids)) ?? []
    }
}

/// The stretches of one body area, for the grouped list.
struct StretchGroup: Identifiable {
    let area: String
    let stretches: [Stretch]
    var id: String { area }
}

/// The bundled stretches and routines, read from `Defaults.workouts`.
enum StretchLibrary {
    /// The short "get ready" pause before each hold in the guided mode.
    static let prepSeconds = 5

    static let all: [Stretch] = Defaults.workouts.stretches ?? []
    static let routines: [StretchRoutine] = (Defaults.workouts.stretchRoutines ?? []).filter { !$0.ids.isEmpty }

    static let byId: [String: Stretch] = {
        var out: [String: Stretch] = [:]
        for s in all where out[s.id] == nil { out[s.id] = s }
        return out
    }()

    /// Areas in the order the file lists them.
    static let groups: [StretchGroup] = {
        var order: [String] = []
        var by: [String: [Stretch]] = [:]
        for s in all {
            let area = s.area.isEmpty ? "أخرى" : s.area
            if by[area] == nil { order.append(area) }
            by[area, default: []].append(s)
        }
        return order.map { StretchGroup(area: $0, stretches: by[$0] ?? []) }
    }()

    static func routine(_ id: String) -> StretchRoutine? {
        routines.first { $0.id == id }
    }

    static func stretches(in routine: StretchRoutine) -> [Stretch] {
        routine.ids.compactMap { byId[$0] }
    }

    /// The routine to suggest after a workout of this kind ("lower" or "upper").
    static func routine(forWorkoutKind kind: String) -> StretchRoutine? {
        switch kind {
        case "lower": return routine("after-lower")
        case "upper": return routine("after-upper")
        default: return nil
        }
    }

    /// Seconds of a guided session: every hold plus its get-ready pause.
    static func seconds(_ stretches: [Stretch]) -> Int {
        stretches.reduce(0) { $0 + $1.totalSeconds + $1.holds * prepSeconds }
    }

    /// Whole minutes, rounded up, at least 1.
    static func minutes(_ stretches: [Stretch]) -> Int {
        max(1, (seconds(stretches) + 59) / 60)
    }

    static func minutes(_ routine: StretchRoutine) -> Int {
        minutes(stretches(in: routine))
    }

    /// "5 إطالات" / "إطالتان" / "إطالة واحدة"; Arabic plural after 3-10, singular after 11+.
    static func countText(_ n: Int) -> String {
        switch n {
        case 1: return "إطالة واحدة"
        case 2: return "إطالتان"
        case 3...10: return Fmt.int(n) + " إطالات"
        default: return Fmt.int(n) + " إطالة"
        }
    }

    /// "دقيقة واحدة" / "دقيقتان" / "6 دقائق" / "12 دقيقة".
    static func minutesText(_ n: Int) -> String {
        switch n {
        case ...1: return "دقيقة واحدة"
        case 2: return "دقيقتان"
        case 3...10: return Fmt.int(n) + " دقائق"
        default: return Fmt.int(n) + " دقيقة"
        }
    }
}
