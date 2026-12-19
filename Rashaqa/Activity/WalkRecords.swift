import SwiftUI

// MARK: - Personal records

/// «أرقامك القياسية»: the longest, farthest, fastest and most-burning walks, the fastest
/// kilometre, the best day and the longest run of days on goal.
struct WalkRecords {
    var walks = 0
    var longest: (seconds: TimeInterval, date: Date)? = nil
    var farthest: (metres: Double, date: Date)? = nil
    var fastest: (kmh: Double, date: Date)? = nil
    var mostKcal: (kcal: Double, date: Date)? = nil
    var fastestKm: (seconds: TimeInterval, date: Date)? = nil
    var bestDay: (steps: Int, date: Date)? = nil
    var bestStreak = 0
    var streak = 0

    /// Her step goal as saved in the settings.
    static var stepGoal: Int {
        let raw = UserDefaults.standard.integer(forKey: StepGoal.key)
        return StepGoal.clamp(raw > 0 ? raw : StepGoal.standard)
    }

    static func make(walks: [WalkRecord], log: ActivityLog, person: WalkBody) -> WalkRecords {
        let goal = stepGoal
        var r = WalkRecords()
        r.walks = walks.count
        for w in walks {
            let n = WalkSessionMath.record(w, person: person)
            if w.seconds > (r.longest?.seconds ?? 0) { r.longest = (w.seconds, w.start) }
            if n.metres > (r.farthest?.metres ?? 0) { r.farthest = (n.metres, w.start) }
            if n.kcal > (r.mostKcal?.kcal ?? 0) { r.mostKcal = (n.kcal, w.start) }
            if (w.plan?.mode ?? .free) != .treadmill, n.metres >= 1000, let v = n.kmh, v > (r.fastest?.kmh ?? 0) {
                r.fastest = (v, w.start)
            }
            if let route = w.route {
                for s in WalkRouteMath.splits(route) where s.metres >= 1000 && s.seconds > 0 {
                    if s.seconds < (r.fastestKm?.seconds ?? .infinity) { r.fastestKm = (s.seconds, w.start) }
                }
            }
        }
        let keys = log.days.keys.sorted()
        var run = 0
        var previous: Date? = nil
        for k in keys {
            guard let day = log.days[k], let date = Fmt.date(k) else { continue }
            if day.steps > (r.bestDay?.steps ?? 0) { r.bestDay = (day.steps, date) }
            if day.steps >= goal {
                if let p = previous, Fmt.calendar.dateComponents([.day], from: Fmt.calendar.startOfDay(for: p),
                                                                 to: Fmt.calendar.startOfDay(for: date)).day == 1 {
                    run += 1
                } else {
                    run = 1
                }
                previous = date
                r.bestStreak = max(r.bestStreak, run)
            } else {
                run = 0
                previous = nil
            }
        }
        // the streak still running: it ends today or yesterday
        if let p = previous {
            let gap = Fmt.calendar.dateComponents([.day], from: Fmt.calendar.startOfDay(for: p),
                                                  to: Fmt.calendar.startOfDay(for: Date())).day ?? 99
            r.streak = gap <= 1 ? run : 0
        }
        return r
    }

    /// A little party when the walk she just ended beats one of her records.
    static func celebrate(_ w: WalkRecord, before: WalkRecords, person: WalkBody) {
        guard before.walks > 0 else {
            Celebrations.shared.show(Celebration(kind: .achievement, title: "أول مشية مسجّلة!",
                                                 subtitle: "بداية حلوة، كمّل", icon: "figure.walk"))
            return
        }
        let n = WalkSessionMath.record(w, person: person)
        if n.metres > (before.farthest?.metres ?? .infinity) {
            Celebrations.shared.show(Celebration(kind: .record, title: "أبعد مشية لك!",
                                                 subtitle: WalkFmt.km(n.metres) + " كم", icon: "map.fill"))
        } else if w.seconds > (before.longest?.seconds ?? .infinity) {
            Celebrations.shared.show(Celebration(kind: .record, title: "أطول مشية لك!",
                                                 subtitle: WalkFmt.duration(w.seconds), icon: "timer"))
        } else if n.kcal > (before.mostKcal?.kcal ?? .infinity) {
            Celebrations.shared.show(Celebration(kind: .record, title: "أكثر حرق في مشية!",
                                                 subtitle: WalkFmt.kcal(n.kcal) + " سعرة", icon: "flame.fill"))
        } else if let v = n.kmh, n.metres >= 1000, (w.plan?.mode ?? .free) != .treadmill,
                  v > (before.fastest?.kmh ?? .infinity) {
            Celebrations.shared.show(Celebration(kind: .record, title: "أسرع مشية لك!",
                                                 subtitle: String(format: "%.1f", v) + " كم/س", icon: "hare.fill"))
        }
    }
}

