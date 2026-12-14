import SwiftUI

/// «الإنجازات»: her streaks and every badge, earned in colour with the date, the rest grey with
/// how far she is. Shown as a sheet.
struct AwardsView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var selected: AwardItem? = nil
    @State private var monthly = false

    var body: some View {
        let board = AwardBoard(store)
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    AwardsHeader(board: board)
                    StreaksCard(stats: board.stats)
                    ForEach(AwardGroup.allCases) { group in
                        let items = board.items(in: group)
                        if !items.isEmpty {
                            AwardGroupGrid(group: group, items: items) { selected = $0 }
                        }
                    }
                    Button { monthly = true } label: {
                        Label("التقرير الشهري", systemImage: "calendar")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SoftButton())
                    Text(gw("الأوسمة تُحسب وحدها من تسجيلاتكِ، ولا تحتاجين إلى فعل شيء غير الاستمرار.",
                            "الأوسمة تُحسب وحدها من تسجيلاتك، ولا تحتاج إلى فعل شيء غير الاستمرار."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("الإنجازات")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } }
            }
            .sheet(item: $selected) { item in AwardDetailSheet(item: item) }
            .sheet(isPresented: $monthly) { MonthlyReportView() }
        }
    }
}

private struct AwardsHeader: View {
    let board: AwardBoard

