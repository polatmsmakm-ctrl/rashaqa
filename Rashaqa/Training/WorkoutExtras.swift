import SwiftUI

// Pieces of the workout screen (Views/WorkoutDetailView.swift): the tools of each exercise,
// warm-up sets, the record badge, the alternatives sheet and the deload banner.

// MARK: - Tools under each exercise

struct ExerciseToolsRow: View {
    let showPlates: Bool
    var alternatives: () -> Void
    var progress: () -> Void
    var plates: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            ToolChip(title: "بديل", icon: "arrow.triangle.2.circlepath", action: alternatives)
            ToolChip(title: "التقدّم", icon: "chart.line.uptrend.xyaxis", action: progress)
            if showPlates {
                ToolChip(title: "الأقراص", icon: "scalemass.fill", action: plates)
            }
            Spacer(minLength: 0)
        }
    }
}

private struct ToolChip: View {
    let title: String
    let icon: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                Text(title)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Theme.soft, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Record badge

struct RecordBadge: View {
    var body: some View {
        HStack(spacing: 4) {
            Text("🏆")
            Text("رقم قياسي")
        }
        .font(.caption.weight(.bold))
        .foregroundStyle(Theme.carbs)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Theme.carbs.opacity(0.15), in: Capsule())
    }
}

// MARK: - Warm-up

/// Suggested warm-up sets before the first heavy compound lift, from her working weight.
struct WarmUpCard: View {
    let exercise: Exercise
    let working: Double?
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) { open.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "flame.fill").foregroundStyle(Theme.carbs)
                    Text("جولات الإحماء المقترحة").font(.subheadline.weight(.semibold))
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                WarmUpList(exercise: exercise, working: working)
                    .transition(.opacity)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.carbs.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct WarmUpList: View {
    let exercise: Exercise
    let working: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let w = working, w > 0 {
                let sets = WarmUpPlan.sets(working: w, bar: WarmUpPlan.usesBar(exercise))
                ForEach(Array(sets.enumerated()), id: \.element.id) { i, s in
                    HStack(spacing: 10) {
                        Text(Fmt.int(i + 1))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 22, height: 22)
                            .background(Theme.carbs, in: Circle())
                        Text(weightText(s))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                        Spacer(minLength: 0)
                        Text("× " + Fmt.int(s.reps))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                    }
                }
                Text(gw("ثم ابدئي جولاتكِ بوزن العمل (", "ثم ابدأ جولاتك بوزن العمل (") + Fmt.n(w, digits: 2)
                     + " كغ). الراحة بين جولات الإحماء 30-60 ثانية، ولا تُحسب من الجولات.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text(gw("لا يوجد وزن سابق لهذا التمرين. أدّي جولة خفيفة جدًا × 10، ثم جولة متوسطة × 5، قبل جولات العمل.",
                        "لا يوجد وزن سابق لهذا التمرين. أدِّ جولة خفيفة جدًا × 10، ثم جولة متوسطة × 5، قبل جولات العمل."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func weightText(_ s: WarmUpSet) -> String {
        if s.barOnly { return "البار فقط (20 كغ)" }
        if s.weight < 0.5 { return "بلا وزن" }
        return Fmt.n(s.weight, digits: 2) + " كغ"
    }
}

// MARK: - Alternatives

/// The library alternatives of an exercise, with their videos; choosing one swaps it into the
/// workout and keeps the sets and reps.
struct AlternativesSheet: View {
    let workoutId: String
    let exercise: Exercise
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let alts = store.exerciseAlternatives(exercise, in: store.workout(workoutId))
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("بدائل: " + exercise.name).font(.headline)
                        Text("تعمل على العضلة نفسها. عند الاستبدال تبقى الجولات (" + Fmt.int(exercise.sets)
                             + ") والتكرارات (" + exercise.reps + ") كما هي.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 4)
                    if alts.isEmpty {
                        Text(gw("لا توجد بدائل مقترحة لهذا التمرين. يمكنكِ إضافة أي تمرين من المكتبة بزر «تعديل».",
                                "لا توجد بدائل مقترحة لهذا التمرين. يمكنك إضافة أي تمرين من المكتبة بزر «تعديل»."))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .card()
                    }
                    ForEach(alts) { alt in
                        AlternativeCard(alt: alt, current: exercise) { swap(to: alt) }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("بديل")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } }
            }
        }
    }

    private func swap(to alt: Exercise) {
        let old = exercise
        store.updateWorkout(workoutId) { w in
            guard let i = w.exercises.firstIndex(where: { $0.id == old.id }) else { return }
            var n = alt
            n.sets = old.sets
            n.reps = old.reps
            w.exercises[i] = n
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}

private struct AlternativeCard: View {
    let alt: Exercise
    let current: Exercise
    var choose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !alt.video.isEmpty {
                VideoThumb(link: alt.video, searchName: alt.en.isEmpty ? alt.name : alt.en)
            }
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(alt.name).font(.headline)
                    if !alt.en.isEmpty {
                        Text(alt.en).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                if !alt.muscle.isEmpty {
                    Text(alt.muscle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Theme.soft, in: Capsule())
                        .lineLimit(1)
                }
            }
            if !alt.tip.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "lightbulb.fill").foregroundStyle(Theme.carbs)
                    Text(alt.tip).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Button(action: choose) {
                Label(gw("استبدلي به ", "استبدل به ") + current.name, systemImage: "arrow.triangle.2.circlepath")
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .buttonStyle(FilledButton())
        }
        .card()
    }
}

