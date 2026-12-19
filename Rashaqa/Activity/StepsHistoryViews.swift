import SwiftUI

// MARK: - Today by the hour

/// Steps in each hour of today: 24 small bars, midnight on the right (right-to-left).
struct StepsHoursCard: View {
    let hours: [Int]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("اليوم ساعةً بساعة", systemImage: "clock")
                    .font(.headline)
                    .foregroundStyle(Theme.good)
                Spacer()
                if let best = StepsHoursCard.busiest(hours) {
                    Text("الأنشط: " + WalkFmt.hour(best))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            if hours.isEmpty {
                Text("نقرأ خطواتك ساعةً بساعة…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                StepsHourBars(hours: hours)
                StepsHourAxis()
            }
        }
        .card()
    }

    /// The hours as read, with the hour now raised to today's live count (the hourly reading
    /// is refreshed every few minutes; the day's total moves with every step).
    static func live(_ hours: [Int], today: Int) -> [Int] {
        guard !hours.isEmpty else { return hours }
        var out = hours
        let last = out.count - 1
        let before = out.prefix(last).reduce(0, +)
        out[last] = max(out[last], today - before)
        return out
    }

    /// The hour with the most steps; nil before any step.
    static func busiest(_ hours: [Int]) -> Int? {
        var best: Int? = nil
        for (h, steps) in hours.enumerated() where steps > 0 {
            if let b = best, hours[b] >= steps { continue }
            best = h
        }
        return best
    }
}

private struct StepsHourBars: View {
    let hours: [Int]

    var body: some View {
        let top = Double(max(hours.max() ?? 0, 1))
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<24, id: \.self) { h in
                StepsHourBar(ratio: h < hours.count ? Double(hours[h]) / top : 0,
                             past: h < hours.count, now: h == hours.count - 1)
            }
        }
        .frame(height: StepsHourBar.height)
    }
}

private struct StepsHourBar: View {
    let ratio: Double
    let past: Bool
    let now: Bool

    static let height: CGFloat = 84

    var body: some View {
        let filled: CGFloat = ratio > 0 ? max(2, StepsHourBar.height * CGFloat(min(ratio, 1))) : 0
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 2)
                .fill(past ? Theme.field : Theme.field.opacity(0.4))
            RoundedRectangle(cornerRadius: 2)
                .fill(now ? Theme.good : Theme.good.opacity(0.6))
                .frame(height: filled)
        }
        .frame(maxWidth: .infinity)
    }
}

/// 12 am, 6 am, 12 pm, 6 pm under the first bar of each quarter of the day.
private struct StepsHourAxis: View {
    var body: some View {
        HStack(spacing: 0) {
            ForEach([0, 6, 12, 18], id: \.self) { h in
                Text(WalkFmt.hour(h))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

// MARK: - Last 7 days

/// The last 7 days, each with steps, km and calories, with the week's total, average, best day
/// and how many days reached the goal. `days` is oldest first, today last.
struct StepsWeekCard: View {
    let days: [StepHistoryDay]
    let target: Int
    let person: WalkBody

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("آخر 7 أيام", systemImage: "calendar")
                .font(.headline)
                .foregroundStyle(Theme.good)
            StepsWeekSummary(days: days, target: target, person: person)
            Divider()
            ForEach(Array(days.reversed())) { day in
                StepsDayRow(day: day, target: target, person: person)
            }
        }
        .card()
    }
}

private struct StepsWeekSummary: View {
    let days: [StepHistoryDay]
    let target: Int
    let person: WalkBody

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                StepsSummaryStat(title: "المجموع", value: StepFmt.steps(total), note: totalKm + " كم")
                StepsSummaryStat(title: "المتوسط اليومي", value: average, note: "للأيام الماضية")
            }
            HStack(spacing: 8) {
                StepsSummaryStat(title: "أفضل يوم", value: bestValue, note: bestName)
                StepsSummaryStat(title: gw("بلغتِ الهدف", "بلغت الهدف"), value: String(reached), note: "من 7 أيام")
            }
        }
    }

    private var total: Int { days.reduce(0) { $0 + $1.steps } }

    private var totalKm: String {
        let metres = days.reduce(0.0) { $0 + person.distance(steps: $1.steps, measured: $1.metres).metres }
        return WalkFmt.km(metres)
    }

    /// Over the finished days that have steps (today is not over yet).
    private var average: String {
        let past = days.dropLast().map { $0.steps }.filter { $0 > 0 }
        guard !past.isEmpty else { return "—" }
        return StepFmt.steps(past.reduce(0, +) / past.count)
    }

    private var best: StepHistoryDay? {
        days.filter { $0.steps > 0 }.max { $0.steps < $1.steps }
    }

    private var bestValue: String { best.map { StepFmt.steps($0.steps) } ?? "—" }

    private var bestName: String { best.map { WalkFmt.dayName($0.date) } ?? "" }

    private var reached: Int { days.filter { $0.steps >= target }.count }
}

