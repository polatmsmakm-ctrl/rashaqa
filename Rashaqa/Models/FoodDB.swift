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
///
/// The list holds tens of thousands of products, so the search keys are normalized once here
/// and kept as UTF-8 bytes in one buffer: a search is then a plain byte scan, with no String
/// work per product. UTF-8 is self-synchronizing, so a byte match always starts and ends on
/// whole characters and finds exactly what `String.contains` would on these normalized keys.
final class ProductIndex: @unchecked Sendable {   // never changes after init
    let items: [Food]
    let byId: [String: Food]
    /// Every product's key, one after another: " name en syn brand " (each part normalized).
    private let blob: [UInt8]
    /// Where product i's key starts in `blob`; the last entry is the end of the last key.
    private let starts: [Int]
    /// Length in bytes of product i's normalized name (its key starts with " " + name + " ").
    private let nameLengths: [Int]
    /// Product index by barcode digits without leading zeros.
    private let byCode: [String: Int]
    /// Barcodes of duplicates left out of the list, pointing to the product that was kept.
    private let aliases: [String: Food]

    init(items: [Food], aliases: [String: String] = [:]) {
        self.items = items
        var blob: [UInt8] = []
        var starts: [Int] = []
        var nameLengths: [Int] = []
        var byId: [String: Food] = [:]
        var byCode: [String: Int] = [:]
        blob.reserveCapacity(items.count * 128)
        starts.reserveCapacity(items.count + 1)
        nameLengths.reserveCapacity(items.count)
        byId.reserveCapacity(items.count)
        byCode.reserveCapacity(items.count)
        for (index, f) in items.enumerated() {
            let name = Array(FoodDB.norm(f.name).utf8)
            let rest = [FoodDB.norm(f.en), FoodDB.norm(f.syn ?? ""), FoodDB.norm(f.brand ?? "")]
                .joined(separator: " ")
            starts.append(blob.count)
            nameLengths.append(name.count)
            // padded with spaces so whole words can be found with " word "
            blob.append(32)
            blob.append(contentsOf: name)
            blob.append(32)
            blob.append(contentsOf: Array(rest.utf8))
            blob.append(32)
            byId[f.id] = f
            if f.id.hasPrefix("off-") {
                let code = String(f.id.dropFirst(4).drop(while: { $0 == "0" }))
                if !code.isEmpty && byCode[code] == nil { byCode[code] = index }
            }
        }
        starts.append(blob.count)
        self.blob = blob
        self.starts = starts
        self.nameLengths = nameLengths
        self.byId = byId
        self.byCode = byCode
        var found: [String: Food] = [:]
        for (code, id) in aliases {
            if let f = byId[id] { found[code] = f }
        }
        self.aliases = found
    }

    static func load() -> ProductIndex {
        struct File: Decodable {
            let products: [Food]
            let alias: [String: String]?
        }
        guard let url = Bundle.main.url(forResource: "products", withExtension: "json"),
              let data = try? Data(contentsOf: url, options: .mappedIfSafe) else {
            return ProductIndex(items: [])
        }
        do {
            let file = try JSONDecoder().decode(File.self, from: data)
            return ProductIndex(items: file.products, aliases: file.alias ?? [:])
        } catch {
            print("Could not read products.json: \(error)")
            return ProductIndex(items: [])
        }
    }

    /// A product by its barcode digits, whatever leading zeros the scanner or the data added.
    func product(barcode digits: String) -> Food? {
        let code = String(digits.drop(while: { $0 == "0" }))
        guard !code.isEmpty else { return nil }
        if let index = byCode[code] { return items[index] }
        return aliases[code]
    }

    /// Best matches first; products scanned more often come first among equals.
    /// Matches and scores exactly like `FoodDB.matchesAll` and the scoring it replaces.
    func search(_ query: String, limit: Int) -> [Food] {
        let q = FoodDB.norm(query).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return Array(items.prefix(limit)) }
        let tokens = FoodDB.tokens(q)
        guard !tokens.isEmpty else { return Array(items.prefix(limit)) }
        guard limit > 0 else { return [] }

        // What each token must match (as in FoodDB.matchesAll): a long token anywhere; a short one
        // ("كي", "دي") as a whole word, or the last one as the start of a word being typed.
        var required: [[[UInt8]]] = []
        // Whole words count more than parts of words ("كي دي دي" is KDD, not "كيك زبادي").
        var wholeWords: [[[UInt8]]] = []
        for (i, t) in tokens.enumerated() {
            let word = [Array((" " + t + " ").utf8), Array((" ال" + t + " ").utf8)]
            wholeWords.append(word)
            if t.count > 2 {
                required.append([Array(t.utf8)])
            } else if i == tokens.count - 1 {
                required.append([Array((" " + t).utf8), Array((" ال" + t).utf8)])
            } else {
                required.append(word)
            }
        }
        let whole = Array(q.utf8)
        let wholeAsWord = Array((" " + q + " ").utf8)
        let first = Array(tokens[0].utf8)

        let starts = self.starts
        let nameLengths = self.nameLengths
        let count = items.count
        var hits: [(index: Int, score: Int)] = []
        blob.withUnsafeBufferPointer { all in
            for i in 0..<count {
                let key = UnsafeBufferPointer(rebasing: all[starts[i]..<starts[i + 1]])
                var matches = true
                for options in required where !ProductIndex.findAny(options, in: key) {
                    matches = false
                    break
                }
                if !matches { continue }
                let name = UnsafeBufferPointer(rebasing: key[1..<(1 + nameLengths[i])])
                var score = 0
                if name.count == whole.count && ProductIndex.hasPrefix(name, whole) {
                    score += 100
                } else if ProductIndex.hasPrefix(name, whole) {
                    score += 50
                } else if ProductIndex.find(whole, in: name) {
                    score += 25
                }
                if ProductIndex.hasPrefix(name, first) { score += 10 }
                if ProductIndex.find(wholeAsWord, in: key) { score += 20 }
                for options in wholeWords where ProductIndex.findAny(options, in: key) { score += 5 }
                hits.append((i, score))
            }
        }
        hits.sort { a, b in a.score != b.score ? a.score > b.score : a.index < b.index }
        return hits.prefix(limit).map { items[$0.index] }
    }

    private static func findAny(_ needles: [[UInt8]], in hay: UnsafeBufferPointer<UInt8>) -> Bool {
        for needle in needles where find(needle, in: hay) { return true }
        return false
    }

    /// Whether `needle` occurs in `hay`, byte for byte.
    private static func find(_ needle: [UInt8], in hay: UnsafeBufferPointer<UInt8>) -> Bool {
        let n = needle.count
        if n == 0 { return true }
        if n > hay.count { return false }
        let firstByte = needle[0]
        let lastIndex = n - 1
        let lastByte = needle[lastIndex]
        let end = hay.count - n
        var i = 0
        while i <= end {
            if hay[i] == firstByte && hay[i + lastIndex] == lastByte {
                var j = 1
                while j < lastIndex && hay[i + j] == needle[j] { j += 1 }
                if j >= lastIndex { return true }
            }
            i += 1
        }
        return false
    }

    private static func hasPrefix(_ s: UnsafeBufferPointer<UInt8>, _ prefix: [UInt8]) -> Bool {
        if prefix.count > s.count { return false }
        var i = 0
        while i < prefix.count {
            if s[i] != prefix[i] { return false }
            i += 1
        }
        return true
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
                let exact = forms.lazy.compactMap { idx?.byId["off-" + $0] }.first
                c.resume(returning: exact ?? idx?.product(barcode: code))
            }
        }
    }
}
