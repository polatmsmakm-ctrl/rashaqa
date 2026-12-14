import SwiftUI
import Charts

// MARK: - The estimate

/// Body fat from tape measurements: the US Navy method (Hodgdon & Beckett, 1984), metric
/// version, with the height. Women: waist + hips − neck; men: waist − neck. About ±3-4 %.
enum BodyFat {
    static func navy(sex: Sex, height: Double, waist: Double, neck: Double, hips: Double?) -> Double? {
        guard height >= 100, height <= 250, waist > 0, neck > 0 else { return nil }
        let value: Double
        switch sex {
        case .female:
            guard let h = hips, h > 0 else { return nil }
            let girth = waist + h - neck
            guard girth > 0 else { return nil }
            value = 495 / (1.29579 - 0.35004 * log10(girth) + 0.22100 * log10(height)) - 450
        case .male:
            let girth = waist - neck
            guard girth > 0 else { return nil }
            value = 495 / (1.0324 - 0.19077 * log10(girth) + 0.15456 * log10(height)) - 450
        }
        guard value.isFinite, value >= 3, value <= 60 else { return nil }
        return value
    }

    /// ACE categories.
    struct Band {
        let title: String
        let low: Double
        let high: Double
        let color: Color
    }

    static func bands(_ sex: Sex) -> [Band] {
        switch sex {
        case .female:
            return [
                Band(title: "أساسية", low: 10, high: 14, color: Theme.carbs),
                Band(title: "رياضية", low: 14, high: 21, color: Theme.fat),
                Band(title: "لياقة", low: 21, high: 25, color: Theme.good),
                Band(title: "مقبولة", low: 25, high: 32, color: Theme.water),
                Band(title: "مرتفعة", low: 32, high: 45, color: Theme.primary),
            ]
        case .male:
            return [
                Band(title: "أساسية", low: 2, high: 6, color: Theme.carbs),
                Band(title: "رياضية", low: 6, high: 14, color: Theme.fat),
                Band(title: "لياقة", low: 14, high: 18, color: Theme.good),
                Band(title: "مقبولة", low: 18, high: 25, color: Theme.water),
                Band(title: "مرتفعة", low: 25, high: 40, color: Theme.primary),
            ]
        }
    }

    static func band(_ pct: Double, sex: Sex) -> Band {
        let all = bands(sex)
        if let b = all.first(where: { pct >= $0.low && pct < $0.high }) { return b }
        if let first = all.first, pct < first.low {
            return Band(title: "أقل من الدهون الأساسية", low: 0, high: first.low, color: Theme.carbs)
        }
        return all[all.count - 1]
    }

    /// The general healthy range, in words (ranges with a dash turn around in right-to-left text).
    static func healthyText(_ sex: Sex) -> String {
        sex == .male ? "بين 8 و19% تقريبًا للرجال" : "بين 21 و32% تقريبًا للنساء"
    }

    static func isHealthy(_ pct: Double, sex: Sex) -> Bool {
        sex == .male ? (pct >= 8 && pct <= 19) : (pct >= 21 && pct <= 32)
    }
}

struct BodyFatPoint: Identifiable {
    var id: String { day }
    let day: String
    let date: Date
    let percent: Double
}

extension Store {
    /// The body-fat estimate of every measurement day that has what the method needs. The neck
    /// changes slowly, so a day without it uses the nearest earlier neck (or the first one).
    func bodyFatSeries() -> [BodyFatPoint] {
        guard let p = d.profile else { return [] }
        let sorted = d.measurements.sorted { $0.day < $1.day }
        let necks: [(day: String, cm: Double)] = sorted.compactMap { (m: BodyMeasurement) -> (day: String, cm: Double)? in
            guard let n = m.neck, n > 0 else { return nil }
            return (day: m.day, cm: n)
        }
        guard let firstNeck = necks.first?.cm else { return [] }
        var out: [BodyFatPoint] = []
        for m in sorted {
            guard let waist = m.waist, let date = Fmt.date(m.day) else { continue }
            let neck = m.neck ?? necks.last(where: { $0.day <= m.day })?.cm ?? firstNeck
            if let pct = BodyFat.navy(sex: p.sex, height: p.height, waist: waist, neck: neck, hips: m.hips) {
                out.append(BodyFatPoint(day: m.day, date: date, percent: pct))
            }
        }
        return out
    }

