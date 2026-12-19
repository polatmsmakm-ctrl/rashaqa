import SwiftUI
import CoreMotion

// MARK: - The day, slot by slot

/// Ten minutes of one day, read from the phone's motion chip.
struct WalkSlot: Equatable {
    let start: Date
    var steps = 0
    var metres: Double? = nil
    var kmh: Double? = nil
    var floors: Int? = nil
}

/// A from–to span of the day.
struct WalkSpan: Equatable {
    let start: Date
    let end: Date
    var seconds: TimeInterval { max(0, end.timeIntervalSince(start)) }
}

/// A stretch of walking without a real break: neighbouring 10-minute slots, each with 250+ steps.
struct WalkBout: Identifiable {
    let start: Date
    let end: Date
    let steps: Int
    let metres: Double
    /// Moving time inside the stretch.
    let seconds: TimeInterval
    let kmh: Double?
    let kcal: Double
    var id: Date { start }
}

/// One hour of the day.
struct WalkHour: Identifiable {
    let hour: Int
    var steps = 0
    var metres: Double = 0
    var seconds: TimeInterval = 0
    var measuredMetres: Double = 0
    var measuredSeconds: TimeInterval = 0
    var kcal: Double = 0
    var id: Int { hour }

    /// Average speed over the parts of the hour whose speed the phone measured.
    var kmh: Double? {
        guard measuredMetres >= 50, measuredSeconds >= 30 else { return nil }
        return measuredMetres / measuredSeconds * 3.6
    }
}

/// Time, distance and calories at one pace.
struct WalkPaceShare: Identifiable {
    let pace: WalkPace
    var seconds: TimeInterval = 0
    var metres: Double = 0
    var steps = 0
    var kcal: Double = 0
    var id: String { pace.rawValue }
}

/// One day of the 7-day table.
struct WalkWeekRow: Identifiable {
    let date: Date
    let steps: Int
    let metres: Double
    let kmh: Double?
    let kcal: Double
    let added: Double
    var id: Date { date }
}

// MARK: - The report

/// «تقرير المشي المفصّل»: one day of walking worked out from its 10-minute slots: the first and
/// last steps, moving time, speeds, the exact burn and where it came from, the walking stretches,
/// hour by hour, and the week around it.
struct WalkReport {
    static let slotMinutes = 10
    /// Steps in 10 minutes that count as walking rather than moving about (about 2.5 minutes).
    static let boutSteps = 250
    /// Steps in 10 minutes below which she was sitting or still.
    static let stillSteps = 60
    /// A date is about 23 kcal.
    static let dateKcal = 23.0

    let day: Date
    let made: Date
    let name: String
    let kg: Double
    let cm: Double
    let male: Bool
    let goal: Int
    let addToNeed: Bool
    let slots: [WalkSlot]
    let firstStep: Date?
    let lastStep: Date?
    let walks: [WalkRecord]
    let week: [WalkWeekRow]

    let steps: Int
    let metres: Double
    let estimated: Bool
    /// Moving time: distance ÷ the phone's speed for each slot, or steps ÷ 105 a minute when unmeasured.
    let seconds: TimeInterval
    /// Walking burn above resting.
    let kcal: Double
    /// Everything the body burned while walking, resting share included.
    let gross: Double
    let added: Double
    let kmh: Double?
    let top: (kmh: Double, at: Date)?
    let floors: Int?
    let hours: [WalkHour]
    let paces: [WalkPaceShare]
    let unmeasured: TimeInterval
    let bouts: [WalkBout]
    /// True when the stretches are the real walks the phone noticed (500+ steps without stopping).
    let realWalks: Bool
    let longestStill: WalkSpan?

