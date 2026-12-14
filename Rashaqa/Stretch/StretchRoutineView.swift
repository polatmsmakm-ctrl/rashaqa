import SwiftUI

/// One routine: its stretches with video, hold time and tip, and «ابدئي» for the guided mode.
/// No NavigationStack of its own (it is pushed from StretchesView, or wrapped by
/// StretchRoutineSheet).
struct StretchRoutineView: View {
    let routine: StretchRoutine
    @State private var running = false

    var body: some View {
        let items = StretchLibrary.stretches(in: routine)
        ScrollView {
            VStack(spacing: 16) {
                StretchRoutineHeader(routine: routine, stretches: items) { running = true }
                ForEach(Array(items.enumerated()), id: \.element.id) { i, s in
                    StretchCard(index: i + 1, stretch: s)
                }
                if !items.isEmpty {
                    Button { running = true } label: {
                        Label(gw("ابدئي الإطالة", "ابدأ الإطالة"), systemImage: "play.fill")
                    }
                    .buttonStyle(FilledButton(color: Theme.upper))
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
            StretchSessionView(title: routine.title, stretches: items)
        }
    }
}

/// StretchRoutineView in a sheet, with its own NavigationStack and a close button
/// (used by StretchSuggestionCard at the end of a workout).
struct StretchRoutineSheet: View {
    let routine: StretchRoutine
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            StretchRoutineView(routine: routine)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("إغلاق") { dismiss() }
                    }
                }
        }
    }
}

private struct StretchRoutineHeader: View {
    let routine: StretchRoutine
    let stretches: [Stretch]
    var onStart: () -> Void

    var body: some View {
        let color = StretchRoutineStyle.color(routine.id)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: StretchRoutineStyle.icon(routine.id))
                    .font(.title)
                    .foregroundStyle(color)
                    .frame(width: 64, height: 64)
                    .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(routine.title).font(.headline)
                    if !routine.subtitle.isEmpty {
                        Text(routine.subtitle).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Text(StretchLibrary.minutesText(StretchLibrary.minutes(stretches)) + " تقريبًا · "
                         + StretchLibrary.countText(stretches.count))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            Text("في الوضع الموجَّه يعدّ التطبيق الثواني لكل إطالة ولكل جهة، مع تنبيه خفيف عند الانتهاء.")
                .font(.caption)
                .foregroundStyle(.secondary)
            if !stretches.isEmpty {
                Button(action: onStart) {
                    Label(gw("ابدئي", "ابدأ"), systemImage: "play.fill")
                }
                .buttonStyle(SoftButton(color: Theme.upper))
            }
        }
        .card()
    }
}

/// A stretch in a routine: its video, then name, hold time and tip.
private struct StretchCard: View {
    let index: Int
    let stretch: Stretch

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if YouTube.id(stretch.video) != nil {
                VideoThumb(link: stretch.video, searchName: stretch.en.isEmpty ? stretch.name : stretch.en)
                    .padding([.horizontal, .top], 16)
            }
            StretchInfo(stretch: stretch, index: index)
        }
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
