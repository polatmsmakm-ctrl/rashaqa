import Combine
import UIKit

/// A backup on the server waiting for her answer: restore it, or keep this device's data.
struct CloudRestoreOffer: Identifiable {
    enum Kind {
        /// Just signed in and both the device and the account have data.
        case afterSignIn
        /// She asked to restore from «حسابي».
        case manual
    }

    let id = UUID()
    let kind: Kind
    let backup: CloudBackup
}

/// Her account and the automatic cloud backup of everything the app keeps (AppData).
///
/// - Signed in: every change is uploaded 8 seconds after the last edit, and again when the
///   app goes to the background.
/// - Data with no profile (still in onboarding, or just reset) is never uploaded, so an
///   empty device can never write over a real backup.
/// - After a sign-in (or a reinstall that kept the sign-in in the Keychain) nothing is
///   uploaded until the server copy was checked ("hold"): an empty device takes the backup,
///   a device with data asks her which one to keep.
@MainActor
final class CloudSync: ObservableObject {
    static let shared = CloudSync()

    enum Status: Equatable {
        case idle
        case syncing(String)
        case done(String)
        case error(String)

        var busyText: String? {
            if case .syncing(let s) = self { return s }
            return nil
        }

        var doneText: String? {
            if case .done(let s) = self { return s }
            return nil
        }

        var errorText: String? {
            if case .error(let s) = self { return s }
            return nil
        }

        var isBusy: Bool { busyText != nil }
    }

    /// What a sign-in or sign-up did with the data.
    enum Outcome: Equatable {
        /// The backup replaced this device's (empty) data.
        case restored
        /// This device's data was uploaded.
        case backedUp
        /// Both have data: `offer` is waiting for her answer.
        case needsChoice
        /// No backup, and nothing on this device to upload yet.
        case nothingYet
        /// Signed in, but the backup could not be checked or written (the text says why).
        case failed(String)
    }

    enum Sheet: String, Identifiable {
        case signIn, signUp, server
        var id: String { rawValue }
    }

    // MARK: published state

    /// The signed-in email, nil when signed out.
    @Published private(set) var email: String? = nil
    /// When the last backup was written or read.
    @Published private(set) var lastSync: Date? = nil
    @Published private(set) var status: Status = .idle
    /// True in the screenshot demo: looks signed in, never touches the network.
    @Published private(set) var demoLook = false

    /// A backup waiting for her answer.
    @Published private(set) var offer: CloudRestoreOffer? = nil
    /// Where the offer is asked: over the account sheet, or on the page under it.
    @Published var offerInSheet = false
    @Published var offerOnPage = false

    /// Sheets and confirmations, shown by `CloudPresenter`.
    @Published var sheet: Sheet? = nil
    @Published var confirmSignOut = false
    @Published var confirmDelete = false

    var isSignedIn: Bool { email != nil }

    /// The account can be used: the server is configured (or this is the screenshot demo).
    var isAvailable: Bool { demoLook || CloudConfig.isConfigured }

    // MARK: private state

    private enum Key {
        static let lastSync = "cloud.lastSync"
        static let hold = "cloud.hold"
        static let installed = "cloud.installed"
    }

    private weak var store: Store?
    private var bag = Set<AnyCancellable>()
    private var uploading = false
    private var uploadAgain = false
    private var reconciling = false
    /// Hash of the JSON last uploaded or restored, to skip uploads with no change.
    private var lastHash: Int? = nil
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid

    private var session: CloudSession { CloudSession.shared }

    /// Set after a sign-in until the server copy has been checked. Kept across launches.
    private var hold: Bool {
        get { UserDefaults.standard.bool(forKey: Key.hold) }
        set { UserDefaults.standard.set(newValue, forKey: Key.hold) }
    }

    private init() {
        if CloudSession.shared.isSignedIn {
            email = CloudSession.shared.email ?? ""
        }
        let t = UserDefaults.standard.double(forKey: Key.lastSync)
        lastSync = t > 0 ? Date(timeIntervalSince1970: t) : nil
    }

    // MARK: attaching to the store