struct WalkRecordsCard: View {
    @EnvironmentObject var store: Store
    @ObservedObject var walk: WalkTracker
    let person: WalkBody

    var body: some View {
        let log: ActivityLog = store.demo ? ActivityDemo.log : store.d.activity
        let walks: [WalkRecord] = store.demo ? walk.demoWalks + log.walks : log.walks
        let r = WalkRecords.make(walks: walks, log: log, person: person)
        let v = WalkRecordTexts(r)
        return VStack(alignment: .leading, spacing: 12) {
            Label("أرقامك القياسية", systemImage: "trophy.fill")
                .font(.headline)
                .foregroundStyle(Theme.carbs)
            if r.walks == 0 && r.bestDay == nil {
                Text("سجّل مشياتك وتطلع هنا أطول وأبعد وأسرع مشية لك، ونحتفل معك إذا كسرت رقمك.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        WalkRecordTile(icon: "map.fill", title: "أبعد مشية", value: v.farthest, date: r.farthest?.date)
                        WalkRecordTile(icon: "timer", title: "أطول مشية", value: v.longest, date: r.longest?.date)
                    }
                    HStack(spacing: 8) {
                        WalkRecordTile(icon: "hare.fill", title: "أسرع مشية", value: v.fastest, date: r.fastest?.date)
                        WalkRecordTile(icon: "stopwatch.fill", title: "أسرع كيلو", value: v.fastestKm, date: r.fastestKm?.date)
                    }
                    HStack(spacing: 8) {
                        WalkRecordTile(icon: "flame.fill", title: "أكثر حرق", value: v.mostKcal, date: r.mostKcal?.date)
                        WalkRecordTile(icon: "shoeprints.fill", title: "أكثر يوم خطوات", value: v.bestDay, date: r.bestDay?.date)
                    }
                    HStack(spacing: 8) {
                        WalkRecordTile(icon: "flame.circle.fill", title: "سلسلتك الحالية",
                                       value: r.streak > 0 ? WalkFmt.dayCount(r.streak) : "—", date: nil)
                        WalkRecordTile(icon: "crown.fill", title: "أطول سلسلة",
                                       value: r.bestStreak > 0 ? WalkFmt.dayCount(r.bestStreak) : "—", date: nil)
                    }
                }
                Text(gw("السلسلة = أيام ورا بعض وصلتي فيها هدف خطواتك.", "السلسلة = أيام ورا بعض وصلت فيها هدف خطواتك."))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .card()
    }
}

private struct WalkRecordTexts {
    let farthest: String?
    let longest: String?
    let fastest: String?
    let fastestKm: String?
    let mostKcal: String?
    let bestDay: String?