    init(day: Date, made: Date = Date(), name: String, person: WalkBody, goal: Int, addToNeed: Bool,
         slots: [WalkSlot], firstStep: Date?, lastStep: Date?, walks: [WalkRecord], history: [StepHistoryDay],
         detected: [DetectedWalk]? = nil) {
        let startDay = Fmt.calendar.startOfDay(for: day)
        self.day = startDay
        self.made = made
        self.name = name
        kg = person.kg
        cm = person.cm
        male = person.male
        self.goal = goal
        self.addToNeed = addToNeed
        self.slots = slots
        self.firstStep = firstStep
        self.lastStep = lastStep
        self.walks = walks

        var totalSteps = 0
        var totalMetres = 0.0
        var anyEstimate = false
        var moving = 0.0
        var net = 0.0
        var all = 0.0
        var climbed: Int? = nil
        var speedMetres = 0.0
        var speedSeconds = 0.0
        var best: (kmh: Double, at: Date)? = nil
        var byHour = (0..<24).map { WalkHour(hour: $0) }
        var byPace = WalkPace.allCases.map { WalkPaceShare(pace: $0) }
        var noSpeed = 0.0
        var parts: [(metres: Double, seconds: Double, kcal: Double)] = []

        for s in slots {
            let dist = person.distance(steps: s.steps, measured: s.metres)
            let m = s.steps > 0 ? dist.metres : 0
            if s.steps > 0 && dist.estimated { anyEstimate = true }
            let raw: Double = s.kmh.map { m / ($0 / 3.6) } ?? Double(s.steps) / 1.75
            let secs = min(raw, Double(WalkReport.slotMinutes * 60))
            let k = person.kcal(metres: m, kmh: s.kmh)
            let g = k + person.kg * secs / 3600
            parts.append((m, secs, k))
            totalSteps += s.steps
            totalMetres += m
            moving += secs
            net += k
            all += g
            if let f = s.floors { climbed = (climbed ?? 0) + f }
            let h = Fmt.calendar.component(.hour, from: s.start)
            if byHour.indices.contains(h) {
                byHour[h].steps += s.steps
                byHour[h].metres += m
                byHour[h].seconds += secs
                byHour[h].kcal += k
            }
            if let v = s.kmh, s.steps > 0 {
                speedMetres += m
                speedSeconds += secs
                if byHour.indices.contains(h) {
                    byHour[h].measuredMetres += m
                    byHour[h].measuredSeconds += secs
                }
                if let i = WalkPace.allCases.firstIndex(of: WalkPace.of(kmh: v)) {
                    byPace[i].seconds += secs
                    byPace[i].metres += m
                    byPace[i].steps += s.steps
                    byPace[i].kcal += k
                }
                if s.steps >= 300, v > (best?.kmh ?? 0) { best = (v, s.start) }
            } else if s.steps > 0 {
                noSpeed += secs
            }
        }

        steps = totalSteps
        metres = totalMetres
        estimated = anyEstimate
        seconds = moving
        kcal = net
        gross = all
        added = WalkBonus.added(burned: net, steps: totalSteps)
        kmh = speedSeconds >= 30 && speedMetres >= 50 ? speedMetres / speedSeconds * 3.6 : nil
        top = best
        floors = climbed
        let lastHour = slots.last.map { Fmt.calendar.component(.hour, from: $0.start) } ?? 23
        hours = Array(byHour.prefix(lastHour + 1))
        paces = byPace
        unmeasured = noSpeed
        if let real = detected {
            bouts = real.map { WalkReport.bout($0, person: person) }
            realWalks = true
        } else {
            bouts = WalkReport.findBouts(slots, parts: parts, firstStep: firstStep, lastStep: lastStep)
            realWalks = false
        }
        longestStill = WalkReport.findStill(slots, firstStep: firstStep, lastStep: lastStep)

        // the 7 days ending on this one; the report's own day uses its exact numbers
        let key = Fmt.dayKey(startDay)
        week = history.suffix(7).map { d in
            if Fmt.dayKey(d.date) == key {
                let v: Double? = speedSeconds >= 30 ? speedMetres / speedSeconds * 3.6 : d.kmh
                return WalkWeekRow(date: d.date, steps: totalSteps, metres: totalMetres, kmh: v,
                                   kcal: net, added: WalkBonus.added(burned: net, steps: totalSteps))
            }
            let m = person.distance(steps: d.steps, measured: d.metres).metres
            let k = person.kcal(metres: m, kmh: d.kmh)
            return WalkWeekRow(date: d.date, steps: d.steps, metres: d.steps > 0 ? m : 0, kmh: d.kmh, kcal: d.steps > 0 ? k : 0,
                               added: WalkBonus.added(burned: k, steps: d.steps))
        }
    }

