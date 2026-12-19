import CoreMotion
import SwiftUI

/// A real walk the phone noticed by itself: 500 steps or more without stopping (a pause of up
/// to 90 seconds, at a crossing say, does not break it), whether or not she pressed «ابدأ المشي».
struct DetectedWalk: Identifiable, Equatable {
    let start: Date
    let end: Date
    var steps: Int
    var metres: Double?
    var kmh: Double?
    var id: Date { start }
    var seconds: TimeInterval { max(0, end.timeIntervalSince(start)) }
}

/// Finds the day's real walks from the motion chip's own record of walking and standing still
/// (CMMotionActivityManager keeps 7 days), then reads each one's steps, distance and speed.
final class WalkDetector: ObservableObject {
    static let minSteps = 500
    static let maxGap: TimeInterval = 90

    @Published private(set) var walks: [DetectedWalk] = []
    /// nil until read; false when the phone cannot tell walking apart (the slots are used then).
    @Published private(set) var available: Bool? = nil
    @Published private(set) var loadedAt: Date? = nil

    private let activity = CMMotionActivityManager()
    private let pedometer = CMPedometer()
    private var generation = 0

    static var canDetect: Bool {
        guard StepCounter.hasUsageText, CMMotionActivityManager.isActivityAvailable() else { return false }
        let auth = CMMotionActivityManager.authorizationStatus()
        return auth != .denied && auth != .restricted
    }

    /// Reads the walks of `day` (up to now for today). `done` gets them, or nil when unavailable.
    func load(day: Date, demo: Bool, done: (([DetectedWalk]?) -> Void)? = nil) {
        generation += 1
        let gen = generation
        let start = Fmt.calendar.startOfDay(for: day)
        if demo {
            let w = WalkDetector.demo(start: start)
            walks = w
            available = true
            loadedAt = Date()
            done?(w)
            return
        }
        guard WalkDetector.canDetect else {
            walks = []
            available = false
            loadedAt = Date()
            done?(nil)
            return
        }
        let end = min(Fmt.addDays(start, 1), Date())
        activity.queryActivityStarting(from: start, to: end, to: OperationQueue.main) { [weak self] acts, error in
            guard let self = self, gen == self.generation else { return }
            guard let acts = acts, error == nil else {
                self.walks = []
                self.available = false
                self.loadedAt = Date()
                done?(nil)
                return
            }
            let spans = WalkDetector.spans(acts, end: end)
            self.measure(spans, generation: gen, done: done)
        }
    }

    /// Walking (or running) stretches, joined across stops of up to 90 seconds.
    static func spans(_ acts: [CMMotionActivity], end: Date) -> [(Date, Date)] {
        var moving: [(Date, Date)] = []
        for (i, a) in acts.enumerated() {
            let next = i + 1 < acts.count ? acts[i + 1].startDate : end
            guard (a.walking || a.running) && a.confidence != .low, next > a.startDate else { continue }
            moving.append((a.startDate, next))
        }
        var merged: [(Date, Date)] = []
        for m in moving {
            if let last = merged.last, m.0.timeIntervalSince(last.1) <= maxGap {
                merged[merged.count - 1].1 = max(last.1, m.1)
            } else {
                merged.append(m)
            }
        }
        // 500 steps take at least about 4 minutes
        return merged.filter { $0.1.timeIntervalSince($0.0) >= 180 }
    }

    private func measure(_ spans: [(Date, Date)], generation gen: Int, done: (([DetectedWalk]?) -> Void)?) {
        guard !spans.isEmpty else {
            walks = []
            available = true
            loadedAt = Date()
            done?([])
            return
        }
        let box = Box(spans.count)
        for (i, s) in spans.enumerated() {
            pedometer.queryPedometerData(from: s.0, to: s.1) { [weak self] data, _ in
                let steps = data?.numberOfSteps.intValue ?? 0
                let metres = data?.distance?.doubleValue
                let pace = WalkEnergy.kmh(pace: data?.averageActivePace?.doubleValue)
                DispatchQueue.main.async {
                    guard let self = self, gen == self.generation else { return }
                    if steps >= WalkDetector.minSteps {
                        let secs: Double = s.1.timeIntervalSince(s.0)
                        let measured: Double? = metres.flatMap { WalkEnergy.kmh(metres: $0, seconds: secs) }
                        box.found[i] = DetectedWalk(start: s.0, end: s.1, steps: steps, metres: metres, kmh: pace ?? measured)
                    }
                    box.pending -= 1
                    guard box.pending == 0 else { return }
                    let out = box.found.compactMap { $0 }
                    self.walks = out
                    self.available = true
                    self.loadedAt = Date()
                    done?(out)
                }
            }
        }
    }

    private final class Box {
        var found: [DetectedWalk?]
        var pending: Int
        init(_ n: Int) {
            found = [DetectedWalk?](repeating: nil, count: n)
            pending = n
        }
    }

