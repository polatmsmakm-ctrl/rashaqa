import CoreMotion
import UIKit

/// «مشية جديدة»: counts one walk exactly, from the moment she starts it, with its own
/// CMPedometer (the shared StepCounter keeps its own live count of the whole day; one
/// CMPedometer never runs two live counts at once).
/// The start time is kept in UserDefaults, so closing the app does not lose the walk: on return,
/// startUpdates(from: start) gives the whole count since the start again. Live updates run only
/// while a view shows the walk and the app is in front; the count stays exact either way.
final class WalkTracker: ObservableObject {
    static let shared = WalkTracker()
    static let startKey = "walkStart"

    /// When the running walk started; nil when no walk is running.
    @Published private(set) var start: Date? = nil
    /// Steps since the start (exact, from the motion chip).
    @Published private(set) var steps = 0
    /// Metres since the start, when the phone measures distance.
    @Published private(set) var metres: Double? = nil
    /// The walk that just ended, shown as a summary until she starts another.
    @Published private(set) var finished: WalkRecord? = nil
    /// True while the final count is being read after she stopped.
    @Published private(set) var stopping = false
    /// Walks finished in demo mode: shown, never saved.
    @Published private(set) var demoWalks: [WalkRecord] = []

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

    private init() {
        let saved = UserDefaults.standard.double(forKey: WalkTracker.startKey)
        if saved > 0 {
            let date = Date(timeIntervalSince1970: saved)
            let age = Date().timeIntervalSince(date)
            // CoreMotion keeps 7 days; a walk started longer ago cannot be counted any more
            if age >= 0 && age < 7 * 86400 {
                start = date
            } else {
                UserDefaults.standard.removeObject(forKey: WalkTracker.startKey)
            }
        }
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: UIApplication.didEnterBackgroundNotification,
                                        object: nil, queue: .main) { [weak self] _ in
            self?.stopLive()
        })
        observers.append(nc.addObserver(forName: UIApplication.willEnterForegroundNotification,
                                        object: nil, queue: .main) { [weak self] _ in
            guard let self = self, self.watchers > 0 else { return }
            self.startLive()
        })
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
        if watchers == 0 { stopLive() }
    }

    func startWalk() {
        guard !isRunning, !stopping else { return }
        if demo {
            startDemo()
            return
        }
        let now = Date()
        steps = 0
        metres = nil
        finished = nil
        start = now
        UserDefaults.standard.set(now.timeIntervalSince1970, forKey: WalkTracker.startKey)
        startLive()
    }

    /// A made-up walk for the screenshots: 23 minutes, 2,940 steps, 2.1 km. Never saved.
    func startDemo() {
        stopLive()
        demoWalk = true
        finished = nil
        start = Date().addingTimeInterval(-23 * 60)
        steps = 2940
        metres = 2100
    }

    /// Ends the walk. The final count is read once more from the motion chip (the live count can
    /// trail by a few seconds); `save` gets the finished walk on the main thread.
    func stopWalk(save: @escaping (WalkRecord) -> Void) {
        guard let walkStart = start, !stopping else { return }
        let end = Date()
        let liveSteps = steps
        let liveMetres = metres
        stopLive()
        if demoWalk || demo {
            let record = WalkRecord(start: walkStart, end: end, steps: liveSteps, metres: liveMetres)
            demoWalks.insert(record, at: 0)
            finish(record, save: nil)
            return
        }
        UserDefaults.standard.removeObject(forKey: WalkTracker.startKey)
        guard WalkTracker.canCount else {
            finish(WalkRecord(start: walkStart, end: end, steps: liveSteps, metres: liveMetres), save: save)
            return
        }
        stopping = true
        stopToken += 1
        let token = stopToken
        let p = pedometer ?? CMPedometer()
        pedometer = p
        p.queryPedometerData(from: walkStart, to: end) { [weak self] data, _ in
            let n = data?.numberOfSteps.intValue
            let m = data?.distance?.doubleValue
            DispatchQueue.main.async {
                guard let self = self, self.stopping, token == self.stopToken else { return }
                let finalSteps = max(liveSteps, n ?? 0)
                let finalMetres = WalkTracker.larger(liveMetres, m)
                self.finish(WalkRecord(start: walkStart, end: end, steps: finalSteps, metres: finalMetres),
                            save: save)
            }
        }
        // never wait for ever: keep the live numbers if the reading does not answer
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self = self, self.stopping, token == self.stopToken else { return }
            self.finish(WalkRecord(start: walkStart, end: end, steps: liveSteps, metres: liveMetres), save: save)
        }
    }

    private func finish(_ record: WalkRecord, save: ((WalkRecord) -> Void)?) {
        stopping = false
        stopToken += 1
        demoWalk = false
        start = nil
        steps = 0
        metres = nil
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
        guard !demo, !demoWalk, !live, watchers > 0, let walkStart = start, WalkTracker.canCount else { return }
        let p = pedometer ?? CMPedometer()
        pedometer = p
        generation += 1
        let gen = generation
        // the count so far at once (after a relaunch), then the live count
        p.queryPedometerData(from: walkStart, to: Date()) { [weak self] data, _ in
            let n = data?.numberOfSteps.intValue
            let m = data?.distance?.doubleValue
            DispatchQueue.main.async {
                self?.received(steps: n, metres: m, generation: gen)
            }
        }
        p.startUpdates(from: walkStart) { [weak self] data, _ in
            // cumulative since the start of the walk
            let n = data?.numberOfSteps.intValue
            let m = data?.distance?.doubleValue
            DispatchQueue.main.async {
                self?.received(steps: n, metres: m, generation: gen)
            }
        }
        live = true
    }

    private func stopLive() {
        if live { pedometer?.stopUpdates() }
        live = false
        generation += 1
    }

    private func received(steps n: Int?, metres m: Double?, generation gen: Int) {
        guard gen == generation, start != nil, let n = n else { return }
        // the count only goes up
        steps = max(steps, n)
        if let m = m { metres = max(metres ?? 0, m) }
    }
}