    private static func slotEnd(_ s: WalkSlot) -> Date {
        s.start.addingTimeInterval(Double(slotMinutes * 60))
    }

    /// A real walk the phone noticed, with her distance and burn.
    static func bout(_ d: DetectedWalk, person: WalkBody) -> WalkBout {
        let metres: Double = person.distance(steps: d.steps, measured: d.metres).metres
        let v: Double? = d.kmh ?? WalkEnergy.kmh(metres: metres, seconds: d.seconds)
        return WalkBout(start: d.start, end: d.end, steps: d.steps, metres: metres, seconds: d.seconds,
                        kmh: v, kcal: person.kcal(metres: metres, kmh: v))
    }

    private static func findBouts(_ slots: [WalkSlot], parts: [(metres: Double, seconds: Double, kcal: Double)],
                                  firstStep: Date?, lastStep: Date?) -> [WalkBout] {
        var out: [WalkBout] = []
        var i = 0
        while i < slots.count {
            guard slots[i].steps >= boutSteps else { i += 1; continue }
            var j = i
            while j + 1 < slots.count && slots[j + 1].steps >= boutSteps { j += 1 }
            var steps = 0
            var metres = 0.0
            var secs = 0.0
            var kcal = 0.0
            var speedMetres = 0.0
            var speedSecs = 0.0
            for k in i...j {
                steps += slots[k].steps
                metres += parts[k].metres
                secs += parts[k].seconds
                kcal += parts[k].kcal
                if slots[k].kmh != nil {
                    speedMetres += parts[k].metres
                    speedSecs += parts[k].seconds
                }
            }
            if steps >= WalkDetector.minSteps {
                var start = slots[i].start
                var end = slotEnd(slots[j])
                if let f = firstStep, f > start, f < end { start = f }
                if let l = lastStep, l > start, l < end { end = l }
                let v: Double? = speedSecs >= 30 && speedMetres >= 50 ? speedMetres / speedSecs * 3.6 : nil
                out.append(WalkBout(start: start, end: end, steps: steps, metres: metres, seconds: secs, kmh: v, kcal: kcal))
            }
            i = j + 1
        }
        return out
    }

    /// The longest still stretch between the first and the last step, when it is 30 minutes or more.
    private static func findStill(_ slots: [WalkSlot], firstStep: Date?, lastStep: Date?) -> WalkSpan? {
        guard let a = slots.firstIndex(where: { $0.steps > 0 }),
              let b = slots.lastIndex(where: { $0.steps > 0 }), b > a else { return nil }
        var best: WalkSpan? = nil
        var i = a
        while i <= b {
            guard slots[i].steps < stillSteps else { i += 1; continue }
            var j = i
            while j + 1 <= b && slots[j + 1].steps < stillSteps { j += 1 }
            let span = WalkSpan(start: slots[i].start, end: slotEnd(slots[j]))
            if span.seconds > (best?.seconds ?? 0) { best = span }
            i = j + 1
        }
        guard let s = best, s.seconds >= 30 * 60 else { return nil }
        return s
    }

    // MARK: Read-outs

    var dayText: String {
        Fmt.longDate(day) + " " + String(Fmt.calendar.component(.year, from: day))
    }

    var activeDay: WalkSpan? {
        guard let a = firstStep, let b = lastStep, b > a else { return nil }
        return WalkSpan(start: a, end: b)
    }

