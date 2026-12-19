import CoreMotion
import UIKit

/// «مشية جديدة»: counts one walk exactly, from the moment she starts it, with its own
/// CMPedometer (the shared StepCounter keeps its own live count of the whole day; one
/// CMPedometer never runs two live counts at once).
/// The start time is kept in UserDefaults, so closing the app does not lose the walk: on return,
/// startUpdates(from: start) gives the whole count since the start again. Live updates run while
/// a view shows the walk and the app is in front, and also in the background while the coach,
/// the step rhythm or the route keep the app awake; the count stays exact either way.
/// «إيقاف مؤقت»: a rest. The steps so far are banked, the clock stops, and steps taken while
/// resting are not counted; «متابعة» counts on from that moment (a new segment).
final class WalkTracker: ObservableObject {
    static let shared = WalkTracker()
    static let startKey = "walkStart"
    static let segmentKey = "walkSegment"
    static let pausedAtKey = "walkPausedAt"
    static let pausedKey = "walkPausedSeconds"
    static let bankStepsKey = "walkBankSteps"
    static let bankMetresKey = "walkBankMetres"
    static let pausesKey = "walkPauses"
    static let bankUpKey = "walkBankUp"
    static let bankDownKey = "walkBankDown"

    /// When the running walk started; nil when no walk is running.
    @Published private(set) var start: Date? = nil
    /// Steps since the start (exact, from the motion chip).
    @Published private(set) var steps = 0
    /// Metres since the start, when the phone measures distance.
    @Published private(set) var metres: Double? = nil
    /// Floors climbed and gone down since the start.
    @Published private(set) var floorsUp = 0
    @Published private(set) var floorsDown = 0
    /// Steps a minute right now, from the phone; nil when it is not walking.
    @Published private(set) var cadence: Double? = nil
    /// The walk that just ended, shown as a summary until she starts another.
    @Published private(set) var finished: WalkRecord? = nil
    /// True while the final count is being read after she stopped.
    @Published private(set) var stopping = false
    /// Walks finished in demo mode: shown, never saved.
    @Published private(set) var demoWalks: [WalkRecord] = []
    /// When the current rest started; nil while walking.
    @Published private(set) var pausedAt: Date? = nil
    /// Seconds of the rests already over.
    @Published private(set) var pausedSeconds: TimeInterval = 0
    /// Rests taken in this walk.
    @Published private(set) var pauses = 0
    /// What she chose for this walk (kind, treadmill, goal, coach).
    @Published private(set) var plan = WalkPlan()
    /// Set once the walk's goal is reached.
    @Published var goalMet = false

    /// Start of the part being counted live (the walk's start, or the last «متابعة»).
    private var segmentStart: Date? = nil
    /// Steps, metres and floors of the parts before the current one.
    private var bankSteps = 0
    private var bankMetres: Double = 0
    private var bankUp = 0
    private var bankDown = 0

    private var pedometer: CMPedometer?
    private var live = false
    private var watchers = 0
    private var demo = false
    /// The running walk is a made-up one (demo mode); it is never saved.
    private var demoWalk = false
    /// Raised on every start and stop of the live count, so late answers are dropped.
    private var generation = 0
    private var stopToken = 0
    private var observers: [NSObjectProtocol] = []

    var isRunning: Bool { start != nil }
    var isPaused: Bool { pausedAt != nil }
    var isDemo: Bool { demo || demoWalk }

    /// The coach, the step rhythm and the route keep the app awake in the background, so the
    /// count goes on live there too.
    private var keepsAwake: Bool {
        isRunning && !isPaused && (plan.voice || plan.metronome || (plan.route && plan.mode == .free)
                                   || plan.mode == .intervals || plan.goal != nil)
    }

    /// The last plan, as the next walk's starting point.
    var lastPlan: WalkPlan { WalkPlan.load(WalkPlan.lastKey) ?? WalkPlan() }

    /// Walking time at `now`, rests left out.
    func activeSeconds(at now: Date) -> TimeInterval {
        guard let s = start else { return 0 }
        let until = pausedAt ?? now
        return max(0, until.timeIntervalSince(s) - pausedSeconds)
    }

    /// Length of the current rest.
    func restSeconds(at now: Date) -> TimeInterval {
        guard let p = pausedAt else { return 0 }
        return max(0, now.timeIntervalSince(p))
    }

