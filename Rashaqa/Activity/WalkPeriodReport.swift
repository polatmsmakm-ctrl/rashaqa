import SwiftUI

// MARK: - The numbers

/// The weekly (last 7 days) or monthly (last 30 days) walking report, compared with the period before.
enum WalkPeriod: Int, CaseIterable, Identifiable {
    case week = 7
    case month = 30

    var id: Int { rawValue }
    var days: Int { rawValue }

    var title: String {
        switch self {
        case .week: return "تقرير المشي الأسبوعي"
        case .month: return "تقرير المشي الشهري"
        }
    }

    var short: String {
        switch self {
        case .week: return "أسبوع"
        case .month: return "شهر"
        }
    }

    var previousName: String {
        switch self {
        case .week: return "الأسبوع اللي قبله"
        case .month: return "الشهر اللي قبله"
        }
    }

    var pageCount: Int { self == .week ? 2 : 3 }
}

struct WalkPeriodDay: Identifiable {
    let date: Date
    let steps: Int
    let metres: Double
    let kcal: Double
    let kmh: Double?
    let goalMet: Bool
    var id: Date { date }
}

struct WalkPeriodTotals {
    var steps = 0
    var metres: Double = 0
    var kcal: Double = 0
    var goalDays = 0
}

struct WalkPeriodReport {
    let period: WalkPeriod
    let name: String
    let kg: Double
    let cm: Double
    let goal: Int
    let made: Date
    let days: [WalkPeriodDay]
    let previous: WalkPeriodTotals
    let walks: [WalkRecord]
    let records: WalkRecords
    let person: WalkBody

    /// `history`: the last 60 days, oldest first (StepHistory.days).
    init(period: WalkPeriod, history: [StepHistoryDay], walks: [WalkRecord], person: WalkBody,
         goal: Int, name: String, records: WalkRecords, now: Date = Date()) {
        self.period = period
        self.name = name
        self.kg = person.kg
        self.cm = person.cm
        self.goal = goal
        self.made = now
        self.records = records
        self.person = person
        let current: [StepHistoryDay] = Array(history.suffix(period.days))
        let before: [StepHistoryDay] = Array(history.dropLast(period.days).suffix(period.days))
        days = current.map { WalkPeriodReport.day($0, person: person, goal: goal) }
        var p = WalkPeriodTotals()
        for d in before.map({ WalkPeriodReport.day($0, person: person, goal: goal) }) {
            p.steps += d.steps
            p.metres += d.metres
            p.kcal += d.kcal
            if d.goalMet { p.goalDays += 1 }
        }
        previous = p
        let from: Date = current.first.map { Fmt.calendar.startOfDay(for: $0.date) } ?? now
        self.walks = walks.filter { $0.start >= from }.sorted { $0.start < $1.start }
    }

    static func day(_ d: StepHistoryDay, person: WalkBody, goal: Int) -> WalkPeriodDay {
        let metres: Double = d.steps > 0 ? person.distance(steps: d.steps, measured: d.metres).metres : 0
        let kcal: Double = person.kcal(metres: metres, kmh: d.kmh)
        return WalkPeriodDay(date: d.date, steps: d.steps, metres: metres, kcal: kcal, kmh: d.kmh,
                             goalMet: d.steps >= goal)
    }

    var totals: WalkPeriodTotals {
        var t = WalkPeriodTotals()
        for d in days {
            t.steps += d.steps
            t.metres += d.metres
            t.kcal += d.kcal
            if d.goalMet { t.goalDays += 1 }
        }
        return t
    }

    var activeDays: Int { days.filter { $0.steps > 0 }.count }
    var average: Int { activeDays > 0 ? totals.steps / activeDays : 0 }
    var best: WalkPeriodDay? { days.filter { $0.steps > 0 }.max { $0.steps < $1.steps } }

    /// Average speed over the days the phone measured one, weighted by distance.
    var kmh: Double? {
        let known: [WalkPeriodDay] = days.filter { $0.kmh != nil && $0.metres > 0 }
        let metres: Double = known.reduce(0) { $0 + $1.metres }
        guard metres > 0 else { return nil }
        let sum: Double = known.reduce(0) { $0 + ($1.kmh ?? 0) * $1.metres }
        return sum / metres
    }

    var rangeText: String {
        guard let a = days.first?.date, let b = days.last?.date else { return "" }
        return Fmt.shortDate(a) + " – " + Fmt.shortDate(b)
    }