    var latestWeightKg: Double? { d.weights.last?.kg ?? d.profile?.weight }

    /// Adds the neck to that day's measurement, or makes a measurement with only the neck.
    func setNeck(_ cm: Double, day: String) {
        var m = d.measurements.first(where: { $0.day == day }) ?? BodyMeasurement(day: day)
        m.neck = cm
        addMeasurement(m)
    }
}

// MARK: - Profile section

/// «نسبة الدهون التقديرية» for the profile list.
struct BodyFatSection: View {
    @EnvironmentObject var store: Store
    @State private var addingNeck = false

    var body: some View {
        let sex = store.d.profile?.sex ?? .female
        let series = store.bodyFatSeries()
        Section {
            Group {
                if let last = series.last {
                    BodyFatSummary(point: last, first: series.first, sex: sex, weight: store.latestWeightKg)
                } else {
                    Text(emptyText(sex))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                }
            }
            .id("bodyfat")
            if series.count >= 2 {
                BodyFatTrend(points: series)
                    .padding(.vertical, 6)
            }
            Button { addingNeck = true } label: {
                Label("تسجيل محيط الرقبة", systemImage: "ruler")
            }
            .sheet(isPresented: $addingNeck) {
                NeckSheet().environmentObject(store)
            }
        } header: {
            Text("نسبة الدهون التقديرية")
        } footer: {
            Text(footer(sex))
        }
    }

    private func emptyText(_ sex: Sex) -> String {
        if sex == .male {
            return "سجّل محيط الخصر ومحيط الرقبة ليظهر تقدير نسبة الدهون، والكتلة الخالية من الدهون مقابل كتلة الدهون."
        }
        return gw("سجّلي محيط الخصر والأرداف ومحيط الرقبة ليظهر تقدير نسبة الدهون، والكتلة الخالية من الدهون مقابل كتلة الدهون.", "سجّل محيط الخصر والأرداف ومحيط الرقبة ليظهر تقدير نسبة الدهون، والكتلة الخالية من الدهون مقابل كتلة الدهون.")
    }

    private func footer(_ sex: Sex) -> String {
        let what = sex == .male ? "محيط الخصر والرقبة" : "محيط الخصر والأرداف والرقبة"
        return "بطريقة البحرية الأمريكية (US Navy) من " + what + gw(" مع الطول. تقدير بهامش خطأ نحو 3 إلى 4%، فتابعي اتجاه الرقم مع الوقت أكثر من الرقم نفسه. المدى الصحي العام ", " مع الطول. تقدير بهامش خطأ نحو 3 إلى 4%، فتابع اتجاه الرقم مع الوقت أكثر من الرقم نفسه. المدى الصحي العام ")
            + BodyFat.healthyText(sex) + "، والتصنيفات من ACE."
    }
}

private struct BodyFatSummary: View {
    let point: BodyFatPoint
    let first: BodyFatPoint?
    let sex: Sex
    let weight: Double?

    var body: some View {
        let band = BodyFat.band(point.percent, sex: sex)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(Fmt.n(point.percent, digits: 1) + "%")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.primary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(band.title)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(band.color.opacity(0.15), in: Capsule())
                        .foregroundStyle(band.color)
                    Text("تقديري ±3-4%")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if let f = first, f.day != point.day, abs(point.percent - f.percent) >= 0.1 {
                    let down = point.percent < f.percent
                    Text((down ? "أقل بـ " : "أعلى بـ ") + Fmt.n(abs(point.percent - f.percent), digits: 1) + "%")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(down ? Theme.good : Theme.carbs)
                }
            }
            BodyFatRangeBar(percent: point.percent, sex: sex)
            if let kg = weight, kg > 0 {
                BodyMassSplit(weight: kg, percent: point.percent)
            }
            Text(healthyLine)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
    }

    private var healthyLine: String {
        let range = BodyFat.healthyText(sex)
        if BodyFat.isHealthy(point.percent, sex: sex) { return "ضمن المدى الصحي العام (" + range + ")." }
        return "المدى الصحي العام " + range + "."
    }
}

/// The ACE bands as coloured segments, with a marker at her estimate. Lowest on the left.
private struct BodyFatRangeBar: View {
    let percent: Double
    let sex: Sex