// MARK: - Deload

/// In the workout screen during the deload week.
struct DeloadBanner: View {
    @EnvironmentObject var store: Store

    var body: some View {
        if store.deloadActive {
            VStack(alignment: .leading, spacing: 8) {
                Label("أسبوع التخفيف · اليوم " + Fmt.int(store.deloadDay) + " من 7", systemImage: "leaf.fill")
                    .font(.headline)
                    .foregroundStyle(Theme.upper)
                Text(gw("هذا الأسبوع أخف: أدّي نحو 60% من الجولات بأوزانكِ المعتادة، أو كل الجولات بأوزان أخف بنحو 10%. الهدف المخفّف مكتوب في كل تمرين.",
                        "هذا الأسبوع أخف: أدِّ نحو 60% من الجولات بأوزانك المعتادة، أو كل الجولات بأوزان أخف بنحو 10%. الهدف المخفّف مكتوب في كل تمرين."))
                    .font(.subheadline)
                Button("إنهاء أسبوع التخفيف") { withAnimation { store.endDeload() } }
                    .buttonStyle(SoftButton(color: Theme.upper))
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.upper.opacity(0.12), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
    }
}

/// The lighter target of one exercise during the deload week.
struct DeloadTarget: View {
    let exercise: Exercise
    let working: Double?

    private var text: String {
        var t = "هدف التخفيف: " + Fmt.int(DeloadPlan.sets(exercise.sets)) + " من " + Fmt.int(exercise.sets) + " جولات"
        if let w = working, w > 0 {
            t += "، أو كل الجولات بـ " + Fmt.n(DeloadPlan.weight(w), digits: 2) + " كغ"
        }
        return t
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "leaf.fill").foregroundStyle(Theme.upper)
            Text(text).font(.subheadline.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Theme.upper.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// On the Workouts tab: suggests a deload week after 6+ regular weeks, or shows the one running.
struct DeloadSuggestionCard: View {
    @EnvironmentObject var store: Store

    var body: some View {
        if store.deloadActive {
            HStack(spacing: 12) {
                Image(systemName: "leaf.fill").font(.title2).foregroundStyle(Theme.upper)
                VStack(alignment: .leading, spacing: 2) {
                    Text("أسبوع التخفيف · اليوم " + Fmt.int(store.deloadDay) + " من 7").font(.headline)
                    Text("الجولات أقل أو الأوزان أخف بنحو 10%، والتمارين نفسها.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .card()
        } else if store.deloadSuggested {
            DeloadOffer(weeks: store.consistentWeeks)
        }
    }
}

private struct DeloadOffer: View {
    let weeks: Int
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("وقت أسبوع تخفيف", systemImage: "leaf.fill")
                .font(.headline)
                .foregroundStyle(Theme.upper)
            Text(gw("تمرّنتِ بانتظام ", "تمرّنتَ بانتظام ") + Fmt.int(weeks)
                 + gw(" أسابيع متتالية دون أسبوع أخف. أسبوع تخفيف واحد يريح العضلات والمفاصل ويعيدكِ أقوى.",
                      " أسابيع متتالية دون أسبوع أخف. أسبوع تخفيف واحد يريح العضلات والمفاصل ويعيدك أقوى."))
                .font(.subheadline)
            point("التمارين نفسها والجدول نفسه.")
            point("نحو 50-60% من الجولات، أو الجولات كلها بأوزان أخف بنحو 10%.")
            point(gw("لمدة أسبوع واحد، ثم تعودين إلى أوزانكِ.", "لمدة أسبوع واحد، ثم تعود إلى أوزانك."))
            HStack(spacing: 10) {
                Button(gw("ابدئي أسبوع التخفيف", "ابدأ أسبوع التخفيف")) {
                    withAnimation { store.startDeload() }
                }
                .buttonStyle(FilledButton(color: Theme.upper))
                Button("ليس الآن") { withAnimation { store.snoozeDeload() } }
                    .buttonStyle(SoftButton(color: Theme.upper))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.upper.opacity(0.12), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func point(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.upper)
            Text(text).font(.subheadline)
        }
    }
}

// MARK: - Workouts tab entry

/// The training log (calendar, streaks, records) and the plate calculator.
struct TrainingToolsCard: View {
    @EnvironmentObject var store: Store
    var calendar: () -> Void
    var plates: () -> Void

    var body: some View {
        let days = TrainingStats.trainedDays(store.d.sessions)
        let streak = TrainingStats.weekStreaks(days, planned: store.plannedPerWeek)
        let month = TrainingStats.monthTotals(store.d, prefix: TrainingStats.monthPrefix(Date()))
        VStack(alignment: .leading, spacing: 12) {
            Button(action: calendar) {
                ToolLine(icon: "calendar", color: Theme.primary, title: "سجلّ التمارين والأرقام القياسية",
                         detail: "هذا الشهر: " + Fmt.int(month.days) + " أيام تمرين · سلسلة " + Fmt.int(streak.current) + " أسابيع")
            }
            .buttonStyle(.plain)
            Divider()
            Button(action: plates) {
                ToolLine(icon: "scalemass.fill", color: Theme.upper, title: "حاسبة الأقراص",
                         detail: "كم قرصًا على كل جانب من البار")
            }
            .buttonStyle(.plain)
        }
        .card()
    }
}

private struct ToolLine: View {
    let icon: String
    let color: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 44, height: 44)
                .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward").foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
    }
}

/// The Workouts tab entry: the tools card, opening the training log, the plate calculator and
/// (for the "records" screenshot) the hip thrust's progress.
struct TrainingEntry: View {
    @EnvironmentObject var store: Store
    @State private var calendar = false
    @State private var plates = false
    @State private var progressFor: ExerciseRef?

    var body: some View {
        TrainingToolsCard(calendar: { calendar = true }, plates: { plates = true })
            .sheet(isPresented: $calendar) { TrainingCalendarSheet() }
            .sheet(isPresented: $plates) {
                PlateCalculatorView(target: hipThrustWeight)
            }
            .sheet(item: $progressFor) { ref in ExerciseProgressView(exerciseId: ref.id) }
            .onAppear {
                if Screens.take("calendar") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { calendar = true }
                } else if Screens.take("plates") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { plates = true }
                } else if Screens.take("records") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { progressFor = ExerciseRef(id: "hip-thrust") }
                }
            }
    }

    /// The calculator starts from her hip thrust weight, the main barbell lift.
    private var hipThrustWeight: Double {
        if let s = store.lastWeight("hip-thrust", before: "9999-12-31"), let w = Fmt.parse(s), w > 0 { return w }
        return 40
    }
}

/// The training log in a sheet.
struct TrainingCalendarSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            TrainingCalendarView()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } }
                }
        }
    }
}
