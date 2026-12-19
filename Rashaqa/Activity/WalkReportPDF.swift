import SwiftUI
import UIKit
import QuickLook

// MARK: - Colours and type for paper

/// Fixed light colours for the printed report (the app's pink, on white).
enum WalkPaper {
    static let size = CGSize(width: 595, height: 842)
    static let pageCount = 4

    static let ink = Color(UIColor(hex: 0x1F1A1C))
    static let muted = Color(UIColor(hex: 0x7A6E73))
    static let line = Color(UIColor(hex: 0xEDE4E8))
    static let panel = Color(UIColor(hex: 0xFBF6F8))
    static let pink = Color(UIColor(hex: 0xD6406E))
    static let pinkSoft = Color(UIColor(hex: 0xFCE8EE))
    static let orange = Color(UIColor(hex: 0xE8962A))
    static let green = Color(UIColor(hex: 0x1F9D55))
    static let teal = Color(UIColor(hex: 0x2A9D8F))
    static let blue = Color(UIColor(hex: 0x2F80ED))
    static let hero = LinearGradient(colors: [Color(UIColor(hex: 0xEE6688)), Color(UIColor(hex: 0xB8285A))],
                                     startPoint: .topLeading, endPoint: .bottomTrailing)

    static func paceColor(_ p: WalkPace?) -> Color {
        switch p {
        case .slow?: return teal
        case .moderate?: return blue
        case .brisk?: return orange
        case nil: return Color(UIColor(hex: 0xC9BFC4))
        }
    }

    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    static func speed(_ v: Double?) -> String {
        guard let v = v else { return "—" }
        return String(format: "%.1f", v)
    }

    /// "4.6 كم/س", or "—" when the speed is not known.
    static func speedText(_ v: Double?) -> String {
        guard let v = v else { return "—" }
        return String(format: "%.1f", v) + " كم/س"
    }

    /// "3 طوابق", "14 طابقًا".
    static func floors(_ n: Int) -> String {
        if n == 1 { return "طابق واحد" }
        if n == 2 { return "طابقان" }
        return String(n) + (n <= 10 ? " طوابق" : " طابقًا")
    }

    static func kcal(_ k: Double) -> String { Fmt.n(max(0, k)) }

    static func km(_ m: Double) -> String { WalkFmt.km(m) }
}

// MARK: - One page

/// A4 page `page` of the report (0 to 3), white, right to left.
struct WalkReportPage: View {
    let report: WalkReport
    let page: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            WalkPageFooter(report: report, page: page)
        }
        .padding(.horizontal, 34)
        .padding(.top, 30)
        .padding(.bottom, 20)
        .frame(width: WalkPaper.size.width, height: WalkPaper.size.height)
        .background(Color.white)
        .foregroundStyle(WalkPaper.ink)
        .environment(\.layoutDirection, .rightToLeft)
        .environment(\.colorScheme, .light)
    }

    @ViewBuilder private var content: some View {
        switch page {
        case 0: WalkSummaryPage(r: report)
        case 1: WalkBoutsPage(r: report)
        case 2: WalkHoursPage(r: report)
        default: WalkWeekPage(r: report)
        }
    }
}

private struct WalkPageFooter: View {
    let report: WalkReport
    let page: Int

    var body: some View {
        let made: String = "أُنشئ " + Fmt.shortDate(report.made) + " " + WalkFmt.time(report.made)
        let number: String = "صفحة " + String(page + 1) + " من " + String(WalkPaper.pageCount)
        return VStack(spacing: 6) {
            Rectangle().fill(WalkPaper.line).frame(height: 1)
            HStack {
                Text("رشاقة · تقرير المشي المفصّل")
                    .font(WalkPaper.font(8.5, .semibold))
                    .foregroundStyle(WalkPaper.pink)
                Spacer()
                Text(made)
                Text("·")
                Text(number)
            }
            .font(WalkPaper.font(8.5))
            .foregroundStyle(WalkPaper.muted)
        }
    }
}

