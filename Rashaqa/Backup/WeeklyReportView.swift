import SwiftUI
import UIKit

/// «التقرير الأسبوعي»: the last 7 days (or the weeks before), to share with her coach.
@MainActor
struct WeeklyReportView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var offset = 0
    @State private var failed = false

    var body: some View {
        let report = WeeklyReport.make(store, weekOffset: offset)
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    WeeklyReportWeekSwitcher(offset: $offset)
                    WeeklyReportCard(report: report, forImage: false)
                    shareButtons(report)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("التقرير الأسبوعي")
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

    private func shareButtons(_ report: WeeklyReport) -> some View {
        VStack(spacing: 10) {
            Button {
                shareImage(report)
            } label: {
                Label("مشاركة التقرير كصورة", systemImage: "photo")
            }
            .buttonStyle(FilledButton())
            Button {
                BackupShare.present([report.shareText])
            } label: {
                Label("مشاركة الملخص كنص", systemImage: "text.alignright")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SoftButton())
            Text(gw("أرسليه إلى المدربة عبر واتساب لكي تتابع معكِ أسبوعًا بأسبوع.", "أرسله إلى المدربة عبر واتساب لكي تتابع معك أسبوعًا بأسبوع."))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func shareImage(_ report: WeeklyReport) {
        guard let url = WeeklyReportImage.write(report) else {
            failed = true
            return
        }
        BackupShare.present([url])
    }
}

/// Renders the report card as a PNG: 390 pt wide, light, right-to-left, at 3×.
enum WeeklyReportImage {
    @MainActor
    static func render(_ report: WeeklyReport) -> UIImage? {
        let content = WeeklyReportCard(report: report, forImage: true)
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
    static func write(_ report: WeeklyReport) -> URL? {
        guard let image = render(report), let png = image.pngData() else { return nil }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("تقرير-رشاقة-" + Fmt.dayKey(report.end) + ".png")
        do {
            try png.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}

private struct WeeklyReportWeekSwitcher: View {
    @Binding var offset: Int

    var body: some View {
        HStack(spacing: 10) {
            Button {
                offset -= 1
            } label: {
                Label("الأسبوع السابق", systemImage: "chevron.backward")
            }
            .disabled(offset <= -104)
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

// MARK: - The card (shown in the sheet and rendered to the image)

struct WeeklyReportCard: View {
    let report: WeeklyReport
    var forImage = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            WeeklyReportHeader(report: report)
            WeeklyReportTiles(report: report, tileColor: tileColor)
            WeeklyReportDays(report: report, tileColor: tileColor)
            if !report.measures.isEmpty {
                WeeklyReportMeasures(report: report, tileColor: tileColor)
            }
            if !report.lifts.isEmpty {
                WeeklyReportLifts(report: report, tileColor: tileColor)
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
        .background(cardColor, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var tileColor: Color { forImage ? Color.black.opacity(0.045) : Theme.field }
    private var cardColor: Color { forImage ? Color.white : Theme.card }
}

private struct WeeklyReportHeader: View {
    let report: WeeklyReport

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(report.name.isEmpty ? "تقريري الأسبوعي" : "تقرير " + report.name + " الأسبوعي")
                    .font(.headline)
                Spacer()
                Text("رشاقة").font(.subheadline.weight(.heavy))
            }
            Text(report.rangeText + " " + Fmt.int(Fmt.calendar.component(.year, from: report.end)))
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

private struct WeeklyReportTile: View {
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

private struct WeeklyReportTiles: View {
    let report: WeeklyReport
    let tileColor: Color

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                weightTile
                workoutsTile
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                kcalTile
                proteinTile
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                waterTile
                daysTile
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private static func tone(_ good: Bool?) -> Color {
        guard let good else { return Color.secondary }
        return good ? Theme.good : Theme.carbs
    }

    private var weightTile: some View {
        var detail: String = gw("لم تسجّلي وزنًا هذا الأسبوع", "لم تسجّل وزنًا هذا الأسبوع")
        var color: Color = Color.secondary
        if let c = report.weightChange {
            detail = "هذا الأسبوع " + WeeklyReport.kgText(c)
            color = Self.tone(report.weightGood(c))
        } else if report.weightTo != nil {
            detail = gw("أول وزن تسجّلينه", "أول وزن تسجّله")
        }
        if let all = report.sinceStart {
            detail += "\nمن البداية " + WeeklyReport.kgText(all)
        }
        var value: String = "—"
        if let kg = report.weightTo { value = Fmt.n(kg, digits: 1) + " كغ" }
        return WeeklyReportTile(icon: "scalemass.fill", title: "الوزن", value: value,
                                detail: detail, detailColor: color, tint: Theme.primary, background: tileColor)
    }

    private var workoutsTile: some View {
        let planned: Int = report.workoutsPlanned
        let done: Int = report.workoutsDone
        var value: String = Fmt.int(done)
        if planned > 0 { value += " من " + Fmt.int(planned) }
        let detail: String
        if planned > 0 && done >= planned {
            detail = "كل تمارين الأسبوع"
        } else if planned > done {
            detail = "تبقّى " + WeeklyReport.workoutsText(planned - done)
        } else {
            detail = gw("تمارين أنجزتِها", "تمارين أنجزتها")
        }
        return WeeklyReportTile(icon: "dumbbell.fill", title: "التمارين", value: value, detail: detail,
                                detailColor: Self.tone(report.workoutsOnTrack), tint: Theme.good, background: tileColor)
    }

    private var kcalTile: some View {
        var value: String = "—"
        var detail: String = "لا يوجد أكل مسجّل"
        if report.daysLogged > 0 {
            value = Fmt.n(report.avgKcal)
            detail = "في اليوم"
            if let t = report.kcalTarget { detail = "من " + Fmt.n(t) + " في اليوم" }
        }
        return WeeklyReportTile(icon: "flame.fill", title: "متوسط السعرات", value: value, detail: detail,
                                detailColor: Self.tone(report.kcalOnTrack), tint: Theme.carbs, background: tileColor)
    }

    private var proteinTile: some View {
        var value: String = "—"
        var detail: String = "لا يوجد أكل مسجّل"
        if report.daysLogged > 0 {
            value = Fmt.n(report.avgProtein) + " غ"
            detail = "في اليوم"
            if let t = report.proteinTarget { detail = "من " + Fmt.n(t) + " غ في اليوم" }
        }
        return WeeklyReportTile(icon: "bolt.fill", title: "متوسط البروتين", value: value, detail: detail,
                                detailColor: Self.tone(report.proteinOnTrack), tint: Theme.protein, background: tileColor)
    }

    private var waterTile: some View {
        var value: String = "—"
        var detail: String = "لا يوجد ماء مسجّل"
        if report.waterDays > 0 {
            value = Fmt.n(report.avgWater / 1000, digits: 1) + " لتر"
            detail = "في اليوم"
            if let t = report.waterTarget { detail = "من " + Fmt.n(t / 1000, digits: 1) + " لتر في اليوم" }
        }
        return WeeklyReportTile(icon: "drop.fill", title: "متوسط الماء", value: value, detail: detail,
                                detailColor: Self.tone(report.waterOnTrack), tint: Theme.water, background: tileColor)
    }

    private var daysTile: some View {
        let good: Bool = report.daysLogged >= 5
        let value: String = Fmt.int(report.daysLogged) + " من 7"
        return WeeklyReportTile(icon: "calendar", title: "أيام التسجيل", value: value,
                                detail: gw("أيام سجّلتِ فيها أكلكِ", "أيام سجّلت فيها أكلك"),
                                detailColor: Self.tone(good), tint: Theme.fat, background: tileColor)
    }
}

private struct WeeklyReportDays: View {
    let report: WeeklyReport
    let tileColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("يومًا بيوم").font(.subheadline.weight(.semibold))
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(report.days) { day in
                    WeeklyReportDayColumn(day: day, target: report.kcalTarget ?? 2000, tileColor: tileColor)
                }
            }
            HStack(spacing: 12) {
                Label("السعرات", systemImage: "square.fill").foregroundStyle(Theme.primary)
                Label("فوق الهدف", systemImage: "square.fill").foregroundStyle(Theme.carbs)
                Label("تمرين", systemImage: "dumbbell.fill").foregroundStyle(Theme.good)
            }
            .font(.caption2)
        }
    }
}

private struct WeeklyReportDayColumn: View {
    let day: WeeklyReport.Day
    let target: Double
    let tileColor: Color

    var body: some View {
        VStack(spacing: 4) {
            Text(day.kcal > 0 ? Fmt.n(day.kcal) : "")
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(tileColor)
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(barColor)
                    .frame(height: barHeight)
            }
            .frame(height: 56)
            Image(systemName: day.trained ? "dumbbell.fill" : "circle")
                .font(.system(size: 8))
                .foregroundStyle(day.trained ? Theme.good : Color.secondary.opacity(0.4))
            Text(weekdayName)
                .font(.system(size: 10))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
    }

    private var barHeight: CGFloat {
        let ratio = min(day.kcal / max(target, 1), 1.3)
        return CGFloat(ratio / 1.3) * 56
    }

    private var barColor: Color { day.kcal > target * 1.1 ? Theme.carbs : Theme.primary }

    private var weekdayName: String {
        let i = day.weekday - 1
        return Fmt.weekdaysShort.indices.contains(i) ? Fmt.weekdaysShort[i] : ""
    }
}

private struct WeeklyReportMeasures: View {
    let report: WeeklyReport
    let tileColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("القياسات").font(.subheadline.weight(.semibold))
                Spacer()
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                ForEach(report.measures) { m in
                    WeeklyReportMeasureTile(measure: m, tileColor: tileColor)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var subtitle: String {
        let last = report.measuredDay.flatMap { Fmt.date($0) }.map { "آخر قياس " + Fmt.shortDate($0) } ?? ""
        return last.isEmpty ? "مقارنة بأول قياس" : last + " · مقارنة بأول قياس"
    }
}

private struct WeeklyReportMeasureTile: View {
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
        guard let c = measure.change, abs(c) >= 0.1 else { return "سم" }
        return (c > 0 ? "زاد " : "نقص ") + Fmt.n(abs(c), digits: 1)
    }

    private var changeColor: Color {
        guard let c = measure.change, abs(c) >= 0.1 else { return Color.secondary }
        return (c > 0) == measure.upIsGood ? Theme.good : Theme.carbs
    }
}

private struct WeeklyReportLifts: View {
    let report: WeeklyReport
    let tileColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("أقوى أوزان الأسبوع").font(.subheadline.weight(.semibold))
            VStack(spacing: 0) {
                ForEach(Array(report.lifts.enumerated()), id: \.element.id) { pair in
                    WeeklyReportLiftRow(rank: pair.offset + 1, lift: pair.element)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(tileColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}

private struct WeeklyReportLiftRow: View {
    let rank: Int
    let lift: WeeklyReport.Lift

    var body: some View {
        HStack(spacing: 8) {
            Text(Fmt.int(rank))
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Theme.primary, in: Circle())
            Text(lift.name)
                .font(.subheadline)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if lift.record {
                Text("رقم جديد")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Theme.good)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Theme.good.opacity(0.15), in: Capsule())
            }
            Spacer(minLength: 4)
            Text(lift.text)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
        }
        .padding(.vertical, 6)
    }
}

// MARK: - Entry points

/// A row that opens the report, with this week's one-line summary under it.
/// Put it in any List section of «حسابي».
@MainActor
struct WeeklyReportRow: View {
    @EnvironmentObject var store: Store
    @State private var open = false

    var body: some View {
        Button {
            open = true
        } label: {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("التقرير الأسبوعي")
                    Text(WeeklyReport.make(store, weekOffset: 0).summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            } icon: {
                Image(systemName: "chart.bar.doc.horizontal")
            }
        }
        .sheet(isPresented: $open) { WeeklyReportView() }
    }
}

/// Opens the report for the CI screenshot `-screen report`. Attach once to ProfileView.
@MainActor
struct WeeklyReportScreenHook: ViewModifier {
    @State private var open = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                if Screens.take("report") {
                    Task {
                        try? await Task.sleep(nanoseconds: 600_000_000)
                        open = true
                    }
                }
            }
            .sheet(isPresented: $open) { WeeklyReportView() }
    }
}
