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
        /// Metres the phone measured that day; nil when it gave no distance.
        var metres: Double? = nil
        /// True once the phone answered for this day (a 0 before that only means "not read yet").
        var known = false
        /// Average walking speed (km/h) from the phone's active pace; nil when it gave none.
        var kmh: Double? = nil
        var id: Date { date }
    }

    static let shared = StepCounter()

    @Published private(set) var status: Status = .waiting
    @Published private(set) var today = 0
    /// Metres walked today, when the phone measures distance.
    @Published private(set) var distance: Double? = nil
    /// The last 7 days, oldest first; the last one is today.
    @Published private(set) var week: [Day] = []
    /// Floors climbed today, when the phone has a barometer.
    @Published private(set) var floors: Int? = nil
    /// Steps per minute from the last live update, and when it came (see `cadenceNow(at:)`).
    @Published private(set) var cadence: Double? = nil
    @Published private(set) var cadenceAt: Date? = nil
    /// Steps in each hour of today, midnight first, up to the hour now. Read only while the
    /// steps screen is open (`beginDetail`), again every few minutes.
    @Published private(set) var hours: [Int] = []
    /// For each hour in `hours`: metres and average walking speed (km/h), when the phone gave them.
    @Published private(set) var hourMetres: [Double?] = []
    @Published private(set) var hourKmh: [Double?] = []
    /// Today's average walking speed (km/h), from the phone's average pace while walking.
    @Published private(set) var todayKmh: Double? = nil

    private var pedometer: CMPedometer?
    private var live = false
    /// How many visible views show steps; live counting runs only while one does.
    private var watchers = 0
    private var demo = false
    /// Raised on every restart and stop, so late answers from an earlier start are dropped.
    private var generation = 0
    private var observers: [NSObjectProtocol] = []
    /// How many open steps screens want the hourly numbers.
    private var detailWatchers = 0
    private var hourTimer: Timer?
    private var hourGeneration = 0
    private var hourBuffer: [Int] = []
    private var hourMetresBuffer: [Double?] = []
    private var hourKmhBuffer: [Double?] = []
    private var hourPending = 0
    /// The start of the day `hours` belongs to.
    private var hoursDay: Date?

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
            if self.detailWatchers > 0 { self.loadHours() }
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

    /// The steps screen appeared: read today hour by hour now, then every 3 minutes while it stays.
    /// Call after `begin(demo:)`.
    func beginDetail() {
        detailWatchers += 1
        loadHours()
        if hourTimer == nil {
            let timer = Timer(timeInterval: 180, repeats: true) { [weak self] _ in
                self?.tick()
            }
            RunLoop.main.add(timer, forMode: .common)
            hourTimer = timer
        }
    }

    /// The steps screen went away; the hourly reading stops when none is left.
    func endDetail() {
        detailWatchers = max(0, detailWatchers - 1)
        if detailWatchers == 0 {
            hourTimer?.invalidate()
            hourTimer = nil
            hourGeneration += 1
        }
    }

    /// True when the phone can count floors (it has a barometer).
    var canCountFloors: Bool { demo || CMPedometer.isFloorCountingAvailable() }

    /// Steps per minute while she walks; nil when no step came in the last 15 seconds.
    func cadenceNow(at now: Date) -> Double? {
        guard let c = cadence, let at = cadenceAt else { return nil }
        if demo { return c }
        return now.timeIntervalSince(at) < 15 ? c : nil
    }

    private func tick() {
        guard watchers > 0 else { return }
        // Past midnight with no step since: the live count only answers when she walks.
        if let first = week.last?.date, !Fmt.calendar.isDateInToday(first) {
            refresh()
        }
        if detailWatchers > 0 { loadHours() }
    }

    /// Reads each hour of today on its own (at most 24 short queries), and publishes them together.
    func loadHours() {
        let now = Date()
        let start = Fmt.calendar.startOfDay(for: now)
        if demo {
            hours = StepCounter.demoHours(now: now)
            hourMetres = hours.map { Double($0) * 0.68 }
            hourKmh = StepCounter.demoSpeeds(count: hours.count)
            hoursDay = start
            return
        }
        guard status != .denied, status != .unavailable,
              StepCounter.hasUsageText, CMPedometer.isStepCountingAvailable() else { return }
        let auth = CMPedometer.authorizationStatus()
        guard auth != .denied, auth != .restricted else { return }

        let count = Fmt.calendar.component(.hour, from: now) + 1
        var fresh = [Int](repeating: 0, count: count)
        var freshMetres = [Double?](repeating: nil, count: count)
        var freshKmh = [Double?](repeating: nil, count: count)
        if hoursDay == start {
            // keep what is known while the new answers come
            for i in 0..<min(count, hours.count) { fresh[i] = hours[i] }
            for i in 0..<min(count, hourMetres.count) { freshMetres[i] = hourMetres[i] }
            for i in 0..<min(count, hourKmh.count) { freshKmh[i] = hourKmh[i] }
        }
        var ranges: [(Int, Date, Date)] = []
        for h in 0..<count {
            guard let from = Fmt.calendar.date(byAdding: .hour, value: h, to: start) else { continue }
            let next = Fmt.calendar.date(byAdding: .hour, value: h + 1, to: start) ?? now
            let to = min(next, now)
            if to > from { ranges.append((h, from, to)) }
        }
        hourGeneration += 1
        let gen = hourGeneration
        hourBuffer = fresh
        hourMetresBuffer = freshMetres
        hourKmhBuffer = freshKmh
        hourPending = ranges.count
        hoursDay = start
        if ranges.isEmpty {
            hours = fresh
            hourMetres = freshMetres
            hourKmh = freshKmh
            return
        }
        let p = pedometer ?? CMPedometer()
        pedometer = p
        for range in ranges {
            let h = range.0
            p.queryPedometerData(from: range.1, to: range.2) { [weak self] data, _ in
                let steps = data?.numberOfSteps.intValue
                let metres = data?.distance?.doubleValue
                let kmh = WalkEnergy.kmh(pace: data?.averageActivePace?.doubleValue)
                DispatchQueue.main.async {
                    self?.receivedHour(h, steps: steps, metres: metres, kmh: kmh, generation: gen)
                }
            }
        }
    }

    private func receivedHour(_ h: Int, steps: Int?, metres: Double?, kmh: Double?, generation gen: Int) {
        guard gen == hourGeneration else { return }
        if let steps = steps, hourBuffer.indices.contains(h) { hourBuffer[h] = steps }
        if let m = metres, hourMetresBuffer.indices.contains(h) { hourMetresBuffer[h] = m }
        if let v = kmh, hourKmhBuffer.indices.contains(h) { hourKmhBuffer[h] = v }
        hourPending -= 1
        if hourPending <= 0 {
            hours = hourBuffer
            hourMetres = hourMetresBuffer
            hourKmh = hourKmhBuffer
        }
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
            floors = nil
            cadence = nil
            cadenceAt = nil
            hours = []
            hourMetres = []
            hourKmh = []
            todayKmh = nil
        }
        let p = pedometer ?? CMPedometer()
        pedometer = p

        for i in 0..<days.count {
            let end = i + 1 < days.count ? days[i + 1].date : now
            p.queryPedometerData(from: days[i].date, to: end) { [weak self] data, error in
                let steps = data?.numberOfSteps.intValue
                let metres = data?.distance?.doubleValue
                let climbed = data?.floorsAscended?.intValue
                let kmh = WalkEnergy.kmh(pace: data?.averageActivePace?.doubleValue)
                let code = (error as NSError?)?.code
                DispatchQueue.main.async {
                    self?.received(index: i, steps: steps, metres: metres, climbed: climbed,
                                   kmh: kmh, code: code, generation: gen)
                }
            }
        }

        let todayIndex = days.count - 1
        p.startUpdates(from: days[todayIndex].date) { [weak self] data, error in
            // cumulative since the start of today; the cadence is steps per second right now
            let steps = data?.numberOfSteps.intValue
            let metres = data?.distance?.doubleValue
            let climbed = data?.floorsAscended?.intValue
            let perSecond = data?.currentCadence?.doubleValue
            let kmh = WalkEnergy.kmh(pace: data?.averageActivePace?.doubleValue)
            let code = (error as NSError?)?.code
            DispatchQueue.main.async {
                self?.received(index: todayIndex, steps: steps, metres: metres, climbed: climbed,
                               perSecond: perSecond, kmh: kmh, code: code, generation: gen)
            }
        }
        live = true
    }

    private func stopLive() {
        if live { pedometer?.stopUpdates() }
        live = false
        generation += 1
    }

    private func received(index: Int, steps: Int?, metres: Double?, climbed: Int? = nil,
                          perSecond: Double? = nil, kmh: Double? = nil, code: Int?, generation gen: Int) {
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
            week[index].metres = distance
            if let f = climbed { floors = max(floors ?? 0, f) }
            if let c = perSecond, c >= 0 {
                cadence = c * 60
                cadenceAt = Date()
            }
            if let v = kmh {
                todayKmh = v
                week[index].kmh = v
            }
        } else {
            week[index].steps = steps
            week[index].metres = metres
            week[index].kmh = kmh
        }
        week[index].known = true
        status = .ready
    }

    /// Made-up numbers for the screenshots; the sensor is never touched in demo mode.
    private func showDemo() {
        let values = [7840, 9120, 5310, 8650, 10230, 7480, 6420]
        var days = StepCounter.days(ending: Date())
        for i in days.indices where i < values.count {
            days[i].steps = values[i]
            days[i].metres = Double(values[i]) * 0.72
            days[i].known = true
        }
        days[days.count - 1].metres = 4620
        let speeds: [Double] = [4.6, 5.8, 3.7, 5.1, 6.0, 4.4, 4.9]
        for i in days.indices where i < speeds.count { days[i].kmh = speeds[i] }
        week = days
        todayKmh = 4.9
        today = days.last?.steps ?? 0
        distance = 4620
        floors = 7
        cadence = 112
        cadenceAt = Date()
        hours = StepCounter.demoHours(now: Date())
        hourMetres = hours.map { Double($0) * 0.68 }
        hourKmh = StepCounter.demoSpeeds(count: hours.count)
        status = .ready
    }

    /// Made-up speeds by the hour: an evening brisk walk, slow steps at home, ordinary ones at work.
    static func demoSpeeds(count: Int) -> [Double?] {
        let pattern: [Double?] = [nil, nil, nil, nil, nil, nil, 3.4, 4.6, 4.8, 3.6, 3.5, 4.2,
                                  4.9, 4.4, 3.7, 3.6, 4.5, 6.1, 5.7, 4.3, 3.8, 3.5, 3.4, nil]
        return Array(pattern.prefix(count))
    }

    /// A made-up day by the hour for the screenshots, adding up to today's 6,420 demo steps.
    /// It runs to at least 5 pm, whatever the hour of the screenshot.
    static func demoHours(now: Date) -> [Int] {
        let pattern = [0, 0, 0, 0, 0, 0, 40, 310, 520, 260, 180, 240,
                       610, 380, 220, 190, 450, 1240, 760, 520, 310, 180, 90, 0]
        let count = min(max(Fmt.calendar.component(.hour, from: now), 17) + 1, pattern.count)
        let part = Array(pattern.prefix(count))
        let sum = part.reduce(0, +)
        guard sum > 0 else { return part }
        var out = part.map { Int((Double($0) * 6420 / Double(sum)).rounded()) }
        // put the rounding left-over on the busiest hour so the day adds up exactly
        let leftOver = 6420 - out.reduce(0, +)
        var top = 0
        for i in out.indices where out[i] > out[top] { top = i }
        out[top] += leftOver
        return out
    }

    /// The starts of the last 7 days, oldest first, with no steps yet.
    static func days(ending date: Date) -> [Day] {
        let start = Fmt.calendar.startOfDay(for: date)
        return (0..<7).map { Day(date: Fmt.addDays(start, $0 - 6), steps: 0) }
    }
}
