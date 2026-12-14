import Foundation
import CryptoKit
import Security
import UserNotifications

/// The app's subscription: a month from the day the profile is first saved, then renewed
/// with codes that only the coach can make.
///
/// How the codes work:
/// - Every phone gets a random «رقم الجهاز» (8 letters, kept in the Keychain so a reinstall
///   keeps it, along with the end date).
/// - A code is signed with the coach's private key (Ed25519). The app holds only the public
///   key below, so nobody can make a code from the app itself.
/// - A code names one phone and a number of days, and works once. It adds the days to the
///   current end date, or to today when the subscription has already ended.
/// - Moving the phone's clock back does not help: the app never counts from a time earlier
///   than the latest it has seen.
/// - The coach's phone becomes «وضع المدرب» once the private key is pasted in: it never
///   expires and can make codes.
final class Subscription: ObservableObject {
    static let shared = Subscription()

    /// The coach's public key (Ed25519, raw, base64). The private key is not in the app.
    static let publicKey = "L0SVIvH7RhYm+Q215GuxjC/4uwYcIOXEOQh5qGIPSPk="

    /// How long a new user may use the app before the first code.
    static let trialMonths = 1

    /// Days left at which the app starts reminding.
    static let warnDays = 3

    /// Changes whenever the state may have changed, so the views redraw.
    @Published private(set) var tick = Date()
    @Published private(set) var expiry: Date?
    @Published private(set) var isAdmin = false
    /// The demo screenshot of the ended screen.
    @Published private(set) var previewEnded = false

    let deviceID: String
    private(set) var demo = false
    private var started = false

    private enum K {
        static let device = "sub.device"
        static let expiry = "sub.expiry"
        static let seen = "sub.lastSeen"
        static let used = "sub.used"
        static let admin = "sub.adminKey"
    }

    private init() {
        switch SubKeychain.read(K.device) {
        case .value(let d) where SubCode.deviceBytes(d) != nil:
            deviceID = d
        case .missing, .value:
            let d = SubCode.newDeviceID()
            SubKeychain.write(d, for: K.device)
            deviceID = d
        case .failed:
            // The Keychain could not be read just now (very early after a restart). Never
            // replace the saved number in that case: use a temporary one until next launch.
            deviceID = SubCode.newDeviceID()
        }
        if case .value(let e) = SubKeychain.read(K.expiry), let t = Double(e) {
            expiry = Date(timeIntervalSince1970: t)
        }
        if case .value(let k) = SubKeychain.read(K.admin), SubCode.privateKey(k) != nil {
            isAdmin = true
        }
    }

    // MARK: the app's life

    /// Called when the root view appears and whenever the profile changes.
    func start(demo: Bool, hasProfile: Bool) {
        if !started {
            started = true
            self.demo = demo
            if demo {
                isAdmin = Screens.name == "codegen"
                expiry = Fmt.addDays(Date(), 24)
                if Screens.take("expired") { previewEnded = true }
            }
        }
        guard !demo else { return }
        if hasProfile && expiry == nil, case .missing = SubKeychain.read(K.expiry) {
            let end = Calendar.current.date(byAdding: .month, value: Subscription.trialMonths, to: now) ?? Fmt.addDays(now, 30)
            setExpiry(end)
        }
        refresh()
    }

    /// Re-reads the clock: called every minute and when the app comes to the front.
    func refresh() {
        guard !demo else { return }
        let t = Date().timeIntervalSince1970
        if t > lastSeen + 60 {
            SubKeychain.write(String(t), for: K.seen)
            lastSeenCache = t
        }
        tick = Date()
    }

    // MARK: state

    /// Now, never earlier than the latest time the app has seen.
    var now: Date { Date(timeIntervalSince1970: max(Date().timeIntervalSince1970, lastSeen)) }

    private var lastSeenCache: Double?
    private var lastSeen: Double {
        if let c = lastSeenCache { return c }
        var v: Double = 0
        if case .value(let s) = SubKeychain.read(K.seen), let d = Double(s) { v = d }
        lastSeenCache = v
        return v
    }

    /// True when the app must show the renewal screen instead of its content.
    var ended: Bool {
        _ = tick
        if previewEnded { return true }
        if demo || isAdmin { return false }
        guard let e = expiry else { return false }
        return now >= e
    }

    /// Whole days left (rounded up), nil when there is no end date.
    var daysLeft: Int? {
        _ = tick
        guard let e = expiry else { return nil }
        let s = e.timeIntervalSince(now)
        return s <= 0 ? 0 : Int((s / 86_400).rounded(.up))
    }

    /// True in the last few days before the end.
    var endingSoon: Bool {
        guard !isAdmin, !ended, let d = daysLeft else { return false }
        return d <= Subscription.warnDays
    }

    static func dateText(_ d: Date) -> String {
        let c = Fmt.calendar.dateComponents([.day, .month, .year], from: d)
        let m = Fmt.months[max(0, min(11, (c.month ?? 1) - 1))]
        return "\(c.day ?? 1) \(m) \(c.year ?? 2026)"
    }

