import SwiftUI
import UIKit
import LocalAuthentication

/// «قفل التطبيق»: Face ID, Touch ID or the phone's passcode (LocalAuthentication,
/// `.deviceOwnerAuthentication`). When it is on, the app locks when it goes to the background,
/// and its content is covered while it is not in front (so the app switcher shows the cover).
///
/// The lock screen lives in its own window above everything (sheets included). The setting is
/// kept in UserDefaults on this phone only, so a restored backup never locks another phone.
/// Never locks in demo mode; the `-screen lock` screenshot shows the lock screen as a preview.
final class AppLock: ObservableObject {
    static let shared = AppLock()
    static let enabledKey = "appLock.enabled"

    @Published private(set) var enabled: Bool
    @Published private(set) var locked = false
    /// The privacy cover while the app is not in front.
    @Published private(set) var covered = false
    /// The demo screenshot of the lock screen.
    @Published private(set) var preview = false
    @Published private(set) var authenticating = false
    /// Why the last unlock did not work, shown under the button.
    @Published var message: String? = nil

    private var demo = false
    private var started = false
    private var autoPrompted = false
    private var window: UIWindow?

    private init() {
        enabled = UserDefaults.standard.bool(forKey: AppLock.enabledKey)
    }

    // MARK: the app's life

    /// Called once when the root view appears.
    func start(demo: Bool) {
        guard !started else { return }
        started = true
        self.demo = demo
        if demo {
            enabled = false
            if Screens.take("lock") { preview = true }
        } else if enabled {
            locked = true
        }
        refresh()
        if locked { promptSoon() }
    }

    /// The scene phase changed.
    func phase(_ p: ScenePhase) {
        guard !demo, enabled else { return }
        switch p {
        case .background:
            locked = true
            covered = true
            autoPrompted = false
        case .inactive:
            covered = true
        case .active:
            covered = false
            if locked { promptSoon() }
        @unknown default:
            break
        }
        refresh()
    }

    // MARK: unlocking

    /// What unlocks the phone: "Face ID", "Touch ID" or the passcode.
    var methodName: String {
        let ctx = LAContext()
        var error: NSError?
        _ = ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        if ctx.biometryType == .faceID { return "Face ID" }
        if ctx.biometryType == .touchID { return "Touch ID" }
        return "رمز الدخول"
    }

    static var reason: String { gw("لفتح رشاقة وحماية بياناتكِ", "لفتح رشاقة وحماية بياناتك") }

    func unlock() {
        if demo || !enabled {
            preview = false
            locked = false
            refresh()
            return
        }
        guard !authenticating else { return }
        let ctx = LAContext()
        ctx.localizedCancelTitle = "إلغاء"
        var error: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // No passcode on the phone any more: the lock cannot work, so it turns itself off.
            setStored(false)
            locked = false
            covered = false
            message = nil
            refresh()
            return
        }
        authenticating = true
        message = nil
        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: AppLock.reason) { ok, err in
            DispatchQueue.main.async {
                self.authenticating = false
                if ok {
                    self.locked = false
                    self.covered = false
                    self.message = nil
                } else {
                    let code = (err as? LAError)?.code
                    if code != .userCancel && code != .systemCancel && code != .appCancel {
                        self.message = gw("لم يتم التحقق. حاولي مرة أخرى.", "لم يتم التحقق. حاول مرة أخرى.")
                    }
                }
                self.refresh()
            }
        }
    }

    /// Asks once each time the app comes back, a moment after it is in front.
    private func promptSoon() {
        guard !autoPrompted else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            guard self.locked, !self.authenticating, !self.autoPrompted,
                  UIApplication.shared.applicationState == .active else { return }
            self.autoPrompted = true
            self.unlock()
        }
    }

    // MARK: the setting

    /// Turns the lock on (after checking that this phone can unlock it) or off.
    /// `done` gets an explanation when it could not be turned on.
    func setEnabled(_ on: Bool, done: @escaping (String?) -> Void) {
        if demo {
            enabled = on
            done(nil)
            return
        }
        guard on else {
            setStored(false)
            done(nil)
            return
        }
        let ctx = LAContext()
        ctx.localizedCancelTitle = "إلغاء"
        var error: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            done(gw("ضعي رمز دخول للهاتف أولًا من الإعدادات ← Face ID ورمز الدخول، ثم فعّلي القفل.",
                    "ضع رمز دخول للهاتف أولًا من الإعدادات ← Face ID ورمز الدخول، ثم فعّل القفل."))
            return
        }
        authenticating = true
        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: AppLock.reason) { ok, _ in
            DispatchQueue.main.async {
                self.authenticating = false
                if ok { self.setStored(true) }
                done(nil)
            }
        }
    }

    private func setStored(_ on: Bool) {
        enabled = on
        UserDefaults.standard.set(on, forKey: AppLock.enabledKey)
    }

    // MARK: the window

    private func refresh() {
        if locked || covered || preview {
            showWindow()
        } else {
            window?.isHidden = true
        }
    }

    private func showWindow() {
        if window == nil {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else { return }
            let w = UIWindow(windowScene: scene)
            w.windowLevel = UIWindow.Level.alert + 1
            let root = AnyView(AppLockScreen(lock: self)
                .environment(\.layoutDirection, .rightToLeft)
                .tint(Theme.primary))
            let host = UIHostingController(rootView: root)
            host.view.backgroundColor = UIColor.systemBackground
            w.rootViewController = host
            window = w
        }
        window?.isHidden = false
    }
}

