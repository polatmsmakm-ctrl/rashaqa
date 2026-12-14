import SwiftUI

enum PilatesStyle {
    static let color = Color.dyn(0x7E57C2, 0xA98BE0)
}

// MARK: - Entry

/// The Workouts-tab card for the Pilates section. Plain, with no navigation of its own;
/// `PilatesEntryLink` is the ready-made version.
struct PilatesEntryCard: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "figure.pilates")
                .font(.title2)
                .foregroundStyle(PilatesStyle.color)
                .frame(width: 56, height: 56)
                .background(PilatesStyle.color.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text("بيلاتيس · اختياري").font(.headline)
                Text("تمارين أرضية للبطن والأرداف والقوام، مع فيديو لكل تمرين.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(countsText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward").foregroundStyle(.tertiary)
        }
        .card()
    }

    private var countsText: String {
        let r = PilatesLibrary.routines.count
        let routines: String
        switch r {
        case 1: routines = "روتين واحد"
        case 2: routines = "روتينان"
        case 3...10: routines = Fmt.int(r) + " روتينات"
        default: routines = Fmt.int(r) + " روتينًا"
        }
        return routines + " · " + PilatesLibrary.countText(PilatesLibrary.all.count)
    }
}

/// PilatesEntryCard that opens the Pilates screen in a sheet (with its own NavigationStack and
/// a «تم» button). Also opens the screens for the CI screenshots:
/// `-screen pilates` → the Pilates sheet, `-screen pilatessession` → the first routine's guided mode.
struct PilatesEntryLink: View {
    @State private var open = false
    @State private var session: StretchRoutine?

    var body: some View {
        Button { open = true } label: { PilatesEntryCard() }
            .buttonStyle(.plain)
            .sheet(isPresented: $open) { PilatesSheet() }
            .fullScreenCover(item: $session) { r in
                PilatesSessionView(title: r.title, exercises: PilatesLibrary.exercises(in: r))
            }
            .onAppear {
                if Screens.take("pilates") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { open = true }
                } else if Screens.take("pilatessession"), let first = PilatesLibrary.routines.first {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { session = first }
                }
            }
    }
}

// MARK: - Main screen

/// The optional Pilates screen: a short note, the ready routines, and every exercise by area.
/// No NavigationStack of its own: push it, or use `PilatesEntryLink` (a sheet).
struct PilatesView: View {
    @State private var detail: PilatesExercise?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PilatesIntroCard()
                if PilatesLibrary.all.isEmpty {
                    Text("لا توجد تمارين بيلاتيس في هذه النسخة.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .card()
                } else {
                    PilatesRoutineList()
                    SectionTitle(text: "كل تمارين البيلاتيس")
                    ForEach(PilatesLibrary.groups) { group in
                        PilatesGroupCard(group: group) { detail = $0 }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle("بيلاتيس")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $detail) { p in PilatesDetailSheet(exercise: p) }
    }
}

/// PilatesView in a sheet with its own NavigationStack and a «تم» button.
struct PilatesSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PilatesView()
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("تم") { dismiss() }
                    }
                }
        }
    }
}

private struct PilatesIntroCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("اختياري", systemImage: "figure.pilates")
                .font(.headline)
                .foregroundStyle(PilatesStyle.color)
            Text("البيلاتيس اختياري: يقوّي البطن والأرداف ويحسّن القوام والتحكم، ويناسب أيام الراحة أو يومًا خفيفًا. لا يُغني عن أيام القوة الأربعة، فهي الأساس لبناء الأرداف.")
                .font(.subheadline)
            Text(gw("ركّزي على التنفس والتحكم لا على السرعة، وأبقي أسفل ظهرك آمنًا، وتوقفي عند أي ألم.", "ركّز على التنفس والتحكم لا على السرعة، وأبقِ أسفل ظهرك آمنًا، وتوقف عند أي ألم."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .card()
    }
}

