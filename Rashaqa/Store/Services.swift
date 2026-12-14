import SwiftUI
import UserNotifications

// MARK: - YouTube

enum YouTube {
    static func id(_ link: String) -> String? {
        guard let u = URLComponents(string: link.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        if let v = u.queryItems?.first(where: { $0.name == "v" })?.value, !v.isEmpty { return v }
        let host = u.host ?? ""
        let parts = u.path.split(separator: "/").map(String.init)
        if host.contains("youtu.be"), let first = parts.first { return first }
        if let i = parts.firstIndex(where: { $0 == "shorts" || $0 == "embed" || $0 == "live" }), i + 1 < parts.count {
            return parts[i + 1]
        }
        return nil
    }

    static func thumbnail(_ link: String) -> URL? {
        guard let id = id(link) else { return nil }
        return URL(string: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg")
    }

    /// Opens the video in the YouTube app, or in the browser when the app is missing.
    static func open(_ link: String) {
        let trimmed = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let web = URL(string: trimmed), web.scheme?.hasPrefix("http") == true else { return }
        if let id = id(trimmed), let app = URL(string: "youtube://www.youtube.com/watch?v=\(id)") {
            UIApplication.shared.open(app, options: [:]) { ok in
                if !ok { UIApplication.shared.open(web) }
            }
        } else {
            UIApplication.shared.open(web)
        }
    }

    static func search(_ query: String) {
        var c = URLComponents(string: "https://www.youtube.com/results")!
        c.queryItems = [URLQueryItem(name: "search_query", value: query + " proper form")]
        if let u = c.url { UIApplication.shared.open(u) }
    }
}

// MARK: - Open Food Facts (packaged products, by barcode or name)

enum OFF {
    struct Flex: Decodable {
        let v: Double?
        init(from decoder: Decoder) {
            let c = try? decoder.singleValueContainer()
            if let x = try? c?.decode(Double.self) {
                v = x
            } else if let s = try? c?.decode(String.self) {
                v = Fmt.parse(s)
            } else {
                v = nil
            }
        }
    }

    struct Nutriments: Decodable {
        let kcal: Flex?
        let kj: Flex?
        let p: Flex?
        let c: Flex?
        let f: Flex?
        enum CodingKeys: String, CodingKey {
            case kcal = "energy-kcal_100g", kj = "energy_100g", p = "proteins_100g"
            case c = "carbohydrates_100g", f = "fat_100g"
        }
    }

    /// Text that may come as a string or a number; anything else reads as nil.
    struct Str: Decodable {
        let s: String?
        init(from decoder: Decoder) {
            let c = try? decoder.singleValueContainer()
            if let x = try? c?.decode(String.self) {
                s = x
            } else if let x = try? c?.decode(Double.self) {
                s = Fmt.n(x, digits: 2)
            } else {
                s = nil
            }
        }
    }

    /// A list of strings such as categories_tags; anything else reads as empty.
    struct Tags: Decodable {
        let list: [String]
        init(from decoder: Decoder) {
            let c = try? decoder.singleValueContainer()
            list = (try? c?.decode([String].self)) ?? []
        }
    }

    struct Product: Decodable {
        let code: String?
        let product_name: String?
        let product_name_ar: String?
        let brands: String?
        let nutriments: Nutriments?
        let serving_quantity: Flex?
        // to tell drinks (amounts in ml) from food
        let serving_quantity_unit: Str?
        let serving_size: Str?
        let product_quantity: Flex?
        let product_quantity_unit: Str?
        let quantity: Str?
        let nutrition_data_per: Str?
        let categories_tags: Tags?
    }

    static let fields = "code,product_name,product_name_ar,brands,nutriments,serving_quantity"
        + ",serving_quantity_unit,serving_size,product_quantity,product_quantity_unit,quantity"
        + ",nutrition_data_per,categories_tags"

    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 20
        c.httpAdditionalHeaders = ["User-Agent": "Rashaqa-iOS/1.0"]
        return URLSession(configuration: c)
    }()

    static func food(from p: Product, code: String?) -> Food? {
        guard let n = p.nutriments else { return nil }
        var kcal = n.kcal?.v
        if kcal == nil, let kj = n.kj?.v { kcal = kj / 4.184 }
        if kcal == nil, let pp = n.p?.v, let cc = n.c?.v, let ff = n.f?.v { kcal = pp * 4 + cc * 4 + ff * 9 }
        guard let k = kcal, k >= 0, k < 1000 else { return nil }
        let names = [p.product_name_ar, p.product_name].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let name = names.first(where: { !$0.isEmpty }) else { return nil }
        let serving = p.serving_quantity?.v ?? 0
        let drink = isLiquid(p)
        let unitName = serving > 0 ? servingName(p, serving: serving, liquid: drink) : nil
        let id = "off-" + (code ?? p.code ?? UUID().uuidString)
        return Food(id: id, name: name, en: p.product_name ?? "", cat: "custom", kcal: k,
                    p: n.p?.v ?? 0, c: n.c?.v ?? 0, f: n.f?.v ?? 0,
                    unit: unitName, unitG: serving > 0 ? serving : nil,
                    syn: nil, brand: p.brands, liquid: drink ? true : nil)
    }

    // MARK: drinks

    /// A number followed by a volume: "330 ml", "1.5L", "6 x 250 مل", "1 لتر". The unit must
    /// end there, so "1 lb", "2 large" or "500 ملغ" are not volumes.
    static let volumePattern = "\\d+(?:[.,]\\d+)?\\s*(?:ml|cl|dl|l|lt|ltr|litres?|liters?|fl\\.?\\s*oz|مل|ملل|لتر|لترات)(?![\\p{L}\\p{N}])"
    /// A number followed by a weight: "250 g", "1kg", "400 غ", "1 كيلو".
    static let massPattern = "\\d+(?:[.,]\\d+)?\\s*(?:g|gr|grs|gm|gms|grams?|kg|kgs|mg|oz|غ|غم|غرام|جم|جرام|كغ|كجم|كيلو)(?![\\p{L}\\p{N}])"
    static let volumeUnits: Set<String> = ["ml", "cl", "dl", "l", "lt", "ltr", "fl oz", "مل", "ملل", "لتر"]
    static let massUnits: Set<String> = ["g", "gr", "kg", "mg", "oz", "غ", "غم", "جم", "كغ"]

    static func has(_ pattern: String, in text: String?) -> Bool {
        guard let t = text, !t.isEmpty else { return false }
        return t.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// True for drinks: the label is per 100 ml, the pack or serving is in ml or litres, or
    /// Open Food Facts files it under beverages and nothing says it is sold by weight (coffee
    /// beans, tea leaves). Powders to mix, yogurts, cheeses, ice cream, desserts and sauces are
    /// not drinks even when sold by the litre.
    static func isLiquid(_ p: Product) -> Bool {
        let tags = Set(p.categories_tags?.list ?? [])
        let notDrinks: [String] = ["en:beverage-preparations", "en:beverages-preparations", "en:cheeses",
                                   "en:ice-creams", "en:frozen-desserts", "en:sauces", "en:condiments", "en:spreads"]
        if notDrinks.contains(where: { tags.contains($0) }) { return false }
        let dry = tags.contains { t in
            t.contains("powder") || t.hasPrefix("en:instant-") || t.hasPrefix("en:dehydrated-") || t.hasPrefix("en:dried-")
        }
        if dry { return false }
        let drinkable = tags.contains("en:beverages") || tags.contains("en:dairy-drinks")
            || tags.contains("en:drinkable-yogurts")
        if (tags.contains("en:yogurts") || tags.contains("en:desserts")) && !drinkable { return false }

        let per = (p.nutrition_data_per?.s ?? "").lowercased().replacingOccurrences(of: " ", with: "")
        if per == "100ml" { return true }
        let units = [p.product_quantity_unit?.s, p.serving_quantity_unit?.s]
            .compactMap { $0?.lowercased().trimmingCharacters(in: .whitespaces) }
        if units.contains(where: { volumeUnits.contains($0) }) { return true }
        let texts: [String?] = [p.quantity?.s, p.serving_size?.s]
        if texts.contains(where: { has(volumePattern, in: $0) }) { return true }

        // by category alone; "plant-based foods" with beverages are often coffee or tea to brew
        guard tags.contains("en:beverages"), !tags.contains("en:plant-based-foods") else { return false }
        if units.contains(where: { massUnits.contains($0) }) { return false }
        return !texts.contains(where: { has(massPattern, in: $0) })
    }

    /// What one serving is called: the whole can or bottle, a cup, or just a serving.
    static func servingName(_ p: Product, serving: Double, liquid: Bool) -> String {
        guard liquid else { return "حصة" }
        let text = p.serving_size?.s ?? ""
        if has("\\b(?:cans?|tins?)\\b", in: text) || text.contains("علبة") || text.contains("علبه") { return "علبة" }
        if has("\\bbottles?\\b", in: text) || text.contains("عبوة") || text.contains("عبوه") || text.contains("قنينة") {
            return "عبوة"
        }
        if let whole = p.product_quantity?.v, whole > 0, abs(whole - serving) < 1 { return "عبوة" }
        if has("\\b(?:cups?|glass|glasses|mug)\\b", in: text) || text.contains("كوب") { return "كوب" }
        return "حصة"
    }

    static func product(barcode: String) async throws -> Food? {
        guard let p = try await raw(barcode: barcode) else { return nil }
        return food(from: p, code: barcode.filter { $0.isNumber })
    }

    /// The product as Open Food Facts has it, even without nutrition values.
    static func raw(barcode: String) async throws -> Product? {
        let clean = barcode.filter { $0.isNumber }
        guard !clean.isEmpty,
              let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(clean).json?fields=\(fields)")
        else { return nil }
        struct Reply: Decodable { let product: Product? }
        let (data, _) = try await session.data(from: url)
        return try JSONDecoder().decode(Reply.self, from: data).product
    }

    /// "عصير ليمون · Yamama": the product's name with its brand, when it has a name.
    static func displayName(_ p: Product) -> String? {
        let names = [p.product_name_ar, p.product_name].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let name = names.first(where: { !$0.isEmpty }) else { return nil }
        let brand = (p.brands ?? "").split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        if brand.isEmpty || name.localizedCaseInsensitiveContains(brand) { return name }
        return name + " · " + brand
    }

    static func search(_ query: String) async throws -> [Food] {
        var c = URLComponents(string: "https://world.openfoodfacts.org/cgi/search.pl")!
        c.queryItems = [
            URLQueryItem(name: "search_terms", value: query),
            URLQueryItem(name: "search_simple", value: "1"),
            URLQueryItem(name: "action", value: "process"),
            URLQueryItem(name: "json", value: "1"),
            URLQueryItem(name: "page_size", value: "40"),
            URLQueryItem(name: "fields", value: fields),
        ]
        guard let url = c.url else { return [] }
        struct Reply: Decodable { let products: [Product]? }
        let (data, _) = try await session.data(from: url)
        let products = try JSONDecoder().decode(Reply.self, from: data).products ?? []
        var seen = Set<String>()
        return products.compactMap { food(from: $0, code: $0.code) }.filter { seen.insert($0.id).inserted }
    }
}

// MARK: - Notifications

enum Notifier {
    static var center: UNUserNotificationCenter { UNUserNotificationCenter.current() }

    static func requestAuth(_ done: @escaping (Bool) -> Void) {
        center.requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in
            DispatchQueue.main.async { done(ok) }
        }
    }

    /// `plan` and `food` name each day's meal in the meal reminders.
    static func apply(_ r: Reminders, schedule: [String: String], workouts: [Workout],
                      plan: [PlanDay] = [], food: (String) -> Food? = { _ in nil }) {
        let ids = (0..<24).map { "water-\($0)" } + (1...7).map { "workout-\($0)" }
        center.removePendingNotificationRequests(withIdentifiers: ids)

        if r.water {
            for h in stride(from: 10, through: 20, by: 2) {
                let c = UNMutableNotificationContent()
                c.title = "حان وقت كوب ماء"
                c.body = gw("كوب ماء الآن يقرّبكِ من هدف اليوم. سجّليه في رشاقة.", "كوب ماء الآن يقرّبك من هدف اليوم. سجّله في رشاقة.")
                c.sound = .default
                let t = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: h, minute: 0), repeats: true)
                center.add(UNNotificationRequest(identifier: "water-\(h)", content: c, trigger: t))
            }
        }
        if r.workout {
            for wd in 1...7 {
                guard let id = schedule[String(wd)], !id.isEmpty,
                      let w = workouts.first(where: { $0.id == id }) else { continue }
                let c = UNMutableNotificationContent()
                c.title = "تمرين اليوم: \(w.title)"
                c.body = "\(w.subtitle) · \(w.exercises.count) تمارين. هيا نبدأ!"
                c.sound = .default
                var comps = DateComponents()
                comps.weekday = wd
                comps.hour = r.hour
                comps.minute = r.minute
                let t = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
                center.add(UNNotificationRequest(identifier: "workout-\(wd)", content: c, trigger: t))
            }
        }
        // meals, weigh-in and protein (Activity/MoreReminders.swift)
        applyMore(r, plan: plan, food: food)
    }

    /// Rings when a rest ends while the app is in the background.
    static func rest(after seconds: Int) {
        cancelRest()
        guard seconds > 0 else { return }
        center.getNotificationSettings { s in
            guard s.authorizationStatus == .authorized else { return }
            let c = UNMutableNotificationContent()
            c.title = "انتهت الراحة"
            c.body = "هيا إلى الجولة التالية."
            c.sound = .default
            let t = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(seconds), repeats: false)
            Notifier.center.add(UNNotificationRequest(identifier: "rest", content: c, trigger: t))
        }
    }

    static func cancelRest() {
        center.removePendingNotificationRequests(withIdentifiers: ["rest"])
    }
}

// MARK: - Rest timer

final class RestTimer: ObservableObject {
    @Published private(set) var end: Date?
    @Published private(set) var remaining = 0
    @Published private(set) var total = 0
    @Published private(set) var label = ""
    private var timer: Timer?

    var active: Bool { end != nil }

    func start(_ seconds: Int, label: String) {
        guard seconds > 0 else { return }
        total = seconds
        self.label = label
        end = Date().addingTimeInterval(TimeInterval(seconds))
        tick()
        timer?.invalidate()
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        Notifier.rest(after: seconds)
    }

    func add(_ seconds: Int) {
        guard let e = end else { return }
        end = e.addingTimeInterval(TimeInterval(seconds))
        total = max(1, total + seconds)
        tick()
        Notifier.rest(after: remaining)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        end = nil
        remaining = 0
        Notifier.cancelRest()
    }

    private func tick() {
        guard let e = end else { return }
        let r = Int(ceil(e.timeIntervalSinceNow))
        if r <= 0 {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            stop()
        } else {
            remaining = r
        }
    }

    deinit { timer?.invalidate() }
}
