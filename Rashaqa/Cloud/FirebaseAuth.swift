import Foundation

/// Firebase Authentication (email and password) over its REST API.
/// https://firebase.google.com/docs/reference/rest/auth
enum FirebaseAuth {
    /// A signed-in user as returned by sign-up, sign-in or a token refresh.
    struct Session {
        let uid: String
        let email: String?
        let idToken: String
        let refreshToken: String
        let expiry: Date
    }

    static func signUp(email: String, password: String, apiKey: String = CloudConfig.apiKey) async throws -> Session {
        let url = try endpoint("signUp", apiKey: apiKey)
        let body = Credentials(email: email, password: password, returnSecureToken: true)
        let data = try await post(url, body)
        return try session(from: data, email: email)
    }

    static func signIn(email: String, password: String, apiKey: String = CloudConfig.apiKey) async throws -> Session {
        let url = try endpoint("signInWithPassword", apiKey: apiKey)
        let body = Credentials(email: email, password: password, returnSecureToken: true)
        let data = try await post(url, body)
        return try session(from: data, email: email)
    }

    /// Emails her a link to choose a new password (in Arabic when the template allows it).
    static func sendPasswordReset(email: String, apiKey: String = CloudConfig.apiKey) async throws {
        let url = try endpoint("sendOobCode", apiKey: apiKey)
        let body = OobBody(requestType: "PASSWORD_RESET", email: email)
        _ = try await post(url, body, locale: "ar")
    }

    /// Deletes the user. The token should be fresh (from a sign-in a moment ago).
    static func deleteAccount(idToken: String, apiKey: String = CloudConfig.apiKey) async throws {
        let url = try endpoint("delete", apiKey: apiKey)
        _ = try await post(url, TokenBody(idToken: idToken))
    }

    /// Trades the long-lived refresh token for a new ID token (valid for an hour).
    static func refresh(_ refreshToken: String, apiKey: String = CloudConfig.apiKey) async throws -> Session {
        guard !apiKey.isEmpty,
              let url = URL(string: "https://securetoken.googleapis.com/v1/token?key=" + CloudHTTP.escape(apiKey))
        else { throw CloudError.notConfigured }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let form = "grant_type=refresh_token&refresh_token=" + CloudHTTP.escape(refreshToken)
        req.httpBody = form.data(using: .utf8)
        let (data, status) = try await CloudHTTP.send(req)
        guard (200..<300).contains(status) else {
            throw CloudError.auth(CloudHTTP.parseError(data, status: status))
        }
        guard let reply = try? JSONDecoder().decode(RefreshReply.self, from: data),
              let id = reply.idToken, !id.isEmpty,
              let uid = reply.userId, !uid.isEmpty
        else { throw CloudError.badReply }
        let newRefresh: String = reply.refreshToken.flatMap { $0.isEmpty ? nil : $0 } ?? refreshToken
        return Session(uid: uid, email: nil, idToken: id, refreshToken: newRefresh,
                       expiry: expiry(reply.expiresIn?.value))
    }

    // MARK: plumbing

    private struct Credentials: Encodable {
        let email: String
        let password: String
        let returnSecureToken: Bool
    }

    private struct OobBody: Encodable {
        let requestType: String
        let email: String
    }

    private struct TokenBody: Encodable {
        let idToken: String
    }

    private struct SignReply: Decodable {
        let idToken: String?
        let refreshToken: String?
        let localId: String?
        let email: String?
        let expiresIn: CloudLossyString?
    }

    private struct RefreshReply: Decodable {
        let idToken: String?
        let refreshToken: String?
        let userId: String?
        let expiresIn: CloudLossyString?

        enum CodingKeys: String, CodingKey {
            case idToken = "id_token"
            case refreshToken = "refresh_token"
            case userId = "user_id"
            case expiresIn = "expires_in"
        }
    }

    private static func endpoint(_ method: String, apiKey: String) throws -> URL {
        guard !apiKey.isEmpty,
              let url = URL(string: "https://identitytoolkit.googleapis.com/v1/accounts:" + method
                                + "?key=" + CloudHTTP.escape(apiKey))
        else { throw CloudError.notConfigured }
        return url
    }

    private static func post<Body: Encodable>(_ url: URL, _ body: Body, locale: String? = nil) async throws -> Data {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let locale { req.setValue(locale, forHTTPHeaderField: "X-Firebase-Locale") }
        req.httpBody = try JSONEncoder().encode(body)
        let (data, status) = try await CloudHTTP.send(req)
        guard (200..<300).contains(status) else {
            throw CloudError.auth(CloudHTTP.parseError(data, status: status))
        }
        return data
    }

    private static func session(from data: Data, email: String) throws -> Session {
        guard let reply = try? JSONDecoder().decode(SignReply.self, from: data),
              let id = reply.idToken, !id.isEmpty,
              let refresh = reply.refreshToken, !refresh.isEmpty,
              let uid = reply.localId, !uid.isEmpty
        else { throw CloudError.badReply }
        let mail: String = reply.email.flatMap { $0.isEmpty ? nil : $0 } ?? email
        return Session(uid: uid, email: mail, idToken: id, refreshToken: refresh,
                       expiry: expiry(reply.expiresIn?.value))
    }

    private static func expiry(_ seconds: String?) -> Date {
        let s = Double(seconds ?? "") ?? 3600
        return Date().addingTimeInterval(s > 0 ? s : 3600)
    }
}

/// The signed-in account on this device. The refresh token, uid and email stay in the
/// Keychain (so she stays signed in); the short-lived ID token stays in memory only.
@MainActor
final class CloudSession {
    static let shared = CloudSession()

    private enum Key {
        static let refresh = "cloud.refreshToken"
        static let uid = "cloud.uid"
        static let email = "cloud.email"
    }

    private(set) var uid: String?
    private(set) var email: String?
    private var refreshToken: String?
    private var idToken: String?
    private var expiry = Date.distantPast

    private init() {
        uid = Keychain.get(Key.uid)
        email = Keychain.get(Key.email)
        refreshToken = Keychain.get(Key.refresh)
    }

    var isSignedIn: Bool { uid != nil && refreshToken != nil }

    func start(_ s: FirebaseAuth.Session) {
        uid = s.uid
        email = s.email
        refreshToken = s.refreshToken
        idToken = s.idToken
        expiry = s.expiry
        Keychain.set(s.uid, for: Key.uid)
        Keychain.set(s.email, for: Key.email)
        Keychain.set(s.refreshToken, for: Key.refresh)
    }

    func clear() {
        uid = nil
        email = nil
        refreshToken = nil
        idToken = nil
        expiry = Date.distantPast
        Keychain.set(nil, for: Key.uid)
        Keychain.set(nil, for: Key.email)
        Keychain.set(nil, for: Key.refresh)
    }

    /// A valid ID token, refreshed when less than five minutes are left.
    func token(forceRefresh: Bool = false) async throws -> String {
        if !forceRefresh, let t = idToken, expiry.timeIntervalSinceNow > 5 * 60 { return t }
        guard let current = refreshToken else { throw CloudError.signedOut }
        do {
            let s = try await FirebaseAuth.refresh(current)
            // She may have signed out while the request was on its way.
            guard refreshToken == current else { throw CloudError.signedOut }
            idToken = s.idToken
            expiry = s.expiry
            if s.refreshToken != current {
                refreshToken = s.refreshToken
                Keychain.set(s.refreshToken, for: Key.refresh)
            }
            return s.idToken
        } catch let e as CloudError where e.endsSession {
            if refreshToken == current { clear() }
            throw CloudError(code: e.code, message: CloudError.sessionExpired.message)
        }
    }
}