private struct PilatesRoutineList: View {
    var body: some View {
        if !PilatesLibrary.routines.isEmpty {
            SectionTitle(text: "روتينات جاهزة")
            ForEach(PilatesLibrary.routines) { r in
                NavigationLink {
                    PilatesRoutineView(routine: r)
                } label: {
                    PilatesRoutineCard(routine: r)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct PilatesRoutineCard: View {
    let routine: StretchRoutine

    var body: some View {
        let count = PilatesLibrary.exercises(in: routine).count
        HStack(spacing: 14) {
            Image(systemName: PilatesLibrary.icon(routine.id))
                .font(.title2)
                .foregroundStyle(PilatesStyle.color)
                .frame(width: 56, height: 56)
                .background(PilatesStyle.color.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(routine.title).font(.headline)
                if !routine.subtitle.isEmpty {
                    Text(routine.subtitle).font(.subheadline).foregroundStyle(.secondary)
                }
                Text(StretchLibrary.minutesText(PilatesLibrary.minutes(routine)) + " · " + PilatesLibrary.countText(count))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward").foregroundStyle(.tertiary)
        }
        .card()
    }
}

private struct PilatesGroupCard: View {
    let group: PilatesGroup
    var onPick: (PilatesExercise) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(group.area).font(.headline)
            ForEach(group.exercises) { p in
                Button { onPick(p) } label: { PilatesRow(exercise: p) }
                    .buttonStyle(.plain)
            }
        }
        .card()
    }
}

private struct PilatesRow: View {
    let exercise: PilatesExercise

    var body: some View {
        HStack(spacing: 12) {
            StretchThumb(link: exercise.video)
            VStack(alignment: .leading, spacing: 3) {
                Text(exercise.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.primary)
                Text(exercise.amountText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
    }
}

// MARK: - One exercise

struct PilatesDetailSheet: View {
    let exercise: PilatesExercise
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if YouTube.id(exercise.video) != nil {
                        VideoThumb(link: exercise.video, searchName: exercise.en.isEmpty ? exercise.name : exercise.en)
                    }
                    PilatesInfo(exercise: exercise)
                }
                .padding(16)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle(exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                }
            }
        }
    }
}

/// Name, area, amount and tip of an exercise, as a card.
struct PilatesInfo: View {
    let exercise: PilatesExercise
    var index: Int? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                if let index {
                    Text(Fmt.int(index))
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(PilatesStyle.color, in: Circle())
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(exercise.name).font(.headline)
                    if !exercise.en.isEmpty {
                        Text(exercise.en).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                if !exercise.area.isEmpty {
                    Text(exercise.area)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(PilatesStyle.color)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(PilatesStyle.color.opacity(0.14), in: Capsule())
                        .lineLimit(1)
                }
            }
            InfoPill(icon: exercise.isTimed ? "timer" : "repeat", text: exercise.amountText)
            if !exercise.tip.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "lightbulb.fill").foregroundStyle(Theme.carbs)
                    Text(exercise.tip)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .card()
    }
}

// MARK: - Routine

/// One routine: its exercises with video, amount and tip, and «ابدئي» for the guided mode.
struct PilatesRoutineView: View {
    let routine: StretchRoutine
    @State private var running = false

    var body: some View {
        let items = PilatesLibrary.exercises(in: routine)
        ScrollView {
            VStack(spacing: 16) {
                PilatesRoutineHeader(routine: routine, exercises: items) { running = true }
                ForEach(Array(items.enumerated()), id: \.element.id) { i, p in
                    PilatesCard(index: i + 1, exercise: p)
                }
                if !items.isEmpty {
                    Button { running = true } label: {
                        Label(gw("ابدئي البيلاتيس", "ابدأ البيلاتيس"), systemImage: "play.fill")
                    }
                    .buttonStyle(FilledButton(color: PilatesStyle.color))
                    .padding(.top, 4)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle(routine.title)
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $running) {
            PilatesSessionView(title: routine.title, exercises: items)
        }
    }
}

private struct PilatesRoutineHeader: View {
    let routine: StretchRoutine
    let exercises: [PilatesExercise]
    var onStart: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: PilatesLibrary.icon(routine.id))
                    .font(.title)
                    .foregroundStyle(PilatesStyle.color)
                    .frame(width: 64, height: 64)
                    .background(PilatesStyle.color.opacity(0.14), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(routine.title).font(.headline)
                    if !routine.subtitle.isEmpty {
                        Text(routine.subtitle).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Text(StretchLibrary.minutesText(PilatesLibrary.minutes(exercises)) + " تقريبًا · "
                         + PilatesLibrary.countText(exercises.count))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            Text(gw("في الوضع الموجَّه: التمارين المؤقتة يُعدّ وقتها تلقائيًا، وتمارين التكرارات تؤدّينها بإيقاعك ثم تضغطين «تم»، مع راحة قصيرة بين التمارين.", "في الوضع الموجَّه: التمارين المؤقتة يُعدّ وقتها تلقائيًا، وتمارين التكرارات تؤدّيها بإيقاعك ثم تضغط «تم»، مع راحة قصيرة بين التمارين."))
                .font(.caption)
                .foregroundStyle(.secondary)
            if !exercises.isEmpty {
                Button(action: onStart) {
                    Label(gw("ابدئي", "ابدأ"), systemImage: "play.fill")
                }
                .buttonStyle(SoftButton(color: PilatesStyle.color))
            }
        }
        .card()
    }
}

private struct PilatesCard: View {
    let index: Int
    let exercise: PilatesExercise

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if YouTube.id(exercise.video) != nil {
                VideoThumb(link: exercise.video, searchName: exercise.en.isEmpty ? exercise.name : exercise.en)
                    .padding([.horizontal, .top], 16)
            }
            PilatesInfo(exercise: exercise, index: index)
        }
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

// MARK: - Guided mode

/// The guided Pilates mode: GuidedSessionView with timed and rep steps and a «راحة» between exercises.
struct PilatesSessionView: View {
    let title: String
    let exercises: [PilatesExercise]

    init(title: String, exercises: [PilatesExercise]) {
        self.title = title
        self.exercises = exercises
    }

    var body: some View {
        GuidedSessionView(title: title, steps: PilatesLibrary.steps(exercises), color: PilatesStyle.color,
                          workLabel: gw("استمري وتنفسي", "استمر وتنفس"), summary: summary,
                          prepSeconds: PilatesLibrary.prepSeconds)
    }

    private var summary: [String] {
        var lines: [String] = []
        if !exercises.isEmpty {
            lines.append(gw("أنهيتِ ", "أنهيت ") + PilatesLibrary.countText(exercises.count) + " في نحو "
                         + StretchLibrary.minutesText(PilatesLibrary.minutes(exercises)) + ".")
        }
        lines.append(gw("اشربي ماءً، ولا تنسي أن تمارين القوة هي الأساس.", "اشرب ماءً، ولا تنسَ أن تمارين القوة هي الأساس."))
        return lines
    }
}
