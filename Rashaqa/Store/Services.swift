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

    struct Product: Decodable {
        let code: String?
        let product_name: String?
        let product_name_ar: String?
        let brands: String?
        let nutriments: Nutriments?
        let serving_quantity: Flex?
    }

    static let fields = "code,product_name,product_name_ar,brands,nutriments,serving_quantity"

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
        guard let k = kcal, k >= 0, k < 1000 else { return nil }
        let names = [p.product_name_ar, p.product_name].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let name = names.first(where: { !$0.isEmpty }) else { return nil }
        let serving = p.serving_quantity?.v ?? 0
        let id = "off-" + (code ?? p.code ?? UUID().uuidString)
        return Food(id: id, name: name, en: p.product_name ?? "", cat: "custom", kcal: k,
                    p: n.p?.v ?? 0, c: n.c?.v ?? 0, f: n.f?.v ?? 0,
                    unit: serving > 0 ? "حصة" : nil, unitG: serving > 0 ? serving : nil,
                    syn: nil, brand: p.brands)
    }

    static func product(barcode: String) async throws -> Food? {
        let clean = barcode.filter { $0.isNumber }
        guard !clean.isEmpty,
              let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(clean).json?fields=\(fields)")
        else { return nil }
        struct Reply: Decodable { let product: Product? }
        let (data, _) = try await session.data(from: url)
        guard let p = try JSONDecoder().decode(Reply.self, from: data).product else { return nil }
        return food(from: p, code: clean)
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

    static func apply(_ r: Reminders, schedule: [String: String], workouts: [Workout]) {
        let ids = (0..<24).map { "water-\($0)" } + (1...7).map { "workout-\($0)" }
        center.removePendingNotificationRequests(withIdentifiers: ids)

        if r.water {
            for h in stride(from: 10, through: 20, by: 2) {
                let c = UNMutableNotificationContent()
                c.title = "وقت كوب ماء"
                c.body = "كوب ماء الحين يقرّبك من هدف اليوم. سجّليه في رشاقة."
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
                c.body = "\(w.subtitle) · \(w.exercises.count) تمارين. يلا نبدأ!"
                c.sound = .default
                var comps = DateComponents()
                comps.weekday = wd
                comps.hour = r.hour
                comps.minute = r.minute
                let t = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
                center.add(UNNotificationRequest(identifier: "workout-\(wd)", content: c, trigger: t))
            }
        }
    }

    /// Rings when a rest ends while the app is in the background.
    static func rest(after seconds: Int) {
        cancelRest()
        guard seconds > 0 else { return }
        center.getNotificationSettings { s in
            guard s.authorizationStatus == .authorized else { return }
            let c = UNMutableNotificationContent()
            c.title = "خلصت الراحة"
            c.body = "يلا الجولة الجاية."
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
