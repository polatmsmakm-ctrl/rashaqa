import SwiftUI
import UIKit

/// «التقرير الشهري»: one month on one page, to keep or share as an image.
@MainActor
struct MonthlyReportView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var offset = MonthlyReportView.defaultOffset()
    @State private var includePhotos = false
    @State private var working = false
    @State private var failed = false

    /// In the first three days of a month, the month before is the useful one.
    nonisolated static func defaultOffset(_ now: Date = Date()) -> Int {
        Fmt.calendar.component(.day, from: now) <= 3 ? -1 : 0
    }

    var body: some View {
        let report = MonthlyReport.make(store, monthOffset: offset)
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    MonthlyReportSwitcher(offset: $offset)
                    MonthlyReportCard(report: report, images: nil, showPhotos: true)
                    shareButtons(report)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("التقرير الشهري")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } }
            }
            .alert("تعذّر تجهيز الصورة", isPresented: $failed) {
                Button("حسنًا", role: .cancel) {}
            } message: {
                Text(gw("حاولي مرة أخرى، أو شاركي التقرير نصًّا.", "حاول مرة أخرى، أو شارك التقرير نصًّا."))
            }
        }
    }

    private func shareButtons(_ report: MonthlyReport) -> some View {
        VStack(spacing: 10) {
            if report.photoAfter != nil {
                Toggle(isOn: $includePhotos) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("إظهار صور التقدّم في الصورة")
                            .font(.subheadline.weight(.semibold))
                        Text(gw("الصور خاصة بكِ، ولا تظهر في الصورة المشاركة إلا إن فعّلتِ هذا الخيار.",
                                "الصور خاصة بك، ولا تظهر في الصورة المشاركة إلا إن فعّلت هذا الخيار."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .tint(Theme.primary)
                .card(14)
            }
            Button {
                shareImage(report)
            } label: {
                HStack(spacing: 8) {
                    if working { ProgressView().tint(.white) }
                    Label("مشاركة التقرير كصورة", systemImage: "photo")
                }
            }
            .buttonStyle(FilledButton())
            .disabled(working)
            Button {
                BackupShare.present([report.shareText])
            } label: {
                Label("مشاركة الملخص كنص", systemImage: "text.alignright")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SoftButton())
        }
    }

    private func shareImage(_ report: MonthlyReport) {
        working = true
        let withPhotos = includePhotos
        Task { @MainActor in
            var images: [String: UIImage] = [:]
            if withPhotos {
                for p in [report.photoBefore, report.photoAfter].compactMap({ $0 }) {
                    if let img = await ProgressPhotoCache.shared.image(p.file, maxPixel: 700) {
                        images[p.file] = img
                    }
                }
            }
            let url = MonthlyReportImage.write(report, images: images, showPhotos: withPhotos)
            working = false
            if let url = url {
                BackupShare.present([url])
            } else {
                failed = true
            }
        }
    }
}

/// Renders the card as a PNG: 390 pt wide, light, right to left, at 3×.
enum MonthlyReportImage {
    @MainActor
    static func render(_ report: MonthlyReport, images: [String: UIImage], showPhotos: Bool) -> UIImage? {
        let content = MonthlyReportCard(report: report, images: images, showPhotos: showPhotos)
            .padding(12)
            .frame(width: 390)
            .background(Color.white)
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 3
        renderer.proposedSize = ProposedViewSize(width: 390, height: nil)
        return renderer.uiImage
    }

    @MainActor
    static func write(_ report: MonthlyReport, images: [String: UIImage], showPhotos: Bool) -> URL? {
        guard let image = render(report, images: images, showPhotos: showPhotos), let png = image.pngData() else { return nil }
        let name = "تقرير-رشاقة-الشهري-" + Fmt.int(report.year) + "-" + String(format: "%02ld", report.month) + ".png"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try png.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}

private struct MonthlyReportSwitcher: View {
    @Binding var offset: Int

    var body: some View {
        HStack(spacing: 10) {
            Button {
                offset -= 1
            } label: {
                Label("الشهر السابق", systemImage: "chevron.backward")
            }
            .disabled(offset <= -36)
            Spacer(minLength: 0)
            Button {
                offset += 1
            } label: {
                HStack(spacing: 6) {
                    Text("التالي")
                    Image(systemName: "chevron.forward")
                }
            }
            .disabled(offset >= 0)
            .opacity(offset >= 0 ? 0.4 : 1)
        }
        .buttonStyle(SoftButton())
    }
}

// MARK: - The card (on screen and in the image)

/// `images` nil: on screen, photos load by themselves. A dictionary: for the image, the photos
/// already loaded (file → picture).
struct MonthlyReportCard: View {
    let report: MonthlyReport
    let images: [String: UIImage]?
    let showPhotos: Bool

    private var forImage: Bool { images != nil }
    private var tileColor: Color { forImage ? Color.black.opacity(0.045) : Theme.field }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            MonthlyReportHeader(report: report)
            MonthlyReportTiles(report: report, tileColor: tileColor)
            if !report.measures.isEmpty {
                MonthlyMeasures(report: report, tileColor: tileColor)
            }
            if showPhotos, let before = report.photoBefore, let after = report.photoAfter {
                MonthlyPhotoPair(before: before, after: after, images: images)
            }
            if !report.badges.isEmpty {
                MonthlyBadges(report: report, tileColor: tileColor)
            }
            HStack {
                Text("من تطبيق رشاقة")
                Spacer()
                Text(BackupFile.dateText(Date()))
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(forImage ? Color.white : Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

private struct MonthlyReportHeader: View {
    let report: MonthlyReport

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(report.name.isEmpty ? "تقريري الشهري" : "تقرير " + report.name + " الشهري")
                    .font(.headline)
                Spacer()
                Text("رشاقة").font(.subheadline.weight(.heavy))
            }
            Text("شهر " + report.title)
                .font(.subheadline)
                .opacity(0.85)
            Text(report.summary)
                .font(.title3.bold())
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.hero, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private struct MonthlyTile: View {
    let icon: String
    let title: String
    let value: String
    let detail: String
    let detailColor: Color
    let tint: Color
    let background: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
            Text(value)
                .font(.title3.bold())
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(detail)
                .font(.caption.weight(.medium))
                .foregroundStyle(detailColor)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct MonthlyReportTiles: View {
    let report: MonthlyReport
    let tileColor: Color

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                weightTile
                workoutsTile
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                recordsTile
                daysTile
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                foodTile
                waterTile
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private static func tone(_ good: Bool?) -> Color {
        guard let good = good else { return Color.secondary }
        return good ? Theme.good : Theme.carbs
    }

    private var weightTile: some View {
        var value: String = "—"
        var detail: String = gw("لم تسجّلي وزنًا هذا الشهر", "لم تسجّل وزنًا هذا الشهر")
        var color: Color = Color.secondary
        if let kg = report.weightTo {
            value = Fmt.n(kg, digits: 1) + " كغ"
            detail = "وزن واحد هذا الشهر"
            if report.weighIns > 1 { detail = Fmt.int(report.weighIns) + " مرات وزن" }
        }
        if let c = report.weightChange {
            detail = "هذا الشهر " + WeeklyReport.kgText(c)
            color = Self.tone(report.weightGood(c))
        }
        return MonthlyTile(icon: "scalemass.fill", title: "الوزن", value: value, detail: detail,
                           detailColor: color, tint: Theme.primary, background: tileColor)
    }

    private var workoutsTile: some View {
        var detail: String = report.sets > 0 ? Fmt.int(report.sets) + " مجموعة منجزة" : "لا مجموعات مسجّلة"
        if report.fullWeeks > 0 { detail += "\n" + AwardText.weeks(report.fullWeeks) + " مكتملة" }
        var good: Bool? = nil
        if report.workoutsPlanned > 0 { good = Double(report.workouts) >= Double(report.workoutsPlanned) * 0.8 }
        return MonthlyTile(icon: "dumbbell.fill", title: "التمارين", value: WeeklyReport.workoutsText(report.workouts),
                           detail: detail, detailColor: Self.tone(good), tint: Theme.good, background: tileColor)
    }

    private var recordsTile: some View {
        let detail: String = report.records > 0
            ? gw("أوزان أثقل من كل ما رفعتِه قبلها", "أوزان أثقل من كل ما رفعته قبلها")
            : "لا أرقام جديدة هذا الشهر"
        return MonthlyTile(icon: "trophy.fill", title: "الأرقام القياسية", value: Fmt.int(report.records),
                           detail: detail, detailColor: report.records > 0 ? Theme.good : Color.secondary,
                           tint: Theme.carbs, background: tileColor)
    }

    private var daysTile: some View {
        let good: Bool = Double(report.loggedDays) >= Double(report.days) * 0.7
        var detail: String = gw("أيام سجّلتِ فيها أكلكِ", "أيام سجّلت فيها أكلك")
        if report.bestStreak >= 2 { detail = "أطول سلسلة " + AwardText.days(report.bestStreak) }
        return MonthlyTile(icon: "calendar", title: "أيام التسجيل",
                           value: Fmt.int(report.loggedDays) + " من " + Fmt.int(report.days),
                           detail: detail, detailColor: report.loggedDays > 0 ? Self.tone(good) : Color.secondary,
                           tint: Theme.fat, background: tileColor)
    }

    private var foodTile: some View {
        var value: String = "—"
        var detail: String = "لا يوجد أكل مسجّل"
        if report.loggedDays > 0 {
            value = Fmt.n(report.avgKcal) + " سعرة"
            detail = "بروتين " + Fmt.n(report.avgProtein) + " غ في اليوم"
            if let t = report.proteinTarget { detail += " من " + Fmt.n(t) }
        }
        var good: Bool? = nil
        if report.loggedDays > 0, let t = report.proteinTarget, t > 0 { good = report.avgProtein >= t * 0.9 }
        return MonthlyTile(icon: "flame.fill", title: "متوسط السعرات", value: value, detail: detail,
                           detailColor: Self.tone(good), tint: Theme.carbs, background: tileColor)
    }

    private var waterTile: some View {
        MonthlyTile(icon: "drop.fill", title: "أيام هدف الماء", value: Fmt.int(report.waterGoalDays),
                    detail: "من " + Fmt.int(report.days) + " يومًا",
                    detailColor: Color.secondary, tint: Theme.water, background: tileColor)
    }
}

private struct MonthlyMeasures: View {
    let report: MonthlyReport
    let tileColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("القياسات").font(.subheadline.weight(.semibold))
                Spacer()
                Text("التغيّر خلال الشهر بالسم").font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                ForEach(report.measures) { m in
                    MonthlyMeasureTile(measure: m, tileColor: tileColor)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct MonthlyMeasureTile: View {
    let measure: WeeklyReport.Measure
    let tileColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(measure.title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(measure.latest.map { Fmt.n($0, digits: 1) } ?? "—")
                .font(.headline)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(changeText)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(changeColor)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(tileColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var changeText: String {
        guard let c = measure.change, abs(c) >= 0.1 else { return measure.first == nil ? "أول قياس" : "ثابت" }
        return (c > 0 ? "زاد " : "نقص ") + Fmt.n(abs(c), digits: 1)
    }

    private var changeColor: Color {
        guard let c = measure.change, abs(c) >= 0.1 else { return Color.secondary }
        return (c > 0) == measure.upIsGood ? Theme.good : Theme.carbs
    }
}

/// The first and the last photo of the month, side by side.
private struct MonthlyPhotoPair: View {
    let before: ProgressPhoto
    let after: ProgressPhoto
    let images: [String: UIImage]?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("الصور: أول الشهر وآخره").font(.subheadline.weight(.semibold))
            HStack(spacing: 8) {
                tile(before)
                tile(after)
            }
        }
    }

    private func tile(_ p: ProgressPhoto) -> some View {
        VStack(spacing: 4) {
            Color.clear
                .aspectRatio(3.0 / 4.0, contentMode: .fit)
                .overlay { picture(p) }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            Text(ProgressPhotoDates.short(p.day) + (p.weight.map { " · " + Fmt.n($0, digits: 1) + " كغ" } ?? ""))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func picture(_ p: ProgressPhoto) -> some View {
        if let images = images {
            if let img = images[p.file] {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                Color.black.opacity(0.06)
            }
        } else {
            ProgressPhotoImage(file: p.file, maxPixel: 600)
        }
    }
}

private struct MonthlyBadges: View {
    let report: MonthlyReport
    let tileColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("أوسمة الشهر").font(.subheadline.weight(.semibold))
                Spacer()
                Text(AwardText.badges(report.badges.count)).font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(report.badges.prefix(8)) { b in
                    HStack(spacing: 10) {
                        Image(systemName: b.icon)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .background(Theme.carbs, in: Circle())
                        Text(b.title)
                            .font(.subheadline)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(Fmt.shortDate(b.date))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .padding(.vertical, 5)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(tileColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}

// MARK: - Entry point

/// A row for any List section of «حسابي» that opens the monthly report.
struct MonthlyReportRow: View {
    @EnvironmentObject var store: Store
    @State private var open = false

    var body: some View {
        Button {
            open = true
        } label: {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("التقرير الشهري")
                    Text(MonthlyReport.make(store, monthOffset: MonthlyReportView.defaultOffset()).summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            } icon: {
                Image(systemName: "calendar")
            }
        }
        .sheet(isPresented: $open) { MonthlyReportView() }
    }
}