    var body: some View {
        let bands = BodyFat.bands(sex)
        let lo = bands.first?.low ?? 0
        let hi = bands.last?.high ?? 45
        let span = max(hi - lo, 1)
        VStack(spacing: 4) {
            GeometryReader { g in
                let w = g.size.width
                ZStack(alignment: .leading) {
                    HStack(spacing: 2) {
                        ForEach(0..<bands.count, id: \.self) { i in
                            RoundedRectangle(cornerRadius: 3)
                                .fill(bands[i].color.opacity(0.55))
                                .frame(width: max(0, CGFloat((bands[i].high - bands[i].low) / span) * w - 2))
                        }
                    }
                    Circle()
                        .fill(Color.white)
                        .overlay(Circle().stroke(Theme.primary, lineWidth: 3))
                        .frame(width: 14, height: 14)
                        .offset(x: CGFloat((min(max(percent, lo), hi) - lo) / span) * w - 7)
                }
            }
            .frame(height: 14)
            HStack(spacing: 2) {
                ForEach(0..<bands.count, id: \.self) { i in
                    Text(bands[i].title)
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// Lean mass against fat mass, from the latest weight.
private struct BodyMassSplit: View {
    let weight: Double
    let percent: Double

    var body: some View {
        let fat = weight * percent / 100
        let lean = weight - fat
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                pill("الكتلة الخالية من الدهون", Fmt.n(lean, digits: 1) + " كغ", Theme.fat)
                Spacer()
                pill("كتلة الدهون", Fmt.n(fat, digits: 1) + " كغ", Theme.carbs)
            }
            GeometryReader { g in
                HStack(spacing: 2) {
                    Capsule().fill(Theme.fat).frame(width: max(0, g.size.width * CGFloat(lean / weight) - 1))
                    Capsule().fill(Theme.carbs)
                }
            }
            .frame(height: 8)
            Text("من وزن " + Fmt.n(weight, digits: 1) + " كغ. الكتلة الخالية تشمل العضلات والعظام والماء.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private func pill(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.subheadline.weight(.semibold)).foregroundStyle(color).monospacedDigit()
        }
    }
}

private struct BodyFatTrend: View {
    let points: [BodyFatPoint]

    var body: some View {
        let values = points.map { $0.percent }
        let lo = (values.min() ?? 20) - 1.5
        let hi = (values.max() ?? 30) + 1.5
        Chart {
            ForEach(points) { pt in
                LineMark(x: .value("التاريخ", pt.date), y: .value("الدهون", pt.percent))
                    .foregroundStyle(Theme.primary)
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2.5))
                PointMark(x: .value("التاريخ", pt.date), y: .value("الدهون", pt.percent))
                    .foregroundStyle(Theme.primary)
            }
        }
        .chartYScale(domain: lo...hi)
        .frame(height: 130)
        .environment(\.layoutDirection, .leftToRight)
    }
}

// MARK: - The neck

/// The neck row for the measurement sheet, in the same look as its other rows.
/// `NeckField(value: $neck, last: store.latestMeasurement({ $0.neck }))`
struct NeckField: View {
    @Binding var value: Double
    var last: Double?

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("الرقبة")
                Text("تحت الحنجرة مباشرة، لنسبة الدهون").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            NumberField(placeholder: last.map { Fmt.n($0, digits: 1) } ?? "سم", value: $value)
                .multilineTextAlignment(.center)
                .frame(width: 80)
                .padding(.vertical, 6)
                .background(Theme.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }
}

/// Records only the neck, added to that day's measurement.
struct NeckSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var neck = 0.0
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NeckField(value: $neck, last: store.latestMeasurement({ $0.neck }))
                } footer: {
                    Text(gw("بالسنتيمتر. قيسي حول الرقبة تحت الحنجرة مباشرة، والشريط أفقي وملاصق للجلد دون شدّ. يكفي قياسها كل شهر أو شهرين.",
                            "بالسنتيمتر. قِس حول الرقبة تحت الحنجرة مباشرة، والشريط أفقي وملاصق للجلد دون شدّ. يكفي قياسها كل شهر أو شهرين."))
                }
                Section {
                    DatePicker("التاريخ", selection: $date, in: ...Date(), displayedComponents: .date)
                }
            }
            .navigationTitle("محيط الرقبة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        store.setNeck(neck, day: Fmt.dayKey(date))
                        dismiss()
                    }
                    .disabled(neck < 20 || neck > 70)
                }
            }
        }
        .presentationDetents([.medium])
        .environment(\.layoutDirection, .rightToLeft)
    }
}
