import SwiftUI

struct WorkoutsView: View {
    @EnvironmentObject var store: Store
    @State private var path: [String] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    StepsMiniCard()
                    PlacePicker()
                    WeekSchedule()
                    DeloadSuggestionCard()
                    TrainingEntry()
                    SectionTitle(text: store.trainsAtHome ? "برامج التمرين المنزلي" : "برامج التمرين")
                    ForEach(store.programs) { w in
                        NavigationLink(value: w.id) { WorkoutCard(workout: w) }
                            .buttonStyle(.plain)
                    }
                    StretchEntryLink()
                    PilatesEntryLink()
                    TrainingTips()
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 150)   // room for the floating assistant button, higher on this tab
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("جدول التمارين")
            .navigationDestination(for: String.self) { WorkoutDetailView(workoutId: $0) }
            .onAppear {
                // "alternatives" opens the first workout; its screen takes the name and opens the sheet
                if Screens.take("workout") || Screens.take("homeworkout") || (Screens.name == "alternatives" && !Screens.shown),
                   let first = store.programs.first {
                    path = [first.id]
                }
            }
        }
    }
}

/// Gym or home: switches the whole program, and each day keeps its matching workout.
private struct PlacePicker: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(gw("أين تتمرّنين؟", "أين تتمرّن؟")).font(.headline)
            Picker("مكان التمرين", selection: Binding(
                get: { store.trainsAtHome },
                set: { home in withAnimation { store.setTrainsAtHome(home) } }
            )) {
                Text("النادي").tag(false)
                Text("البيت").tag(true)
            }
            .pickerStyle(.segmented)
            Text(store.trainsAtHome
                 ? "برنامج بأدوات النادي المنزلي: بار وأوزان، بنش، دمبلز، أحزمة، وكيبل."
                 : gw("برنامج بأجهزة النادي. إذا كنتِ تتمرّنين في البيت فاختاري «البيت».",
                       "برنامج بأجهزة النادي. إذا كنت تتمرّن في البيت فاختر «البيت»."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .card()
    }
}

private struct WeekSchedule: View {
    @EnvironmentObject var store: Store

    var body: some View {
        let today = Fmt.weekday(Date())
        let start = Fmt.startOfWeek(Date())
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("أسبوعك").font(.headline)
                Spacer()
                Text(Fmt.int(store.sessionsThisWeek()) + " من " + Fmt.int(store.plannedPerWeek) + " تمارين")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.primary)
            }
            HStack(spacing: 6) {
                ForEach(1...7, id: \.self) { wd in
                    let w = store.workout(store.d.schedule[String(wd)] ?? "")
                    let key = Fmt.dayKey(Fmt.addDays(start, wd - 1))
                    Menu {
                        ForEach(store.programs) { x in
                            Button(x.title + " · " + x.subtitle) { store.d.schedule[String(wd)] = x.id }
                        }
                        Button("راحة") { store.d.schedule[String(wd)] = "" }
                    } label: {
                        DayCell(name: Fmt.weekdaysShort[wd - 1], workout: w, isToday: wd == today,
                                done: store.trained(on: key))
                    }
                }
            }
            Text(gw("اضغطي على أي يوم لتغيير تمرينه.", "اضغط على أي يوم لتغيير تمرينه."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .card()
    }
}

private struct DayCell: View {
    let name: String
    let workout: Workout?
    let isToday: Bool
    let done: Bool

    var body: some View {
        let color: Color = workout == nil ? Color.secondary.opacity(0.5) : (workout!.isLower ? Theme.primary : Theme.upper)
        VStack(spacing: 6) {
            Text(name)
                .font(.caption2.weight(isToday ? .bold : .medium))
                .foregroundStyle(isToday ? Theme.primary : Color.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(workout == nil ? Theme.field : color.opacity(0.15))
                if done {
                    Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(Theme.good)
                } else {
                    Text(workout?.title ?? "راحة")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(color)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .multilineTextAlignment(.center)
                        .padding(2)
                }
            }
            .frame(height: 46)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isToday ? Theme.primary : Color.clear, lineWidth: 2)
            )
        }
        .frame(maxWidth: .infinity)
    }
}

private struct WorkoutCard: View {
    let workout: Workout

    var body: some View {
        HStack(spacing: 14) {
            WorkoutBadge(workout: workout, size: 56)
            VStack(alignment: .leading, spacing: 4) {
                Text(workout.title).font(.headline)
                Text(workout.subtitle).font(.subheadline).foregroundStyle(.secondary)
                Text([Fmt.int(workout.exercises.count) + " تمارين", Fmt.int(workout.totalSets) + " جولة",
                      Fmt.int(workout.minutes) + " دقيقة"].joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let gear = workout.gear, !gear.isEmpty {
                    Label(gear, systemImage: "dumbbell.fill")
                        .font(.caption)
                        .foregroundStyle(Theme.primary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward").foregroundStyle(.tertiary)
        }
        .card()
    }
}

private struct TrainingTips: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("قبل التمرين وبعده", systemImage: "lightbulb.fill")
                .font(.headline)
                .foregroundStyle(Theme.carbs)
            step("1", "إحماء 5-10 دقائق: مشي سريع أو دراجة، ثم جولة خفيفة من التمرين الأول.")
            step("2", gw("اختاري وزنًا يمكنكِ به إكمال العدد المكتوب، على أن يكون آخر تكرارين صعبين دون أن يختلّ الأداء.",
                          "اختر وزنًا يمكنك به إكمال العدد المكتوب، على أن يكون آخر تكرارين صعبين دون أن يختلّ الأداء."))
            step("3", gw("عندما تصلين إلى أعلى عدد في كل الجولات بسهولة، زيدي الوزن قليلًا في المرة القادمة.",
                          "عندما تصل إلى أعلى عدد في كل الجولات بسهولة، زد الوزن قليلًا في المرة القادمة."))
            step("4", "بعد التمرين: تمدد 5 دقائق، ووجبة فيها بروتين خلال ساعتين.")
        }
        .card()
    }

    private func step(_ n: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(n)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Theme.carbs, in: Circle())
            Text(text).font(.subheadline)
        }
    }
}
