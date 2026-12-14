import SwiftUI

/// The training log: a month calendar of the days she trained, week and day streaks, the
/// month's totals and her records per exercise. Shown in a sheet (TrainingCalendarSheet) from the Workouts tab.
struct TrainingCalendarView: View {
    @EnvironmentObject var store: Store
    @State private var month = TrainingCalendarView.firstOfMonth(Date())
    @State private var selected: String?
    @State private var progressFor: ExerciseRef?

    static func firstOfMonth(_ d: Date) -> Date {
        let c = Fmt.calendar.dateComponents([.year, .month], from: d)
        return Fmt.calendar.date(from: DateComponents(year: c.year, month: c.month, day: 1, hour: 12)) ?? d
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                MonthCard(month: $month, selected: $selected)
                if let day = selected {
                    DayDetail(day: day)
                }
                StreakCard()
                MonthTotalsCard(month: month)
                RecordsList { progressFor = ExerciseRef(id: $0) }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 40)
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle("سجلّ التمارين")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $progressFor) { ref in ExerciseProgressView(exerciseId: ref.id) }
    }
}

// MARK: - Month

private struct MonthCard: View {
    @Binding var month: Date
    @Binding var selected: String?
    @EnvironmentObject var store: Store

    private struct Cell: Identifiable {
        let id: Int
        let day: Int?
        let key: String
    }

    private var cells: [Cell] {
        let range = Fmt.calendar.range(of: .day, in: .month, for: month) ?? 1..<31
        let blanks = Fmt.weekday(month) - 1
        var out: [Cell] = []
        for i in 0..<blanks { out.append(Cell(id: -1 - i, day: nil, key: "")) }
        for d in range {
            let date = Fmt.addDays(month, d - 1)
            out.append(Cell(id: d, day: d, key: Fmt.dayKey(date)))
        }
        return out
    }

    private var title: String {
        let c = Fmt.calendar.dateComponents([.year, .month], from: month)
        return Fmt.months[(c.month ?? 1) - 1] + " " + String(c.year ?? 2000)
    }

