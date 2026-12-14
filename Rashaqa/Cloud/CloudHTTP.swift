import Foundation

/// An account or backup error, with the text to show her in Arabic.
struct CloudError: LocalizedError {
    /// The server's code ("EMAIL_EXISTS", "PERMISSION_DENIED", …) or one of ours ("OFFLINE", …).
    let code: String
    let message: String

    var errorDescription: String? { message }

    /// Refreshing the sign-in can never work again: she has to sign in afresh.
    var endsSession: Bool {
        ["TOKEN_EXPIRED", "INVALID_REFRESH_TOKEN", "MISSING_REFRESH_TOKEN", "USER_NOT_FOUND",
         "USER_DISABLED", "PROJECT_NUMBER_MISMATCH", "SIGNED_OUT"].contains(code)
    }

    static var notConfigured: CloudError { CloudError(code: "NOT_CONFIGURED", message: "الحساب غير مفعّل بعد.") }
    static var signedOut: CloudError { CloudError(code: "SIGNED_OUT", message: gw("سجّلي الدخول أولًا.", "سجّل الدخول أولًا.")) }
    static var sessionExpired: CloudError { CloudError(code: "SESSION_EXPIRED", message: gw("انتهت جلستكِ. سجّلي الدخول مرة أخرى.", "انتهت جلستك. سجّل الدخول مرة أخرى.")) }
    static var demo: CloudError { CloudError(code: "DEMO", message: "الحساب لا يعمل في وضع العرض.") }
    static var offline: CloudError { CloudError(code: "OFFLINE", message: gw("لا يوجد اتصال بالإنترنت. تحقّقي من الشبكة وحاولي مرة أخرى.", "لا يوجد اتصال بالإنترنت. تحقّق من الشبكة وحاول مرة أخرى.")) }
    static var timeout: CloudError { CloudError(code: "TIMEOUT", message: gw("لم يردّ الخادم. حاولي مرة أخرى بعد قليل.", "لم يردّ الخادم. حاول مرة أخرى بعد قليل.")) }
    static var badConfig: CloudError { CloudError(code: "BAD_CONFIG",
                                      message: gw("إعدادات الخادم غير صحيحة. تحقّقي من مفتاح API ورقم المشروع في «إعدادات الخادم».", "إعدادات الخادم غير صحيحة. تحقّق من مفتاح API ورقم المشروع في «إعدادات الخادم».")) }
    static var badReply: CloudError { CloudError(code: "BAD_REPLY", message: gw("ردّ الخادم غير مفهوم. حاولي مرة أخرى.", "ردّ الخادم غير مفهوم. حاول مرة أخرى.")) }
    static var tooLarge: CloudError { CloudError(code: "TOO_LARGE",
                                     message: gw("أصبحت بياناتكِ أكبر من حد النسخة الاحتياطية (1 ميغا بعد الضغط). تواصلي مع المطوّر.", "أصبحت بياناتك أكبر من حد النسخة الاحتياطية (1 ميغا بعد الضغط). تواصل مع المطوّر.")) }
    static var badBackup: CloudError { CloudError(code: "BAD_BACKUP",
                                      message: "تعذّرت قراءة النسخة المحفوظة. ربما تكون تالفة أو من إصدار أحدث من التطبيق.") }

    /// The Arabic text for any error thrown by the cloud code.
    static func text(_ error: Error) -> String {
        if let e = error as? CloudError { return e.message }
        if let e = error as? URLError { return network(e).message }
        if error is CancellationError { return "أُلغيت العملية." }
        if error is DecodingError { return badBackup.message }
        return gw("حدث خطأ غير متوقع. حاولي مرة أخرى.", "حدث خطأ غير متوقع. حاول مرة أخرى.")
    }