    var body: some View {
        let total = board.items.count
        let got = board.unlockedCount
        HStack(spacing: 16) {
            ZStack {
                Ring(progress: total > 0 ? Double(got) / Double(total) : 0, color: .white,
                     track: .white.opacity(0.25), width: 10)
                Image(systemName: "medal.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 84, height: 84)
            VStack(alignment: .leading, spacing: 4) {
                Text(Fmt.int(got) + " من " + Fmt.int(total))
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text(gw("وسامًا حصلتِ عليه", "وسامًا حصلت عليه"))
                    .font(.subheadline.weight(.medium))
                    .opacity(0.85)
                if let latest = board.latest {
                    Text("آخرها: " + latest.award.title)
                        .font(.caption.weight(.semibold))
                        .opacity(0.85)
                        .lineLimit(1)
                }
            }
            .foregroundStyle(.white)
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.hero, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

// MARK: - Streaks

/// The logging streak with a living flame, her best streak, and full program weeks in a row.
struct StreaksCard: View {
    let stats: AwardStats

    var body: some View {
        let current = stats.foodRun.current
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                AnimatedFlame(active: current > 0, size: 46)
                    .frame(width: 70, height: 70)
                    .background(Color.orange.opacity(current > 0 ? 0.14 : 0.06), in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text("سلسلة التسجيل")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(current > 0 ? AwardText.days(current) + " متتالية" : gw("ابدئي سلسلتكِ اليوم", "ابدأ سلسلتك اليوم"))
                        .font(.title2.bold())
                        .monospacedDigit()
                    Text(MotivationText.streakHint(stats))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            Divider()
            HStack(spacing: 10) {
                StreakFact(icon: "flame", color: .orange, title: "أطول سلسلة",
                           value: AwardText.days(stats.foodRun.best))
                StreakFact(icon: "calendar", color: Theme.good, title: "أسابيع التمرين المتتالية",
                           value: stats.plannedPerWeek > 0 ? AwardText.weeks(stats.weekRun.current) : "—")
                StreakFact(icon: "dumbbell.fill", color: Theme.upper, title: "كل التمارين",
                           value: Fmt.int(stats.workouts.best))
            }
        }
        .card()
    }
}

private struct StreakFact: View {
    let icon: String
    let color: Color
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(color)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Text(value)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// A flame that flickers while the streak is alive; grey and still otherwise or with Reduce Motion.
struct AnimatedFlame: View {
    let active: Bool
    var size: CGFloat = 40
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !active || reduceMotion)) { context in
            let t: Double = (active && !reduceMotion) ? context.date.timeIntervalSinceReferenceDate : 0
            flame(t)
        }
        .accessibilityHidden(true)
    }

    private func flame(_ t: Double) -> some View {
        let sx = CGFloat(1 + 0.035 * sin(t * 9.1))
        let sy = CGFloat(1 + 0.07 * sin(t * 6.7) + 0.025 * sin(t * 15.3))
        let glow = CGFloat(6 + 3 * sin(t * 4.1))
        let colors: [Color] = active
            ? [Color(red: 1.0, green: 0.85, blue: 0.25), Color(red: 1.0, green: 0.5, blue: 0.1), Color(red: 0.92, green: 0.22, blue: 0.16)]
            : [Color.gray.opacity(0.5), Color.gray.opacity(0.7)]
        return Image(systemName: "flame.fill")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(LinearGradient(colors: colors, startPoint: .bottom, endPoint: .top))
            .scaleEffect(x: sx, y: sy, anchor: .bottom)
            .shadow(color: active ? Color.orange.opacity(0.55) : Color.clear, radius: glow)
    }
}

// MARK: - Badges

private struct AwardGroupGrid: View {
    let group: AwardGroup
    let items: [AwardItem]
    let select: (AwardItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(group.title).font(.headline)
                Spacer()
                Text(Fmt.int(items.filter { $0.unlocked }.count) + " من " + Fmt.int(items.count))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10, alignment: .top),
                                GridItem(.flexible(), spacing: 10, alignment: .top),
                                GridItem(.flexible(), spacing: 10, alignment: .top)],
                      spacing: 14) {
                ForEach(items) { item in
                    Button { select(item) } label: {
                        AwardCell(item: item, color: group.color)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .card()
    }
}

/// A round badge: in colour with its date when earned, grey with a progress bar when not.
struct AwardCell: View {
    let item: AwardItem
    let color: Color

    var body: some View {
        VStack(spacing: 6) {
            AwardMedal(icon: item.award.icon, color: color, unlocked: item.unlocked, size: 62)
            Text(item.award.title)
                .font(.caption.weight(.semibold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .foregroundStyle(item.unlocked ? Color.primary : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if item.unlocked {
                Text(item.date.map { Fmt.shortDate($0) } ?? "")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            } else {
                VStack(spacing: 3) {
                    Bar(progress: item.award.progress, color: color, height: 5)
                    Text(item.award.progressText)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .padding(.horizontal, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The medal itself.
struct AwardMedal: View {
    let icon: String
    let color: Color
    let unlocked: Bool
    var size: CGFloat = 62

    var body: some View {
        ZStack {
            Circle()
                .fill(unlocked
                      ? AnyShapeStyle(LinearGradient(colors: [color.opacity(0.75), color],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                      : AnyShapeStyle(Theme.field))
            Circle()
                .stroke(unlocked ? Color.white.opacity(0.55) : Color.secondary.opacity(0.15), lineWidth: 2)
                .padding(4)
            Image(systemName: icon)
                .font(.system(size: size * 0.38, weight: .bold))
                .foregroundStyle(unlocked ? Color.white : Color.secondary.opacity(0.55))
            if !unlocked {
                Image(systemName: "lock.fill")
                    .font(.system(size: size * 0.16, weight: .bold))
                    .foregroundStyle(Color.secondary)
                    .padding(5)
                    .background(Theme.card, in: Circle())
                    .offset(x: size * 0.33, y: size * 0.33)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: unlocked ? color.opacity(0.35) : Color.clear, radius: 6, y: 3)
    }
}

private struct AwardDetailSheet: View {
    let item: AwardItem
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            AwardMedal(icon: item.award.icon, color: item.award.group.color, unlocked: item.unlocked, size: 96)
                .padding(.top, 28)
            Text(item.award.title)
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            Text(item.unlocked ? item.award.done : item.award.how)
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if item.unlocked {
                if let d = item.date {
                    InfoPill(icon: "calendar", text: gw("حصلتِ عليه في ", "حصلت عليه في ") + AwardText.date(d))
                }
            } else {
                VStack(spacing: 6) {
                    Bar(progress: item.award.progress, color: item.award.group.color, height: 10)
                    Text(item.award.progressText)
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
                .padding(.horizontal, 30)
            }
            Spacer(minLength: 0)
            Button("حسنًا") { dismiss() }
                .buttonStyle(FilledButton())
        }
        .padding(20)
        .presentationDetents([.medium])
    }
}

// MARK: - Entry points

/// A row for any List section of «حسابي» that opens «الإنجازات».
struct AwardsRow: View {
    @EnvironmentObject var store: Store
    @State private var open = false

    var body: some View {
        let board = AwardBoard(store)
        Button { open = true } label: {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("الإنجازات")
                    Text(AwardText.badges(board.unlockedCount) + " من " + Fmt.int(board.items.count)
                         + " · " + MotivationText.streakShort(board.stats))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } icon: {
                Image(systemName: "medal.fill")
            }
        }
        .sheet(isPresented: $open) { AwardsView() }
    }
}