    var body: some View {
        let trained = TrainingStats.trainedDays(store.d.sessions)
        let today = Fmt.dayKey(Date())
        let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
        VStack(spacing: 12) {
            HStack {
                Button { shift(-1) } label: { Image(systemName: "chevron.backward").frame(width: 36, height: 36) }
                Spacer()
                Text(title).font(.headline)
                Spacer()
                Button { shift(1) } label: { Image(systemName: "chevron.forward").frame(width: 36, height: 36) }
            }
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    Text(Fmt.weekdaysShort[i])
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                ForEach(cells) { cell in
                    if let n = cell.day {
                        DayCircle(number: n, trained: trained.contains(cell.key), today: cell.key == today,
                                  selected: cell.key == selected)
                            .onTapGesture {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    selected = (selected == cell.key || !trained.contains(cell.key)) ? nil : cell.key
                                }
                            }
                    } else {
                        Color.clear.frame(height: 38)
                    }
                }
            }
            HStack(spacing: 6) {
                Circle().fill(Theme.primary).frame(width: 10, height: 10)
                Text("يوم تمرين").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text(gw("اضغطي على يوم التمرين لتفاصيله", "اضغط على يوم التمرين لتفاصيله"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .card()
    }

    private func shift(_ n: Int) {
        if let m = Fmt.calendar.date(byAdding: .month, value: n, to: month) {
            withAnimation(.easeInOut(duration: 0.2)) {
                month = TrainingCalendarView.firstOfMonth(m)
                selected = nil
            }
        }
    }
}

private struct DayCircle: View {
    let number: Int
    let trained: Bool
    let today: Bool
    let selected: Bool

    var body: some View {
        Text(Fmt.int(number))
            .font(.subheadline.weight(trained ? .bold : .regular))
            .monospacedDigit()
            .foregroundStyle(trained ? Color.white : Color.primary)
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background(
                Circle()
                    .fill(trained ? Theme.primary : Color.clear)
                    .frame(width: 36, height: 36)
            )
            .overlay(
                Circle()
                    .stroke(selected ? Theme.carbs : (today ? Theme.primary : Color.clear), lineWidth: 2)
                    .frame(width: 38, height: 38)
            )
            .contentShape(Rectangle())
    }
}

private struct DayDetail: View {
    let day: String
    @EnvironmentObject var store: Store

    var body: some View {
        let sessions = store.d.sessions.filter { $0.day == day }
        let logs = store.d.setLogs[day] ?? [:]
        let done: Int = logs.values.reduce(0) { sum, sets in sum + sets.filter { s in s.done }.count }
        VStack(alignment: .leading, spacing: 8) {
            Text(Fmt.date(day).map { Fmt.longDate($0) } ?? day).font(.headline)
            ForEach(sessions) { s in
                Label(sessionTitle(s), systemImage: "checkmark.seal.fill")
                    .font(.subheadline)
                    .foregroundStyle(Theme.good)
            }
            if done > 0 {
                Text(Fmt.int(done) + " جولة منتهية").font(.caption).foregroundStyle(.secondary)
            }
        }
        .card()
    }

    private func sessionTitle(_ s: WorkoutSession) -> String {
        if let w = store.workout(s.workoutId) { return w.title + " · " + w.subtitle }
        return s.title
    }
}

// MARK: - Streaks and totals

private struct StreakCard: View {
    @EnvironmentObject var store: Store

    var body: some View {
        let days = TrainingStats.trainedDays(store.d.sessions)
        let weeks = TrainingStats.weekStreaks(days, planned: store.plannedPerWeek)
        let dayRun = TrainingStats.dayStreak(days)
        let bestDays = TrainingStats.bestDayStreak(days)
        VStack(alignment: .leading, spacing: 10) {
            Label("السلاسل", systemImage: "flame.fill")
                .font(.headline)
                .foregroundStyle(Theme.carbs)
            HStack(spacing: 10) {
                StatTile(value: Fmt.int(weeks.current), unit: "أسابيع", title: "السلسلة الحالية")
                StatTile(value: Fmt.int(weeks.best), unit: "أسابيع", title: "أفضل سلسلة")
                StatTile(value: Fmt.int(dayRun), unit: "أيام", title: "أيام متتالية")
            }
            Text(gw("الأسبوع يُحسب في السلسلة عندما تُكملين فيه ", "الأسبوع يُحسب في السلسلة عندما تُكمل فيه ")
                 + Fmt.int(max(1, store.plannedPerWeek))
                 + gw(" تمارين كما في جدولكِ. أطول سلسلة أيام: ", " تمارين كما في جدولك. أطول سلسلة أيام: ")
                 + Fmt.int(bestDays) + ".")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .card()
    }
}

private struct MonthTotalsCard: View {
    let month: Date
    @EnvironmentObject var store: Store

    var body: some View {
        let t = TrainingStats.monthTotals(store.d, prefix: TrainingStats.monthPrefix(month))
        let c = Fmt.calendar.dateComponents([.month], from: month)
        VStack(alignment: .leading, spacing: 10) {
            Text("مجموع " + Fmt.months[(c.month ?? 1) - 1]).font(.headline)
            HStack(spacing: 10) {
                StatTile(value: Fmt.int(t.sessions), unit: "تمرين", title: "الجلسات")
                StatTile(value: Fmt.int(t.sets), unit: "جولة", title: "الجولات")
                StatTile(value: TrainingStats.volumeText(t.volume), unit: "", title: "الحجم الكلي")
            }
            Text("الحجم = الوزن × التكرارات لكل جولة منتهية.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .card()
    }
}

private struct StatTile: View {
    let value: String
    let unit: String
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            Text(value)
                .font(.title3.bold())
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if !unit.isEmpty {
                Text(unit).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - Records

private struct RecordsList: View {
    @EnvironmentObject var store: Store
    var open: (String) -> Void

    private struct Item: Identifiable {
        let id: String
        let name: String
        let best: String
        let e1rm: String
    }

    private var items: [Item] {
        store.loggedExercises().compactMap { entry -> Item? in
            let r = store.exerciseRecords(store.exerciseHistory(entry.id))
            guard let heavy = r.heaviest, let e = r.bestE1RM else { return nil }
            let name = store.exerciseInfo(entry.id)?.name ?? entry.id
            return Item(id: entry.id, name: name, best: TrainingMath.setText(heavy.topWeight, heavy.topReps),
                        e1rm: Fmt.n(e.e1rm, digits: 1))
        }
    }

    var body: some View {
        let list: [Item] = items
        VStack(alignment: .leading, spacing: 10) {
            Label(gw("أرقامكِ القياسية", "أرقامك القياسية"), systemImage: "trophy.fill")
                .font(.headline)
                .foregroundStyle(Theme.carbs)
            if list.isEmpty {
                Text(gw("اكتبي الوزن والتكرارات في جولات التمرين لتظهر أرقامكِ هنا.",
                        "اكتب الوزن والتكرارات في جولات التمرين لتظهر أرقامك هنا."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(list) { item in
                Button { open(item.id) } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                            Text("1RM تقديري " + item.e1rm + " كغ").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 6)
                        Text(item.best)
                            .font(.subheadline.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(Theme.primary)
                        Image(systemName: "chevron.forward").font(.caption).foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if item.id != list.last?.id { Divider() }
            }
        }
        .card()
    }
}