/// The small heading on pages 2 to 4.
private struct WalkPageHeading: View {
    let title: String
    let subtitle: String
    let report: WalkReport

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(WalkPaper.font(19, .bold))
                Spacer()
                Text(report.dayText)
                    .font(WalkPaper.font(10, .semibold))
                    .foregroundStyle(WalkPaper.pink)
            }
            Text(subtitle)
                .font(WalkPaper.font(9.5))
                .foregroundStyle(WalkPaper.muted)
            Rectangle().fill(WalkPaper.pink).frame(height: 2).padding(.top, 4)
        }
    }
}

struct WalkSectionTitle: View {
    let title: String
    let icon: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(WalkPaper.pink)
            Text(title)
                .font(WalkPaper.font(13, .bold))
        }
    }
}

// MARK: - Page 1: the summary

private struct WalkSummaryPage: View {
    let r: WalkReport

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            WalkHeroHeader(r: r)
            WalkTiles(r: r)
            WalkBurnPanel(r: r)
            WalkPaceSplit(r: r)
        }
    }
}

private struct WalkHeroHeader: View {
    let r: WalkReport

    var body: some View {
        let who: String = r.name.isEmpty ? "" : r.name + " · "
        let size: String = Fmt.n(r.kg, digits: 1) + " كغ · " + Fmt.n(r.cm) + " سم"
        let bodyText: String = who + size
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("رشاقة")
                    .font(WalkPaper.font(10, .bold))
                    .opacity(0.85)
                Text("تقرير المشي المفصّل")
                    .font(WalkPaper.font(24, .heavy))
                Text(r.dayText)
                    .font(WalkPaper.font(12, .semibold))
                Text(bodyText)
                    .font(WalkPaper.font(10))
                    .opacity(0.9)
            }
            Spacer()
            Image(systemName: "figure.walk.motion")
                .font(.system(size: 44, weight: .bold))
                .opacity(0.9)
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WalkPaper.hero, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct WalkTile: View {
    let icon: String
    let title: String
    let value: String
    let unit: String
    let note: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(color)
                Text(title)
                    .font(WalkPaper.font(9, .semibold))
                    .foregroundStyle(WalkPaper.muted)
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(WalkPaper.font(17, .bold))
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(unit)
                    .font(WalkPaper.font(9))
                    .foregroundStyle(WalkPaper.muted)
            }
            Text(note)
                .font(WalkPaper.font(8))
                .foregroundStyle(WalkPaper.muted)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading)
        .padding(9)
        .background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct WalkTiles: View {
    let r: WalkReport

    var body: some View {
        let goalNote: String = "الهدف " + StepFmt.steps(r.goal) + " · " + Fmt.n(r.goalShare * 100) + "%"
        let kmNote: String = r.estimated ? "تقدير بطول خطوتك" : "مقاسة من الهاتف"
        let pace: WalkPace? = r.kmh.map { WalkPace.of(kmh: $0) }
        let paceNote: String = pace?.title ?? "لم تُقَس"
        let topValue: String = WalkPaper.speed(r.top?.kmh)
        let topNote: String = r.top.map { "الساعة " + WalkFmt.time($0.at) } ?? "—"
        let first: String = r.firstStep.map { WalkFmt.time($0) } ?? "—"
        let last: String = r.lastStep.map { WalkFmt.time($0) } ?? "—"
        let span: String = r.activeDay.map { "يوم نشاط " + WalkFmt.duration($0.seconds) } ?? ""
        let climbed: Int = r.floors ?? 0
        let floors: String = climbed > 0 ? "صعود " + WalkPaper.floors(climbed) : ""
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                WalkTile(icon: "shoeprints.fill", title: "الخطوات", value: StepFmt.steps(r.steps), unit: "خطوة",
                         note: goalNote, color: WalkPaper.pink)
                WalkTile(icon: "point.topleft.down.curvedto.point.bottomright.up", title: "المسافة",
                         value: WalkPaper.km(r.metres), unit: "كم", note: kmNote, color: WalkPaper.teal)
                WalkTile(icon: "timer", title: "وقت المشي الفعلي", value: WalkFmt.duration(r.seconds), unit: "",
                         note: "حركة فعلية دون التوقفات", color: WalkPaper.blue)
                WalkTile(icon: "flame.fill", title: "الحرق الصافي", value: WalkPaper.kcal(r.kcal), unit: "سعرة",
                         note: "فوق حرق الراحة", color: WalkPaper.orange)
            }
            HStack(spacing: 8) {
                WalkTile(icon: "speedometer", title: "متوسط السرعة", value: WalkPaper.speed(r.kmh), unit: "كم/س",
                         note: paceNote, color: WalkPaper.paceColor(pace))
                WalkTile(icon: "hare.fill", title: "أعلى سرعة", value: topValue, unit: "كم/س",
                         note: topNote, color: WalkPaper.orange)
                WalkTile(icon: "sunrise.fill", title: "أول خطوة", value: first, unit: "",
                         note: floors, color: WalkPaper.green)
                WalkTile(icon: "moon.stars.fill", title: "آخر خطوة", value: last, unit: "",
                         note: span, color: WalkPaper.pink)
            }
        }
    }
}

