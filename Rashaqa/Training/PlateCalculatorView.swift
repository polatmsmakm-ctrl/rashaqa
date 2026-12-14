import SwiftUI

/// Target weight → the plates on each side of the bar, with a drawing of the loaded bar.
/// Shown as a sheet from a weighted exercise or from the Workouts tab.
struct PlateCalculatorView: View {
    var title = ""
    @State var target: Double
    @Environment(\.dismiss) private var dismiss
    @AppStorage("plateBar") private var bar: Double = 20

    init(title: String = "", target: Double = 40) {
        self.title = title
        _target = State(initialValue: target > 0 ? target : 40)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PlateInputCard(title: title, target: $target, bar: $bar)
                    PlateResultCard(target: target, bar: bar)
                    Text("الأقراص المكتوبة لكل جانب من البار. الإجمالي = وزن البار + ضعف أقراص الجانب الواحد. الأقراص المحسوبة: 25، 20، 15، 10، 5، 2.5، 1.25 كغ.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(Theme.bg.ignoresSafeArea())
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("حاسبة الأقراص")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("تم") { hideKeyboard() }
                }
            }
        }
    }
}

private struct PlateInputCard: View {
    let title: String
    @Binding var target: Double
    @Binding var bar: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !title.isEmpty {
                Text(title).font(.headline)
            }
            Text("الوزن المطلوب (مع البار)").font(.subheadline).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Button { target = max(0, target - 2.5) } label: {
                    Image(systemName: "minus").frame(width: 20)
                }
                .buttonStyle(SoftButton())
                NumberField(placeholder: "40", value: $target, digits: 2)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Theme.field, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                Button { target += 2.5 } label: {
                    Image(systemName: "plus").frame(width: 20)
                }
                .buttonStyle(SoftButton())
            }
            Text("وزن البار").font(.subheadline).foregroundStyle(.secondary)
            Picker("وزن البار", selection: $bar) {
                Text("20 كغ").tag(20.0)
                Text("15 كغ").tag(15.0)
                Text("10 كغ").tag(10.0)
                Text("بلا بار").tag(0.0)
            }
            .pickerStyle(.segmented)
            if bar == 0 {
                Text("لأجهزة الأقراص مثل الليق برس: الوزن كله أقراص.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .card()
    }
}

private struct PlateResultCard: View {
    let target: Double
    let bar: Double

    var body: some View {
        let result = PlateMath.perSide(target: target, bar: bar)
        let loaded = bar + 2 * result.plates.reduce(0, +)
        VStack(alignment: .leading, spacing: 14) {
            if target < bar - 0.001 {
                Label("الوزن المطلوب أقل من وزن البار (" + Fmt.n(bar) + " كغ).", systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.carbs)
            } else {
                Text("لكل جانب").font(.subheadline).foregroundStyle(.secondary)
                Text(result.plates.isEmpty ? (bar > 0 ? "البار فقط" : "—")
                     : result.plates.map { Fmt.n($0, digits: 2) }.joined(separator: " + ") + " كغ")
                    .font(.title3.bold())
                    .monospacedDigit()
                LoadedBar(plates: result.plates, hasBar: bar > 0)
                    .frame(maxWidth: .infinity)
                PlateCounts(plates: result.plates)
                if result.missing > 0.001 {
                    Label("لا يمكن الوصول إلى " + Fmt.n(target, digits: 2) + " كغ بالضبط بهذه الأقراص. الأقرب: "
                          + Fmt.n(loaded, digits: 2) + " كغ.", systemImage: "info.circle.fill")
                        .font(.caption)
                        .foregroundStyle(Theme.carbs)
                } else {
                    Label("الإجمالي " + Fmt.n(loaded, digits: 2) + " كغ", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.good)
                }
            }
        }
        .card()
    }
}

/// "2 × 20 كغ" chips.
private struct PlateCounts: View {
    let plates: [Double]

    private struct Group: Identifiable {
        let kg: Double
        let count: Int
        var id: Double { kg }
    }

    private var groups: [Group] {
        PlateMath.sizes.compactMap { size -> Group? in
            let n = plates.filter { abs($0 - size) < 0.001 }.count
            return n > 0 ? Group(kg: size, count: n) : nil
        }
    }

    var body: some View {
        let list: [Group] = groups
        if !list.isEmpty {
            HStack(spacing: 8) {
                ForEach(list) { g in
                    HStack(spacing: 6) {
                        Circle().fill(PlateStyle.color(g.kg)).frame(width: 10, height: 10)
                        Text(Fmt.int(g.count) + " × " + Fmt.n(g.kg, digits: 2))
                            .monospacedDigit()
                    }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Theme.field, in: Capsule())
                }
            }
        }
    }
}

enum PlateStyle {
    static func color(_ kg: Double) -> Color {
        switch kg {
        case 25: return Color(red: 0.86, green: 0.18, blue: 0.2)
        case 20: return Color(red: 0.16, green: 0.4, blue: 0.85)
        case 15: return Color(red: 0.95, green: 0.75, blue: 0.1)
        case 10: return Color(red: 0.2, green: 0.65, blue: 0.35)
        case 5: return Color(white: 0.92)
        case 2.5: return Color(red: 0.55, green: 0.12, blue: 0.16)
        default: return Color(white: 0.6)
        }
    }

    static func height(_ kg: Double) -> CGFloat {
        switch kg {
        case 25, 20: return 110
        case 15: return 96
        case 10: return 80
        case 5: return 60
        case 2.5: return 48
        default: return 40
        }
    }
}

/// The bar seen from the front: sleeves with the plates, heaviest inside.
private struct LoadedBar: View {
    let plates: [Double]
    let hasBar: Bool

    var body: some View {
        let width: CGFloat = plates.count > 7 ? 8 : (plates.count > 5 ? 10 : 13)
        HStack(spacing: 0) {
            sleeve(width: 14)
            side(Array(plates.reversed()), width: width)
            collar
            Rectangle()
                .fill(barGradient)
                .frame(width: hasBar ? 90 : 60, height: 8)
            collar
            side(plates, width: width)
            sleeve(width: 14)
        }
        .frame(height: 118)
        .environment(\.layoutDirection, .leftToRight)
    }

    private var barGradient: LinearGradient {
        LinearGradient(colors: [Color(white: 0.75), Color(white: 0.5)], startPoint: .top, endPoint: .bottom)
    }

    private var collar: some View {
        RoundedRectangle(cornerRadius: 2).fill(Color(white: 0.45)).frame(width: 6, height: 24)
    }

    private func sleeve(width: CGFloat) -> some View {
        Rectangle().fill(barGradient).frame(width: width, height: 12)
    }

    private func side(_ list: [Double], width: CGFloat) -> some View {
        HStack(spacing: 1) {
            if list.isEmpty {
                Rectangle().fill(barGradient).frame(width: 40, height: 12)
            }
            ForEach(Array(list.enumerated()), id: \.offset) { _, kg in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(PlateStyle.color(kg))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .stroke(Color.black.opacity(0.25), lineWidth: 0.5)
                    )
                    .frame(width: width, height: PlateStyle.height(kg))
            }
        }
    }
}