    /// Starts the automatic backup for this store. Safe to call more than once.
    func attach(_ store: Store) {
        if self.store === store { return }
        self.store = store
        bag.removeAll()

        if store.demo {
            if Screens.name == "account" {
                demoLook = true
                email = "sara@example.com"
                lastSync = Date().addingTimeInterval(-5 * 60)
                status = .idle
            }
            return
        }

        // The Keychain outlives the app: after a reinstall she can still be signed in while the
        // device is empty. Check the server before writing anything to it.
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: Key.installed) {
            defaults.set(true, forKey: Key.installed)
            if session.isSignedIn { hold = true }
        }

        store.$d
            .dropFirst()
            .debounce(for: .seconds(8), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                guard let me = self else { return }
                Task { @MainActor in me.dataChanged() }
            }
            .store(in: &bag)

        NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)
            .sink { [weak self] _ in
                guard let me = self else { return }
                Task { @MainActor in me.enteredBackground() }
            }
            .store(in: &bag)

        if isSignedIn && hold && CloudConfig.isConfigured {
            Task { _ = await self.reconcile() }
        }
    }

    // MARK: account

    func signUp(email: String, password: String) async throws -> Outcome {
        try checkUsable()
        let s = try await FirebaseAuth.signUp(email: email, password: password)
        begin(s, typedEmail: email)
        // A new account has no backup to protect.
        hold = false
        guard store?.d.profile != nil else { return .nothingYet }
        if await upload(force: true) { return .backedUp }
        return .failed(status.errorText ?? CloudError.badReply.message)
    }

    func signIn(email: String, password: String) async throws -> Outcome {
        try checkUsable()
        let s = try await FirebaseAuth.signIn(email: email, password: password)
        begin(s, typedEmail: email)
        hold = true
        return await reconcile(interactive: true)
    }

    /// Signs out on this device. The data on the device stays.
    func signOut() {
        session.clear()
        email = nil
        hold = false
        offer = nil
        offerInSheet = false
        offerOnPage = false
        lastHash = nil
        setLastSync(nil)
        status = .idle
        demoLook = false
    }

    /// Uploads any change not yet saved, then signs out.
    func finishAndSignOut() {
        Task {
            if self.canAutoUpload { _ = await self.upload(force: false) }
            self.signOut()
        }
    }

    func resetPassword(email: String) async throws {
        try checkUsable()
        try await FirebaseAuth.sendPasswordReset(email: email)
    }

    /// Deletes the backup document, then the account. Asks for the password again so the
    /// server accepts the deletion however long ago she signed in.
    func deleteAccount(password: String) async throws {
        try checkUsable()
        guard isSignedIn, let mail = session.email ?? email, !mail.isEmpty else { throw CloudError.signedOut }
        let s = try await FirebaseAuth.signIn(email: mail, password: password)
        try await CloudStore.delete(idToken: s.idToken, uid: s.uid)
        try await FirebaseAuth.deleteAccount(idToken: s.idToken)
        signOut()
    }

    // MARK: backup and restore

    /// Uploads now, even when nothing changed.
    func backupNow() async {
        guard let store, !store.demo, !demoLook, isSignedIn else { return }
        if hold {
            _ = await reconcile(interactive: true)
            return
        }
        guard store.d.profile != nil else {
            status = .error("لا توجد بيانات لحفظها بعد.")
            return
        }
        if await upload(force: true) {
            status = .done(gw("حُفظت نسخة من بياناتكِ.", "حُفظت نسخة من بياناتك."))
        }
    }

    /// Fetches the backup and asks her before replacing this device's data.
    func restore() async {
        guard let store, !store.demo, !demoLook, isSignedIn else { return }
        status = .syncing("جارٍ تحميل النسخة…")
        do {
            let found = try await authorized { token, uid in
                try await CloudStore.download(idToken: token, uid: uid)
            }
            guard let backup = found else {
                status = .done(gw("لا توجد نسخة محفوظة في حسابكِ بعد.", "لا توجد نسخة محفوظة في حسابك بعد."))
                return
            }
            status = .idle
            present(CloudRestoreOffer(kind: .manual, backup: backup), interactive: true)
        } catch {
            fail(error)
        }
    }

    /// Her answer «استرجاع»: the backup replaces this device's data.
    func acceptOffer() {
        guard let o = offer else { return }
        clearOffer()
        apply(o.backup)
        hold = false
        status = .done(gw("استُعيدت بياناتكِ من حسابكِ.", "استُعيدت بياناتك من حسابك."))
        sheet = nil
    }

    /// Her answer «إبقاء بيانات الجهاز» (after a sign-in: upload them over the backup), or «إلغاء».
    func declineOffer() {
        guard let o = offer else { return }
        clearOffer()
        sheet = nil
        if o.kind == .afterSignIn {
            hold = false
            Task { _ = await self.upload(force: true) }
        }
    }

    // MARK: actions for buttons (no await needed)

    func startBackup() {
        Task { await self.backupNow() }
    }

    func startRestore() {
        Task { await self.restore() }
    }

    func startDelete(password: String) {
        status = .syncing("جارٍ حذف الحساب…")
        Task {
            do {
                try await self.deleteAccount(password: password)
                self.status = .done(gw("حُذف حسابكِ ونسختكِ المحفوظة. بياناتكِ باقية على هذا الجهاز.", "حُذف حسابك ونسختك المحفوظة. بياناتك باقية على هذا الجهاز."))
            } catch {
                self.fail(error)
            }
        }
    }

    /// «عندي حساب — رجّعي بياناتي» on the first onboarding page.
    func restoreFromOnboarding() {
        guard isAvailable, !demoLook else { return }
        guard isSignedIn else {
            sheet = .signIn
            return
        }
        Task {
            let outcome = await self.reconcile(interactive: true)
            if outcome == .nothingYet {
                self.status = .done(gw("لا توجد نسخة محفوظة في حسابكِ بعد. أكملي التسجيل وسيُحفظ تقدّمكِ تلقائيًا.", "لا توجد نسخة محفوظة في حسابك بعد. أكمل التسجيل وسيُحفظ تقدّمك تلقائيًا."))
            }
        }
    }

    /// The server settings changed: a session from another project is no use any more.
    func configChanged() {
        if isSignedIn && !demoLook {
            signOut()
            status = .done(gw("تغيّرت إعدادات الخادم. سجّلي الدخول مرة أخرى.", "تغيّرت إعدادات الخادم. سجّل الدخول مرة أخرى."))
        } else {
            status = .idle
        }
    }

    // MARK: private

    private func checkUsable() throws {
        if demoLook || store?.demo == true { throw CloudError.demo }
        guard CloudConfig.isConfigured else { throw CloudError.notConfigured }
    }

    private func begin(_ s: FirebaseAuth.Session, typedEmail: String) {
        session.start(s)
        email = s.email ?? typedEmail
        lastHash = nil
        setLastSync(nil)
        clearOffer()
        status = .idle
    }

    private var canAutoUpload: Bool {
        guard let store, !store.demo, !demoLook, isSignedIn, CloudConfig.isConfigured else { return false }
        return !hold && offer == nil && store.d.profile != nil
    }

    private var deviceName: String {
        let d = UIDevice.current
        return d.model + " · iOS " + d.systemVersion
    }

    private func setLastSync(_ date: Date?) {
        lastSync = date
        if let date {
            UserDefaults.standard.set(date.timeIntervalSince1970, forKey: Key.lastSync)
        } else {
            UserDefaults.standard.removeObject(forKey: Key.lastSync)
        }
    }

    private func clearOffer() {
        offer = nil
        offerInSheet = false
        offerOnPage = false
    }

    /// Asks over the account sheet when it is open, otherwise on the page she is looking at.
    /// A check that ran by itself (at launch) only leaves the offer for the row in «حسابي».
    private func present(_ o: CloudRestoreOffer, interactive: Bool) {
        offer = o
        if sheet != nil {
            offerInSheet = true
        } else if interactive {
            offerOnPage = true
        }
    }

    private func fail(_ error: Error) {
        status = .error(CloudError.text(error))
        // A refresh token that stopped working signs her out.
        if !session.isSignedIn && !demoLook {
            email = nil
            hold = false
        }
    }

    /// Runs `work` with a valid ID token and her uid; on 401 refreshes the token once and retries.
    private func authorized<T>(_ work: (String, String) async throws -> T) async throws -> T {
        guard let uid = session.uid else { throw CloudError.signedOut }
        let token = try await session.token()
        do {
            return try await work(token, uid)
        } catch let e as CloudError where e.code == "UNAUTHENTICATED" {
            let fresh = try await session.token(forceRefresh: true)
            return try await work(fresh, uid)
        }
    }

    /// Writes the backup. Skips data with no profile, and unchanged data unless `force`.
    @discardableResult
    private func upload(force: Bool) async -> Bool {
        guard let store, !store.demo, !demoLook, isSignedIn else { return false }
        guard store.d.profile != nil else { return false }
        let json: Data
        do {
            json = try CloudStore.encode(store.d)
        } catch {
            status = .error(CloudError.text(error))
            return false
        }
        let hash = json.hashValue
        if !force && hash == lastHash { return true }
        status = .syncing("جارٍ حفظ نسخة…")
        let device = deviceName
        do {
            let when = try await authorized { token, uid in
                try await CloudStore.upload(json: json, idToken: token, uid: uid, device: device)
            }
            lastHash = hash
            setLastSync(when)
            status = .idle
            return true
        } catch {
            fail(error)
            return false
        }
    }

    /// Checks the server copy after a sign-in and settles which data wins.
    @discardableResult
    private func reconcile(interactive: Bool = false) async -> Outcome {
        // Another check is on its way (the one started at launch): wait for it, then check again.
        while reconciling {
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        guard let store, !store.demo, !demoLook, isSignedIn else { return .failed(CloudError.signedOut.message) }
        reconciling = true
        defer { reconciling = false }
        status = .syncing(gw("جارٍ التحقق من حسابكِ…", "جارٍ التحقق من حسابك…"))
        let found: CloudBackup?
        do {
            found = try await authorized { token, uid in
                try await CloudStore.download(idToken: token, uid: uid)
            }
        } catch {
            fail(error)
            return .failed(CloudError.text(error))
        }
        if let backup = found {
            if store.d.profile == nil {
                apply(backup)
                hold = false
                status = .done(gw("استُعيدت بياناتكِ من حسابكِ.", "استُعيدت بياناتك من حسابك."))
                sheet = nil
                return .restored
            }
            // Same data on both sides: nothing to ask.
            if let mine = try? CloudStore.encode(store.d), let theirs = try? CloudStore.encode(backup.data), mine == theirs {
                hold = false
                lastHash = mine.hashValue
                setLastSync(backup.updated ?? Date())
                status = .idle
                return .backedUp
            }
            status = .idle
            present(CloudRestoreOffer(kind: .afterSignIn, backup: backup), interactive: interactive)
            return .needsChoice
        }
        hold = false
        guard store.d.profile != nil else {
            status = .idle
            return .nothingYet
        }
        if await upload(force: true) { return .backedUp }
        return .failed(status.errorText ?? CloudError.badReply.message)
    }

    /// Puts the backup on this device.
    private func apply(_ backup: CloudBackup) {
        guard let store else { return }
        store.d = backup.data
        store.saveNow()
        lastHash = (try? CloudStore.encode(store.d))?.hashValue
        setLastSync(backup.updated ?? Date())
    }

    /// The data changed and stayed unchanged for 8 seconds.
    private func dataChanged() {
        guard let store, !store.demo, !demoLook, isSignedIn, CloudConfig.isConfigured else { return }
        if hold {
            // The server copy was never checked (offline at sign-in): check before writing.
            if offer == nil && !reconciling && store.d.profile != nil {
                Task { _ = await self.reconcile() }
            }
            return
        }
        requestUpload()
    }

    private func enteredBackground() {
        guard canAutoUpload else { return }
        beginBackgroundTask()
        requestUpload()
    }

    /// One upload at a time; a change made meanwhile is uploaded right after.
    private func requestUpload() {
        guard canAutoUpload else {
            endBackgroundTask()
            return
        }
        if uploading {
            uploadAgain = true
            return
        }
        uploading = true
        Task {
            repeat {
                self.uploadAgain = false
                _ = await self.upload(force: false)
            } while self.uploadAgain && self.canAutoUpload
            self.uploading = false
            self.endBackgroundTask()
        }
    }

    private func beginBackgroundTask() {
        guard backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "rashaqa-backup") { [weak self] in
            self?.endBackgroundTask()
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }
}