    static func daysText(_ n: Int) -> String {
        switch n {
        case 0: return "أقل من يوم"
        case 1: return "يوم واحد"
        case 2: return "يومان"
        case 3...10: return "\(n) أيام"
        default: return "\(n) يومًا"
        }
    }

    static func durationText(_ days: Int) -> String {
        switch days {
        case 30: return "شهر"
        case 60: return "شهران"
        case 90: return "3 أشهر"
        case 180: return "6 أشهر"
        case 365: return "سنة"
        default: return daysText(days)
        }
    }

    // MARK: renewing

    enum RedeemError: Error {
        case noCode, invalid, otherPhone, used

        var text: String {
            switch self {
            case .noCode: return gw("لم أجد كودًا. الصقي الكود كما وصلكِ.", "لم أجد كودًا. الصق الكود كما وصلك.")
            case .invalid: return "الكود غير صحيح. تأكّد من نسخه كاملًا."
            case .otherPhone: return gw("هذا الكود لهاتف آخر. أرسلي رقم جهازكِ الظاهر هنا للمدرب.", "هذا الكود لهاتف آخر. أرسل رقم جهازك الظاهر هنا للمدرب.")
            case .used: return "هذا الكود استُخدم من قبل."
            }
        }
    }

    /// Applies a renewal code found anywhere in `text` (a pasted message works).
    /// Returns the number of days added.
    @discardableResult
    func redeem(_ text: String) -> Result<Int, RedeemError> {
        guard let raw = SubCode.find(in: text) else { return .failure(.noCode) }
        guard let code = SubCode.verify(raw) else { return .failure(.invalid) }
        guard code.device == SubCode.deviceBytes(deviceID) else { return .failure(.otherPhone) }
        var used = usedSerials()
        guard !used.contains(code.serial) else { return .failure(.used) }
        used.append(code.serial)
        SubKeychain.write(used.suffix(300).joined(separator: ","), for: K.used)
        let base = max(now, expiry ?? now)
        setExpiry(base.addingTimeInterval(Double(code.days) * 86_400))
        previewEnded = false
        refresh()
        return .success(code.days)
    }

    private func usedSerials() -> [String] {
        guard case .value(let s) = SubKeychain.read(K.used) else { return [] }
        return s.split(separator: ",").map(String.init)
    }

    private func setExpiry(_ d: Date) {
        expiry = d
        SubKeychain.write(String(d.timeIntervalSince1970), for: K.expiry)
        scheduleReminders()
    }

    // MARK: the coach

    /// Saves the coach's private key after checking that it matches the app's public key.
    func setAdminKey(_ text: String) -> Bool {
        guard let key = SubCode.privateKey(text) else { return false }
        SubKeychain.write(SubCode.encodeKey(key), for: K.admin)
        isAdmin = true
        scheduleReminders()
        refresh()
        return true
    }

    func removeAdminKey() {
        SubKeychain.write(nil, for: K.admin)
        isAdmin = false
        scheduleReminders()
        refresh()
    }

    /// A new code for the phone `device` (as the client reads it out), or nil when the number
    /// is not valid or this phone has no private key.
    func makeCode(device: String, days: Int) -> String? {
        if demo { return SubCode.demoCode }
        guard case .value(let k) = SubKeychain.read(K.admin), let key = SubCode.privateKey(k),
              let dev = SubCode.deviceBytes(device) else { return nil }
        return SubCode.make(key: key, device: dev, days: days)
    }

    // MARK: reminders

    private func scheduleReminders() {
        guard !demo else { return }
        let center = UNUserNotificationCenter.current()
        let ids = ["sub.soon", "sub.end"]
        center.removePendingNotificationRequests(withIdentifiers: ids)
        guard !isAdmin, let e = expiry else { return }
        let items: [(String, Date, String)] = [
            (ids[0], e.addingTimeInterval(-2 * 86_400),
             gw("يتبقّى يومان على انتهاء اشتراككِ في رشاقة. اطلبي كود التجديد من المدرب.",
                "يتبقّى يومان على انتهاء اشتراكك في رشاقة. اطلب كود التجديد من المدرب.")),
            (ids[1], e,
             gw("انتهى اشتراككِ في رشاقة. أدخلي كود التجديد لمتابعة استخدام التطبيق.",
                "انتهى اشتراكك في رشاقة. أدخل كود التجديد لمتابعة استخدام التطبيق.")),
        ]
        for (id, date, body) in items where date > Date() {
            let c = UNMutableNotificationContent()
            c.title = "الاشتراك"
            c.body = body
            c.sound = .default
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            let t = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            center.add(UNNotificationRequest(identifier: id, content: c, trigger: t))
        }
    }
}

// MARK: - Codes

/// The code format: "RSQ-" + base64url( payload | Ed25519 signature of payload ).
/// Payload (12 bytes): version 1, device (5 bytes), days (UInt16, big-endian), serial (4 random bytes).
enum SubCode {
    static let prefix = "RSQ-"
    static let keyPrefix = "RSQKEY-"
    static let demoCode = "RSQ-AQ2b4Vf3HwAeAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"

    struct Parsed {
        let device: [UInt8]
        let days: Int
        let serial: String
    }