    /// "+12%", "−5%", or nil when there is nothing to compare with.
    static func change(_ now: Double, _ before: Double) -> (text: String, up: Bool)? {
        guard before > 0 else { return nil }
        let pct: Double = (now - before) / before * 100
        let sign: String = pct >= 0 ? "+" : "−"
        return (sign + Fmt.n(abs(pct)) + "%", pct >= 0)
    }

    var notes: [String] {
        var out: [String] = []
        let t = totals
        if let c = WalkPeriodReport.change(Double(t.steps), Double(previous.steps)) {
            let word: String = c.up ? "أكثر" : "أقل"
            out.append(gw("مشيتي ", "مشيت ") + c.text.replacingOccurrences(of: "+", with: "").replacingOccurrences(of: "−", with: "")
                       + " " + word + " من " + period.previousName + ".")
        }
        out.append(gw("وصلتي هدف ", "وصلت هدف ") + StepFmt.steps(goal) + " خطوة في " + WalkFmt.dayCount(t.goalDays)
                   + " من " + WalkFmt.dayCount(days.count) + ".")
        if let b = best {
            out.append("أفضل يوم: " + WalkFmt.dayName(b.date) + " بـ " + StepFmt.steps(b.steps) + " خطوة.")
        }
        if let v = kmh {
            out.append("متوسط سرعتك " + String(format: "%.1f", v) + " كم/س (" + WalkPace.of(kmh: v).title + ").")
        }
        if !walks.isEmpty {
            let minutes: Double = walks.reduce(0) { $0 + $1.seconds } / 60
            out.append(gw("سجّلتي ", "سجّلت ") + String(walks.count) + " مشية بمجموع " + WalkFmt.duration(minutes * 60) + ".")
        }
        let fat: Double = t.kcal / 7700
        if fat >= 0.05 {
            out.append("حرق المشي يعادل تقريباً " + Fmt.n(fat * 1000) + " غرام دهون.")
        }
        return out
    }
}

// MARK: - The pages

struct WalkPeriodPage: View {
    let r: WalkPeriodReport
    let page: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            WalkPeriodFooter(r: r, page: page)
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
        if page == 0 {
            WalkPeriodSummary(r: r)
        } else if r.period == .week {
            WalkPeriodDaysPage(r: r, from: 0, to: r.days.count, last: true)
        } else if page == 1 {
            WalkPeriodDaysPage(r: r, from: 0, to: min(15, r.days.count), last: false)
        } else {
            WalkPeriodDaysPage(r: r, from: min(15, r.days.count), to: r.days.count, last: true)
        }
    }
}

private struct WalkPeriodFooter: View {
    let r: WalkPeriodReport
    let page: Int

