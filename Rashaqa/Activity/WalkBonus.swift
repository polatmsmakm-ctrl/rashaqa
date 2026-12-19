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
        guard enabled, counter.status == .ready, counter.today > baseline else { return 0 }
        let share = Double(counter.today - baseline) / Double(counter.today)
        return (burned(counter, person: person) * share).rounded()
    }
}

/// «سرعة المشي والحرق» on the steps screen: today's average speed, how the day split between
/// slow, ordinary and brisk walking (from the phone's pace hour by hour), and the switch that
/// adds walking to the daily need.
struct StepsPaceCard: View {
    @ObservedObject var counter: StepCounter
    let person: WalkBody
    @AppStorage(WalkBonus.key) private var addToNeed = true

    private struct Share: Identifiable {
        let pace: WalkPace
        var minutes: Double = 0
        var kcal: Double = 0
        var id: String { pace.rawValue }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("سرعة المشي والحرق", systemImage: "speedometer")
                .font(.headline)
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
