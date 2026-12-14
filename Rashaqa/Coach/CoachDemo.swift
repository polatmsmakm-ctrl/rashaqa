import Foundation

/// Two made-up trainees for the `-screen coach` screenshot. In memory only.
enum CoachDemo {
    static func trainees(now: Date = Date()) -> [CoachShare] {
        [
            make(id: "demo-sara", name: "سارة", age: 31, height: 160, goal: .lose, goalWeight: 62,
                 start: 74.2, weeklyChange: -0.45, kcal: 1650, protein: 120, planned: 4, logged: 24, trained: 13,
                 waist: [82, 80.5, 79], hips: [104, 103, 102], now: now),
            make(id: "demo-reem", name: "ريم", age: 26, height: 165, goal: .gain, goalWeight: 60,
                 start: 53.0, weeklyChange: 0.22, kcal: 2150, protein: 105, planned: 4, logged: 18, trained: 10,
                 waist: [64, 64.5, 64.5], hips: [88, 89.5, 91], now: now),
        ]
    }

    private static func make(id: String, name: String, age: Int, height: Double, goal: Goal, goalWeight: Double,
                             start: Double, weeklyChange: Double, kcal: Double, protein: Double, planned: Int,
                             logged: Int, trained: Int, waist: [Double], hips: [Double], now: Date) -> CoachShare {
        func key(_ back: Int) -> String { Fmt.dayKey(Fmt.addDays(now, -back)) }
        let iso = ISO8601DateFormatter()
        var s = CoachShare(id: id, exported: iso.string(from: Fmt.addDays(now, -1)), name: name, sex: Sex.female.rawValue,
                           age: age, height: height, goal: goal.rawValue, goalTitle: goal.title, goalWeight: goalWeight,
                           kcalTarget: kcal, proteinTarget: protein, plannedPerWeek: planned)
        // two weigh-ins a week for 8 weeks, with a little day-to-day noise
        let noise: [Double] = [0.2, -0.1, 0.3, 0.0, -0.2, 0.1, 0.2, -0.1]
        var weights: [CoachShare.Weight] = []
        for week in 0..<8 {
            for half in 0..<2 {
                let back = (7 - week) * 7 + (1 - half) * 3 + 1
                let kg = start + weeklyChange * (Double(week) + Double(half) * 0.45) + noise[(week + half) % noise.count]
                weights.append(CoachShare.Weight(day: key(back), kg: (kg * 10).rounded() / 10))
            }
        }
        s.weights = weights
        var measures: [CoachShare.Measure] = []
        for i in 0..<min(waist.count, hips.count) {
            measures.append(CoachShare.Measure(day: key(28 - i * 14 + 1), waist: waist[i], hips: hips[i],
                                               thigh: nil, arm: nil, neck: 31))
        }
        s.measurements = measures
        var days: [CoachShare.Day] = []
        for back in (1...28).reversed() {
            let ate = back % 7 != 3 && days.filter({ $0.kcal > 0 }).count < logged
            let k: Double = ate ? kcal + Double((back * 37) % 220) - 110 : 0
            days.append(CoachShare.Day(day: key(back), kcal: k, p: ate ? protein - Double((back * 13) % 30) : 0,
                                       c: ate ? k * 0.45 / 4 : 0, f: ate ? k * 0.3 / 9 : 0, water: ate ? 2000 : nil))
        }
        s.days = days
        var sessions: [CoachShare.Session] = []
        for i in 0..<trained {
            sessions.append(CoachShare.Session(day: key(1 + i * 2), title: i % 2 == 0 ? "الجزء السفلي" : "الجزء العلوي"))
        }
        s.sessions = sessions
        s.checkIns = [
            CoachShare.Check(day: key(8), rate: weeklyChange, avgWeight: weights.last?.kg, oldKcal: kcal, newKcal: kcal,
                             applied: false, note: "معدّل ضمن المطلوب."),
        ]
        s.bodyFat = goal == .lose ? 31.4 : 23.1
        return s
    }
}
