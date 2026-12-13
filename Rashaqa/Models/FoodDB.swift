import Foundation

/// The data that ships with the app (Resources/*.json, made by tools/gen_data.py).
enum Defaults {
    static let workouts: WorkoutBundle = load("workouts") ?? WorkoutBundle(workouts: [], schedule: [:], library: [])
    static let plan: [PlanDay] = (load("plan") as PlanBundle?)?.days ?? []

    static func load<T: Decodable>(_ name: String) -> T? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            print("Could not read \(name).json: \(error)")
            return nil
        }
    }
}

private struct FoodFile: Codable {
    var categories: [FoodCategory]
    var foods: [Food]
}

final class FoodDB {
    static let shared = FoodDB()

    let foods: [Food]
    let categories: [FoodCategory]
    let byId: [String: Food]

    private init() {
        let file: FoodFile? = Defaults.load("foods")
        foods = file?.foods ?? []
        categories = file?.categories ?? []
        byId = Dictionary(foods.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    func category(_ id: String) -> FoodCategory? {
        categories.first { $0.id == id }
    }

    func categoryName(_ id: String) -> String {
        if id == "custom" { return "أكلاتي" }
        return category(id)?.name ?? ""
    }

    /// Lower-case, without tashkeel or tatweel, one form of alef, ta marbuta and ya.
    static func norm(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        for u in s.lowercased().unicodeScalars {
            switch u.value {
            case 0x064B...0x065F, 0x0670, 0x0640:
                continue
            case 0x0622, 0x0623, 0x0625, 0x0671:
                out.append("ا")
            case 0x0629:
                out.append("ه")
            case 0x0649, 0x0626:
                out.append("ي")
            case 0x0624:
                out.append("و")
            default:
                out.append(u)
            }
        }
        return String(out)
    }

    static func search(_ query: String, in foods: [Food], category: String?) -> [Food] {
        let pool = category == nil ? foods : foods.filter { $0.cat == category }
        let q = norm(query).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return pool }
        let tokens: [String] = q.split(separator: " ").map { t in
            var s = String(t)
            if s.hasPrefix("ال"), s.count > 3 { s = String(s.dropFirst(2)) }
            return s
        }
        var scored: [(Food, Int)] = []
        for f in pool {
            let name = norm(f.name)
            let hay = [name, norm(f.en), norm(f.syn ?? ""), norm(f.brand ?? "")].joined(separator: " ")
            guard tokens.allSatisfy({ hay.contains($0) }) else { continue }
            var score = 0
            if name == q { score += 100 } else if name.hasPrefix(q) { score += 50 } else if name.contains(q) { score += 25 }
            if let first = tokens.first, name.hasPrefix(first) { score += 10 }
            score -= name.count / 4
            scored.append((f, score))
        }
        return scored.sorted { $0.1 > $1.1 }.map { $0.0 }
    }
}