    static func network(_ e: URLError) -> CloudError {
        switch e.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff,
             .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
            return offline
        case .timedOut:
            return timeout
        case .cancelled:
            return CloudError(code: "CANCELLED", message: "أُلغيت العملية.")
        default:
            return CloudError(code: "NETWORK", message: gw("تعذّر الوصول إلى الخادم. حاولي مرة أخرى.", "تعذّر الوصول إلى الخادم. حاول مرة أخرى."))
        }
    }

    /// Errors from Firebase Authentication (identitytoolkit and securetoken).
    static func auth(_ g: CloudHTTP.GoogleError) -> CloudError {
        let raw = g.message
        let upper = raw.uppercased()
        if upper.contains("API KEY NOT VALID") || upper.contains("API_KEY_INVALID")
            || g.reasons.contains("API_KEY_INVALID") || g.reasons.contains("API_KEY_SERVICE_BLOCKED")
            || upper.hasPrefix("CONFIGURATION_NOT_FOUND") || upper.hasPrefix("PROJECT_NOT_FOUND")
            || upper.contains("ARE BLOCKED") {
            return badConfig
        }
        // "WEAK_PASSWORD : Password should be at least 6 characters" → "WEAK_PASSWORD"
        let first = raw.components(separatedBy: CharacterSet(charactersIn: " :")).first ?? raw
        let code = first.isEmpty ? (g.status.isEmpty ? "HTTP_\(g.httpStatus)" : g.status) : first
        let text: String
        switch code {
        case "EMAIL_EXISTS":
            text = gw("يوجد حساب بهذا البريد الإلكتروني من قبل. جرّبي «تسجيل الدخول».", "يوجد حساب بهذا البريد الإلكتروني من قبل. جرّب «تسجيل الدخول».")
        case "EMAIL_NOT_FOUND":
            text = gw("لا يوجد حساب بهذا البريد الإلكتروني. تحقّقي منه أو أنشئي حسابًا جديدًا.", "لا يوجد حساب بهذا البريد الإلكتروني. تحقّق منه أو أنشئ حسابًا جديدًا.")
        case "INVALID_PASSWORD":
            text = "كلمة السر غير صحيحة."
        case "INVALID_LOGIN_CREDENTIALS":
            text = "البريد الإلكتروني أو كلمة السر غير صحيح."
        case "INVALID_EMAIL", "MISSING_EMAIL":
            text = "البريد الإلكتروني غير مكتوب بشكل صحيح."
        case "MISSING_PASSWORD":
            text = gw("اكتبي كلمة السر.", "اكتب كلمة السر.")
        case "WEAK_PASSWORD":
            text = "كلمة السر ضعيفة. يجب أن تتكوّن من 6 حروف أو أرقام على الأقل."
        case "TOO_MANY_ATTEMPTS_TRY_LATER":
            text = gw("محاولات كثيرة. انتظري قليلًا ثم حاولي مرة أخرى.", "محاولات كثيرة. انتظر قليلًا ثم حاول مرة أخرى.")
        case "USER_DISABLED":
            text = "هذا الحساب موقوف."
        case "OPERATION_NOT_ALLOWED", "PASSWORD_LOGIN_DISABLED", "ADMIN_ONLY_OPERATION":
            text = "التسجيل بالبريد الإلكتروني وكلمة السر غير مفعّل في الخادم بعد (Firebase ← Authentication ← Sign-in method ← Email/Password)."
        case "TOKEN_EXPIRED", "INVALID_REFRESH_TOKEN", "MISSING_REFRESH_TOKEN", "USER_NOT_FOUND",
             "INVALID_ID_TOKEN", "PROJECT_NUMBER_MISMATCH":
            text = sessionExpired.message
        case "CREDENTIAL_TOO_OLD_LOGIN_AGAIN":
            text = gw("لأمانكِ، سجّلي الخروج ثم ادخلي مرة أخرى، وبعدها كرّري العملية.", "لأمانك، سجّل الخروج ثم ادخل مرة أخرى، وبعدها كرّر العملية.")
        case "QUOTA_EXCEEDED", "RESOURCE_EXHAUSTED":
            text = gw("الخادم مشغول الآن. حاولي بعد قليل.", "الخادم مشغول الآن. حاول بعد قليل.")
        default:
            text = g.httpStatus >= 500 ? gw("في الخادم مشكلة الآن. حاولي بعد قليل.", "في الخادم مشكلة الآن. حاول بعد قليل.") : "حدث خطأ من الخادم (\(code))."
        }
        return CloudError(code: code, message: text)
    }

    /// Errors from the Firestore REST API.
    static func firestore(_ g: CloudHTTP.GoogleError) -> CloudError {
        let m = g.message.lowercased()
        if g.httpStatus == 401 || g.status == "UNAUTHENTICATED" {
            return CloudError(code: "UNAUTHENTICATED", message: sessionExpired.message)
        }
        if m.contains("has not been used") || m.contains("is disabled") || g.reasons.contains("SERVICE_DISABLED") {
            return CloudError(code: "FIRESTORE_DISABLED",
                              message: "خدمة Firestore غير مفعّلة في مشروع Firebase بعد.")
        }
        if m.contains("database") && m.contains("does not exist") {
            return CloudError(code: "NO_DATABASE",
                              message: "قاعدة بيانات Firestore غير منشأة في المشروع بعد (Firestore Database ← Create database).")
        }
        if m.contains("api key not valid") || g.reasons.contains("API_KEY_INVALID") {
            return badConfig
        }
        if g.status == "PERMISSION_DENIED" || g.httpStatus == 403 {
            return CloudError(code: "PERMISSION_DENIED",
                              message: gw("رفض الخادم الوصول إلى النسخة. تحقّقي من قواعد Firestore (Rules) ورقم المشروع.", "رفض الخادم الوصول إلى النسخة. تحقّق من قواعد Firestore (Rules) ورقم المشروع."))
        }
        if g.status == "RESOURCE_EXHAUSTED" || g.httpStatus == 429 {
            return CloudError(code: "RESOURCE_EXHAUSTED", message: "بلغنا حد الاستخدام المجاني لهذا اليوم. سنحاول مرة أخرى لاحقًا.")
        }
        if g.status == "INVALID_ARGUMENT" && (m.contains("size") || m.contains("too large") || m.contains("exceeds")) {
            return tooLarge
        }
        if g.httpStatus >= 500 {
            return CloudError(code: "SERVER", message: gw("في الخادم مشكلة الآن. حاولي بعد قليل.", "في الخادم مشكلة الآن. حاول بعد قليل."))
        }
        let code = g.status.isEmpty ? "HTTP_\(g.httpStatus)" : g.status
        return CloudError(code: code, message: "حدث خطأ من الخادم (\(code)).")
    }
}

