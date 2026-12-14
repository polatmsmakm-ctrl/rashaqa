import SwiftUI
import Charts

/// Wraps an exercise id for `.sheet(item:)`.
struct ExerciseRef: Identifiable, Hashable {
    let id: String
}

/// One exercise over time: chart of the top weight and the estimated 1RM, all-time records,
/// a plateau hint, and the past sessions. Shown as a sheet.
struct ExerciseProgressView: View {
    let exerciseId: String
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                ExerciseProgressContent(exerciseId: exerciseId)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("تقدّم التمرين")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } }
            }
        }
    }
}

private struct ExerciseProgressContent: View {
    let exerciseId: String
    @EnvironmentObject var store: Store

    var body: some View {
        let history = store.exerciseHistory(exerciseId)
        let ex = store.exerciseInfo(exerciseId)
        VStack(alignment: .leading, spacing: 16) {
            ProgressHeader(name: ex?.name ?? exerciseId, en: ex?.en ?? "", muscle: ex?.muscle ?? "", history: history)
            if history.isEmpty {
                Text(gw("لم تسجّلي أوزانًا لهذا التمرين بعد. اكتبي الوزن والتكرارات في كل جولة وضعي علامة «تم»، وسيظهر تقدّمكِ هنا.",
                        "لم تسجّل أوزانًا لهذا التمرين بعد. اكتب الوزن والتكرارات في كل جولة وضع علامة «تم»، وسيظهر تقدّمك هنا."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .card()
            } else {
                RecordTiles(records: store.exerciseRecords(history))
                ProgressChartCard(history: history)
                if store.isPlateau(history) && !store.deloadActive {
                    PlateauCard(exercise: ex)
                }
                SessionList(history: history)
            }
        }
    }
}

private struct ProgressHeader: View {
    let name: String
    let en: String
    let muscle: String
    let history: [DayBest]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(name).font(.title3.bold())
            if !en.isEmpty {
                Text(en).font(.caption).foregroundStyle(.secondary)
            }
            if let first = history.first, let last = history.last, history.count >= 2 {
                let change = last.topWeight - first.topWeight
                let text = change > 0
                    ? gw("زدتِ ", "زدتَ ") + Fmt.n(change, digits: 2) + " كغ منذ " + Fmt.shortDate(first.date)
                    : "الوزن الأعلى ثابت منذ " + Fmt.shortDate(first.date)
                Label(text, systemImage: change > 0 ? "arrow.up.right.circle.fill" : "equal.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(change > 0 ? Theme.good : Theme.carbs)
            }
            if !muscle.isEmpty {
                Text(muscle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Theme.soft, in: Capsule())
            }
        }
        .card()
    }
}

private struct RecordTiles: View {
    let records: ExerciseRecords

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("الأرقام القياسية", systemImage: "trophy.fill")
                .font(.headline)
                .foregroundStyle(Theme.carbs)
            HStack(spacing: 10) {
                tile("أثقل وزن",
                     records.heaviest.map { TrainingMath.setText($0.topWeight, $0.topReps) } ?? "—",
                     records.heaviest.map { Fmt.shortDate($0.date) } ?? "")
                tile("أفضل 1RM تقديري",
                     records.bestE1RM.map { Fmt.n($0.e1rm, digits: 1) + " كغ" } ?? "—",
                     records.bestE1RM.map { TrainingMath.setText($0.bestWeight, $0.bestReps) } ?? "")
            }
            HStack(spacing: 10) {
                tile("أعلى حجم في جلسة",
                     records.bestVolume.map { TrainingStats.volumeText($0.volume) } ?? "—",
                     records.bestVolume.map { Fmt.shortDate($0.date) } ?? "")
                tile("الجلسات", Fmt.int(records.sessions), "بأوزان مسجّلة")
            }
        }
        .card()
    }

    private func tile(_ title: String, _ value: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value)
                .font(.headline)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(note).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct ProgressChartCard: View {
    let history: [DayBest]

    private struct Point: Identifiable {
        let id: String
        let date: Date
        let kg: Double
        let series: String
    }

    static let weightSeries = "الوزن الأعلى"
    static let e1rmSeries = "1RM التقديري"

    var body: some View {
        let points: [Point] = history.flatMap { h -> [Point] in
            [Point(id: h.day + "w", date: h.date, kg: h.topWeight, series: ProgressChartCard.weightSeries),
             Point(id: h.day + "e", date: h.date, kg: h.e1rm, series: ProgressChartCard.e1rmSeries)]
        }
        let values: [Double] = points.map { $0.kg }
        let minValue: Double = values.min() ?? 0
        let maxValue: Double = values.max() ?? 10
        let lo: Double = max(0, ((minValue - 5) / 5).rounded(.down) * 5)
        let hi: Double = ((maxValue + 5) / 5).rounded(.up) * 5
        VStack(alignment: .leading, spacing: 10) {
            Text("التقدّم مع الوقت").font(.headline)
            if history.count >= 2 {
                chart(points, lo: lo, hi: max(hi, lo + 5))
            } else {
                Text(gw("سجّلي هذا التمرين في جلسة أخرى ليظهر الرسم.", "سجّل هذا التمرين في جلسة أخرى ليظهر الرسم."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Text("الـ1RM التقديري هو أقصى وزن يمكن رفعه مرة واحدة، محسوبًا من أفضل جولة (معادلة Epley).")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .card()
    }

    private func chart(_ points: [Point], lo: Double, hi: Double) -> some View {
        Chart(points) { p in
            LineMark(x: .value("التاريخ", p.date), y: .value("كغ", p.kg))
                .foregroundStyle(by: .value("النوع", p.series))
                .interpolationMethod(.catmullRom)
                .lineStyle(StrokeStyle(lineWidth: 3))
            PointMark(x: .value("التاريخ", p.date), y: .value("كغ", p.kg))
                .foregroundStyle(by: .value("النوع", p.series))
        }
        .chartForegroundStyleScale([ProgressChartCard.weightSeries: Theme.primary,
                                    ProgressChartCard.e1rmSeries: Theme.carbs])
        .chartLegend(position: .top, alignment: .leading)
        .chartYScale(domain: lo...hi)
        .frame(height: 220)
        .environment(\.layoutDirection, .leftToRight)
    }
}

private struct PlateauCard: View {
    let exercise: Exercise?
    @EnvironmentObject var store: Store

    var body: some View {
        let alts: [Exercise] = exercise.map { store.exerciseAlternatives($0, in: nil) } ?? []
        VStack(alignment: .leading, spacing: 10) {
            Label("الوزن ثابت منذ 3 أسابيع", systemImage: "equal.circle.fill")
                .font(.headline)
                .foregroundStyle(Theme.upper)
            Text(gw("هذا طبيعي ويحدث للجميع. جرّبي واحدة من هذه الأفكار في الأسابيع القادمة:",
                    "هذا طبيعي ويحدث للجميع. جرّب واحدة من هذه الأفكار في الأسابيع القادمة:"))
                .font(.subheadline)
            idea("1", gw("زيدي التكرارات أولًا: بالوزن نفسه، أضيفي تكرارًا أو اثنين حتى تصلي إلى أعلى العدد في كل الجولات، ثم زيدي الوزن.",
                         "زد التكرارات أولًا: بالوزن نفسه، أضف تكرارًا أو اثنين حتى تصل إلى أعلى العدد في كل الجولات، ثم زد الوزن."))
            idea("2", gw("غيّري نطاق التكرارات 3-4 أسابيع: 6-8 تكرارات بوزن أثقل، أو 12-15 بوزن أخف وحركة أبطأ.",
                         "غيّر نطاق التكرارات 3-4 أسابيع: 6-8 تكرارات بوزن أثقل، أو 12-15 بوزن أخف وحركة أبطأ."))
            idea("3", alts.isEmpty
                 ? gw("استبدلي التمرين ببديل يعمل على العضلة نفسها لبضعة أسابيع.", "استبدل التمرين ببديل يعمل على العضلة نفسها لبضعة أسابيع.")
                 : gw("استبدلي التمرين ببديل لبضعة أسابيع (زر «بديل» في صفحة التمرين): ", "استبدل التمرين ببديل لبضعة أسابيع (زر «بديل» في صفحة التمرين): ")
                    + alts.map { $0.name }.joined(separator: "، ") + ".")
            Text(gw("وتأكّدي من النوم الكافي والبروتين، فهما جزء من التقدّم.", "وتأكّد من النوم الكافي والبروتين، فهما جزء من التقدّم."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.upper.opacity(0.12), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func idea(_ n: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(n)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Theme.upper, in: Circle())
            Text(text).font(.subheadline)
        }
    }
}

private struct SessionList: View {
    let history: [DayBest]

    private struct Row: Identifiable {
        let item: DayBest
        let record: Bool
        var id: String { item.day }
    }

    /// Newest first; a day is marked when it beat every day before it.
    private func rows() -> [Row] {
        var out: [Row] = []
        var bestW = 0.0
        var bestE = 0.0
        for (i, h) in history.enumerated() {
            let rec = i > 0 && (h.topWeight > bestW + 0.001 || h.e1rm > bestE + 0.05)
            out.append(Row(item: h, record: rec))
            bestW = max(bestW, h.topWeight)
            bestE = max(bestE, h.e1rm)
        }
        return Array(out.reversed())
    }

    var body: some View {
        let shown: [Row] = rows()
        VStack(alignment: .leading, spacing: 10) {
            Text("الجلسات السابقة").font(.headline)
            ForEach(shown) { r in
                SessionRow(item: r.item, record: r.record)
                if r.id != shown.last?.id { Divider() }
            }
        }
        .card()
    }
}

private struct SessionRow: View {
    let item: DayBest
    let record: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Fmt.longDate(item.date)).font(.subheadline.weight(.semibold))
                Text(Fmt.int(item.sets) + " جولات · الحجم " + TrainingStats.volumeText(item.volume))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 2) {
                HStack(spacing: 4) {
                    if record { Text("🏆").font(.caption) }
                    Text(TrainingMath.setText(item.topWeight, item.topReps))
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                }
                Text("1RM " + Fmt.n(item.e1rm, digits: 1))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }
}
