import SwiftUI

struct WorkoutDetailView: View {
    let workoutId: String
    @EnvironmentObject var store: Store
    @StateObject private var timer = WorkoutRestTimer()
    @State private var editing = false
    @State private var altFor: Exercise?
    @State private var editExercise: Exercise?
    @State private var adding = false
    @State private var celebrate = false
    @State private var confirmReset = false
    private let day = Fmt.dayKey(Date())

    var body: some View {
        Group {
            if let w = store.workout(workoutId) {
                if editing { editList(w) } else { content(w) }
            } else {
                Text("التمرين غير موجود").foregroundStyle(.secondary)
            }
        }
        .navigationTitle(store.workout(workoutId)?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(editing ? "تم" : "تعديل") { withAnimation { editing.toggle() } }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("تم") { hideKeyboard() }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if timer.active && !editing { RestBar(timer: timer) }
        }
        .sheet(item: $editExercise) { ex in ExerciseEditor(workoutId: workoutId, exercise: ex) }
        .sheet(isPresented: $adding) { ExercisePicker(workoutId: workoutId) }
        .sheet(item: $altFor) { ex in AlternativesSheet(workoutId: workoutId, exercise: ex) }
        .onAppear {
            if Screens.take("alternatives"), let first = store.workout(workoutId)?.exercises.first {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { altFor = first }
            }
        }
        .alert(gw("أحسنتِ!", "أحسنت!"), isPresented: $celebrate) {
            Button("حسنًا") {}
        } message: {
            Text(gw("سجّلنا تمرين اليوم. الاستمرارية هي السر، فواصلي على هذا النحو.",
                     "سجّلنا تمرين اليوم. الاستمرارية هي السر، فواصل على هذا النحو."))
        }
        .confirmationDialog("استرجاع التمارين الأصلية لهذا البرنامج؟", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("استرجاع", role: .destructive) { store.resetWorkout(workoutId) }
        }
    }

    // MARK: training

    private func content(_ w: Workout) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                WorkoutHeader(workout: w, day: day)
                DeloadBanner()
                let warmUpId = w.exercises.first(where: { WarmUpPlan.isHeavyCompound($0) })?.id
                ForEach(Array(w.exercises.enumerated()), id: \.element.id) { i, ex in
                    ExerciseCard(index: i + 1, exercise: ex, day: day, onSetDone: {
                        timer.start(ex.rest, label: ex.name, notify: !store.demo)
                    }, warmUp: ex.id == warmUpId, onAlternatives: { altFor = ex })
                }
                Button {
                    store.finish(w, day: day)
                    timer.stop()
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    celebrate = true
                } label: {
                    Label(store.isFinished(w.id, day: day) ? "تم تسجيل تمرين اليوم" : "إنهاء التمرين",
                          systemImage: "checkmark.seal.fill")
                }
                .buttonStyle(FilledButton(color: Theme.good))
                .padding(.top, 4)
                StretchSuggestionCard(kind: w.kind)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.bg.ignoresSafeArea())
    }

    // MARK: editing

    private func editList(_ w: Workout) -> some View {
        List {
            Section {
                ForEach(w.exercises) { ex in
                    Button { editExercise = ex } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ex.name.isEmpty ? "بلا اسم" : ex.name)
                                Text([Fmt.int(ex.sets) + " × " + ex.reps, "راحة " + Fmt.int(ex.rest) + " ث"].joined(separator: " · "))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "pencil").foregroundStyle(Theme.primary)
                        }
                    }
                    .buttonStyle(.plain)
                }
                .onDelete { offsets in store.updateWorkout(workoutId) { $0.exercises.remove(atOffsets: offsets) } }
                .onMove { from, to in store.updateWorkout(workoutId) { $0.exercises.move(fromOffsets: from, toOffset: to) } }
            } header: {
                Text(gw("اسحبي لترتيب التمارين، واضغطي على التمرين لتعديل الجولات والفيديو.",
                         "اسحب لترتيب التمارين، واضغط على التمرين لتعديل الجولات والفيديو."))
                    .textCase(nil)
            }
            Section {
                Button { adding = true } label: { Label("إضافة تمرين", systemImage: "plus.circle.fill") }
            }
            Section {
                Button(role: .destructive) { confirmReset = true } label: {
                    Label("استرجاع التمارين الأصلية", systemImage: "arrow.counterclockwise")
                }
            }
        }
        .environment(\.editMode, .constant(.active))
    }
}