/// The small HTTP layer shared by the auth and Firestore calls.
enum CloudHTTP {
    /// No cache: a backup read must always come from the server.
    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.urlCache = nil
        c.timeoutIntervalForRequest = 30
        c.timeoutIntervalForResource = 120
        return URLSession(configuration: c)
    }()

    /// A Google API error body: {"error": {"code": 400, "message": "…", "status": "…", "details": [{"reason": "…"}]}}
    struct GoogleError {
        let httpStatus: Int
        let message: String
        let status: String
        let reasons: [String]
    }

    /// Sends the request and returns the body and the HTTP status. Network failures become
    /// a CloudError with Arabic text; HTTP errors are left to the caller.
    static func send(_ request: URLRequest) async throws -> (Data, Int) {
        var req = request
        if let bundle = Bundle.main.bundleIdentifier {
            // Lets the Web API key be restricted to this iOS app in the Google Cloud console.
            req.setValue(bundle, forHTTPHeaderField: "X-Ios-Bundle-Identifier")
        }
        do {
            let (data, response) = try await session.data(for: req)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            return (data, status)
        } catch let e as URLError {
            throw CloudError.network(e)
        }
    }

    static func parseError(_ data: Data, status: Int) -> GoogleError {
        var message = ""
        var code = ""
        var reasons: [String] = []
        if let root = (try? JSONSerialization.jsonObject(with: data, options: [])) as? [String: Any] {
            if let err = root["error"] as? [String: Any] {
                message = (err["message"] as? String) ?? ""
                code = (err["status"] as? String) ?? ""
                if let details = err["details"] as? [[String: Any]] {
                    for d in details {
                        if let r = d["reason"] as? String { reasons.append(r) }
                    }
                }
                if let errors = err["errors"] as? [[String: Any]] {
                    for e in errors {
                        if let r = e["reason"] as? String { reasons.append(r) }
                    }
                }
            } else if let s = root["error"] as? String {
                // OAuth style: {"error": "invalid_grant", "error_description": "…"}
                message = (root["error_description"] as? String) ?? s
                code = s.uppercased()
            }
        }
        return GoogleError(httpStatus: status, message: message, status: code, reasons: reasons)
    }

    private static let unreserved = CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    /// Strict percent-encoding for a query value, a form value or a path segment.
    static func escape(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: unreserved) ?? s
    }
}