    var body: some View {
        let made: String = "أُنشئ " + Fmt.shortDate(r.made) + " " + WalkFmt.time(r.made)
        let number: String = "صفحة " + String(page + 1) + " من " + String(r.period.pageCount)
        return VStack(spacing: 6) {
            Rectangle().fill(WalkPaper.line).frame(height: 1)
            HStack {
                Text("رشاقة · " + r.period.title)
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

private struct WalkPeriodSummary: View {
    let r: WalkPeriodReport

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            WalkPeriodHero(r: r)
            WalkPeriodTiles(r: r)
            if r.previous.steps > 0 {
                WalkPeriodCompare(r: r)
            } else {
                Text("المقارنة مع " + r.period.previousName + " تظهر لما تتجمّع خطواته في التطبيق.")
                    .font(WalkPaper.font(10))
                    .foregroundStyle(WalkPaper.muted)
            }
            WalkPeriodBars(r: r)
            WalkNotes(notes: r.notes)
        }
    }
}

private struct WalkPeriodHero: View {
    let r: WalkPeriodReport

    var body: some View {
        let who: String = r.name.isEmpty ? "" : r.name + " · "
        let size: String = Fmt.n(r.kg, digits: 1) + " كغ · " + Fmt.n(r.cm) + " سم"
        let range: String = r.rangeText + " (" + WalkFmt.dayCount(r.days.count) + ")"
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("رشاقة")
                    .font(WalkPaper.font(10, .bold))
                    .opacity(0.85)
                Text(r.period.title)
                    .font(WalkPaper.font(24, .heavy))
                Text(range)
                    .font(WalkPaper.font(12, .semibold))
                Text(who + size)
                    .font(WalkPaper.font(10))
                    .opacity(0.9)
            }
            Spacer()
            Image(systemName: r.period == .week ? "calendar" : "calendar.badge.clock")
                .font(.system(size: 42, weight: .bold))
                .opacity(0.9)
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WalkPaper.hero, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private struct WalkPeriodTiles: View {
    let r: WalkPeriodReport

    var body: some View {
        let t = r.totals
        let goalText: String = String(t.goalDays) + " / " + String(r.days.count)
        let bestValue: String = r.best.map { StepFmt.steps($0.steps) } ?? "—"
        let bestNote: String = r.best.map { WalkFmt.dayName($0.date) } ?? ""
        let pace: WalkPace? = r.kmh.map { WalkPace.of(kmh: $0) }
        let walkMinutes: Double = r.walks.reduce(0) { $0 + $1.seconds }
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                WalkTile(icon: "shoeprints.fill", title: "مجموع الخطوات", value: StepFmt.steps(t.steps), unit: "خطوة",
                         note: "متوسط " + StepFmt.steps(r.average) + " باليوم", color: WalkPaper.pink)
                WalkTile(icon: "point.topleft.down.curvedto.point.bottomright.up", title: "المسافة",
                         value: WalkPaper.km(t.metres), unit: "كم", note: "كل المشي باليوم", color: WalkPaper.teal)
                WalkTile(icon: "flame.fill", title: "الحرق الصافي", value: WalkPaper.kcal(t.kcal), unit: "سعرة",
                         note: "فوق حرق الراحة", color: WalkPaper.orange)
                WalkTile(icon: "target", title: "أيام الهدف", value: goalText, unit: "",
                         note: "هدف " + StepFmt.steps(r.goal) + " خطوة", color: WalkPaper.green)
            }
            HStack(spacing: 8) {
                WalkTile(icon: "crown.fill", title: "أفضل يوم", value: bestValue, unit: "خطوة",
                         note: bestNote, color: WalkPaper.pink)
                WalkTile(icon: "speedometer", title: "متوسط السرعة", value: WalkPaper.speed(r.kmh), unit: "كم/س",
                         note: pace?.title ?? "لم تُقَس", color: WalkPaper.paceColor(pace))
                WalkTile(icon: "figure.walk", title: "المشيات المسجّلة", value: String(r.walks.count), unit: "مشية",
                         note: walkMinutes > 0 ? WalkFmt.duration(walkMinutes) : "—", color: WalkPaper.blue)
                WalkTile(icon: "flame.circle.fill", title: "السلسلة الحالية", value: r.records.streak > 0 ? String(r.records.streak) : "—", unit: r.records.streak > 0 ? "يوم" : "",
                         note: "الأفضل " + String(max(r.records.bestStreak, r.records.streak)), color: WalkPaper.orange)
            }
        }
    }
}

private struct WalkPeriodCompare: View {
    let r: WalkPeriodReport

    var body: some View {
        let t = r.totals
        let p = r.previous
        return VStack(alignment: .leading, spacing: 8) {
            WalkSectionTitle(title: "مقارنة مع " + r.period.previousName, icon: "arrow.left.arrow.right")
            HStack(spacing: 8) {
                WalkCompareCell(title: "الخطوات", now: StepFmt.steps(t.steps), before: StepFmt.steps(p.steps),
                                change: WalkPeriodReport.change(Double(t.steps), Double(p.steps)))
                WalkCompareCell(title: "المسافة", now: WalkPaper.km(t.metres) + " كم", before: WalkPaper.km(p.metres) + " كم",
                                change: WalkPeriodReport.change(t.metres, p.metres))
                WalkCompareCell(title: "الحرق", now: WalkPaper.kcal(t.kcal), before: WalkPaper.kcal(p.kcal),
                                change: WalkPeriodReport.change(t.kcal, p.kcal))
                WalkCompareCell(title: "أيام الهدف", now: String(t.goalDays), before: String(p.goalDays),
                                change: WalkPeriodReport.change(Double(t.goalDays), Double(p.goalDays)))
            }
        }
    }
}

private struct WalkCompareCell: View {
    let title: String
    let now: String
    let before: String
    let change: (text: String, up: Bool)?