private struct WalkKeyRow: View {
    let title: String
    let note: String
    let value: String
    let color: Color

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(WalkPaper.font(10.5, .semibold))
                if !note.isEmpty {
                    Text(note)
                        .font(WalkPaper.font(8.5))
                        .foregroundStyle(WalkPaper.muted)
                }
            }
            Spacer(minLength: 8)
            Text(value)
                .font(WalkPaper.font(12, .bold))
                .foregroundStyle(color)
        }
    }
}

private struct WalkBurnPanel: View {
    let r: WalkReport

    var body: some View {
        let added: String = r.addToNeed ? "+" + WalkPaper.kcal(r.added) + " سعرة" : "متوقف"
        let addedNote: String = r.addToNeed ? "حرق ما بعد أول 5,000 خطوة، أُضيف إلى هدف أكلك" : "إضافة الحرق إلى الاحتياج متوقفة"
        let perKm: String = r.kcalPerKm.map { Fmt.n($0) + " سعرة/كم" } ?? "—"
        let per1000: String = r.kcalPer1000Steps.map { Fmt.n($0) + " سعرة لكل 1,000 خطوة" } ?? ""
        let dates: String = r.kcal >= WalkReport.dateKcal ? "≈ " + Fmt.n(r.dates) + " تمرات" : "—"
        return VStack(alignment: .leading, spacing: 9) {
            WalkSectionTitle(title: "الحرق بالتفصيل", icon: "flame.fill")
            WalkKeyRow(title: "حرق المشي الصافي", note: "ما زاد على حرق جسمك وهو مرتاح؛ هذا ما يُحسب لك",
                       value: WalkPaper.kcal(r.kcal) + " سعرة", color: WalkPaper.orange)
            Rectangle().fill(WalkPaper.line).frame(height: 1)
            WalkKeyRow(title: "الحرق الكامل أثناء المشي", note: "مع ما يحرقه الجسم في الراحة خلال وقت المشي",
                       value: WalkPaper.kcal(r.gross) + " سعرة", color: WalkPaper.ink)
            Rectangle().fill(WalkPaper.line).frame(height: 1)
            WalkKeyRow(title: "أُضيف إلى احتياجك اليومي", note: addedNote, value: added, color: WalkPaper.pink)
            Rectangle().fill(WalkPaper.line).frame(height: 1)
            WalkKeyRow(title: "معدّل الحرق", note: per1000, value: perKm, color: WalkPaper.ink)
            Rectangle().fill(WalkPaper.line).frame(height: 1)
            WalkKeyRow(title: "يعادل تقريبًا", note: "التمرة الواحدة ≈ 23 سعرة", value: dates, color: WalkPaper.ink)
        }
        .padding(14)
        .background(WalkPaper.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct WalkPaceSplit: View {
    let r: WalkReport

    var body: some View {
        let total: Double = max(1, r.paces.reduce(0) { $0 + $1.seconds })
        let unmeasuredTime: String = WalkFmt.duration(r.unmeasured)
        let unmeasured: String = r.unmeasured >= 60 ? "و" + unmeasuredTime + " مشي لم يقس الهاتف سرعته (حُسب بسرعة متوسطة)." : ""
        return VStack(alignment: .leading, spacing: 9) {
            WalkSectionTitle(title: "وقتك وحرقك حسب السرعة", icon: "speedometer")
            ForEach(r.paces) { s in
                WalkPaceBar(share: s, fraction: s.seconds / total)
            }
            if !unmeasured.isEmpty {
                Text(unmeasured)
                    .font(WalkPaper.font(8.5))
                    .foregroundStyle(WalkPaper.muted)
            }
        }
    }
}

private struct WalkPaceBar: View {
    let share: WalkPaceShare
    let fraction: Double

    var body: some View {
        let color: Color = WalkPaper.paceColor(share.pace)
        let time: String = WalkFmt.duration(share.seconds)
        let km: String = WalkPaper.km(share.metres)
        let stepsText: String = StepFmt.steps(share.steps)
        let detail: String = time + " · " + km + " كم · " + stepsText + " خطوة"
        let percent: String = Fmt.n(fraction * 100) + "%"
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(share.pace.title)
                    .font(WalkPaper.font(10.5, .bold))
                    .foregroundStyle(color)
                Text(share.pace.range)
                    .font(WalkPaper.font(8))
                    .foregroundStyle(WalkPaper.muted)
            }
            .frame(width: 92, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(color.opacity(0.14))
                        Capsule().fill(color)
                            .frame(width: max(fraction > 0 ? 6 : 0, geo.size.width * CGFloat(min(1, fraction))))
                    }
                }
                .frame(height: 9)
                Text(detail)
                    .font(WalkPaper.font(8.5))
                    .foregroundStyle(WalkPaper.muted)
            }
            VStack(alignment: .trailing, spacing: 1) {
                Text(WalkPaper.kcal(share.kcal) + " سعرة")
                    .font(WalkPaper.font(10.5, .bold))
                Text(percent + " من الوقت")
                    .font(WalkPaper.font(8))
                    .foregroundStyle(WalkPaper.muted)
            }
            .frame(width: 78, alignment: .trailing)
        }
    }
}