private struct WorkoutHeader: View {
    @EnvironmentObject var store: Store
    let workout: Workout
    let day: String

    var body: some View {
        let done = store.doneSets(workout, day: day)
        let total = max(workout.totalSets, 1)
        HStack(spacing: 16) {
            ZStack {
                Ring(progress: Double(done) / Double(total), color: Theme.good, width: 9)
                VStack(spacing: 0) {
                    Text(Fmt.int(done)).font(.title3.bold()).monospacedDigit()
                    Text("من " + Fmt.int(total)).font(.caption2).foregroundStyle(.secondary)
                }
            }
            .frame(width: 76, height: 76)
            VStack(alignment: .leading, spacing: 4) {
                Text(workout.title + " · " + workout.subtitle).font(.headline)
                Text(Fmt.int(workout.exercises.count) + " تمارين · " + Fmt.int(workout.minutes) + " دقيقة تقريباً")
                    .font(.subheadline).foregroundStyle(.secondary)
                if let gear = workout.gear, !gear.isEmpty {
                    Label(gear, systemImage: "dumbbell.fill")
                        .font(.caption)
                        .foregroundStyle(Theme.primary)
                }
                Text(gw("ضعي علامة على كل جولة تُنهينها، وسيبدأ مؤقت الراحة تلقائيًا.",
                         "ضع علامة على كل جولة تُنهيها، وسيبدأ مؤقت الراحة تلقائيًا."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .card()
    }
}

struct ExerciseCard: View {
    let index: Int
    let exercise: Exercise
    let day: String
    var onSetDone: () -> Void
    /// Shows the suggested warm-up sets (the first heavy compound lift of the workout).
    var warmUp = false
    var onAlternatives: () -> Void = {}
    @EnvironmentObject var store: Store
    @State private var progressFor: ExerciseRef?
    @State private var showPlates = false

    var body: some View {
        let sets = store.setLogs(day, exercise.id, count: exercise.sets)
        let doneCount = sets.filter { $0.done }.count
        let placeholder = store.lastWeight(exercise.id, before: day) ?? "كغ"
        let prior = store.priorBest(exercise.id, before: day)
        let working = store.workingWeight(exercise, day: day)

        VStack(alignment: .leading, spacing: 14) {
            if !exercise.video.isEmpty {
                VideoThumb(link: exercise.video, searchName: exercise.en.isEmpty ? exercise.name : exercise.en)
            }
            HStack(alignment: .top, spacing: 12) {
                Text(Fmt.int(index))
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(doneCount >= exercise.sets ? Theme.good : Theme.primary, in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(exercise.name).font(.headline)
                    if !exercise.en.isEmpty {
                        Text(exercise.en).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                if !exercise.muscle.isEmpty {
                    Text(exercise.muscle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Theme.soft, in: Capsule())
                        .lineLimit(1)
                }
            }
            HStack(spacing: 8) {
                InfoPill(icon: "repeat", text: Fmt.int(exercise.sets) + " جولات × " + exercise.reps + " تكرار")
                InfoPill(icon: "timer", text: "راحة " + Fmt.int(exercise.rest) + " ث")
            }
            VStack(alignment: .leading, spacing: 14) {
                ExerciseToolsRow(showPlates: WarmUpPlan.usesPlates(exercise),
                                 alternatives: onAlternatives,
                                 progress: { progressFor = ExerciseRef(id: exercise.id) },
                                 plates: { showPlates = true })
                if store.deloadActive {
                    DeloadTarget(exercise: exercise, working: working)
                }
                if warmUp {
                    WarmUpCard(exercise: exercise, working: working)
                }
            }
            if !exercise.tip.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "lightbulb.fill").foregroundStyle(Theme.carbs)
                    Text(exercise.tip).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            if store.readyToAddWeight(exercise, before: day) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "arrow.up.circle.fill").foregroundStyle(Theme.good)
                    Text(gw("في المرة الماضية أكملتِ كل الجولات بأعلى عدد. زيدي الوزن قليلًا هذه المرة.",
                             "في المرة الماضية أكملتَ كل الجولات بأعلى عدد. زد الوزن قليلًا هذه المرة."))
                        .font(.subheadline.weight(.semibold))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(Theme.good.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    Text("الجولة").frame(width: 44)
                    Text("الوزن (كغ)").frame(maxWidth: .infinity)
                    Text("التكرارات").frame(maxWidth: .infinity)
                    Text("تم").frame(width: 44)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                ForEach(0..<exercise.sets, id: \.self) { i in
                    SetRow(number: i + 1, set: sets[i], weightHint: placeholder, defaultReps: exercise.defaultReps,
                           update: { change in
                               store.updateSet(day, exercise.id, index: i, count: exercise.sets, change)
                           },
                           onDone: {
                               onSetDone()
                               store.checkRecord(exercise, day: day)
                           },
                           record: Store.isRecord(sets[i], prior: prior))
                }
            }
            if let last = store.last(exercise.id, before: day) {
                Label("آخر مرة: " + last, systemImage: "clock.arrow.circlepath")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .card()
        .sheet(item: $progressFor) { ref in ExerciseProgressView(exerciseId: ref.id) }
        .sheet(isPresented: $showPlates) {
            PlateCalculatorView(title: exercise.name, target: store.workingWeight(exercise, day: day) ?? 40)
        }
    }
}

private struct SetRow: View {
    let number: Int
    let set: SetLog
    let weightHint: String
    let defaultReps: String
    var update: ((inout SetLog) -> Void) -> Void
    var onDone: () -> Void
    /// This finished set beats her previous best (Training/TrainingStats.swift).
    var record = false

    @State private var weight = ""
    @State private var reps = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            row
            if record {
                RecordBadge()
                    .padding(.leading, 54)
                    .transition(.scale(scale: 0.3).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.5), value: record)
    }

    private var row: some View {
        HStack(spacing: 10) {
            Text(Fmt.int(number))
                .font(.subheadline.weight(.bold))
                .frame(width: 44)
            field(weightHint, text: $weight, pad: .decimalPad)
                .onChange(of: weight) { v in if v != set.weight { update { $0.weight = v } } }
            field(defaultReps.isEmpty ? "—" : defaultReps, text: $reps, pad: .numberPad)
                .onChange(of: reps) { v in if v != set.reps { update { $0.reps = v } } }
            Button(action: toggle) {
                Image(systemName: set.done ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(set.done ? Theme.good : Color.secondary.opacity(0.6))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
        }
        .onAppear {
            weight = set.weight
            reps = set.reps
        }
    }

    private func field(_ hint: String, text: Binding<String>, pad: UIKeyboardType) -> some View {
        TextField(hint, text: text)
            .keyboardType(pad)
            .multilineTextAlignment(.center)
            .font(.body.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(Theme.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func toggle() {
        let nowDone = !set.done
        if nowDone && reps.isEmpty && !defaultReps.isEmpty { reps = defaultReps }
        let r = reps
        update {
            $0.done = nowDone
            $0.reps = r
        }
        if nowDone {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            onDone()
        }
    }
}

/// The video of an exercise: its YouTube picture, opening the YouTube app on tap.
struct VideoThumb: View {
    let link: String
    var searchName = ""

    var body: some View {
        Button { YouTube.open(link) } label: {
            Rectangle()
                .fill(LinearGradient(colors: [Color(white: 0.18), Color(white: 0.08)], startPoint: .top, endPoint: .bottom))
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    if let url = YouTube.thumbnail(link) {
                        AsyncImage(url: url) { phase in
                            if let image = phase.image {
                                image.resizable().scaledToFill()
                            } else {
                                Color.clear
                            }
                        }
                    }
                }
                .overlay {
                    LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom)
                }
                .overlay {
                    Image(systemName: "play.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .frame(width: 66, height: 46)
                        .background(Theme.youtube, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .overlay(alignment: .bottomLeading) {
                    Label(gw("شاهدي طريقة التمرين على يوتيوب", "شاهد طريقة التمرين على يوتيوب"), systemImage: "play.rectangle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(12)
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button { YouTube.open(link) } label: { Label("فتح الفيديو", systemImage: "play.rectangle") }
            if !searchName.isEmpty {
                Button { YouTube.search(searchName) } label: { Label("البحث عن فيديو آخر", systemImage: "magnifyingglass") }
            }
        }
    }
}

private struct RestBar: View {
    @ObservedObject var timer: WorkoutRestTimer

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Ring(progress: timer.total > 0 ? Double(timer.remaining) / Double(timer.total) : 0,
                     color: .white, track: .white.opacity(0.25), width: 5)
                Image(systemName: "timer").font(.caption.weight(.bold)).foregroundStyle(.white)
            }
            .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text("راحة").font(.caption).foregroundStyle(.white.opacity(0.8))
                Text(clock(timer.remaining))
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
            Spacer()
            Button { timer.add(15) } label: { Text("+15") }
                .buttonStyle(SoftButton(color: .white))
            Button { timer.stop() } label: { Text(gw("تخطي", "تخطَّ")) }
                .buttonStyle(SoftButton(color: .white))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Theme.hero, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    private func clock(_ s: Int) -> String {
        String(format: "%d:%02d", s / 60, s % 60)
    }
}

// MARK: - Edit one exercise

struct ExerciseEditor: View {
    let workoutId: String
    @State var exercise: Exercise
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    private var isNew: Bool { !(store.workout(workoutId)?.exercises.contains { $0.id == exercise.id } ?? false) }

    var body: some View {
        NavigationStack {
            Form {
                Section("التمرين") {
                    TextField("الاسم", text: $exercise.name)
                    TextField("الاسم بالإنجليزية (للبحث في يوتيوب)", text: $exercise.en)
                        .autocorrectionDisabled()
                    TextField("العضلة المستهدفة", text: $exercise.muscle)
                }
                Section("الجولات") {
                    Stepper(value: $exercise.sets, in: 1...10) {
                        Text("الجولات: " + Fmt.int(exercise.sets))
                    }
                    LabeledRow(title: "التكرارات") {
                        TextField("8-12", text: $exercise.reps).multilineTextAlignment(.trailing)
                    }
                    Stepper(value: $exercise.rest, in: 15...300, step: 15) {
                        Text("الراحة: " + Fmt.int(exercise.rest) + " ثانية")
                    }
                }
                Section {
                    TextField("https://www.youtube.com/watch?v=…", text: $exercise.video)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if YouTube.id(exercise.video) != nil {
                        VideoThumb(link: exercise.video, searchName: exercise.en)
                            .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                    }
                    if !exercise.en.isEmpty || !exercise.name.isEmpty {
                        Button {
                            YouTube.search(exercise.en.isEmpty ? exercise.name : exercise.en)
                        } label: {
                            Label(gw("ابحثي عن فيديو في يوتيوب", "ابحث عن فيديو في يوتيوب"), systemImage: "magnifyingglass")
                        }
                    }
                } header: {
                    Text("فيديو يوتيوب")
                } footer: {
                    Text(gw("في يوتيوب: افتحي الفيديو ← مشاركة ← نسخ الرابط، ثم الصقيه هنا.",
                             "في يوتيوب: افتح الفيديو ← مشاركة ← نسخ الرابط، ثم الصقه هنا."))
                }
                Section("نصيحة الأداء") {
                    TextField("مثال: الظهر مستقيم والحركة ببطء", text: $exercise.tip, axis: .vertical)
                        .lineLimit(2...6)
                }
            }
            .navigationTitle(isNew ? "تمرين جديد" : "تعديل التمرين")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        let ex = exercise
                        store.updateWorkout(workoutId) { w in
                            if let i = w.exercises.firstIndex(where: { $0.id == ex.id }) {
                                w.exercises[i] = ex
                            } else {
                                w.exercises.append(ex)
                            }
                        }
                        dismiss()
                    }
                    .disabled(exercise.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

private struct ExercisePicker: View {
    let workoutId: String
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var creating: Exercise?

    var body: some View {
        let have = Set(store.workout(workoutId)?.exercises.map { $0.id } ?? [])
        NavigationStack {
            List {
                Section {
                    Button { creating = Exercise.blank() } label: {
                        Label("تمرين جديد بفيديو من اختيارك", systemImage: "square.and.pencil")
                    }
                }
                Section("مكتبة التمارين") {
                    ForEach(store.library.filter { !have.contains($0.id) }) { ex in
                        Button {
                            store.updateWorkout(workoutId) { $0.exercises.append(ex) }
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(ex.name).foregroundStyle(Color.primary)
                                    Text(ex.muscle + " · " + Fmt.int(ex.sets) + " × " + ex.reps)
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "plus.circle.fill").foregroundStyle(Theme.primary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("إضافة تمرين")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
            .sheet(item: $creating, onDismiss: {
                if let w = store.workout(workoutId), w.exercises.count > have.count { dismiss() }
            }) { ex in
                ExerciseEditor(workoutId: workoutId, exercise: ex)
            }
        }
    }
}