    var goalShare: Double { goal > 0 ? Double(steps) / Double(goal) : 0 }

    var kcalPerKm: Double? { metres >= 200 ? kcal / (metres / 1000) : nil }

    var kcalPer1000Steps: Double? { steps >= 200 ? kcal / Double(steps) * 1000 : nil }

    var dates: Double { kcal / WalkReport.dateKcal }

    var briskMinutes: Double {
        (paces.first(where: { $0.pace == .brisk })?.seconds ?? 0) / 60
    }

    var busiestHour: WalkHour? {
        hours.filter { $0.steps > 0 }.max(by: { $0.steps < $1.steps })
    }

    var longestBout: WalkBout? { bouts.max(by: { $0.seconds < $1.seconds }) }

    var fastestBout: WalkBout? {
        bouts.filter { $0.kmh != nil && $0.seconds >= 5 * 60 }.max(by: { ($0.kmh ?? 0) < ($1.kmh ?? 0) })
    }

    /// The average of the other days of the week that have steps.
    var weekAverage: Int? {
        let key = Fmt.dayKey(day)
        let others = week.filter { Fmt.dayKey($0.date) != key && $0.steps > 0 }
        guard !others.isEmpty else { return nil }
        return others.map { $0.steps }.reduce(0, +) / others.count
    }

    /// Short findings in plain words, for the first pages.
    var notes: [String] {
        var out: [String] = []
        if steps >= goal {
            var t: String = gw("وصلتِ هدفك ", "وصلت هدفك ") + StepFmt.steps(goal) + " خطوة"
            t += gw("، وزدتِ عليه ", "، وزدت عليه ") + StepFmt.steps(steps - goal) + " خطوة."
            out.append(t)
        } else if steps > 0 {
            var t: String = gw("بقي لكِ ", "بقي لك ") + StepFmt.steps(goal - steps) + " خطوة"
            t += " على هدف " + StepFmt.steps(goal) + " (" + Fmt.n(goalShare * 100) + "% منه)."
            out.append(t)
        }
        if let avg = weekAverage, avg > 0 {
            let diff: Double = Double(steps - avg) / Double(avg) * 100
            let side: String = diff >= 0 ? "أكثر" : "أقل"
            var t: String = "خطواتك " + side + " بـ " + Fmt.n(abs(diff)) + "%"
            t += " من متوسط بقية الأسبوع (" + StepFmt.steps(avg) + " خطوة)."
            out.append(t)
        }
        if let h = busiestHour {
            let t: String = "أكثر ساعة مشيًا: " + WalkFmt.hour(h.hour) + " بـ " + StepFmt.steps(h.steps) + " خطوة."
            out.append(t)
        }
        if let b = longestBout {
            var t: String = "أطول مشية متواصلة: " + WalkFmt.duration(b.seconds)
            t += " من " + WalkFmt.time(b.start) + " إلى " + WalkFmt.time(b.end) + "."
            out.append(t)
        }
        if let b = fastestBout, let v = b.kmh {
            var t: String = "أسرع مشية: " + String(format: "%.1f", v) + " كم/س"
            t += " (" + WalkPace.of(kmh: v).title + ") الساعة " + WalkFmt.time(b.start) + "."
            out.append(t)
        }
        let brisk = briskMinutes
        if brisk >= 1 {
            var t: String = "مشي سريع اليوم " + Fmt.n(brisk) + " دقيقة"
            t += "، والتوصية الصحية 150 دقيقة نشاط متوسط في الأسبوع (حوالي 22 دقيقة يوميًا)."
            out.append(t)
        } else if steps > 1000 {
            out.append(gw("لم تمشي اليوم بسرعة فوق 5.5 كم/س. 20 دقيقة مشي سريع تحرق قرابة ضعف المشي البطيء لنفس الوقت.",
                          "لم تمشِ اليوم بسرعة فوق 5.5 كم/س. 20 دقيقة مشي سريع تحرق قرابة ضعف المشي البطيء لنفس الوقت."))
        }
        if let s = longestStill {
            var t: String = "أطول جلوس بين أول خطوة وآخرها: " + WalkFmt.duration(s.seconds)
            t += " (" + WalkFmt.time(s.start) + " – " + WalkFmt.time(s.end) + "). "
            t += gw("قومي وامشي دقيقتين كل ساعة.", "قم وامشِ دقيقتين كل ساعة.")
            out.append(t)
        }
        if kcal >= WalkReport.dateKcal {
            let t: String = "حرق مشيك يعادل تقريبًا " + Fmt.n(dates) + " تمرات (التمرة ≈ 23 سعرة)."
            out.append(t)
        }
        return out
    }
}