    // Crockford base32, without the letters that look like digits.
    private static let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")

    static func newDeviceID() -> String {
        var b = [UInt8](repeating: 0, count: 5)
        if SecRandomCopyBytes(kSecRandomDefault, b.count, &b) != errSecSuccess {
            b = (0..<5).map { _ in UInt8.random(in: 0...255) }
        }
        return base32(b)
    }

    /// "ABCD-EFGH" for 5 bytes.
    static func base32(_ b: [UInt8]) -> String {
        var v: UInt64 = 0
        for x in b { v = (v << 8) | UInt64(x) }
        var chars: [Character] = []
        for i in (0..<8).reversed() {
            chars.append(alphabet[Int((v >> (UInt64(i) * 5)) & 31)])
        }
        let s = String(chars)
        return String(s.prefix(4)) + "-" + String(s.suffix(4))
    }

    /// The 5 bytes of a device number typed by hand ("abcd efgh", "ABCD-EFGH", O for 0…).
    static func deviceBytes(_ text: String) -> [UInt8]? {
        var v: UInt64 = 0
        var n = 0
        for ch in text.uppercased() {
            if ch == "-" || ch == " " { continue }
            var c = ch
            if c == "O" { c = "0" }
            if c == "I" || c == "L" { c = "1" }
            guard let i = alphabet.firstIndex(of: c) else { return nil }
            v = (v << 5) | UInt64(i)
            n += 1
        }
        guard n == 8 else { return nil }
        return (0..<5).map { UInt8((v >> (UInt64(4 - $0) * 8)) & 0xFF) }
    }

    /// The first code in a pasted text.
    static func find(in text: String) -> String? {
        guard let r = text.range(of: "RSQ-[A-Za-z0-9_-]{90,}", options: .regularExpression) else { return nil }
        return String(text[r])
    }

    static func verify(_ code: String) -> Parsed? {
        guard code.hasPrefix(prefix), let data = fromBase64URL(String(code.dropFirst(prefix.count))),
              data.count == 12 + 64,
              let keyData = Data(base64Encoded: Subscription.publicKey),
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData) else { return nil }
        let payload = data.prefix(12)
        let signature = data.suffix(64)
        guard key.isValidSignature(signature, for: payload) else { return nil }
        let p = [UInt8](payload)
        guard p[0] == 1 else { return nil }
        let days = Int(p[6]) << 8 | Int(p[7])
        guard (1...1000).contains(days) else { return nil }
        let serial = p[8..<12].map { String(format: "%02x", $0) }.joined()
        return Parsed(device: Array(p[1..<6]), days: days, serial: serial)
    }

    static func make(key: Curve25519.Signing.PrivateKey, device: [UInt8], days: Int) -> String? {
        var serial = [UInt8](repeating: 0, count: 4)
        if SecRandomCopyBytes(kSecRandomDefault, serial.count, &serial) != errSecSuccess {
            serial = (0..<4).map { _ in UInt8.random(in: 0...255) }
        }
        let d = UInt16(max(1, min(1000, days)))
        var payload: [UInt8] = [1]
        payload += device
        payload += [UInt8(d >> 8), UInt8(d & 0xFF)]
        payload += serial
        guard let sig = try? key.signature(for: Data(payload)) else { return nil }
        return prefix + toBase64URL(Data(payload) + sig)
    }

    /// The private key from the key file's text, only if it matches the app's public key.
    static func privateKey(_ text: String) -> Curve25519.Signing.PrivateKey? {
        guard let r = text.range(of: "RSQKEY-[A-Za-z0-9_-]{40,}", options: .regularExpression),
              let raw = fromBase64URL(String(text[r].dropFirst(keyPrefix.count))), raw.count == 32,
              let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw),
              key.publicKey.rawRepresentation.base64EncodedString() == Subscription.publicKey else { return nil }
        return key
    }

    static func encodeKey(_ key: Curve25519.Signing.PrivateKey) -> String {
        keyPrefix + toBase64URL(key.rawRepresentation)
    }

    static func toBase64URL(_ d: Data) -> String {
        d.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func fromBase64URL(_ s: String) -> Data? {
        var t = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while t.count % 4 != 0 { t += "=" }
        return Data(base64Encoded: t)
    }
}

// MARK: - Keychain with a clear "missing" answer

/// Like `Keychain`, but tells "not saved" apart from "could not read now", so a failed read
/// never starts a new trial or replaces the device number.
enum SubKeychain {
    enum Read {
        case value(String)
        case missing
        case failed
    }

    private static let service = "com.rashaqa.app.subscription"

    static func read(_ key: String) -> Read {
        var query = base(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &out)
        if status == errSecItemNotFound { return .missing }
        guard status == errSecSuccess, let data = out as? Data, let s = String(data: data, encoding: .utf8) else { return .failed }
        return .value(s)
    }

    /// Saves the value, or deletes the key when it is nil.
    static func write(_ value: String?, for key: String) {
        SecItemDelete(base(key) as CFDictionary)
        guard let value, let data = value.data(using: .utf8) else { return }
        var item = base(key)
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(item as CFDictionary, nil)
    }

    private static func base(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: key]
    }
}
