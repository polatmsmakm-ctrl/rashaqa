import SwiftUI

/// Before and after: one pose on two days, side by side or one over the other with a divider to drag.
struct ProgressPhotoCompare: View {
    @EnvironmentObject var store: Store
    @State private var pose: ProgressPose = .front
    @State private var beforeDay: String? = nil
    @State private var afterDay: String? = nil
    @State private var slider = false
    @State private var split: CGFloat = 0.5
    @State private var picked = false

    /// `startSlider`: open in «سحب للمقارنة» (used by the screenshot `-screen slider`).
    init(startSlider: Bool = false) {
        _slider = State(initialValue: startSlider)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Picker("الوضعية", selection: $pose) {
                    ForEach(ProgressPose.allCases) { p in
                        Text(p.title).tag(p)
                    }
                }
                .pickerStyle(.segmented)
                compareContent
            }
            .padding(16)
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle("قبل وبعد")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { pickPose() }
    }

    @ViewBuilder
    private var compareContent: some View {
        let days = store.poseDays(pose)
        if days.count < 2 {
            VStack(alignment: .leading, spacing: 8) {
                Text(gw("تحتاجين إلى صور «" + pose.title + "» بتاريخين مختلفين لكي تقارني.",
                        "تحتاج إلى صور «" + pose.title + "» بتاريخين مختلفين لكي تقارن."))
                    .font(.subheadline.weight(.semibold))
                Text(gw("صوّري كل أسبوعين في المكان نفسه وبالإضاءة والملابس نفسها، ثم شاهدي الفرق هنا.",
                        "صوّر كل أسبوعين في المكان نفسه وبالإضاءة والملابس نفسها، ثم شاهد الفرق هنا."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .card()
        } else if let before = photo(on: chosen(beforeDay, in: days, fallback: days[0])),
                  let after = photo(on: chosen(afterDay, in: days, fallback: days[days.count - 1])) {
            ProgressCompareLoaded(days: days, before: before, after: after,
                                  beforeDay: $beforeDay, afterDay: $afterDay, slider: $slider, split: $split)
        }
    }

    private func chosen(_ day: String?, in days: [String], fallback: String) -> String {
        if let day = day, days.contains(day) { return day }
        return fallback
    }

    private func photo(on day: String) -> ProgressPhoto? {
        store.photo(pose, on: day)
    }

    /// Opens on the first pose that has two days to compare.
    private func pickPose() {
        guard !picked else { return }
        picked = true
        if store.poseDays(pose).count >= 2 { return }
        if let p = ProgressPose.allCases.first(where: { store.poseDays($0).count >= 2 }) { pose = p }
    }
}

/// The day menus, the photos and the summary, once there are two days to compare.
private struct ProgressCompareLoaded: View {
    let days: [String]
    let before: ProgressPhoto
    let after: ProgressPhoto
    @Binding var beforeDay: String?
    @Binding var afterDay: String?
    @Binding var slider: Bool
    @Binding var split: CGFloat

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 10) {
                ProgressDayMenu(title: "قبل", days: days, selected: before.day) { beforeDay = $0 }
                ProgressDayMenu(title: "بعد", days: days, selected: after.day) { afterDay = $0 }
            }
            Picker("طريقة المقارنة", selection: $slider) {
                Text("جنبًا إلى جنب").tag(false)
                Text("سحب للمقارنة").tag(true)
            }
            .pickerStyle(.segmented)
            if slider {
                ProgressBeforeAfterSlider(before: before, after: after, split: $split)
                Text(gw("اسحبي الخط يمينًا ويسارًا لكي تري الفرق.", "اسحب الخط يمينًا ويسارًا لكي ترى الفرق."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                HStack(alignment: .top, spacing: 10) {
                    ProgressCompareColumn(photo: before, title: "قبل")
                    ProgressCompareColumn(photo: after, title: "بعد")
                }
            }
            ProgressCompareSummary(before: before, after: after)
        }
    }
}

/// Picks one of the days that have this pose.
private struct ProgressDayMenu: View {
    let title: String
    let days: [String]
    let selected: String
    let onPick: (String) -> Void

    var body: some View {
        Menu {
            ForEach(Array(days.reversed()), id: \.self) { day in
                Button { onPick(day) } label: {
                    if day == selected {
                        Label(ProgressPhotoDates.long(day), systemImage: "checkmark")
                    } else {
                        Text(ProgressPhotoDates.long(day))
                    }
                }
            }
        } label: {
            VStack(spacing: 2) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    Text(ProgressPhotoDates.short(selected))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                }
                .foregroundStyle(Theme.primary)
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}

/// One photo with its date and weight under it.
private struct ProgressCompareColumn: View {
    let photo: ProgressPhoto
    let title: String

    var body: some View {
        VStack(spacing: 6) {
            Color.clear
                .aspectRatio(3.0 / 4.0, contentMode: .fit)
                .overlay { ProgressPhotoImage(file: photo.file, maxPixel: 900) }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(alignment: .topLeading) {
                    Text(title)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.45), in: Capsule())
                        .padding(8)
                }
            Text(ProgressPhotoDates.short(photo.day))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
            Text(progressPhotoWeight(photo.weight) ?? "بدون وزن")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
    }
}

/// Both photos in one frame: "after" underneath, "before" on the right of the divider.
/// Drawn left-to-right so the drag follows the finger; "before" sits on the right because
/// the app reads right to left.
private struct ProgressBeforeAfterSlider: View {
    let before: ProgressPhoto
    let after: ProgressPhoto
    @Binding var split: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var nudged = false

    var body: some View {
        GeometryReader { g in
            layers(width: g.size.width, height: g.size.height)
        }
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .environment(\.layoutDirection, .leftToRight)
        .onAppear(perform: nudge)
    }

    /// Moves the divider a little once, to show that it can be dragged.
    private func nudge() {
        guard !nudged, !reduceMotion else { return }
        nudged = true
        let start = split
        withAnimation(.easeInOut(duration: 0.45).delay(0.3)) { split = min(start + 0.12, 0.98) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { split = start }
        }
    }

    private func layers(width w: CGFloat, height h: CGFloat) -> some View {
        let x = w * split
        return ZStack(alignment: .topLeading) {
            ProgressPhotoImage(file: after.file, maxPixel: 1200)
                .frame(width: w, height: h)
                .clipped()
            ProgressPhotoImage(file: before.file, maxPixel: 1200)
                .frame(width: w, height: h)
                .clipped()
                .mask(alignment: .leading) {
                    HStack(spacing: 0) {
                        Color.clear.frame(width: x)
                        Color.black
                    }
                    .frame(width: w, height: h)
                }
            Rectangle()
                .fill(Color.white)
                .frame(width: 3, height: h)
                .shadow(color: .black.opacity(0.3), radius: 2)
                .offset(x: x - 1.5)
            handle
                .offset(x: x - 20, y: h / 2 - 20)
            HStack {
                tag("بعد")
                Spacer()
                tag("قبل")
            }
            .padding(10)
            .frame(width: w)
        }
        .frame(width: w, height: h, alignment: .topLeading)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in
                    split = min(max(v.location.x / max(w, 1), 0.02), 0.98)
                }
        )
    }

    private var handle: some View {
        Image(systemName: "arrow.left.and.right")
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(Theme.primary)
            .frame(width: 40, height: 40)
            .background(Color.white, in: Circle())
            .shadow(color: .black.opacity(0.25), radius: 3)
    }

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color.black.opacity(0.45), in: Capsule())
    }
}

