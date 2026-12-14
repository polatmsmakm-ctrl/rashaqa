import SwiftUI

/// The motivation card of the Today screen: her logging streak with a living flame, the badge she
/// is closest to, and a short encouraging line that changes every few seconds. A tap opens
/// «الإنجازات».
struct MotivationCard: View {
    @EnvironmentObject var store: Store
    @State private var open = false

    var body: some View {
        let board = AwardBoard(store)
        Button { open = true } label: {
            VStack(alignment: .leading, spacing: 12) {
                MotivationStreakRow(stats: board.stats, unlocked: board.unlockedCount)
                if let next = board.next {
                    MotivationNextRow(item: next)
                }
                MotivationLine()
            }
            .card()
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $open) { AwardsView() }
    }
}

private struct MotivationStreakRow: View {
    let stats: AwardStats
    let unlocked: Int

    var body: some View {
        let current = stats.foodRun.current
        HStack(spacing: 12) {
            AnimatedFlame(active: current > 0, size: 28)
                .frame(width: 50, height: 50)
                .background(Color.orange.opacity(current > 0 ? 0.14 : 0.06), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(current > 0 ? AwardText.days(current) + " متتالية" : gw("ابدئي سلسلتكِ اليوم", "ابدأ سلسلتك اليوم"))
                    .font(.headline)
                    .monospacedDigit()
                Text(MotivationText.streakHint(stats))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            VStack(spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: "medal.fill").foregroundStyle(Theme.carbs)
                    Text(Fmt.int(unlocked)).monospacedDigit()
                }
                .font(.headline)
                Text("وسامًا")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Image(systemName: "chevron.forward")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
    }
}

private struct MotivationNextRow: View {
    let item: AwardItem

    var body: some View {
        HStack(spacing: 10) {
            AwardMedal(icon: item.award.icon, color: item.award.group.color, unlocked: false, size: 34)
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("الوسام القادم: " + item.award.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 4)
                    Text(item.award.progressText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .lineLimit(1)
                }
                Bar(progress: item.award.progress, color: item.award.group.color, height: 6)
            }
        }
        .padding(10)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// A short line in Modern Standard Arabic that changes every 8 seconds.
struct MotivationLine: View {
    var body: some View {
        TimelineView(.periodic(from: Date(), by: 8)) { context in
            let lines = MotivationText.lines()
            let i = MotivationText.index(context.date, count: lines.count)
            ZStack(alignment: .leading) {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(Theme.primary)
                    Text(lines[i])
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .id(i)
                .transition(.opacity)
            }
            .font(.footnote.weight(.medium))
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(.easeInOut(duration: 0.6), value: i)
        }
    }
}

enum MotivationText {
    static func lines() -> [String] {
        [
            gw("كل يوم تسجّلين فيه خطوة إلى هدفكِ.", "كل يوم تسجّل فيه خطوة إلى هدفك."),
            "الاستمرار أهم من الكمال.",
            gw("جسمكِ يتغيّر حتى حين لا يتحرّك الميزان.", "جسمك يتغيّر حتى حين لا يتحرّك الميزان."),
            gw("تمرين اليوم هو قوّتكِ غدًا.", "تمرين اليوم هو قوّتك غدًا."),
            "خطوات صغيرة كل يوم تصنع فرقًا كبيرًا.",
            gw("أنتِ أقوى مما تظنين.", "أنت أقوى مما تظن."),
            gw("البروتين صديق عضلاتكِ، فلا تنسيه.", "البروتين صديق عضلاتك، فلا تنسه."),
            gw("كوب ماء الآن؟ جسمكِ سيشكركِ.", "كوب ماء الآن؟ جسمك سيشكرك."),
            gw("لا تقارني بدايتكِ بنهاية غيركِ.", "لا تقارن بدايتك بنهاية غيرك."),
            gw("يوم متعثّر لا يُلغي أسبوعًا جيدًا. تابعي.", "يوم متعثّر لا يُلغي أسبوعًا جيدًا. تابع."),
            "النوم الجيد جزء من التمرين.",
            gw("فخورون بكِ، واصلي!", "فخورون بك، واصل!"),
        ]
    }

    /// Changes every 8 seconds, and starts at a different line each day.
    static func index(_ date: Date, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let day = Fmt.calendar.ordinality(of: .day, in: .year, for: date) ?? 0
        let tick = Int(date.timeIntervalSinceReferenceDate / 8)
        return abs(day * 5 + tick) % count
    }

    /// The line under the streak.
    static func streakHint(_ s: AwardStats) -> String {
        let current = s.foodRun.current
        if current == 0 {
            return gw("سجّلي وجبة اليوم لتبدأ سلسلتكِ.", "سجّل وجبة اليوم لتبدأ سلسلتك.")
        }
        if !s.loggedToday {
            return gw("سجّلي اليوم لكي لا تنقطع السلسلة.", "سجّل اليوم لكي لا تنقطع السلسلة.")
        }
        if let next = [3, 7, 14, 30, 100].first(where: { $0 > current }) {
            return gw("أحسنتِ! بقي ", "أحسنت! بقي ") + AwardText.days(next - current) + " على وسام " + AwardText.days(next) + "."
        }
        return gw("سلسلة مذهلة! حافظي عليها.", "سلسلة مذهلة! حافظ عليها.")
    }

    /// "سلسلة 5 أيام"
    static func streakShort(_ s: AwardStats) -> String {
        let current = s.foodRun.current
        return current > 0 ? "سلسلة " + AwardText.days(current) : "لا سلسلة الآن"
    }
}
