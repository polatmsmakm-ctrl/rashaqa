import SwiftUI

/// Walking calories added to today's need. The first 5,000 steps are left out: that much daily
/// movement is already inside her activity level (below 5,000 steps a day counts as sedentary),
/// so only the steps past it are added, at the speed she walked.
enum WalkBonus {
    static let key = "walk.addToTarget"
    static let baseline = 5000

    static var enabled: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

    /// What today's walking burned, above resting, at her average speed.
    static func burned(_ counter: StepCounter, person: WalkBody) -> Double {
        let d = person.distance(steps: counter.today, measured: counter.distance)
        return person.kcal(metres: d.metres, kmh: counter.todayKmh)
    }

    /// The calories added to today's need: the burn of the steps past the first 5,000.
    static func today(_ counter: StepCounter, person: WalkBody) -> Double {
        guard enabled, counter.status == .ready else { return 0 }
        return added(burned: burned(counter, person: person), steps: counter.today)
    }

    /// The part of a day's walking burn that goes on top of the need.
    static func added(burned: Double, steps: Int) -> Double {
        guard steps > baseline else { return 0 }
        let share = Double(steps - baseline) / Double(steps)
        return (burned * share).rounded()
    }
}

/// «سرعة المشي والحرق» on the steps screen: today's average speed, how the day split between
/// slow, ordinary and brisk walking (from the phone's pace hour by hour), and the switch that
/// adds walking to the daily need.
struct StepsPaceCard: View {
    @EnvironmentObject var store: Store
    @ObservedObject var counter: StepCounter
    let person: WalkBody
    @AppStorage(WalkBonus.key) private var addToNeed = true
    @State private var showingLog = false