/// Reads a JSON value that may come as a string or a number ("3600" or 3600).
struct CloudLossyString: Decodable {
    let value: String

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) {
            value = s
        } else if let i = try? c.decode(Int.self) {
            value = String(i)
        } else if let d = try? c.decode(Double.self) {
            value = String(d)
        } else {
            value = ""
        }
    }
}

/// Dates for the account section, in Arabic with Western digits like the rest of the app.
enum CloudFmt {
    /// "قبل لحظات", "قبل 5 دقائق", "قبل ساعتين", "أمس", "قبل 3 أيام", or the date.
    static func relative(_ date: Date, now: Date = Date()) -> String {
        let seconds = now.timeIntervalSince(date)
        if seconds < 60 { return "قبل لحظات" }
        let minutes = Int(seconds / 60)
        if minutes < 60 { return "قبل " + count(minutes, one: "دقيقة", two: "دقيقتين", few: "دقائق", many: "دقيقة") }
        let hours = Int(seconds / 3600)
        if hours < 24 { return "قبل " + count(hours, one: "ساعة", two: "ساعتين", few: "ساعات", many: "ساعة") }
        let cal = Fmt.calendar
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: date), to: cal.startOfDay(for: now)).day ?? 0
        if days <= 1 { return "أمس" }
        if days <= 30 { return "قبل " + count(days, one: "يوم", two: "يومين", few: "أيام", many: "يومًا") }
        return stamp(date)
    }

    /// The line under her email in «حسابي».
    static func lastBackup(_ date: Date?, now: Date) -> String {
        guard let date else { return "لم تُحفظ أي نسخة بعد" }
        return "آخر نسخة احتياطية: " + relative(date, now: now)
    }

    /// "الأحد 13 ديسمبر الساعة 9:30 م" (with the year when it is not this year).
    static func stamp(_ date: Date) -> String {
        let cal = Fmt.calendar
        var s = Fmt.longDate(date)
        let year = cal.component(.year, from: date)
        if year != cal.component(.year, from: Date()) { s += " " + String(year) }
        return s + " الساعة " + time(date)
    }

    static func time(_ date: Date) -> String {
        let c = Fmt.calendar.dateComponents([.hour, .minute], from: date)
        let h = c.hour ?? 0
        let h12 = h % 12 == 0 ? 12 : h % 12
        return String(format: "%d:%02d", h12, c.minute ?? 0) + (h < 12 ? " ص" : " م")
    }

    private static func count(_ n: Int, one: String, two: String, few: String, many: String) -> String {
        if n <= 1 { return one }
        if n == 2 { return two }
        if n <= 10 { return String(n) + " " + few }
        return String(n) + " " + many
    }
}