// MARK: - Page 2: findings, the day's shape and the walking stretches

private struct WalkBoutsPage: View {
    let r: WalkReport
    static let maxRows = 11

    var body: some View {
        let shown: [WalkBout] = WalkBoutsPage.pick(r.bouts)
        let hidden: Int = r.bouts.count - shown.count
        return VStack(alignment: .leading, spacing: 16) {
            WalkPageHeading(title: "يومك في المشي", subtitle: "أهم ما في يومك، وشكل مشيك ساعة بساعة، وفترات المشي المتواصل.", report: r)
            WalkNotes(notes: r.notes)
            WalkHourChart(r: r)
            VStack(alignment: .leading, spacing: 8) {
                WalkSectionTitle(title: r.realWalks ? "المشيات الحقيقية (500 خطوة متواصلة أو أكثر)" : "فترات المشي المتواصل",
                                 icon: "figure.walk")
                if shown.isEmpty {
                    Text("لا توجد مشية متواصلة بـ 500 خطوة أو أكثر هذا اليوم.")
                        .font(WalkPaper.font(10))
                        .foregroundStyle(WalkPaper.muted)
                } else {
                    WalkTable(columns: WalkBoutsPage.columns, rows: shown.enumerated().map { WalkBoutsPage.row($0.offset, $0.element) })
                    if hidden > 0 {
                        Text("و" + String(hidden) + " فترات أقصر لم تظهر هنا.")
                            .font(WalkPaper.font(8.5))
                            .foregroundStyle(WalkPaper.muted)
                    }
                }
            }
        }
    }

    static let columns: [WalkTableColumn] = [
        WalkTableColumn(title: "#", width: 22), WalkTableColumn(title: "من – إلى", width: 110),
        WalkTableColumn(title: "المدة", width: 66), WalkTableColumn(title: "الخطوات", width: 62),
        WalkTableColumn(title: "المسافة", width: 58), WalkTableColumn(title: "السرعة", width: 62),
        WalkTableColumn(title: "الحرق", width: 0),
    ]

    static func pick(_ bouts: [WalkBout]) -> [WalkBout] {
        guard bouts.count > maxRows else { return bouts }
        let biggest = bouts.sorted { $0.steps > $1.steps }.prefix(maxRows)
        return biggest.sorted { $0.start < $1.start }
    }

