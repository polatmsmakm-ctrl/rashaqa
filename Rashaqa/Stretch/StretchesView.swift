import SwiftUI

/// The optional stretching screen: a short note, the ready routines, and every stretch by
/// body area. It has no NavigationStack of its own: push it inside one, or use
/// `StretchEntryLink`, which shows it in a sheet with its own stack.
struct StretchesView: View {
    @State private var detail: Stretch?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                StretchIntroCard()
                if StretchLibrary.all.isEmpty {
                    Text("لا توجد تمارين إطالة في هذه النسخة.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .card()
                } else {
                    StretchRoutineList()
                    SectionTitle(text: "كل تمارين الإطالة")
                    ForEach(StretchLibrary.groups) { group in
                        StretchGroupCard(group: group) { detail = $0 }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle("تمارين الإطالة")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $detail) { s in StretchDetailSheet(stretch: s) }
    }
}

/// StretchesView in a sheet with its own NavigationStack and a «تم» button.
struct StretchesSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            StretchesView()
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("تم") { dismiss() }
                    }
                }
        }
    }
}

private struct StretchIntroCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("اختيارية", systemImage: "figure.cooldown")
                .font(.headline)
                .foregroundStyle(Theme.upper)
            Text(gw("الإطالة اختيارية: تفيد المرونة وتخفف الشد بعد التمرين، لكنها لا تبني العضل. مارسيها بعد التمرين أو قبل النوم، ومن دون ألم.", "الإطالة اختيارية: تفيد المرونة وتخفف الشد بعد التمرين، لكنها لا تبني العضل. مارسها بعد التمرين أو قبل النوم، ومن دون ألم."))
                .font(.subheadline)
            Text(gw("اثبتي في كل إطالة وتنفسي ببطء. الشد اللطيف طبيعي، أما الألم الحاد فيعني أن عليكِ التخفيف.", "اثبت في كل إطالة وتنفس ببطء. الشد اللطيف طبيعي، أما الألم الحاد فيعني أن عليك التخفيف."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .card()
    }
}

private struct StretchRoutineList: View {
    var body: some View {
        if !StretchLibrary.routines.isEmpty {
            SectionTitle(text: "روتينات جاهزة")
            ForEach(StretchLibrary.routines) { r in
                NavigationLink {
                    StretchRoutineView(routine: r)
                } label: {
                    StretchRoutineCard(routine: r)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// The look of each routine: an icon and a colour by its id.
enum StretchRoutineStyle {
    static func icon(_ id: String) -> String {
        switch id {
        case "after-lower": return "figure.cooldown"
        case "after-upper": return "figure.flexibility"
        case "morning": return "sunrise.fill"
        case "bedtime": return "moon.stars.fill"
        case "sitting": return "chair.lounge.fill"
        default: return "figure.mind.and.body"
        }
    }

    static func color(_ id: String) -> Color {
        switch id {
        case "after-lower": return Theme.primary
        case "after-upper": return Theme.upper
        case "morning": return Theme.carbs
        case "bedtime": return Theme.water
        default: return Theme.fat
        }
    }
}

struct StretchRoutineCard: View {
    let routine: StretchRoutine

    var body: some View {
        let count = StretchLibrary.stretches(in: routine).count
        let color = StretchRoutineStyle.color(routine.id)
        HStack(spacing: 14) {
            Image(systemName: StretchRoutineStyle.icon(routine.id))
                .font(.title2)
                .foregroundStyle(color)
                .frame(width: 56, height: 56)
                .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(routine.title).font(.headline)
                if !routine.subtitle.isEmpty {
                    Text(routine.subtitle).font(.subheadline).foregroundStyle(.secondary)
                }
                Text(StretchLibrary.minutesText(StretchLibrary.minutes(routine)) + " · " + StretchLibrary.countText(count))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward").foregroundStyle(.tertiary)
        }
        .card()
    }
}

private struct StretchGroupCard: View {
    let group: StretchGroup
    var onPick: (Stretch) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(group.area).font(.headline)
            ForEach(group.stretches) { s in
                Button { onPick(s) } label: { StretchRow(stretch: s) }
                    .buttonStyle(.plain)
            }
        }
        .card()
    }
}

private struct StretchRow: View {
    let stretch: Stretch

    var body: some View {
        HStack(spacing: 12) {
            StretchThumb(link: stretch.video)
            VStack(alignment: .leading, spacing: 3) {
                Text(stretch.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.primary)
                Text(stretch.holdText + " · " + stretch.roundsText)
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

/// A small YouTube picture for a list row.
struct StretchThumb: View {
    let link: String
    var width: CGFloat = 76

    var body: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Theme.field)
            .frame(width: width, height: width * 9 / 16)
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
                Image(systemName: "play.fill")
                    .font(.caption2)
                    .foregroundStyle(.white)
                    .padding(6)
                    .background(Color.black.opacity(0.45), in: Circle())
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// One stretch: its video, how long to hold it and how to do it.
struct StretchDetailSheet: View {
    let stretch: Stretch
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if YouTube.id(stretch.video) != nil {
                        VideoThumb(link: stretch.video, searchName: stretch.en.isEmpty ? stretch.name : stretch.en)
                    }
                    StretchInfo(stretch: stretch)
                }
                .padding(16)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle(stretch.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                }
            }
        }
    }
}

/// Name, area, hold and rounds, and the tip of a stretch, as a card.
struct StretchInfo: View {
    let stretch: Stretch
    var index: Int? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                if let index {
                    Text(Fmt.int(index))
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Theme.upper, in: Circle())
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(stretch.name).font(.headline)
                    if !stretch.en.isEmpty {
                        Text(stretch.en).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                if !stretch.area.isEmpty {
                    Text(stretch.area)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.upper)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Theme.upper.opacity(0.14), in: Capsule())
                        .lineLimit(1)
                }
            }
            HStack(spacing: 8) {
                InfoPill(icon: "timer", text: stretch.holdText)
                InfoPill(icon: "repeat", text: stretch.roundsText)
            }
            if !stretch.tip.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "lightbulb.fill").foregroundStyle(Theme.carbs)
                    Text(stretch.tip)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .card()
    }
}