    init(_ r: WalkRecords) {
        farthest = r.farthest.map { (x) -> String in WalkFmt.km(x.metres) + " كم" }
        longest = r.longest.map { (x) -> String in WalkFmt.duration(x.seconds) }
        fastest = r.fastest.map { (x) -> String in String(format: "%.1f", x.kmh) + " كم/س" }
        fastestKm = r.fastestKm.map { (x) -> String in WalkFmt.clock(x.seconds) }
        mostKcal = r.mostKcal.map { (x) -> String in WalkFmt.kcal(x.kcal) + " سعرة" }
        bestDay = r.bestDay.map { (x) -> String in StepFmt.steps(x.steps) }
    }
}

private struct WalkRecordTile: View {
    let icon: String
    let title: String
    let value: String?
    let date: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Label(title, systemImage: icon)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value ?? "—")
                .font(.headline)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let d = date {
                Text(WalkFmt.dayName(d))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Theme.carbs.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - One walk in full

/// A finished walk: the route on a map, every number, kilometre by kilometre, and how it felt.
struct WalkDetailView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let walk: WalkRecord
    let person: WalkBody

    var body: some View {
        let n = WalkSessionMath.record(walk, person: person)
        let mode: WalkMode = walk.plan?.mode ?? .free
        let splits: [WalkSplit] = walk.route.map { WalkRouteMath.splits($0) } ?? []
        let rows: [(String, String)] = WalkDetailView.rows(walk, n)
        return NavigationStack {
            List {
                if let route = walk.route, route.count >= 2 {
                    Section {
                        WalkRouteMap(points: route)
                            .frame(height: 260)
                            .listRowInsets(EdgeInsets())
                    }
                }
                Section {
                    ForEach(Array(rows.enumerated()), id: \.offset) { item in
                        HStack {
                            Text(item.element.0)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(item.element.1)
                                .font(.body.weight(.semibold))
                                .monospacedDigit()
                        }
                    }
                } header: {
                    Label(mode.title, systemImage: mode.icon)
                }
                if !splits.isEmpty {
                    Section {
                        ForEach(splits) { s in
                            WalkSplitRow(split: s, best: splits.filter { $0.metres >= 1000 }.map { $0.seconds }.min())
                        }
                    } header: {
                        Text("كيلو بكيلو")
                    }
                }
                if let r = walk.rating {
                    Section {
                        WalkAdviceSummary(walk: walk, rating: r)
                    } header: {
                        Text("كيف كانت")
                    }
                }
            }
            .navigationTitle(WalkFmt.dayName(walk.start) + " · " + WalkFmt.time(walk.start))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } }
            }
        }
    }

    static func rows(_ w: WalkRecord, _ n: (metres: Double, estimated: Bool, kmh: Double?, kcal: Double)) -> [(String, String)] {
        var out: [(String, String)] = []
        out.append(("وقت المشي", WalkFmt.duration(w.seconds)))
        if let p = w.paused, p >= 30 { out.append(("الاستراحات", WalkFmt.duration(p))) }
        out.append(("الخطوات", StepFmt.steps(w.steps)))
        out.append(("المسافة", (n.estimated ? "≈ " : "") + WalkFmt.km(n.metres) + " كم"))
        if let v = n.kmh {
            out.append(("السرعة", String(format: "%.1f", v) + " كم/س · " + WalkPace.of(kmh: v).title))
            out.append(("الوتيرة", WalkFmt.pace(seconds: w.seconds, metres: n.metres) + " دقيقة/كم"))
        }
        out.append(("الحرق", WalkFmt.kcal(n.kcal) + " سعرة"))
        if w.seconds >= 60 {
            let perMin: Double = n.kcal / (w.seconds / 60)
            out.append(("الحرق بالدقيقة", Fmt.n(perMin, digits: 1) + " سعرة"))
        }
        if let plan = w.plan {
            if plan.mode == .treadmill {
                out.append(("الميلان", Fmt.n(plan.incline) + "%"))
            }
            if plan.mode == .intervals {
                let set: String = String(plan.fastMinutes) + " سريع + " + String(plan.slowMinutes) + " بطيء"
                out.append(("الجولات", set + " × " + String(plan.sets)))
            }
            if plan.loadKg > 0 { out.append(("وزن إضافي", Fmt.n(plan.loadKg) + " كغ")) }
            if let g = plan.goal {
                let goal: String = g.kind.text(g.value) + " " + g.kind.unit
                out.append(("الهدف", goal + ((w.goalMet ?? false) ? " ✅" : "")))
            }
        }
        if let up = w.floorsUp { out.append(("طوابق صعود", String(up))) }
        if let down = w.floorsDown { out.append(("طوابق نزول", String(down))) }
        if let route = w.route {
            let c = WalkRouteMath.climb(route)
            if c.up >= 3 { out.append(("الطلعات", Fmt.n(c.up) + " م")) }
        }
        return out
    }
}

private struct WalkSplitRow: View {
    let split: WalkSplit
    let best: TimeInterval?

    var body: some View {
        let full: Bool = split.metres >= 1000
        let label: String = full ? "كيلو " + String(split.km) : "آخر " + Fmt.n(split.metres) + " م"
        let isBest: Bool = full && best != nil && split.seconds <= (best ?? 0)
        let speed: String = split.kmh.map { String(format: "%.1f", $0) + " كم/س" } ?? ""
        return HStack {
            Text(label)
            if isBest {
                Image(systemName: "bolt.fill")
                    .foregroundStyle(Theme.carbs)
            }
            Spacer()
            Text(speed)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(WalkFmt.clock(split.seconds))
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .frame(width: 70, alignment: .trailing)
        }
    }
}

private struct WalkAdviceSummary: View {
    let walk: WalkRecord
    let rating: Int

    var body: some View {
        let advice = WalkAdvice.suggest(walk, rating: rating)
        return VStack(alignment: .leading, spacing: 6) {
            Text(WalkAdvice.ratingTitle(rating))
                .font(.headline)
            Text(advice.text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}