// MARK: - Reading the day from the phone

/// Reads one day of the last 7 in 10-minute slots (CoreMotion keeps 7 days), then the first and
/// last slot minute by minute for the exact first and last step.
final class WalkDayLoader: ObservableObject {
    enum State: Equatable { case idle, loading, ready, unavailable }

    @Published private(set) var state: State = .idle
    @Published private(set) var slots: [WalkSlot] = []
    @Published private(set) var firstStep: Date? = nil
    @Published private(set) var lastStep: Date? = nil
    @Published private(set) var day: Date = Fmt.calendar.startOfDay(for: Date())
    /// The real walks (500+ steps without stopping); nil when the phone cannot tell walking apart.
    @Published private(set) var detected: [DetectedWalk]? = nil

    private let detector = WalkDetector()

    private let pedometer = CMPedometer()
    private var generation = 0
    private var buffer: [WalkSlot] = []
    private var pending = 0

    private final class Minutes {
        var steps: [Int]
        var pending: Int
        init(_ n: Int) {
            steps = [Int](repeating: 0, count: n)
            pending = n
        }
    }

    func load(day date: Date, demo: Bool, demoSteps: Int) {
        generation += 1
        let gen = generation
        let start = Fmt.calendar.startOfDay(for: date)
        day = start
        firstStep = nil
        detected = nil
        lastStep = nil
        if demo {
            slots = WalkDayLoader.demoSlots(start: start, total: demoSteps)
            firstStep = start.addingTimeInterval(6 * 3600 + 47 * 60)
            lastStep = start.addingTimeInterval(22 * 3600 + 38 * 60)
            detected = WalkDetector.demo(start: start)
            state = .ready
            return
        }
        let auth = CMPedometer.authorizationStatus()
        guard StepCounter.hasUsageText, CMPedometer.isStepCountingAvailable(),
              auth != .denied, auth != .restricted else {
            slots = []
            state = .unavailable
            return
        }
        let end = min(Fmt.addDays(start, 1), Date())
        var ranges: [(Date, Date)] = []
        var t = start
        let step = Double(WalkReport.slotMinutes * 60)
        while t < end {
            let next = t.addingTimeInterval(step)
            ranges.append((t, min(next, end)))
            t = next
        }
        buffer = ranges.map { WalkSlot(start: $0.0) }
        pending = ranges.count
        state = .loading
        guard !ranges.isEmpty else {
            finish(gen)
            return
        }
        for (i, r) in ranges.enumerated() {
            pedometer.queryPedometerData(from: r.0, to: r.1) { [weak self] data, _ in
                let steps = data?.numberOfSteps.intValue ?? 0
                let metres = data?.distance?.doubleValue
                let kmh = WalkEnergy.kmh(pace: data?.averageActivePace?.doubleValue)
                let floors = data?.floorsAscended?.intValue
                DispatchQueue.main.async {
                    self?.received(i, steps: steps, metres: metres, kmh: kmh, floors: floors, generation: gen)
                }
            }
        }
    }

