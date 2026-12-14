import Foundation

/// A backup read back from the server.
struct CloudBackup {
    let data: AppData
    /// When the backup was made (the "updated" field, or the document's update time).
    let updated: Date?
    /// The device that made it, e.g. "iPhone · iOS 18.1".
    let device: String?
}

/// The one Firestore document that holds her backup: users/{uid}, over the Firestore REST API.
///
/// Fields:
///   data     bytesValue      AppData as JSON (sorted keys), compressed with Apple's ZLIB
///                            (raw DEFLATE, RFC 1951, no zlib header), base64 in transit
///   size     integerValue    byte count of the uncompressed JSON
///   updated  timestampValue  when it was uploaded (UTC)
///   device   stringValue     which device uploaded it
///   version  integerValue    format version, "1"
enum CloudStore {
    /// Firestore documents hold at most 1 MiB; keep room for the other fields.
    static let maxCompressedBytes = 1_000_000

    static func documentURL(uid: String, projectId: String = CloudConfig.projectId) throws -> URL {
        guard !projectId.isEmpty, !uid.isEmpty else { throw CloudError.notConfigured }
        // "(default)" is the literal name of the project's default database.
        let s = "https://firestore.googleapis.com/v1/projects/" + CloudHTTP.escape(projectId)
            + "/databases/(default)/documents/users/" + CloudHTTP.escape(uid)
        guard let url = URL(string: s) else { throw CloudError.notConfigured }
        return url
    }

    /// The JSON that is uploaded. Sorted keys, so the same data always gives the same bytes.
    static func encode(_ data: AppData) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(data)
    }

    /// Replaces the document with this JSON. Returns the time written into "updated".
    static func upload(json: Data, idToken: String, uid: String, device: String) async throws -> Date {
        let packed = try compress(json)
        guard packed.count <= maxCompressedBytes else { throw CloudError.tooLarge }
        let now = Date()
        let fields: [String: Any] = [
            "data": ["bytesValue": packed.base64EncodedString()],
            "size": ["integerValue": String(json.count)],
            "updated": ["timestampValue": timestamp(now)],
            "device": ["stringValue": device],
            "version": ["integerValue": "1"],
        ]
        let body: [String: Any] = ["fields": fields]
        let url = try documentURL(uid: uid)
        var req = URLRequest(url: url)
        req.httpMethod = "PATCH"
        req.timeoutInterval = 60
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer " + idToken, forHTTPHeaderField: "Authorization")
        req.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])
        let (data, status) = try await CloudHTTP.send(req)
        guard (200..<300).contains(status) else {
            throw CloudError.firestore(CloudHTTP.parseError(data, status: status))
        }
        return now
    }

    /// Her backup, or nil when she has none yet.
    static func download(idToken: String, uid: String) async throws -> CloudBackup? {
        let url = try documentURL(uid: uid)
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("Bearer " + idToken, forHTTPHeaderField: "Authorization")
        let (data, status) = try await CloudHTTP.send(req)
        if status == 404 {
            let g = CloudHTTP.parseError(data, status: status)
            let m = g.message.lowercased()
            // A missing database also answers 404; only a missing document means "no backup yet".
            if m.contains("database") && m.contains("does not exist") { throw CloudError.firestore(g) }
            return nil
        }
        guard (200..<300).contains(status) else {
            throw CloudError.firestore(CloudHTTP.parseError(data, status: status))
        }
        let doc: Document
        do {
            doc = try JSONDecoder().decode(Document.self, from: data)
        } catch {
            throw CloudError.badReply
        }
        guard let fields = doc.fields, let base64 = fields["data"]?.bytesValue else { return nil }
        guard let packed = Data(base64Encoded: base64, options: [.ignoreUnknownCharacters]) else {
            throw CloudError.badBackup
        }
        let json: Data
        let app: AppData
        do {
            json = try decompress(packed)
            app = try JSONDecoder().decode(AppData.self, from: json)
        } catch {
            throw CloudError.badBackup
        }
        let written: Date? = (fields["updated"]?.timestampValue).flatMap { CloudStore.parseTimestamp($0) }
        let updated: Date? = written ?? doc.updateTime.flatMap { CloudStore.parseTimestamp($0) }
        return CloudBackup(data: app, updated: updated, device: fields["device"]?.stringValue)
    }

    /// Deletes her backup document. A document that is already gone is fine.
    static func delete(idToken: String, uid: String) async throws {
        let url = try documentURL(uid: uid)
        var req = URLRequest(url: url)
        req.httpMethod = "DELETE"
        req.setValue("Bearer " + idToken, forHTTPHeaderField: "Authorization")
        let (data, status) = try await CloudHTTP.send(req)
        if status == 404 || (200..<300).contains(status) { return }
        throw CloudError.firestore(CloudHTTP.parseError(data, status: status))
    }

    // MARK: compression

    static func compress(_ data: Data) throws -> Data {
        try (data as NSData).compressed(using: .zlib) as Data
    }

    static func decompress(_ data: Data) throws -> Data {
        try (data as NSData).decompressed(using: .zlib) as Data
    }

    // MARK: timestamps

    /// RFC 3339 in UTC with fractional seconds, e.g. "2026-12-13T09:41:07.123Z".
    static func timestamp(_ date: Date) -> String {
        let f = ISO8601DateFormatter()
        f.timeZone = TimeZone(identifier: "UTC")
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: date)
    }

    /// Reads Firestore times, which may carry up to nine fractional digits.
    static func parseTimestamp(_ s: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = withFraction.date(from: s) { return d }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        guard let dot = s.firstIndex(of: ".") else { return plain.date(from: s) }
        var end = s.index(after: dot)
        while end < s.endIndex, s[end].isNumber { end = s.index(after: end) }
        let fraction = Double("0" + String(s[dot..<end])) ?? 0
        let trimmed = String(s[s.startIndex..<dot]) + String(s[end...])
        return plain.date(from: trimmed).map { $0.addingTimeInterval(fraction) }
    }

    // MARK: Firestore JSON

    private struct Document: Decodable {
        let fields: [String: Value]?
        let updateTime: String?
    }

    /// One Firestore value; only the kinds this app writes.
    private struct Value: Decodable {
        var stringValue: String?
        var integerValue: String?
        var bytesValue: String?
        var timestampValue: String?

        enum CodingKeys: String, CodingKey {
            case stringValue, integerValue, bytesValue, timestampValue
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            stringValue = try? c.decodeIfPresent(String.self, forKey: .stringValue)
            integerValue = (try? c.decodeIfPresent(CloudLossyString.self, forKey: .integerValue))?.value
            bytesValue = try? c.decodeIfPresent(String.self, forKey: .bytesValue)
            timestampValue = try? c.decodeIfPresent(String.self, forKey: .timestampValue)
        }
    }

    // MARK: connection check (advanced screen)

    /// Reads a test document without signing in. With the right rules the server must refuse.
    static func probe(projectId: String) async -> CloudCheck {
        let url: URL
        do {
            url = try documentURL(uid: "connection-test", projectId: projectId)
        } catch {
            return CloudCheck(ok: false, text: gw("اكتبي رقم المشروع (projectId).", "اكتب رقم المشروع (projectId)."))
        }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        do {
            let (data, status) = try await CloudHTTP.send(req)
            let g = CloudHTTP.parseError(data, status: status)
            let m = g.message.lowercased()
            if (200..<300).contains(status) || (status == 404 && m.contains("document") && m.contains("not found")) {
                return CloudCheck(ok: false, text: gw("قاعدة البيانات تعمل، لكن القواعد مفتوحة للجميع! ضعي قواعد تسمح لكل مستخدمة بقراءة ملفها فقط.", "قاعدة البيانات تعمل، لكن القواعد مفتوحة للجميع! ضع قواعد تسمح لكل مستخدمة بقراءة ملفها فقط."))
            }
            if m.contains("insufficient permissions") {
                return CloudCheck(ok: true, text: gw("قاعدة البيانات تعمل ومحمية: من لم يسجّل الدخول لا يستطيع القراءة. تأكدي أن القواعد تسمح لكل مستخدمة بملفها users/{uid} فقط.", "قاعدة البيانات تعمل ومحمية: من لم يسجّل الدخول لا يستطيع القراءة. تأكد أن القواعد تسمح لكل مستخدمة بملفها users/{uid} فقط."))
            }
            return CloudCheck(ok: false, text: CloudError.firestore(g).message
                              + (g.message.isEmpty ? "" : "\n" + g.message))
        } catch {
            return CloudCheck(ok: false, text: CloudError.text(error))
        }
    }
}