/// The dates, the weights and how they changed.
private struct ProgressCompareSummary: View {
    let before: ProgressPhoto
    let after: ProgressPhoto

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            row("قبل", before)
            row("بعد", after)
            Divider()
            if let days = ProgressPhotoDates.between(before.day, after.day), days != 0 {
                HStack {
                    Text("المدة بين الصورتين").font(.subheadline)
                    Spacer()
                    Text(ProgressPhotoDates.days(abs(days)))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
            }
            HStack {
                Text("فرق الوزن").font(.subheadline)
                Spacer()
                Text(weightChange)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.primary)
                    .monospacedDigit()
            }
            Text(gw("قارني شكل الأرداف والخصر لا الرقم فقط: الشكل يتغيّر حتى لو لم يتحرّك الميزان.",
                    "قارن شكل الجسم لا الرقم فقط: الشكل يتغيّر حتى لو لم يتحرّك الميزان."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }

    private func row(_ title: String, _ p: ProgressPhoto) -> some View {
        HStack {
            Text(title).font(.subheadline.weight(.semibold))
            Text(ProgressPhotoDates.long(p.day))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(progressPhotoWeight(p.weight) ?? "—")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
        }
    }

    private var weightChange: String {
        guard let a = before.weight, let b = after.weight else { return "لا يوجد وزن مسجّل" }
        let diff = b - a
        if abs(diff) < 0.05 { return "الوزن نفسه" }
        return (diff > 0 ? "زاد " : "نقص ") + Fmt.n(abs(diff), digits: 1) + " كغ"
    }
}