    private func received(_ i: Int, steps: Int, metres: Double?, kmh: Double?, floors: Int?, generation gen: Int) {
        guard gen == generation else { return }
        if buffer.indices.contains(i) {
            buffer[i].steps = steps
            buffer[i].metres = metres
            buffer[i].kmh = kmh
            buffer[i].floors = floors
        }
        pending -= 1
        if pending <= 0 { finish(gen) }
    }

    private func finish(_ gen: Int) {
        slots = buffer
        detector.load(day: day, demo: false) { [weak self] found in
            guard let self = self, gen == self.generation else { return }
            self.detected = found
            self.state = .ready
        }
        guard let a = slots.firstIndex(where: { $0.steps > 0 }),
              let b = slots.lastIndex(where: { $0.steps > 0 }) else { return }
        firstStep = slots[a].start
        lastStep = slots[b].start.addingTimeInterval(Double(WalkReport.slotMinutes * 60))
        exactMinute(in: slots[a].start, first: true, generation: gen)
        exactMinute(in: slots[b].start, first: false, generation: gen)
    }

    /// Reads one slot minute by minute and moves the first (or last) step to its exact minute.
    private func exactMinute(in start: Date, first: Bool, generation gen: Int) {
        let n = WalkReport.slotMinutes
        let now = Date()
        let box = Minutes(n)
        for m in 0..<n {
            let from = start.addingTimeInterval(Double(m * 60))
            let to = min(from.addingTimeInterval(60), now)
            guard to > from else {
                box.pending -= 1
                continue
            }
            pedometer.queryPedometerData(from: from, to: to) { [weak self] data, _ in
                let steps = data?.numberOfSteps.intValue ?? 0
                DispatchQueue.main.async {
                    guard let self = self, gen == self.generation else { return }
                    box.steps[m] = steps
                    box.pending -= 1
                    guard box.pending <= 0 else { return }
                    if first, let i = box.steps.firstIndex(where: { $0 > 0 }) {
                        self.firstStep = start.addingTimeInterval(Double(i * 60))
                    } else if !first, let i = box.steps.lastIndex(where: { $0 > 0 }) {
                        self.lastStep = min(start.addingTimeInterval(Double((i + 1) * 60)), Date())
                    }
                }
            }
        }
    }

    /// A made-up day for the screenshots: a morning, a working day and a brisk evening walk.
    static func demoSlots(start: Date, total: Int) -> [WalkSlot] {
        let hours = [0, 0, 0, 0, 0, 0, 40, 310, 520, 260, 180, 240,
                     610, 380, 220, 190, 450, 1240, 760, 520, 310, 180, 90, 0]
        let speeds = StepCounter.demoSpeeds(count: 24)
        let shapes: [[Double]] = [[0.05, 0.1, 0.2, 0.3, 0.25, 0.1], [0.3, 0.25, 0.15, 0.1, 0.1, 0.1],
                                  [0.1, 0.15, 0.3, 0.3, 0.1, 0.05], [0.2, 0.05, 0.05, 0.3, 0.3, 0.1]]
        let jitter: [Double] = [-0.2, 0.1, 0.25, 0, -0.1, 0.15]
        let sum = Double(hours.reduce(0, +))
        let scale = total > 0 ? Double(total) / sum : 1
        var out: [WalkSlot] = []
        for h in 0..<24 {
            let shape: [Double] = h == 17 ? [0.04, 0.24, 0.26, 0.26, 0.16, 0.04] : shapes[h % shapes.count]
            for k in 0..<6 {
                let s = Int((Double(hours[h]) * scale * shape[k]).rounded())
                var slot = WalkSlot(start: start.addingTimeInterval(Double(h * 3600 + k * 600)))
                slot.steps = s
                if s > 0 {
                    slot.metres = Double(s) * 0.68
                    if let v = speeds[h] { slot.kmh = max(2.6, v + jitter[k] * (s > 150 ? 1 : 0.5)) }
                    slot.floors = (h + k) % 7 == 0 ? 1 : 0
                }
                out.append(slot)
            }
        }
        return out
    }
}