    /// Made-up walks for the screenshots, matching the demo day.
    static func demo(start: Date) -> [DetectedWalk] {
        func at(_ h: Int, _ m: Int) -> Date { start.addingTimeInterval(Double(h * 3600 + m * 60)) }
        return [
            DetectedWalk(start: at(7, 52), end: at(8, 1), steps: 812, metres: 560, kmh: 4.6),
            DetectedWalk(start: at(12, 18), end: at(12, 27), steps: 905, metres: 625, kmh: 5.0),
            DetectedWalk(start: at(17, 8), end: at(17, 44), steps: 3960, metres: 2830, kmh: 6.1),
            DetectedWalk(start: at(18, 20), end: at(18, 29), steps: 690, metres: 470, kmh: 4.4),
        ]
    }
}

// MARK: - On the steps screen

/// «مشياتك الحقيقية اليوم»: the day's real walks, found by themselves, and how much of the
/// day's steps they were.
struct StepsRealWalksCard: View {
    @EnvironmentObject var store: Store
    @ObservedObject var counter: StepCounter
    let person: WalkBody
    @StateObject private var detector = WalkDetector()

    var body: some View {
        let walks = detector.walks
        let steps: Int = walks.reduce(0) { $0 + $1.steps }
        let seconds: Double = walks.reduce(0) { $0 + $1.seconds }
        let share: Double = counter.today > 0 ? Double(steps) / Double(counter.today) * 100 : 0
        return VStack(alignment: .leading, spacing: 12) {
            Label("مشياتك الحقيقية اليوم", systemImage: "figure.walk.motion")
                .font(.headline)
                .foregroundStyle(Theme.good)
            if detector.available == false {
                Text("هاتفك لا يميّز المشي من الحركة البسيطة، أو لم تسمح بـ «الحركة واللياقة».")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if walks.isEmpty {
                Text(detector.loadedAt == nil ? StepsRealWalksCard.searching : StepsRealWalksCard.none)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                StepsRealWalksSummary(count: walks.count, steps: steps, seconds: seconds, share: share)
                VStack(spacing: 10) {
                    ForEach(walks.reversed()) { w in
                        StepsRealWalkRow(walk: w, person: person)
                    }
                }
            }
            Text("المشية الحقيقية = 500 خطوة أو أكثر بشكل متواصل (توقف أقل من دقيقة ونص ما يقطعها). يكتشفها الهاتف بنفسه ولو ما ضغطت «ابدأ المشي»، والحركة البسيطة في البيت ما تنحسب منها.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .card()
        .onAppear { reload() }
        .onChange(of: counter.today / 250) { _ in
            if let at = detector.loadedAt, Date().timeIntervalSince(at) < 60 { return }
            reload()
        }
    }

    static let searching = "نبحث عن مشياتك…"
    static let none = "ما فيه مشية حقيقية اليوم بعد. المشية تنحسب إذا مشيت 500 خطوة أو أكثر بدون توقف."

    private func reload() {
        detector.load(day: Date(), demo: store.demo)
    }
}

private struct StepsRealWalksSummary: View {
    let count: Int
    let steps: Int
    let seconds: Double
    let share: Double

    var body: some View {
        let countText: String = count == 1 ? "مشية واحدة" : (count == 2 ? "مشيتين" : String(count) + " مشيات")
        return HStack(spacing: 8) {
            StepsRealStat(value: countText, title: "متواصلة")
            StepsRealStat(value: WalkFmt.duration(seconds), title: "وقتها")
            StepsRealStat(value: Fmt.n(share) + "%", title: "من خطواتك")
        }
    }
}

private struct StepsRealStat: View {
    let value: String
    let title: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .background(Theme.good.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct StepsRealWalkRow: View {
    let walk: DetectedWalk
    let person: WalkBody

    var body: some View {
        let d = person.distance(steps: walk.steps, measured: walk.metres)
        let kcal: Double = person.kcal(metres: d.metres, kmh: walk.kmh)
        let pace: WalkPace? = walk.kmh.map { WalkPace.of(kmh: $0) }
        let when: String = WalkFmt.time(walk.start) + " – " + WalkFmt.time(walk.end)
        let length: String = WalkFmt.duration(walk.seconds)
        let km: String = WalkFmt.km(d.metres)
        let burn: String = WalkFmt.kcal(kcal)
        let detail: String = length + " · " + km + " كم · " + burn + " سعرة"
        let speed: String = walk.kmh.map { String(format: "%.1f", $0) + " كم/س" } ?? ""
        return HStack(spacing: 12) {
            Image(systemName: pace?.icon ?? "figure.walk")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(pace?.color ?? Theme.good)
                .frame(width: 34, height: 34)
                .background((pace?.color ?? Theme.good).opacity(0.13), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(when)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let p = pace {
                    Text(p.title + " · " + speed)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(p.color)
                }
            }
            .monospacedDigit()
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 0) {
                Text(StepFmt.steps(walk.steps))
                    .font(.headline)
                    .monospacedDigit()
                Text("خطوة")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
