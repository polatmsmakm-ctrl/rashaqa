import SwiftUI

/// The Workouts-tab card for the stretching section. Plain: it has no navigation of its own,
/// so it can be the label of a NavigationLink. `StretchEntryLink` is the ready-made version.
struct StretchEntryCard: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "figure.cooldown")
                .font(.title2)
                .foregroundStyle(Theme.upper)
                .frame(width: 56, height: 56)
                .background(Theme.upper.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text("تمارين الإطالة · اختيارية").font(.headline)
                Text("تخفف الشد بعد التمرين وتحسّن المرونة، مع فيديو لكل إطالة.")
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
        let r = StretchLibrary.routines.count
        let routines: String
        switch r {
        case 1: routines = "روتين واحد"
        case 2: routines = "روتينان"
        case 3...10: routines = Fmt.int(r) + " روتينات"
        default: routines = Fmt.int(r) + " روتينًا"
        }
        return routines + " · " + StretchLibrary.countText(StretchLibrary.all.count)
    }
}

/// StretchEntryCard that opens the stretching screen in a sheet (with its own NavigationStack
/// and a «تم» button). Also opens the screens for the CI screenshots:
/// `-screen stretch` → the stretching sheet, `-screen stretchsession` → the first routine's guided mode.
struct StretchEntryLink: View {
    @State private var open = false
    @State private var session: StretchRoutine?

    var body: some View {
        Button { open = true } label: { StretchEntryCard() }
            .buttonStyle(.plain)
            .sheet(isPresented: $open) { StretchesSheet() }
            .fullScreenCover(item: $session) { r in
                StretchSessionView(title: r.title, stretches: StretchLibrary.stretches(in: r))
            }
            .onAppear {
                if Screens.take("stretch") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { open = true }
                } else if Screens.take("stretchsession"), let first = StretchLibrary.routines.first {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { session = first }
                }
            }
    }
}

/// A small optional card for the end of a workout: «lower» suggests the after-lower routine,
/// «upper» the after-upper one, other kinds show nothing. Opens the routine in a sheet.
struct StretchSuggestionCard: View {
    let kind: String
    @State private var open = false

    var body: some View {
        if let routine = StretchLibrary.routine(forWorkoutKind: kind) {
            Button { open = true } label: { StretchSuggestionLabel(routine: routine) }
                .buttonStyle(.plain)
                .sheet(isPresented: $open) { StretchRoutineSheet(routine: routine) }
        }
    }
}

private struct StretchSuggestionLabel: View {
    let routine: StretchRoutine

    var body: some View {
        let color = StretchRoutineStyle.color(routine.id)
        HStack(spacing: 12) {
            Image(systemName: StretchRoutineStyle.icon(routine.id))
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 44, height: 44)
                .background(color.opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text("إطالة بعد التمرين · اختيارية")
                    .font(.subheadline.weight(.semibold))
                Text(routine.title + " · " + StretchLibrary.minutesText(StretchLibrary.minutes(routine)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .card(14)
    }
}