struct StepsSummaryStat: View {
    let title: String
    let value: String
    let note: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.headline)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(note)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct StepsDayRow: View {
    let day: StepHistoryDay
    let target: Int
    let person: WalkBody

    var body: some View {
        let reached = day.steps >= target
        HStack(spacing: 10) {
            Image(systemName: reached ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(reached ? Theme.good : Color.secondary.opacity(0.4))
            VStack(alignment: .leading, spacing: 2) {
                Text(WalkFmt.dayName(day.date))
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Spacer(minLength: 0)
            Text(day.steps > 0 ? StepFmt.steps(day.steps) : "—")
                .font(.headline)
                .monospacedDigit()
        }
    }

    private var detail: String {
        guard day.steps > 0 else { return "لا خطوات مسجّلة" }
        let distance = person.distance(steps: day.steps, measured: day.metres)
        let km: String = WalkFmt.km(distance.metres)
        let kcal: String = WalkFmt.kcal(person.kcal(metres: distance.metres, kmh: day.kmh))
        let pace: String = day.kmh.map { " · " + WalkPace.of(kmh: $0).short } ?? ""
        return km + " كم · " + kcal + " سعرة" + pace
    }
}

// MARK: - Last 30 days

/// 30 bars from the saved days and the phone's 7, with a line at her goal.
struct StepsMonthCard: View {
    let days: [StepHistoryDay]
    let target: Int
    let person: WalkBody

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("آخر 30 يوماً", systemImage: "chart.bar.fill")
                .font(.headline)
                .foregroundStyle(Theme.good)
            StepsMonthBars(days: days, target: target)
            HStack {
                Text(firstLabel)
                Spacer()
                Text("اليوم")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                StepsSummaryStat(title: "المتوسط اليومي", value: average, note: "خطوة")
                StepsSummaryStat(title: "المسافة الكلية", value: totalKm, note: "كم")
                StepsSummaryStat(title: "أيام الهدف", value: String(reached), note: "من " + WalkFmt.dayCount(counted))
            }
            Text("يحتفظ الهاتف بآخر 7 أيام فقط، لذا يحفظ التطبيق خطوات كل يوم لكي يمتد سجلك إلى 30 يوماً.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }

    /// The oldest day's date, under the first bar.
    private var firstLabel: String {
        guard let first = days.first else { return "" }
        return Fmt.shortDate(first.date)
    }

    /// Days with steps; a day before she had the app (or with the phone left home) is not counted.
    private var counted: Int { days.filter { $0.steps > 0 }.count }

    private var average: String {
        let full = days.dropLast().map { $0.steps }.filter { $0 > 0 }
        guard !full.isEmpty else { return "—" }
        return StepFmt.steps(full.reduce(0, +) / full.count)
    }

    private var totalKm: String {
        let metres = days.reduce(0.0) { $0 + person.distance(steps: $1.steps, measured: $1.metres).metres }
        return WalkFmt.km(metres)
    }

    private var reached: Int { days.filter { $0.steps >= target }.count }
}

private struct StepsMonthBars: View {
    let days: [StepHistoryDay]
    let target: Int

    static let height: CGFloat = 90

    var body: some View {
        let most = days.map { $0.steps }.max() ?? 0
        let top = Double(max(most, target, 1))
        let goalY = StepsMonthBars.height * CGFloat(Double(target) / top)
        ZStack(alignment: .bottom) {
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(days) { day in
                    StepsMonthBar(ratio: Double(day.steps) / top, reached: day.steps >= target,
                                  today: Fmt.calendar.isDateInToday(day.date))
                }
            }
            Rectangle()
                .fill(Theme.good.opacity(0.5))
                .frame(height: 1)
                .offset(y: -goalY)
        }
        .frame(height: StepsMonthBars.height)
    }
}

private struct StepsMonthBar: View {
    let ratio: Double
    let reached: Bool
    let today: Bool

    var body: some View {
        let filled: CGFloat = ratio > 0 ? max(2, StepsMonthBars.height * CGFloat(min(ratio, 1))) : 0
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Theme.field)
            RoundedRectangle(cornerRadius: 3)
                .fill(reached ? Theme.good : Theme.good.opacity(today ? 0.7 : 0.4))
                .frame(height: filled)
        }
        .frame(maxWidth: .infinity)
    }
}
