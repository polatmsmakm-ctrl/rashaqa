import Foundation

/// What can go wrong talking to Gemini, with a message she can read.
enum GeminiError: Error {
    case noKey
    case badKey
    case rateLimited
    case offline
    case timeout
    case modelNotFound
    case busy
    case blocked
    case badReply
    case server(Int, String)

    var message: String {
        switch self {
        case .noKey:
            return "ضيفي مفتاح Gemini من الإعدادات أول (رمز الترس فوق)."
        case .badKey:
            return "المفتاح غير صحيح. تأكدي منه من الإعدادات (رمز الترس فوق)."
        case .rateLimited:
            return "وصلتي الحد، جربي بعد شوي."
        case .offline:
            return "ما فيه إنترنت. تأكدي من الاتصال وجربي مرة ثانية."
        case .timeout:
            return "الرد تأخر وايد. جربي مرة ثانية."
        case .modelNotFound:
            return "نموذج Gemini مو متوفر الحين. جربي مرة ثانية بعد شوي."
        case .busy:
            return "Gemini مشغول الحين، جربي بعد شوي."
        case .blocked:
            return "ما أقدر أرد على هذا الطلب. جربي تكتبينه بطريقة ثانية."
        case .badReply:
            return "وصلني رد غريب من Gemini. جربي مرة ثانية."
        case .server(let code, let detail):
            let head = "صار خطأ من Gemini (" + String(code) + "). جربي مرة ثانية."
            return detail.isEmpty ? head : head + "\n" + detail
        }
    }
}

/// The Gemini REST API: the model list and generateContent.
struct GeminiClient {
    let apiKey: String

    static let base = "https://generativelanguage.googleapis.com/v1beta"
    /// Used when the model list can't be read.
    static let fallbackModel = "gemini-3.5-flash"

    private static let modelKey = "gemini.model"
    private static let modelTimeKey = "gemini.modelAt"
    private static let cacheSeconds: Double = 24 * 60 * 60

    // MARK: choosing the model

    /// The model picked last time, however old (for the settings screen).
    static var cachedModel: String? {
        let m = UserDefaults.standard.string(forKey: modelKey) ?? ""
        return m.isEmpty ? nil : m
    }

    static func remember(model: String) {
        UserDefaults.standard.set(model, forKey: modelKey)
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: modelTimeKey)
    }

    static func clearModelCache() {
        UserDefaults.standard.removeObject(forKey: modelKey)
        UserDefaults.standard.removeObject(forKey: modelTimeKey)
    }

    /// The newest stable flash model, from a one-day cache or the model list.
    /// Falls back to `fallbackModel` when the list can't be read.
    func resolveModel(forceRefresh: Bool = false) async -> String {
        let d = UserDefaults.standard
        if !forceRefresh, let m = Self.cachedModel {
            let age = Date().timeIntervalSince1970 - d.double(forKey: Self.modelTimeKey)
            if age >= 0 && age < Self.cacheSeconds { return m }
        }
        let listed: String?
        do {
            listed = try await newestFlash()
        } catch {
            listed = nil
        }
        if let m = listed {
            Self.remember(model: m)
            return m
        }
        return Self.fallbackModel
    }

    private struct ModelList: Decodable {
        struct Item: Decodable {
            let name: String?
            let supportedGenerationMethods: [String]?
        }
        let models: [Item]?
        let nextPageToken: String?
    }

    /// Reads the model list and picks the highest "models/gemini-X.Y-flash" that can
    /// generate content (no -lite, -preview, -exp or other suffix). Throws on network or key errors.
    func newestFlash() async throws -> String? {
        var best: (major: Int, minor: Int, id: String)? = nil
        var pageToken: String? = nil
        var pages = 0
        repeat {
            var comps = URLComponents(string: Self.base + "/models")
            var items = [URLQueryItem(name: "pageSize", value: "1000")]
            if let t = pageToken { items.append(URLQueryItem(name: "pageToken", value: t)) }
            comps?.queryItems = items
            guard let url = comps?.url else { return nil }
            var req = URLRequest(url: url, timeoutInterval: 60)
            req.httpMethod = "GET"
            req.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
            let data = try await send(req)
            guard let list = try? JSONDecoder().decode(ModelList.self, from: data) else { break }
            for m in list.models ?? [] {
                guard let name = m.name,
                      (m.supportedGenerationMethods ?? []).contains("generateContent"),
                      let v = Self.flashVersion(name) else { continue }
                if let b = best, (b.major, b.minor) >= (v.major, v.minor) { continue }
                best = (major: v.major, minor: v.minor, id: String(name.dropFirst("models/".count)))
            }
            pageToken = list.nextPageToken
            pages += 1
        } while pageToken != nil && !(pageToken ?? "").isEmpty && pages < 5
        return best?.id
    }

    /// The version of a name that is exactly "models/gemini-<digits>.<digits>-flash".
    static func flashVersion(_ name: String) -> (major: Int, minor: Int)? {
        let prefix = "models/gemini-"
        let suffix = "-flash"
        guard name.hasPrefix(prefix), name.hasSuffix(suffix),
              name.count > prefix.count + suffix.count else { return nil }
        let middle = String(name.dropFirst(prefix.count).dropLast(suffix.count))
        let parts = middle.split(separator: ".", omittingEmptySubsequences: false).map { String($0) }
        guard parts.count == 2 else { return nil }
        for p in parts {
            guard !p.isEmpty, p.unicodeScalars.allSatisfy({ $0.value >= 48 && $0.value <= 57 }) else { return nil }
        }
        guard let major = Int(parts[0]), let minor = Int(parts[1]) else { return nil }
        return (major: major, minor: minor)
    }

    // MARK: generating

    /// POST models/{model}:generateContent with a ready request body; returns the reply as JSON.
    func generate(model: String, body: JSONValue) async throws -> JSONValue {
        guard let url = URL(string: Self.base + "/models/" + model + ":generateContent") else {
            throw GeminiError.modelNotFound
        }
        var req = URLRequest(url: url, timeoutInterval: 60)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        req.httpBody = try JSONEncoder().encode(body)
        let data = try await send(req)
        guard let json = try? JSONDecoder().decode(JSONValue.self, from: data) else {
            throw GeminiError.badReply
        }
        return json
    }

    // MARK: transport

    private func send(_ req: URLRequest) async throws -> Data {
        let result: (Data, URLResponse)
        do {
            result = try await URLSession.shared.data(for: req)
        } catch let e as URLError {
            switch e.code {
            case .cancelled:
                throw CancellationError()
            case .timedOut:
                throw GeminiError.timeout
            default:
                throw GeminiError.offline
            }
        }
        let status = (result.1 as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw Self.error(status: status, data: result.0) }
        return result.0
    }

    static func error(status: Int, data: Data) -> GeminiError {
        let raw = String(data: data, encoding: .utf8) ?? ""
        let json = try? JSONDecoder().decode(JSONValue.self, from: data)
        let message = json?["error"]?["message"]?.stringValue ?? ""
        switch status {
        case 400:
            if raw.contains("API_KEY") || message.localizedCaseInsensitiveContains("api key") {
                return .badKey
            }
            return .server(status, String(message.prefix(160)))
        case 401, 403:
            return .badKey
        case 404:
            return .modelNotFound
        case 429:
            return .rateLimited
        case 500, 502, 503, 504:
            return .busy
        default:
            return .server(status, String(message.prefix(160)))
        }
    }
}