    private struct Share: Identifiable {
        let pace: WalkPace
        var minutes: Double = 0
        var kcal: Double = 0
        var id: String { pace.rawValue }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("سرعة المشي والحرق", systemImage: "speedometer")
                    .font(.headline)
                Spacer()
                Button { showingLog = true } label: {
                    Label("السجل", systemImage: "list.bullet.rectangle")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderless)
            }
            if let v = counter.todayKmh {
                let pace = WalkPace.of(kmh: v)
                HStack(spacing: 8) {
                    Image(systemName: pace.icon)
                        .foregroundStyle(pace.color)
                    Text("متوسط سرعتك اليوم " + String(format: "%.1f", v) + " كم/س · " + pace.title)
                        .font(.subheadline.weight(.semibold))
                }
            }
            let shares = split
            if shares.contains(where: { $0.minutes >= 1 }) {
                VStack(spacing: 10) {
                    ForEach(shares) { s in
                        row(s)
                    }
                }
            } else {
                Text(gw("يظهر هنا كم مشيتِ ببطء أو بسرعة متوسطة أو بسرعة، بعد أن يقيس الهاتف سرعة مشيكِ.",
                        "يظهر هنا كم مشيت ببطء أو بسرعة متوسطة أو بسرعة، بعد أن يقيس الهاتف سرعة مشيك."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Divider()
            Toggle(isOn: $addToNeed) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("إضافة حرق المشي إلى احتياجي اليومي")
                        .font(.subheadline.weight(.semibold))
                    Text(bonusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .tint(Theme.primary)
            Text("الحرق تقدير حسب وزنك والمسافة وسرعة المشي (جداول Compendium of Physical Activities)، ولا يشمل ما يحرقه الجسم في الراحة لأنه محسوب في احتياجك. أول 5,000 خطوة محسوبة أصلًا في مستوى نشاطك، فيُضاف حرق ما بعدها فقط.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .card()
        .sheet(isPresented: $showingLog) {
            WalkBurnLogView(counter: counter, person: person)
                .environmentObject(store)
        }
        .onAppear {
            if Screens.take("walklog") { showingLog = true }
        }
    }

    private var bonusText: String {
        guard addToNeed else { return "متوقف: هدفك اليومي ثابت" }
        let b = WalkBonus.today(counter, person: person)
        if b > 0 { return "اليوم: +" + Fmt.n(b) + " سعرة على هدفك" }
        return "يبدأ بعد 5,000 خطوة في اليوم"
    }

    private func row(_ s: Share) -> some View {
        HStack(spacing: 12) {
            Image(systemName: s.pace.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(s.pace.color)
                .frame(width: 34, height: 34)
                .background(s.pace.color.opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text(s.pace.title)
                    .font(.subheadline.weight(.semibold))
                Text(s.pace.range)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 1) {
                Text(Fmt.n(s.minutes) + " دقيقة")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                Text(Fmt.n(s.kcal) + " سعرة")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    /// Minutes and calories at each pace, hour by hour: an hour counts at its own average speed.
    private var split: [Share] {
        var out = WalkPace.allCases.map { Share(pace: $0) }
        for i in counter.hours.indices {
            guard counter.hourKmh.indices.contains(i), let v = counter.hourKmh[i] else { continue }
            let steps = counter.hours[i]
            guard steps > 0 else { continue }
            let measured = counter.hourMetres.indices.contains(i) ? counter.hourMetres[i] : nil
            let metres = person.distance(steps: steps, measured: measured).metres
            guard let k = WalkPace.allCases.firstIndex(of: WalkPace.of(kmh: v)) else { continue }
            out[k].minutes += metres / 1000 / v * 60
            out[k].kcal += person.kcal(metres: metres, kmh: v)
        }
        return out
    }
}

// MARK: - The burn log

/// «سجل الحرق»: the last 30 days of walking, each with its steps, distance, speed, what it
/// burned and what it added to that day's need, with the week's and the month's totals.
struct WalkBurnLogView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var counter: StepCounter
    let person: WalkBody
    @AppStorage(WalkBonus.key) private var addToNeed = true

    struct Entry: Identifiable {
        let day: StepHistoryDay
        let metres: Double
        let estimated: Bool
        let burned: Double
        let added: Double
        var id: Date { day.date }
    }

    var body: some View {
        NavigationStack {
            List {
                let all = entries
                let walked = all.filter { $0.day.steps > 0 }
                Section {
                    summary(walked)
                }
                Section {
                    if walked.isEmpty {
                        Text("لا خطوات مسجّلة بعد.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(walked.reversed()) { e in
                        row(e)
                    }
                } header: {
                    Text("آخر 30 يومًا")
                } footer: {
                    Text("الحرق تقدير حسب وزنك الحالي والمسافة ومتوسط سرعة المشي في اليوم، دون ما يحرقه الجسم في الراحة. «أُضيف لاحتياجك» هو حرق ما بعد أول 5,000 خطوة.")
                }
            }
            .navigationTitle("سجل الحرق")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } }
            }
        }
    }

    private var entries: [Entry] {
        let log: ActivityLog = store.demo ? ActivityDemo.log : store.d.activity
        return StepHistory.days(30, counter: counter, log: log).map { d in
            let dist = person.distance(steps: d.steps, measured: d.metres)
            let burned = person.kcal(metres: dist.metres, kmh: d.kmh)
            return Entry(day: d, metres: dist.metres, estimated: dist.estimated, burned: burned,
                         added: WalkBonus.added(burned: burned, steps: d.steps))
        }
    }

    private func summary(_ walked: [Entry]) -> some View {
        let week = walked.filter { $0.day.date >= Fmt.addDays(Fmt.calendar.startOfDay(for: Date()), -6) }
        let weekBurn: Double = week.reduce(0) { $0 + $1.burned }
        let monthBurn: Double = walked.reduce(0) { $0 + $1.burned }
        let average: Double = walked.isEmpty ? 0 : monthBurn / Double(walked.count)
        let monthAdded: Double = walked.reduce(0) { $0 + $1.added }
        let brisk: Int = walked.filter { e in e.day.kmh.map { WalkPace.of(kmh: $0) == .brisk } ?? false }.count
        return VStack(spacing: 12) {
            HStack(spacing: 10) {
                tile("هذا الأسبوع", Fmt.n(weekBurn), "سعرة", Theme.carbs)
                tile("آخر 30 يومًا", Fmt.n(monthBurn), "سعرة", Theme.primary)
            }
            HStack(spacing: 10) {
                tile("متوسط اليوم", Fmt.n(average), "سعرة", Theme.good)
                tile("أيام المشي السريع", Fmt.int(brisk), "يوم", WalkPace.brisk.color)
            }
            if addToNeed && monthAdded > 0 {
                Label("أُضيف إلى احتياجك في 30 يومًا: " + Fmt.n(monthAdded) + " سعرة", systemImage: "plus.circle.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 4)
    }

    private func tile(_ title: String, _ value: String, _ unit: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.title3.bold())
                    .foregroundStyle(color)
                    .monospacedDigit()
                Text(unit)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func row(_ e: Entry) -> some View {
        let pace: WalkPace? = e.day.kmh.map { WalkPace.of(kmh: $0) }
        let km: String = (e.estimated ? "≈ " : "") + WalkFmt.km(e.metres) + " كم"
        let steps: String = StepFmt.steps(e.day.steps) + " خطوة"
        let speed: String = e.day.kmh.map { String(format: "%.1f", $0) + " كم/س" } ?? ""
        let paceText: String = (pace?.title ?? "") + " · " + speed
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(dayTitle(e.day.date))
                    .font(.subheadline.weight(.semibold))
                Text(steps + " · " + km)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                if let p = pace {
                    Label(paceText, systemImage: p.icon)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(p.color)
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                Text(Fmt.n(e.burned) + " سعرة")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.carbs)
                    .monospacedDigit()
                if addToNeed && e.added > 0 {
                    Text("+" + Fmt.n(e.added) + " لاحتياجك")
                        .font(.caption2)
                        .foregroundStyle(Theme.primary)
                        .monospacedDigit()
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func dayTitle(_ d: Date) -> String {
        if Fmt.calendar.isDateInToday(d) { return "اليوم" }
        if Fmt.calendar.isDateInYesterday(d) { return "أمس" }
        return Fmt.weekdays[Fmt.weekday(d) - 1] + " " + Fmt.shortDate(d)
    }
}
