import Foundation

/// Demo data for the CI screenshots: a cycle (today is day 12), a week of sleep and the neck on
/// the demo measurements. In memory only.
enum BodyDemo {
    static func fill(_ d: inout AppData) {
        let now = Date()
        func key(_ back: Int) -> String { Fmt.dayKey(Fmt.addDays(now, -back)) }

        // Cycle: 28 and 29 days, the last one started 11 days ago.
        var c = CycleLog()
        c.periods = [
            CyclePeriod(start: key(68), end: key(64)),
            CyclePeriod(start: key(40), end: key(36)),
            CyclePeriod(start: key(11), end: key(7)),
        ]
        c.cycleLength = 29
        c.periodLength = 5
        c.symptoms = [
            key(11): [CycleSymptom.cramps.rawValue, CycleSymptom.fatigue.rawValue],
            key(10): [CycleSymptom.cramps.rawValue],
            key(13): [CycleSymptom.bloating.rawValue, CycleSymptom.appetite.rawValue],
            key(0): [CycleSymptom.appetite.rawValue],
        ]
        d.cycle = c

        // Sleep: the last 7 nights, a little short on average.
        var s = SleepLog()
        let nights: [(Int, Double, Int)] = [(6, 7.5, 4), (5, 6.0, 3), (4, 6.5, 3), (3, 7.0, 4), (2, 5.5, 2), (1, 6.75, 3), (0, 7.25, 4)]
        s.entries = nights.map { n in SleepEntry(day: key(n.0), hours: n.1, quality: n.2) }
        s.reminderOn = true
        s.hour = 22
        s.minute = 30
        d.sleep = s

        // The neck on the demo measurements (for the body-fat estimate).
        let necks: [Double] = [31.5, 31.2, 31.0]
        for i in d.measurements.indices {
            d.measurements[i].neck = i < necks.count ? necks[i] : 31.0
        }
    }
}