// MARK: - The lock screen

struct AppLockScreen: View {
    @ObservedObject var lock: AppLock

    var body: some View {
        ZStack {
            Theme.hero.ignoresSafeArea()
            VStack(spacing: 18) {
                Spacer()
                Image(systemName: lock.locked || lock.preview ? "lock.fill" : "sparkles")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: 84, height: 84)
                    .background(Color.white.opacity(0.18), in: Circle())
                Text("رشاقة")
                    .font(.largeTitle.bold())
                    .foregroundStyle(Color.white)
                if lock.locked || lock.preview {
                    Text(gw("التطبيق مقفل لحماية بياناتكِ", "التطبيق مقفل لحماية بياناتك"))
                        .font(.subheadline)
                        .foregroundStyle(Color.white.opacity(0.85))
                }
                Spacer()
                if lock.locked || lock.preview {
                    unlockButton
                }
            }
            .padding(24)
        }
    }

    private var unlockButton: some View {
        VStack(spacing: 10) {
            Button { lock.unlock() } label: {
                Label("فتح بـ " + lock.methodName, systemImage: icon)
                    .font(.headline)
                    .foregroundStyle(Theme.primary)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(lock.authenticating)
            if let m = lock.message {
                Text(m)
                    .font(.footnote)
                    .foregroundStyle(Color.white)
            }
        }
        .padding(.bottom, 20)
    }

    private var icon: String {
        switch lock.methodName {
        case "Face ID": return "faceid"
        case "Touch ID": return "touchid"
        default: return "lock.open.fill"
        }
    }
}

// MARK: - Profile section

/// «الخصوصية» for the profile list: the app lock switch.
struct AppLockSection: View {
    @ObservedObject private var lock = AppLock.shared
    @State private var problem: String? = nil

    var body: some View {
        Section {
            Toggle(isOn: binding) {
                Label("قفل التطبيق بـ " + lock.methodName, systemImage: "lock.shield.fill")
            }
            .id("lock")
            .disabled(lock.authenticating)
            if let p = problem {
                Text(p)
                    .font(.footnote)
                    .foregroundStyle(Theme.carbs)
            }
        } header: {
            Text("الخصوصية")
        } footer: {
            Text(gw("يُقفل التطبيق كلما خرجتِ منه، ويُخفى محتواه في قائمة التطبيقات المفتوحة. يُفتح بـ Face ID أو Touch ID أو رمز الهاتف. الإعداد خاص بهذا الهاتف.",
                    "يُقفل التطبيق كلما خرجت منه، ويُخفى محتواه في قائمة التطبيقات المفتوحة. يُفتح بـ Face ID أو Touch ID أو رمز الهاتف. الإعداد خاص بهذا الهاتف."))
        }
    }

    private var binding: Binding<Bool> {
        Binding(
            get: { lock.enabled },
            set: { on in
                problem = nil
                lock.setEnabled(on) { msg in problem = msg }
            }
        )
    }
}
