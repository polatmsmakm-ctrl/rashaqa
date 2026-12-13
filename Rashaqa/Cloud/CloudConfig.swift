import Foundation

// MARK: - Firebase project: paste the two values here
//
// The account and the cloud backup use a free Firebase project (Spark plan), reached over
// plain REST: no SDK and no Swift packages.
//
// Where to find the values:
//   Firebase console → ⚙︎ Project settings → General → "Your apps" → the Web app (</>)
//   → "SDK setup and configuration" → Config. Copy:
//     apiKey     → builtInApiKey     (looks like "AIzaSy…")
//     projectId  → builtInProjectId  (looks like "rashaqa-1a2b3")
//
// Neither value is a secret: they only name the project. Each user's data is protected by
// the Firestore security rules (users/{uid} readable and writable only by that signed-in user).
//
// Until both are filled in, «حسابي» shows «الحساب غير مفعّل بعد». The values can also be
// typed in the app (حسابي → الحساب والنسخ الاحتياطي → إعدادات الخادم); typed values are kept
// in UserDefaults and win over the built-in ones.
enum CloudConfig {
    static let builtInApiKey = ""
    static let builtInProjectId = ""

    static let apiKeyDefaultsKey = "cloud.apiKey"
    static let projectIdDefaultsKey = "cloud.projectId"

    /// The Web API key in use: the one typed in the app, otherwise the built-in one.
    static var apiKey: String { saved(apiKeyDefaultsKey) ?? clean(builtInApiKey) }

    /// The Firebase project id in use: the one typed in the app, otherwise the built-in one.
    static var projectId: String { saved(projectIdDefaultsKey) ?? clean(builtInProjectId) }

    static var isConfigured: Bool { !apiKey.isEmpty && !projectId.isEmpty }

    static var hasBuiltIn: Bool { !clean(builtInApiKey).isEmpty && !clean(builtInProjectId).isEmpty }

    /// True when values typed in the app replace the built-in ones.
    static var hasOverride: Bool { saved(apiKeyDefaultsKey) != nil || saved(projectIdDefaultsKey) != nil }

    /// Saves values typed in the advanced screen. An empty value, or one equal to the
    /// built-in value, removes the override. Returns true when the values in use changed.
    @discardableResult
    static func save(apiKey newKey: String, projectId newProject: String) -> Bool {
        let before = [apiKey, projectId]
        put(newKey, builtIn: builtInApiKey, key: apiKeyDefaultsKey)
        put(newProject, builtIn: builtInProjectId, key: projectIdDefaultsKey)
        return before != [apiKey, projectId]
    }

    /// Forgets the typed values and goes back to the built-in ones.
    @discardableResult
    static func useBuiltIn() -> Bool {
        let before = [apiKey, projectId]
        UserDefaults.standard.removeObject(forKey: apiKeyDefaultsKey)
        UserDefaults.standard.removeObject(forKey: projectIdDefaultsKey)
        return before != [apiKey, projectId]
    }

    private static func saved(_ key: String) -> String? {
        guard let s = UserDefaults.standard.string(forKey: key) else { return nil }
        let v = clean(s)
        return v.isEmpty ? nil : v
    }

    private static func put(_ value: String, builtIn: String, key: String) {
        let v = clean(value)
        if v.isEmpty || v == clean(builtIn) {
            UserDefaults.standard.removeObject(forKey: key)
        } else {
            UserDefaults.standard.set(v, forKey: key)
        }
    }

    /// Trims spaces and the quotes or commas that come along when copying from the JS config.
    static func clean(_ s: String) -> String {
        s.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"',;")))
    }
}
