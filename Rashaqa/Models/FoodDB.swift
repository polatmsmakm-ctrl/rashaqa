import Foundation

/// The data that ships with the app (Resources/*.json, made by tools/gen_data.py).
enum Defaults {
    static let workouts: WorkoutBundle = load("workouts") ?? WorkoutBundle(workouts: [], schedule: [:], library: [])
    private static let planBundle: PlanBundle? = load("plan")
    static let plan: [PlanDay] = planBundle?.days ?? []
    static let gainPlan: [PlanDay] = planBundle?.gain ?? plan

    /// "gain" gives the lean-gain week, anything else the weight-loss week.
    static func plan(_ kind: String) -> [PlanDay] { kind == "gain" ? gainPlan : plan }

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
        if id == FoodDB.market { return "منتجات السوبرماركت" }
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
        let tokens = FoodDB.tokens(q)
        var scored: [(Food, Int)] = []
        for f in pool {
            let name = norm(f.name)
            let hay = " " + [name, norm(f.en), norm(f.syn ?? ""), norm(f.brand ?? "")].joined(separator: " ") + " "
            guard matchesAll(hay, tokens) else { continue }
            var score = 0
            if name == q { score += 100 } else if name.hasPrefix(q) { score += 50 } else if name.contains(q) { score += 25 }
            if let first = tokens.first, name.hasPrefix(first) { score += 10 }
            score -= name.count / 4
            scored.append((f, score))
        }
        return scored.sorted { $0.1 > $1.1 }.map { $0.0 }
    }
}

// MARK: - Supermarket products

extension FoodDB {
    /// Category id of the packaged products (Resources/products.json).
    static let market = "market"

    /// `hay` starts and ends with a space. Short tokens ("كي", "دي") must be whole words, so
    /// "كي دي دي" doesn't find "ديك رومي"; the last one may still be the start of a word being typed.
    static func matchesAll(_ hay: String, _ tokens: [String]) -> Bool {
        for (i, t) in tokens.enumerated() {
            let found: Bool
            if t.count > 2 {
                found = hay.contains(t)
            } else if i == tokens.count - 1 {
                found = hay.contains(" " + t) || hay.contains(" ال" + t)
            } else {
                found = hay.contains(" " + t + " ") || hay.contains(" ال" + t + " ")
            }
            if !found { return false }
        }
        return true
    }

    static func tokens(_ normalizedQuery: String) -> [String] {
        normalizedQuery.split(separator: " ").map { t in
            var s = String(t)
            if s.hasPrefix("ال"), s.count > 3 { s = String(s.dropFirst(2)) }
            return s
        }
    }
}

/// The packaged products with their search keys, built once off the main thread.
final class ProductIndex: @unchecked Sendable {   // never changes after init
    let items: [Food]
    private let keys: [String]
    private let names: [String]
    let byId: [String: Food]

    init(items: [Food]) {
        self.items = items
        var keys: [String] = []
        var names: [String] = []
        var byId: [String: Food] = [:]
        keys.reserveCapacity(items.count)
        names.reserveCapacity(items.count)
        byId.reserveCapacity(items.count)
        for f in items {
            let n = FoodDB.norm(f.name)
            names.append(n)
            // padded with spaces so whole words can be found with " word "
            let all = [n, FoodDB.norm(f.en), FoodDB.norm(f.syn ?? ""), FoodDB.norm(f.brand ?? "")]
            keys.append(" " + all.joined(separator: " ") + " ")
            byId[f.id] = f
        }
        self.keys = keys
        self.names = names
        self.byId = byId
    }

    static func load() -> ProductIndex {
        struct File: Decodable { let products: [Food] }
        let file: File? = Defaults.load("products")
        return ProductIndex(items: file?.products ?? [])
    }

    /// Best matches first; products scanned more often come first among equals.
    func search(_ query: String, limit: Int) -> [Food] {
        let q = FoodDB.norm(query).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return Array(items.prefix(limit)) }
        let tokens = FoodDB.tokens(q)
        var hits: [(index: Int, score: Int)] = []
        for i in keys.indices {
            let key = keys[i]
            guard FoodDB.matchesAll(key, tokens) else { continue }
            let name = names[i]
            var score = 0
            if name == q { score += 100 } else if name.hasPrefix(q) { score += 50 } else if name.contains(q) { score += 25 }
            if let first = tokens.first, name.hasPrefix(first) { score += 10 }
            if key.contains(" " + q + " ") { score += 20 }
            // whole words count more than parts of words ("كي دي دي" is KDD, not "كيك زبادي")
            for t in tokens where key.contains(" " + t + " ") || key.contains(" ال" + t + " ") { score += 5 }
            hits.append((i, score))
        }
        hits.sort { a, b in a.score != b.score ? a.score > b.score : a.index < b.index }
        return hits.prefix(limit).map { items[$0.index] }
    }
}

/// Loads the product list in the background at launch and searches it off the main thread.
final class ProductDB {
    static let shared = ProductDB()

    private let lock = NSLock()
    private var loaded: ProductIndex?
    private var started = false
    private var waiting: [() -> Void] = []

    var index: ProductIndex? {
        lock.lock()
        defer { lock.unlock() }
        return loaded
    }

    var count: Int { index?.items.count ?? 0 }

    /// Starts loading once; `done` runs on the main thread when the list is ready.
    func preload(_ done: @escaping () -> Void = {}) {
        lock.lock()
        if loaded != nil {
            lock.unlock()
            DispatchQueue.main.async(execute: done)
            return
        }
        waiting.append(done)
        let first = !started
        started = true
        lock.unlock()
        guard first else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let built = ProductIndex.load()
            self.lock.lock()
            self.loaded = built
            let callbacks = self.waiting
            self.waiting = []
            self.lock.unlock()
            DispatchQueue.main.async { callbacks.forEach { $0() } }
        }
    }

    func food(_ id: String) -> Food? { index?.byId[id] }

    func search(_ query: String, limit: Int) async -> [Food] {
        await withCheckedContinuation { (c: CheckedContinuation<[Food], Never>) in
            preload {
                let idx = self.index
                DispatchQueue.global(qos: .userInitiated).async {
                    c.resume(returning: idx?.search(query, limit: limit) ?? [])
                }
            }
        }
    }

    /// A product by barcode, trying the EAN and UPC forms of the number.
    func product(barcode: String) async -> Food? {
        let code = barcode.filter { $0.isNumber }
        guard !code.isEmpty else { return nil }
        var forms = [code, "0" + code]
        if code.hasPrefix("0") { forms.append(String(code.dropFirst())) }
        return await withCheckedContinuation { (c: CheckedContinuation<Food?, Never>) in
            preload {
                let idx = self.index
                c.resume(returning: forms.lazy.compactMap { idx?.byId["off-" + $0] }.first)
            }
        }
    }
}