    var body: some View {
        let color: Color = change.map { $0.up ? WalkPaper.green : WalkPaper.orange } ?? WalkPaper.muted
        let arrow: String = change.map { $0.up ? "arrow.up.right" : "arrow.down.right" } ?? "minus"
        return VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(WalkPaper.font(9, .semibold))
                .foregroundStyle(WalkPaper.muted)
            Text(now)
                .font(WalkPaper.font(13, .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            HStack(spacing: 3) {
                Image(systemName: arrow)
                    .font(.system(size: 8, weight: .bold))
                Text(change?.text ?? "—")
                    .font(WalkPaper.font(9, .bold))
            }
            .foregroundStyle(color)
            Text("قبل: " + before)
                .font(WalkPaper.font(8))
                .foregroundStyle(WalkPaper.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(9)
        .background(WalkPaper.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// One bar a day, green on the days she reached her goal.
private struct WalkPeriodBars: View {
    let r: WalkPeriodReport

    var body: some View {
        let top: Int = max(r.days.map { $0.steps }.max() ?? 0, r.goal, 1)
        let goalHeight: CGFloat = CGFloat(Double(r.goal) / Double(top)) * 96
        let spacing: CGFloat = r.period == .week ? 14 : 3
        return VStack(alignment: .leading, spacing: 8) {
            WalkSectionTitle(title: "الخطوات يوم بيوم", icon: "chart.bar.fill")
            ZStack(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: spacing) {
                    ForEach(r.days) { d in
                        WalkPeriodBar(day: d, height: CGFloat(Double(d.steps) / Double(top)) * 96,
                                      label: WalkPeriodBars.label(d.date, period: r.period))
                    }
                }
                Rectangle()
                    .fill(WalkPaper.green.opacity(0.6))
                    .frame(height: 1)
                    .padding(.bottom, goalHeight + 14)
            }
            .frame(height: 112)
            .environment(\.layoutDirection, .leftToRight)
        }
    }

    static func label(_ d: Date, period: WalkPeriod) -> String {
        if period == .week { return Fmt.weekdaysShort[Fmt.weekday(d) - 1] }
        let day: Int = Fmt.calendar.component(.day, from: d)
        return day % 5 == 0 || day == 1 ? String(day) : ""
    }
}

private struct WalkPeriodBar: View {
    let day: WalkPeriodDay
    let height: CGFloat
    let label: String

    var body: some View {
        VStack(spacing: 3) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(day.goalMet ? WalkPaper.green : WalkPaper.pink.opacity(0.55))
                .frame(height: max(2, height))
            Text(label)
                .font(WalkPaper.font(7))
                .foregroundStyle(WalkPaper.muted)
                .frame(height: 11)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct WalkPeriodDaysPage: View {
    let r: WalkPeriodReport
    let from: Int
    let to: Int
    let last: Bool

    var body: some View {
        let rows: [WalkTableRow] = Array(r.days[from..<to]).map { WalkPeriodDaysPage.row($0) }
        let maxWalks: Int = r.period == .week ? 12 : 8
        let walks: [WalkRecord] = Array(r.walks.suffix(maxWalks))
        return VStack(alignment: .leading, spacing: 14) {
            WalkPeriodHeading(r: r, title: from == 0 ? "الأيام" : "الأيام (تكملة)")
            WalkTable(columns: WalkPeriodDaysPage.columns, rows: rows)
            if last {
                if !walks.isEmpty {
                    WalkSectionTitle(title: "المشيات المسجّلة", icon: "figure.walk")
                    WalkTable(columns: WalkPeriodDaysPage.walkColumns,
                              rows: walks.map { WalkPeriodDaysPage.walkRow($0, person: r.person) })
                }
                WalkPeriodRecords(records: r.records)
            }
        }
    }

    static let columns: [WalkTableColumn] = [
        WalkTableColumn(title: "اليوم", width: 0),
        WalkTableColumn(title: "الخطوات", width: 66),
        WalkTableColumn(title: "المسافة كم", width: 62),
        WalkTableColumn(title: "الحرق", width: 52),
        WalkTableColumn(title: "السرعة", width: 56),
        WalkTableColumn(title: "الهدف", width: 40),
    ]

    static func row(_ d: WalkPeriodDay) -> WalkTableRow {
        let day: String = Fmt.weekdays[Fmt.weekday(d.date) - 1] + " " + Fmt.shortDate(d.date)
        let goal: String = d.goalMet ? "✓" : "—"
        let speed: String = d.kmh.map { String(format: "%.1f", $0) } ?? "—"
        return WalkTableRow(cells: [day, StepFmt.steps(d.steps), WalkPaper.km(d.metres), WalkPaper.kcal(d.kcal), speed, goal],
                            accent: d.goalMet ? WalkPaper.green : WalkPaper.muted, accentColumn: 5, bold: false)
    }

    static let walkColumns: [WalkTableColumn] = [
        WalkTableColumn(title: "المشية", width: 0),
        WalkTableColumn(title: "النوع", width: 74),
        WalkTableColumn(title: "المدة", width: 62),
        WalkTableColumn(title: "المسافة كم", width: 58),
        WalkTableColumn(title: "الحرق", width: 48),
        WalkTableColumn(title: "التقييم", width: 46),
    ]

    static func walkRow(_ w: WalkRecord, person: WalkBody) -> WalkTableRow {
        let n = WalkSessionMath.record(w, person: person)
        let when: String = Fmt.shortDate(w.start) + " " + WalkFmt.time(w.start)
        let mode: String = (w.plan?.mode ?? .free).title
        let rating: String = w.rating.map { String($0) + "/5" } ?? "—"
        return WalkTableRow(cells: [when, mode, WalkFmt.duration(w.seconds), WalkPaper.km(n.metres), WalkPaper.kcal(n.kcal), rating])
    }
}

private struct WalkPeriodHeading: View {
    let r: WalkPeriodReport
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(WalkPaper.font(19, .bold))
                Spacer()
                Text(r.rangeText)
                    .font(WalkPaper.font(10, .semibold))
                    .foregroundStyle(WalkPaper.pink)
            }
            Text(gw("كل يوم: الخطوات، المسافة، الحرق الصافي، متوسط السرعة، وهل وصلتي الهدف", "كل يوم: الخطوات، المسافة، الحرق الصافي، متوسط السرعة، وهل وصلت الهدف"))
                .font(WalkPaper.font(9.5))
                .foregroundStyle(WalkPaper.muted)
            Rectangle().fill(WalkPaper.pink).frame(height: 2).padding(.top, 4)
        }
    }
}

private struct WalkPeriodRecords: View {
    let records: WalkRecords

    var body: some View {
        let items: [(String, String)] = WalkPeriodRecords.items(records)
        return VStack(alignment: .leading, spacing: 8) {
            WalkSectionTitle(title: "أرقامك القياسية", icon: "trophy.fill")
            if items.isEmpty {
                Text("ما فيه أرقام بعد: أول مشية مسجّلة تبدأ فيها.")
                    .font(WalkPaper.font(10))
                    .foregroundStyle(WalkPaper.muted)
            } else {
                VStack(spacing: 5) {
                    ForEach(Array(items.enumerated()), id: \.offset) { item in
                        HStack {
                            Text(item.element.0)
                                .font(WalkPaper.font(10))
                                .foregroundStyle(WalkPaper.muted)
                            Spacer()
                            Text(item.element.1)
                                .font(WalkPaper.font(10.5, .semibold))
                        }
                    }
                }
                .padding(11)
                .background(WalkPaper.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    static func items(_ r: WalkRecords) -> [(String, String)] {
        var out: [(String, String)] = []
        if let x = r.farthest { out.append(("أبعد مشية", WalkFmt.km(x.metres) + " كم · " + Fmt.shortDate(x.date))) }
        if let x = r.longest { out.append(("أطول مشية", WalkFmt.duration(x.seconds) + " · " + Fmt.shortDate(x.date))) }
        if let x = r.fastest { out.append(("أسرع مشية", String(format: "%.1f", x.kmh) + " كم/س · " + Fmt.shortDate(x.date))) }
        if let x = r.fastestKm { out.append(("أسرع كيلو", WalkFmt.clock(x.seconds) + " · " + Fmt.shortDate(x.date))) }
        if let x = r.mostKcal { out.append(("أكثر حرق بمشية", WalkFmt.kcal(x.kcal) + " سعرة · " + Fmt.shortDate(x.date))) }
        if let x = r.bestDay { out.append(("أكثر يوم خطوات", StepFmt.steps(x.steps) + " · " + Fmt.shortDate(x.date))) }
        if r.bestStreak > 0 { out.append(("أطول سلسلة أيام هدف", WalkFmt.dayCount(r.bestStreak))) }
        return out
    }
}

// MARK: - The file

enum WalkPeriodPDF {
    @MainActor
    static func write(_ r: WalkPeriodReport) -> URL? {
        let c = Fmt.calendar.dateComponents([.year, .month, .day], from: r.made)
        let date: String = String(format: "%04ld-%02ld-%02ld", c.year ?? 2000, c.month ?? 1, c.day ?? 1)
        let kind: String = r.period == .week ? "الأسبوعي-" : "الشهري-"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("تقرير-المشي-" + kind + date + ".pdf")
        var box = CGRect(origin: .zero, size: WalkPaper.size)
        guard let pdf = CGContext(url as CFURL, mediaBox: &box, nil) else { return nil }
        for page in 0..<r.period.pageCount {
            let renderer = ImageRenderer(content: WalkPeriodPage(r: r, page: page))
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