    static func row(_ i: Int, _ b: WalkBout) -> WalkTableRow {
        let pace: WalkPace? = b.kmh.map { WalkPace.of(kmh: $0) }
        let when: String = WalkFmt.time(b.start) + " – " + WalkFmt.time(b.end)
        let speed: String = WalkPaper.speedText(b.kmh)
        return WalkTableRow(cells: [String(i + 1), when, WalkFmt.duration(b.seconds), StepFmt.steps(b.steps),
                               WalkPaper.km(b.metres) + " كم", speed, WalkPaper.kcal(b.kcal) + " سعرة"],
                       accent: WalkPaper.paceColor(pace), accentColumn: 5)
    }
}

struct WalkNotes: View {
    let notes: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            WalkSectionTitle(title: "أهم الملاحظات", icon: "sparkles")
            ForEach(Array(notes.enumerated()), id: \.offset) { item in
                HStack(alignment: .top, spacing: 7) {
                    Circle().fill(WalkPaper.pink).frame(width: 5, height: 5).padding(.top, 5)
                    Text(item.element)
                        .font(WalkPaper.font(10.5))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WalkPaper.pinkSoft.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// 24 bars of steps, each coloured by its hour's speed.
private struct WalkHourChart: View {
    let r: WalkReport

    var body: some View {
        let all: [WalkHour] = (0..<24).map { h in r.hours.first(where: { $0.hour == h }) ?? WalkHour(hour: h) }
        let top: Int = max(1, all.map { $0.steps }.max() ?? 1)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                WalkSectionTitle(title: "الخطوات ساعة بساعة", icon: "chart.bar.fill")
                Spacer()
                ForEach(WalkPace.allCases) { p in
                    HStack(spacing: 3) {
                        Circle().fill(WalkPaper.paceColor(p)).frame(width: 6, height: 6)
                        Text(p.short).font(WalkPaper.font(8)).foregroundStyle(WalkPaper.muted)
                    }
                }
            }
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(all) { h in
                    WalkHourBar(hour: h, fraction: Double(h.steps) / Double(top))
                }
            }
            .frame(height: 118)
            HStack(spacing: 3) {
                ForEach(0..<24, id: \.self) { h in
                    Text(h % 3 == 0 ? WalkFmt.hour(h) : "")
                        .font(WalkPaper.font(7))
                        .foregroundStyle(WalkPaper.muted)
                        .lineLimit(1)
                        .fixedSize()
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

private struct WalkHourBar: View {
    let hour: WalkHour
    let fraction: Double

    var body: some View {
        let pace: WalkPace? = hour.kmh.map { WalkPace.of(kmh: $0) }
        let label: String = hour.steps >= 1000 ? Fmt.n(Double(hour.steps) / 1000, digits: 1) + "k" : ""
        return VStack(spacing: 2) {
            Spacer(minLength: 0)
            Text(label)
                .font(WalkPaper.font(6.5, .semibold))
                .foregroundStyle(WalkPaper.muted)
                .lineLimit(1)
                .fixedSize()
            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                .fill(hour.steps > 0 ? WalkPaper.paceColor(pace) : WalkPaper.line)
                .frame(height: max(2, 100 * CGFloat(fraction)))
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Tables

struct WalkTableColumn {
    let title: String
    /// 0: takes what is left.
    let width: CGFloat
}

struct WalkTableRow {
    let cells: [String]
    var accent: Color? = nil
    var accentColumn: Int = -1
    var bold = false
}

struct WalkTable: View {
    let columns: [WalkTableColumn]
    let rows: [WalkTableRow]

    var body: some View {
        VStack(spacing: 0) {
            line(WalkTableRow(cells: columns.map { $0.title }), header: true, shade: false)
            ForEach(Array(rows.enumerated()), id: \.offset) { item in
                line(item.element, header: false, shade: item.offset % 2 == 1)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(WalkPaper.line, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func line(_ row: WalkTableRow, header: Bool, shade: Bool) -> some View {
        let background: Color = header ? WalkPaper.pinkSoft : (shade ? WalkPaper.panel : Color.white)
        return HStack(spacing: 4) {
            ForEach(Array(columns.enumerated()), id: \.offset) { item in
                cell(row, index: item.offset, column: item.element, header: header)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: header ? 24 : 23)
        .background(background)
    }

    @ViewBuilder
    private func cell(_ row: WalkTableRow, index: Int, column: WalkTableColumn, header: Bool) -> some View {
        let text: String = index < row.cells.count ? row.cells[index] : ""
        let color: Color = header ? WalkPaper.pink : (index == row.accentColumn ? (row.accent ?? WalkPaper.ink) : WalkPaper.ink)
        let weight: Font.Weight = header || row.bold ? .bold : (index == row.accentColumn ? .semibold : .regular)
        if column.width > 0 {
            Text(text)
                .font(WalkPaper.font(header ? 8.5 : 9.5, weight))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: column.width, alignment: .leading)
        } else {
            Text(text)
                .font(WalkPaper.font(header ? 8.5 : 9.5, weight))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Page 3: hour by hour

private struct WalkHoursPage: View {
    let r: WalkReport

    var body: some View {
        let walked: [WalkHour] = r.hours.filter { $0.steps > 0 }
        var rows: [WalkTableRow] = walked.map { WalkHoursPage.row($0) }
        let totalSecs: Double = walked.reduce(0) { $0 + $1.seconds }
        rows.append(WalkTableRow(cells: ["المجموع", StepFmt.steps(r.steps), WalkPaper.km(r.metres) + " كم",
                                    WalkFmt.duration(totalSecs), WalkPaper.speedText(r.kmh), "",
                                    WalkPaper.kcal(r.kcal) + " سعرة"], bold: true))
        return VStack(alignment: .leading, spacing: 16) {
            WalkPageHeading(title: "ساعة بساعة", subtitle: "كل ساعة مشيت فيها: الخطوات والمسافة ووقت المشي الفعلي والسرعة ونوعها والحرق.", report: r)
            if walked.isEmpty {
                Text("لا خطوات في هذا اليوم.")
                    .font(WalkPaper.font(11))
                    .foregroundStyle(WalkPaper.muted)
            } else {
                WalkTable(columns: WalkHoursPage.columns, rows: rows)
            }
        }
    }

    static let columns: [WalkTableColumn] = [
        WalkTableColumn(title: "الساعة", width: 74), WalkTableColumn(title: "الخطوات", width: 62),
        WalkTableColumn(title: "المسافة", width: 60), WalkTableColumn(title: "وقت المشي", width: 70),
        WalkTableColumn(title: "السرعة", width: 62), WalkTableColumn(title: "النوع", width: 70),
        WalkTableColumn(title: "الحرق", width: 0),
    ]

    static func row(_ h: WalkHour) -> WalkTableRow {
        let pace: WalkPace? = h.kmh.map { WalkPace.of(kmh: $0) }
        let span: String = WalkFmt.hour(h.hour) + " – " + WalkFmt.hour((h.hour + 1) % 24)
        let speed: String = WalkPaper.speedText(h.kmh)
        return WalkTableRow(cells: [span, StepFmt.steps(h.steps), WalkPaper.km(h.metres) + " كم", WalkFmt.duration(h.seconds),
                               speed, pace?.short ?? "—", WalkPaper.kcal(h.kcal) + " سعرة"],
                       accent: WalkPaper.paceColor(pace), accentColumn: 5)
    }
}

// MARK: - Page 4: the week, recorded walks and the method

private struct WalkWeekPage: View {
    let r: WalkReport

    var body: some View {
        let walked: [WalkWeekRow] = r.week.filter { $0.steps > 0 }
        let totalSteps: Int = walked.reduce(0) { $0 + $1.steps }
        let totalMetres: Double = walked.reduce(0) { $0 + $1.metres }
        let totalKcal: Double = walked.reduce(0) { $0 + $1.kcal }
        let totalAdded: Double = walked.reduce(0) { $0 + $1.added }
        var rows: [WalkTableRow] = r.week.map { WalkWeekPage.row($0, isDay: Fmt.dayKey($0.date) == Fmt.dayKey(r.day)) }
        rows.append(WalkTableRow(cells: ["المجموع", StepFmt.steps(totalSteps), WalkPaper.km(totalMetres) + " كم", "", "",
                                    WalkPaper.kcal(totalKcal) + " سعرة", "+" + WalkPaper.kcal(totalAdded)], bold: true))
        let days: Int = max(1, walked.count)
        let avgSteps: String = StepFmt.steps(totalSteps / days)
        let avgKcal: String = WalkPaper.kcal(totalKcal / Double(days))
        let average: String = walked.isEmpty ? "—" : avgSteps + " خطوة و" + avgKcal + " سعرة في اليوم"
        return VStack(alignment: .leading, spacing: 16) {
            WalkPageHeading(title: "أسبوعك", subtitle: "آخر 7 أيام حتى يوم التقرير، ومشياتك المسجّلة، وطريقة الحساب.", report: r)
            WalkTable(columns: WalkWeekPage.columns, rows: rows)
            Text("المتوسط: " + average)
                .font(WalkPaper.font(10, .semibold))
                .foregroundStyle(WalkPaper.pink)
            WalkRecordedWalks(r: r)
            WalkMethod(r: r)
        }
    }

    static let columns: [WalkTableColumn] = [
        WalkTableColumn(title: "اليوم", width: 92), WalkTableColumn(title: "الخطوات", width: 60),
        WalkTableColumn(title: "المسافة", width: 58), WalkTableColumn(title: "السرعة", width: 60),
        WalkTableColumn(title: "النوع", width: 58), WalkTableColumn(title: "الحرق", width: 66),
        WalkTableColumn(title: "للاحتياج", width: 0),
    ]

    static func row(_ d: WalkWeekRow, isDay: Bool) -> WalkTableRow {
        let pace: WalkPace? = d.kmh.map { WalkPace.of(kmh: $0) }
        let name: String = Fmt.weekdays[Fmt.weekday(d.date) - 1] + " " + Fmt.shortDate(d.date)
        guard d.steps > 0 else {
            return WalkTableRow(cells: [name, "0", "—", "—", "—", "—", "—"])
        }
        return WalkTableRow(cells: [name, StepFmt.steps(d.steps), WalkPaper.km(d.metres) + " كم", WalkPaper.speedText(d.kmh),
                               pace?.short ?? "—", WalkPaper.kcal(d.kcal) + " سعرة", d.added > 0 ? "+" + WalkPaper.kcal(d.added) : "—"],
                       accent: WalkPaper.paceColor(pace), accentColumn: 4, bold: isDay)
    }
}

private struct WalkRecordedWalks: View {
    let r: WalkReport

    var body: some View {
        let rows: [WalkTableRow] = r.walks.prefix(6).map { WalkRecordedWalks.row($0, r: r) }
        return VStack(alignment: .leading, spacing: 8) {
            WalkSectionTitle(title: "مشياتك المسجّلة في هذا اليوم", icon: "stopwatch.fill")
            if rows.isEmpty {
                Text(gw("لم تسجّلي مشية بزر «ابدئي المشي» في هذا اليوم.", "لم تسجّل مشية بزر «ابدأ المشي» في هذا اليوم."))
                    .font(WalkPaper.font(9.5))
                    .foregroundStyle(WalkPaper.muted)
            } else {
                WalkTable(columns: WalkRecordedWalks.columns, rows: rows)
            }
        }
    }

    static let columns: [WalkTableColumn] = [
        WalkTableColumn(title: "البداية", width: 62), WalkTableColumn(title: "المدة", width: 70),
        WalkTableColumn(title: "الاستراحة", width: 64), WalkTableColumn(title: "الخطوات", width: 58),
        WalkTableColumn(title: "المسافة", width: 56), WalkTableColumn(title: "السرعة", width: 58),
        WalkTableColumn(title: "الحرق", width: 0),
    ]

    static func row(_ w: WalkRecord, r: WalkReport) -> WalkTableRow {
        let stride: Double = r.cm * (r.male ? 0.415 : 0.413) / 100
        let metres: Double = (w.metres ?? 0) > 0 ? (w.metres ?? 0) : Double(w.steps) * stride
        let kmh: Double? = WalkEnergy.kmh(metres: metres, seconds: w.seconds)
        let kcal: Double = WalkEnergy.netPerKgKm(kmh: kmh) * r.kg * metres / 1000
        let rest: String = (w.paused ?? 0) >= 30 ? WalkFmt.duration(w.paused ?? 0) : "—"
        return WalkTableRow(cells: [WalkFmt.time(w.start), WalkFmt.duration(w.seconds), rest, StepFmt.steps(w.steps),
                               WalkPaper.km(metres) + " كم", WalkPaper.speedText(kmh), WalkPaper.kcal(kcal) + " سعرة"],
                       accent: WalkPaper.paceColor(kmh.map { WalkPace.of(kmh: $0) }), accentColumn: 5)
    }
}

private struct WalkMethod: View {
    let r: WalkReport

    var body: some View {
        let lines: [String] = [
            "الخطوات والمسافة وسرعة المشي من حسّاس الحركة في الهاتف، مقروءة كل 10 دقائق، وأول خطوة وآخرها بالدقيقة.",
            "الحرق الصافي = (MET − 1) × الوزن × وقت المشي، وقيم MET حسب السرعة من جداول Compendium of Physical Activities: بطيء 3.2 كم/س ≈ 2.8، متوسط 4.8 كم/س ≈ 3.5، سريع 6.4 كم/س ≈ 5.0.",
            "الحرق الكامل يضيف حرق الراحة (1 سعرة لكل كغ في الساعة) خلال وقت المشي فقط.",
            "وقت المشي الفعلي = المسافة ÷ السرعة المقاسة، أو الخطوات ÷ 105 خطوة في الدقيقة إن لم تُقَس السرعة.",
            "يُضاف إلى احتياجك حرق ما بعد أول 5,000 خطوة، لأن الحركة العادية محسوبة أصلًا في مستوى نشاطك.",
            "الأرقام تقدير جيد وليست قياسًا طبيًا؛ وزنك المستخدم " + Fmt.n(r.kg, digits: 1) + " كغ وطولك " + Fmt.n(r.cm) + " سم.",
        ]
        return VStack(alignment: .leading, spacing: 6) {
            WalkSectionTitle(title: "طريقة الحساب", icon: "info.circle.fill")
            ForEach(Array(lines.enumerated()), id: \.offset) { item in
                HStack(alignment: .top, spacing: 6) {
                    Text(String(item.offset + 1) + ".")
                        .font(WalkPaper.font(9, .bold))
                        .foregroundStyle(WalkPaper.pink)
                    Text(item.element)
                        .font(WalkPaper.font(9))
                        .foregroundStyle(WalkPaper.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(12)
        .background(WalkPaper.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - The PDF file

enum WalkReportPDF {
    /// Writes the 4 pages as a vector PDF in the temporary folder.
    @MainActor
    static func write(_ report: WalkReport) -> URL? {
        let c = Fmt.calendar.dateComponents([.year, .month, .day], from: report.day)
        let date: String = String(format: "%04ld-%02ld-%02ld", c.year ?? 2000, c.month ?? 1, c.day ?? 1)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("تقرير-المشي-" + date + ".pdf")
        var box = CGRect(origin: .zero, size: WalkPaper.size)
        guard let pdf = CGContext(url as CFURL, mediaBox: &box, nil) else { return nil }
        for page in 0..<WalkPaper.pageCount {
            let renderer = ImageRenderer(content: WalkReportPage(report: report, page: page))
            renderer.proposedSize = ProposedViewSize(WalkPaper.size)
            pdf.beginPDFPage(nil)
            renderer.render { _, draw in
                draw(pdf)
            }
            pdf.endPDFPage()
        }
        pdf.closePDF()
        return url
    }
}

/// Shows a PDF full screen (Quick Look: zoom, print, save to Files, share).
@MainActor
final class WalkPDFPreview: NSObject, QLPreviewControllerDataSource {
    static let shared = WalkPDFPreview()
    private var url: URL?

    static func show(_ url: URL) {
        shared.url = url
        let vc = QLPreviewController()
        vc.dataSource = shared
        BackupShare.topController()?.present(vc, animated: true)
    }

    func numberOfPreviewItems(in controller: QLPreviewController) -> Int { url == nil ? 0 : 1 }

    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
        (url ?? URL(fileURLWithPath: "/")) as NSURL
    }
}