/// One line of the connection test.
struct CloudCheck: Identifiable {
    let id = UUID()
    let ok: Bool
    let text: String
}

enum CloudDiagnostics {
    /// Tries the API key (a sign-in with an account that does not exist) and the database.
    static func run(apiKey: String, projectId: String) async -> [CloudCheck] {
        var out: [CloudCheck] = []
        if apiKey.isEmpty {
            out.append(CloudCheck(ok: false, text: gw("اكتبي مفتاح API (apiKey).", "اكتب مفتاح API (apiKey).")))
        } else {
            do {
                _ = try await FirebaseAuth.signIn(email: "connection-test@example.com",
                                                  password: "connection-test-only", apiKey: apiKey)
                out.append(CloudCheck(ok: true, text: "الاتصال يعمل."))
            } catch let e as CloudError {
                switch e.code {
                case "EMAIL_NOT_FOUND", "INVALID_LOGIN_CREDENTIALS", "INVALID_PASSWORD", "USER_DISABLED",
                     "TOO_MANY_ATTEMPTS_TRY_LATER":
                    out.append(CloudCheck(ok: true, text: "الاتصال يعمل: مفتاح API صحيح والدخول بالبريد الإلكتروني مفعّل."))
                case "OPERATION_NOT_ALLOWED", "PASSWORD_LOGIN_DISABLED":
                    out.append(CloudCheck(ok: false, text: "مفتاح API صحيح، لكن الدخول بالبريد الإلكتروني وكلمة السر غير مفعّل: Authentication ← Sign-in method ← Email/Password."))
                default:
                    out.append(CloudCheck(ok: false, text: e.message))
                }
            } catch {
                out.append(CloudCheck(ok: false, text: CloudError.text(error)))
            }
        }
        let database = await CloudStore.probe(projectId: projectId)
        out.append(database)
        return out
    }
}
