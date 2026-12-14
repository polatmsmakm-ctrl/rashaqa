import CoreMotion
import UIKit

/// Steps from the phone's motion chip. HealthKit needs a paid developer account, so this reads
/// CoreMotion's CMPedometer directly: today live, and each of the last 7 days (iOS keeps 7).
/// It never touches the sensor in demo mode, nor when the app has no NSMotionUsageDescription
/// in its Info.plist (iOS ends the app on the first query without it).
final class StepCounter: ObservableObject {
    enum Status: Equatable {
        /// Not read yet; iOS may be asking her for permission.
        case waiting
        case ready
        /// She said no, or Motion & Fitness is off in Settings.
        case denied
        /// The phone cannot count steps, or the app was built without the usage text.
        case unavailable
    }

    struct Day: Identifiable, Equatable {
        let date: Date
        var steps: Int
        var id: Date { date }
    }

    static let shared = StepCounter()

    @Published private(set) var status: Status = .waiting
    @Published private(set) var today = 0
    /// Metres walked today, when the phone measures distance.
    @Published private(set) var distance: Double? = nil
    /// The last 7 days, oldest first; the last one is today.
    @Published private(set) var week: [Day] = []

    private var pedometer: CMPedometer?
    private var live = false
    /// How many visible views show steps; live counting runs only while one does.
    private var watchers = 0
    private var demo = false
    /// Raised on every restart and stop, so late answers from an earlier start are dropped.
    private var generation = 0
    private var observers: [NSObjectProtocol] = []

    private init() {
        week = StepCounter.days(ending: Date())
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: UIApplication.didEnterBackgroundNotification,
                                        object: nil, queue: .main) { [weak self] _ in
            self?.stopLive()
        })
        observers.append(nc.addObserver(forName: UIApplication.willEnterForegroundNotification,
                                        object: nil, queue: .main) { [weak self] _ in
            guard let self = self, self.watchers > 0 else { return }
            self.refresh()
        })
    }

    static var hasUsageText: Bool {
        Bundle.main.object(forInfoDictionaryKey: "NSMotionUsageDescription") != nil
    }

    /// A view showing steps appeared: read the sensor (or the demo week) and follow live.
    func begin(demo: Bool) {
        self.demo = demo
        watchers += 1
        refresh()
    }

    /// A view showing steps went away; live counting stops when none is left.
    func end() {
        watchers = max(0, watchers - 1)
        if watchers == 0 { stopLive() }
    }

    /// The average of the full days before today that have steps; nil when none has.
    var average: Int? {
        let past = week.dropLast().map { $0.steps }.filter { $0 > 0 }
        guard !past.isEmpty else { return nil }
        return past.reduce(0, +) / past.count
    }

    /// Reads today and the 6 days before it again, and restarts the live count.
    func refresh() {
        if demo {
            showDemo()
            return
        }
        guard StepCounter.hasUsageText, CMPedometer.isStepCountingAvailable() else {
            status = .unavailable
            return
        }
        let auth = CMPedometer.authorizationStatus()
        if auth == .denied || auth == .restricted {
            stopLive()
            status = .denied
            return
        }

        stopLive()
        let gen = generation
        let now = Date()
        let days = StepCounter.days(ending: now)
        if week.last?.date != days.last?.date {
            // a new day: the week starts over
            week = days
            today = 0
            distance = nil
        }
        let p = pedometer ?? CMPedometer()
        pedometer = p

        for i in 0..<days.count {
            let end = i + 1 < days.count ? days[i + 1].date : now
            p.queryPedometerData(from: days[i].date, to: end) { [weak self] data, error in
                let steps = data?.numberOfSteps.intValue
                let metres = data?.distance?.doubleValue
                let code = (error as NSError?)?.code
                DispatchQueue.main.async {
                    self?.received(index: i, steps: steps, metres: metres, code: code, generation: gen)
                }
            }
        }

        let todayIndex = days.count - 1
        p.startUpdates(from: days[todayIndex].date) { [weak self] data, error in
            // cumulative since the start of today
            let steps = data?.numberOfSteps.intValue
            let metres = data?.distance?.doubleValue
            let code = (error as NSError?)?.code
            DispatchQueue.main.async {
                self?.received(index: todayIndex, steps: steps, metres: metres, code: code, generation: gen)
            }
        }
        live = true
    }

    private func stopLive() {
        if live { pedometer?.stopUpdates() }
        live = false
        generation += 1
    }

    private func received(index: Int, steps: Int?, metres: Double?, code: Int?, generation gen: Int) {
        guard gen == generation else { return }
        if let code = code {
            // 105 and 111: CoreMotion's "not authorized" errors
            let auth = CMPedometer.authorizationStatus()
            if code == 105 || code == 111 || auth == .denied || auth == .restricted {
                stopLive()
                status = .denied
            } else if index == week.count - 1 && status == .waiting {
                status = .ready  // show what there is rather than wait for ever
            }
            return
        }
        guard let steps = steps, week.indices.contains(index) else { return }
        let isToday = index == week.count - 1
        if isToday && !Fmt.calendar.isDateInToday(week[index].date) {
            // past midnight while counting: start the new day
            refresh()
            return
        }
        if isToday {
            // the query and the live count can answer in either order; steps only go up
            week[index].steps = max(week[index].steps, steps)
            today = week[index].steps
            if let m = metres { distance = max(distance ?? 0, m) }
        } else {
            week[index].steps = steps
        }
        status = .ready
    }

    /// Made-up numbers for the screenshots; the sensor is never touched in demo mode.
    private func showDemo() {
        let values = [7840, 9120, 5310, 8650, 10230, 7480, 6420]
        var days = StepCounter.days(ending: Date())
        for i in days.indices where i < values.count {
            days[i].steps = values[i]
        }
        week = days
        today = days.last?.steps ?? 0
        distance = 4620
        status = .ready
    }

    /// The starts of the last 7 days, oldest first, with no steps yet.
    static func days(ending date: Date) -> [Day] {
        let start = Fmt.calendar.startOfDay(for: date)
        return (0..<7).map { Day(date: Fmt.addDays(start, $0 - 6), steps: 0) }
    }
}