    private init() {
        let saved = UserDefaults.standard.double(forKey: WalkTracker.startKey)
        if saved > 0 {
            let date = Date(timeIntervalSince1970: saved)
            let age = Date().timeIntervalSince(date)
            // CoreMotion keeps 7 days; a walk started longer ago cannot be counted any more
            if age >= 0 && age < 7 * 86400 {
                let d = UserDefaults.standard
                start = date
                let seg = d.double(forKey: WalkTracker.segmentKey)
                segmentStart = seg > 0 ? Date(timeIntervalSince1970: seg) : date
                let p = d.double(forKey: WalkTracker.pausedAtKey)
                pausedAt = p > 0 ? Date(timeIntervalSince1970: p) : nil
                pausedSeconds = max(0, d.double(forKey: WalkTracker.pausedKey))
                bankSteps = max(0, d.integer(forKey: WalkTracker.bankStepsKey))
                bankMetres = max(0, d.double(forKey: WalkTracker.bankMetresKey))
                bankUp = max(0, d.integer(forKey: WalkTracker.bankUpKey))
                bankDown = max(0, d.integer(forKey: WalkTracker.bankDownKey))
                pauses = max(0, d.integer(forKey: WalkTracker.pausesKey))
                plan = WalkPlan.load(WalkPlan.key) ?? WalkPlan()
                steps = bankSteps
                metres = bankMetres > 0 ? bankMetres : nil
                floorsUp = bankUp
                floorsDown = bankDown
            } else {
                WalkTracker.clearSaved()
            }
        }
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: UIApplication.didEnterBackgroundNotification,
                                        object: nil, queue: .main) { [weak self] _ in
            guard let self = self, !self.keepsAwake else { return }
            self.stopLive()
        })
        observers.append(nc.addObserver(forName: UIApplication.willEnterForegroundNotification,
                                        object: nil, queue: .main) { [weak self] _ in
            guard let self = self, self.watchers > 0 || self.keepsAwake else { return }
            self.startLive()
        })
        if isRunning && !isPaused {
            // the app was closed during a walk: the coach and the route carry on when it opens
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                WalkCoach.shared.walkResumed(self)
                WalkRouteRecorder.shared.resume(plan: self.plan)
                if self.keepsAwake { self.startLive() }
            }
        }
    }

    /// True when the phone can count steps and she allowed Motion & Fitness (or has not answered yet).
    static var canCount: Bool {
        guard StepCounter.hasUsageText, CMPedometer.isStepCountingAvailable() else { return false }
        let auth = CMPedometer.authorizationStatus()
        return auth != .denied && auth != .restricted
    }

    /// A view showing the walk appeared.
    func begin(demo: Bool) {
        self.demo = demo
        watchers += 1
        if demo && isRunning && !demoWalk {
            // a real walk is never shown or counted in demo mode
            start = nil
            steps = 0
            metres = nil
        }
        startLive()
    }

    /// A view showing the walk went away; live updates stop when none is left.
    func end() {
        watchers = max(0, watchers - 1)
        if watchers == 0 && !keepsAwake { stopLive() }
    }

    /// Starts a walk with `plan` (or the last one).
    func startWalk(_ chosen: WalkPlan? = nil) {
        guard !isRunning, !stopping else { return }
        let p = chosen ?? lastPlan
        p.save(WalkPlan.lastKey)
        if demo {
            startDemo(plan: p)
            return
        }
        let now = Date()
        steps = 0
        metres = nil
        floorsUp = 0
        floorsDown = 0
        cadence = nil
        finished = nil
        goalMet = false
        resetPauses()
        plan = p
        start = now
        segmentStart = now
        persist()
        startLive()
        WalkRouteRecorder.shared.start(plan: p)
        WalkCoach.shared.walkStarted(self)
    }

    /// «إيقاف مؤقت»: stops the clock and banks the steps so far; steps while resting do not count.
    func pauseWalk() {
        guard start != nil, pausedAt == nil, !stopping else { return }
        let now = Date()
        let seg = segmentStart ?? start ?? now
        let base = bankSteps
        let baseMetres = bankMetres
        let baseUp = bankUp
        let baseDown = bankDown
        stopLive()
        pausedAt = now
        pauses += 1
        cadence = nil
        bankSteps = max(base, steps)
        bankMetres = max(baseMetres, metres ?? 0)
        bankUp = max(baseUp, floorsUp)
        bankDown = max(baseDown, floorsDown)
        persist()
        WalkCoach.shared.walkPaused(self)
        WalkRouteRecorder.shared.pause()
        guard !demo, !demoWalk, WalkTracker.canCount else { return }
        // the live count can trail by a few seconds: read the part once more
        let p = pedometer ?? CMPedometer()
        pedometer = p
        p.queryPedometerData(from: seg, to: now) { [weak self] data, _ in
            let n = data?.numberOfSteps.intValue
            let m = data?.distance?.doubleValue
            let up = data?.floorsAscended?.intValue
            let down = data?.floorsDescended?.intValue
            DispatchQueue.main.async {
                guard let self = self, self.pausedAt == now else { return }
                if let n = n { self.bankSteps = max(self.bankSteps, base + n) }
                if let m = m { self.bankMetres = max(self.bankMetres, baseMetres + m) }
                if let up = up { self.bankUp = max(self.bankUp, baseUp + up) }
                if let down = down { self.bankDown = max(self.bankDown, baseDown + down) }
                self.steps = self.bankSteps
                self.metres = self.bankMetres > 0 ? self.bankMetres : nil
                self.floorsUp = self.bankUp
                self.floorsDown = self.bankDown
                self.persist()
            }
        }
    }

    /// «متابعة»: the rest ends and counting goes on from now.
    func resumeWalk() {
        guard start != nil, let p = pausedAt, !stopping else { return }
        let now = Date()
        pausedSeconds += max(0, now.timeIntervalSince(p))
        pausedAt = nil
        segmentStart = now
        persist()
        startLive()
        WalkRouteRecorder.shared.resume(plan: plan)
        WalkCoach.shared.walkResumed(self)
    }

    private func resetPauses() {
        pausedAt = nil
        pausedSeconds = 0
        pauses = 0
        bankSteps = 0
        bankMetres = 0
        bankUp = 0
        bankDown = 0
        segmentStart = nil
    }

    /// Keeps the running walk in UserDefaults, so closing the app loses nothing.
    private func persist() {
        guard !demo, !demoWalk, let s = start else { return }
        let d = UserDefaults.standard
        d.set(s.timeIntervalSince1970, forKey: WalkTracker.startKey)
        d.set((segmentStart ?? s).timeIntervalSince1970, forKey: WalkTracker.segmentKey)
        if let p = pausedAt {
            d.set(p.timeIntervalSince1970, forKey: WalkTracker.pausedAtKey)
        } else {
            d.removeObject(forKey: WalkTracker.pausedAtKey)
        }
        d.set(pausedSeconds, forKey: WalkTracker.pausedKey)
        d.set(bankSteps, forKey: WalkTracker.bankStepsKey)
        d.set(bankMetres, forKey: WalkTracker.bankMetresKey)
        d.set(bankUp, forKey: WalkTracker.bankUpKey)
        d.set(bankDown, forKey: WalkTracker.bankDownKey)
        d.set(pauses, forKey: WalkTracker.pausesKey)
        plan.save(WalkPlan.key)
    }

    private static func clearSaved() {
        let d = UserDefaults.standard
        for key in [startKey, segmentKey, pausedAtKey, pausedKey, bankStepsKey, bankMetresKey, pausesKey,
                    bankUpKey, bankDownKey] {
            d.removeObject(forKey: key)
        }
        WalkPlan.remove(WalkPlan.key)
    }

    /// The made-up walk, resting for a minute and a half after an earlier 2-minute rest.
    func startDemoPaused() {
        startDemo()
        let now = Date()
        start = now.addingTimeInterval(-27 * 60)
        pausedSeconds = 2 * 60
        pausedAt = now.addingTimeInterval(-95)
        pauses = 2
        bankSteps = steps
        bankMetres = metres ?? 0
    }

    /// A made-up walk for the screenshots: 23 minutes, 2,940 steps, 2.1 km. Never saved.
    func startDemo(plan chosen: WalkPlan? = nil) {
        stopLive()
        demoWalk = true
        finished = nil
        goalMet = false
        resetPauses()
        plan = chosen ?? WalkPlan()
        start = Date().addingTimeInterval(-23 * 60)
        steps = 2940
        metres = 2100
        floorsUp = plan.mode == .stairs ? 18 : 0
        floorsDown = plan.mode == .stairs ? 17 : 0
        cadence = 124
    }

    /// Ends the walk. The final count is read once more from the motion chip (the live count can
    /// trail by a few seconds); `save` gets the finished walk on the main thread.
    func stopWalk(save: @escaping (WalkRecord) -> Void) {
        guard let walkStart = start, !stopping else { return }
        // ended during a rest: the walk ended when the rest began
        let restingSince = pausedAt
        let end = restingSince ?? Date()
        let liveSteps = steps
        let liveMetres = metres
        let liveUp = floorsUp
        let liveDown = floorsDown
        let rest: TimeInterval? = pausedSeconds > 0 ? pausedSeconds : nil
        let seg = segmentStart ?? walkStart
        let base = bankSteps
        let baseMetres = bankMetres
        let baseUp = bankUp
        let baseDown = bankDown
        let chosen = plan
        let met = goalMet
        stopLive()
        WalkCoach.shared.walkStopped(self)
        let route = WalkRouteRecorder.shared.stop()

        func record(_ n: Int, _ m: Double?, _ up: Int, _ down: Int) -> WalkRecord {
            var r = WalkRecord(start: walkStart, end: end, steps: n, metres: m, paused: rest)
            r.plan = chosen
            r.floorsUp = up > 0 ? up : nil
            r.floorsDown = down > 0 ? down : nil
            r.goalMet = chosen.goal != nil ? met : nil
            r.route = route.count >= 2 ? route : nil
            return r
        }

        if demoWalk || demo {
            let r = record(liveSteps, liveMetres, liveUp, liveDown)
            demoWalks.insert(r, at: 0)
            finish(r, save: nil)
            return
        }
        WalkTracker.clearSaved()
        guard WalkTracker.canCount, restingSince == nil else {
            finish(record(liveSteps, liveMetres, liveUp, liveDown), save: save)
            return
        }
        stopping = true
        stopToken += 1
        let token = stopToken
        let p = pedometer ?? CMPedometer()
        pedometer = p
        p.queryPedometerData(from: seg, to: end) { [weak self] data, _ in
            let n = data?.numberOfSteps.intValue
            let m = data?.distance?.doubleValue
            let up = data?.floorsAscended?.intValue
            let down = data?.floorsDescended?.intValue
            DispatchQueue.main.async {
                guard let self = self, self.stopping, token == self.stopToken else { return }
                let finalSteps = max(liveSteps, base + (n ?? 0))
                let finalMetres = WalkTracker.larger(liveMetres, m.map { baseMetres + $0 })
                let finalUp = max(liveUp, baseUp + (up ?? 0))
                let finalDown = max(liveDown, baseDown + (down ?? 0))
                self.finish(record(finalSteps, finalMetres, finalUp, finalDown), save: save)
            }
        }
        // never wait for ever: keep the live numbers if the reading does not answer
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self = self, self.stopping, token == self.stopToken else { return }
            self.finish(record(liveSteps, liveMetres, liveUp, liveDown), save: save)
        }
    }

    /// Her rating of the walk she just ended (1 easy, 2 just right, 3 hard).
    func rateFinished(_ rating: Int, store: Store) {
        guard var r = finished else { return }
        r.rating = rating
        finished = r
        if let i = demoWalks.firstIndex(where: { $0.id == r.id }) {
            demoWalks[i] = r
            return
        }
        ActivityRecorder.updateWalk(r, store: store)
    }

    private func finish(_ record: WalkRecord, save: ((WalkRecord) -> Void)?) {
        stopping = false
        stopToken += 1
        demoWalk = false
        start = nil
        steps = 0
        metres = nil
        floorsUp = 0
        floorsDown = 0
        cadence = nil
        resetPauses()
        // a walk with no step (started by mistake) is not kept
        guard record.steps > 0 else {
            finished = nil
            return
        }
        finished = record
        save?(record)
    }

    private static func larger(_ a: Double?, _ b: Double?) -> Double? {
        let value = max(a ?? 0, b ?? 0)
        return value > 0 ? value : nil
    }

    private func startLive() {
        guard !demo, !demoWalk, !live, watchers > 0 || keepsAwake, pausedAt == nil,
              let walkStart = segmentStart ?? start, WalkTracker.canCount else { return }
        let p = pedometer ?? CMPedometer()
        pedometer = p
        generation += 1
        let gen = generation
        // the count of this part so far at once (after a relaunch), then the live count
        p.queryPedometerData(from: walkStart, to: Date()) { [weak self] data, _ in
            let reading = WalkTracker.Reading(data)
            DispatchQueue.main.async {
                self?.received(reading, generation: gen)
            }
        }
        p.startUpdates(from: walkStart) { [weak self] data, _ in
            // cumulative since the start of this part
            let reading = WalkTracker.Reading(data)
            DispatchQueue.main.async {
                self?.received(reading, generation: gen)
            }
        }
        live = true
    }

    private func stopLive() {
        if live { pedometer?.stopUpdates() }
        live = false
        generation += 1
    }

    private struct Reading {
        let steps: Int?
        let metres: Double?
        let up: Int?
        let down: Int?
        let cadence: Double?

        init(_ data: CMPedometerData?) {
            steps = data?.numberOfSteps.intValue
            metres = data?.distance?.doubleValue
            up = data?.floorsAscended?.intValue
            down = data?.floorsDescended?.intValue
            cadence = data?.currentCadence.map { $0.doubleValue * 60 }
        }
    }

    private func received(_ r: Reading, generation gen: Int) {
        guard gen == generation, start != nil, pausedAt == nil, let n = r.steps else { return }
        // the count only goes up; earlier parts are banked
        steps = max(steps, bankSteps + n)
        if let m = r.metres { metres = max(metres ?? 0, bankMetres + m) }
        if let up = r.up { floorsUp = max(floorsUp, bankUp + up) }
        if let down = r.down { floorsDown = max(floorsDown, bankDown + down) }
        if let c = r.cadence, c > 0, c < 260 { cadence = c }
        WalkCoach.shared.tick(self)
    }
}
