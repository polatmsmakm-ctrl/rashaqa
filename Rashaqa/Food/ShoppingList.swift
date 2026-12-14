import SwiftUI

/// One line of the shopping list made from the meal plan.
struct ShoppingLine: Identifiable, Hashable {
    /// The food id; ticks are saved under it.
    let id: String
    let name: String
    let amount: String
    let category: String
}

struct ShoppingGroup: Identifiable {
    let name: String
    let lines: [ShoppingLine]
    var id: String { name }
}

/// Adds up the plan for the coming days and turns grams into things to buy.
enum ShoppingBuilder {
    /// Cooked grains bought dry: cooked weight ÷ factor.
    private static let dryFactor: [String: Double] = [
        "basmati-rice-cooked": 3.0, "bulgur-cooked": 2.6, "quinoa-cooked": 2.7,
    ]
    /// Units that are counted when buying.
    private static let countable: Set<String> = ["حبة", "رغيف", "علبة", "شريحة", "سمكة", "بيضتين"]

    static func groups(_ store: Store, days: Int) -> [ShoppingGroup] {
        var grams: [String: Double] = [:]
        var order: [String] = []
        for offset in 0..<max(1, days) {
            let index = Fmt.weekday(Fmt.addDays(Date(), offset)) - 1
            guard store.d.plan.indices.contains(index) else { continue }
            for m in store.d.plan[index].meals {
                for it in m.items {
                    if grams[it.food] == nil { order.append(it.food) }
                    grams[it.food, default: 0] += it.grams
                }
            }
        }
        var byCat: [String: [ShoppingLine]] = [:]
        for id in order {
            guard let f = store.food(id) ?? FoodExtras.shared.food(id), let g = grams[id], g > 0 else { continue }
            let cat = categoryName(f)
            byCat[cat, default: []].append(line(f, grams: g))
        }
        var names: [String] = FoodDB.shared.categories.map { categoryName(id: $0.id) }
        for k in byCat.keys.sorted() where !names.contains(k) { names.append(k) }
        var out: [ShoppingGroup] = []
        for n in names {
            if let lines = byCat[n], !lines.isEmpty {
                out.append(ShoppingGroup(name: n, lines: lines.sorted { $0.name < $1.name }))
            }
        }
        return out
    }

    private static func categoryName(_ f: Food) -> String { categoryName(id: f.cat) }

    private static func categoryName(id: String) -> String {
        if id == "dishes" { return "أطباق تُحضَّر في البيت" }
        let n = FoodDB.shared.categoryName(id)
        return n.isEmpty ? "أخرى" : n
    }

    static func line(_ f: Food, grams g: Double) -> ShoppingLine {
        var name = f.name
        let amount: String
        if let k = dryFactor[f.id] {
            name = name.replacingOccurrences(of: " مطبوخ", with: "").replacingOccurrences(of: " مطبوخة", with: "")
                + " (قبل الطبخ)"
            amount = weight(g / k)
        } else if (f.cat == "meat" || f.cat == "fish") && f.unit != "علبة" {
            name += " (نيّ)"
            amount = weight(g / 0.75)
        } else if f.isLiquid {
            amount = volume(g)
        } else if f.cat == "dishes", f.hasUnit, let u = f.unit, let ug = f.unitG {
            amount = Fmt.n((g / ug * 2).rounded(.up) / 2, digits: 1) + " × " + u
        } else if f.hasUnit, let u = f.unit, let ug = f.unitG, countable.contains(u), ug <= 300 {
            var n = (g / ug - 0.05).rounded(.up)
            var unit = u
            if u == "بيضتين" {
                n *= 2
                unit = "بيضة"
            }
            amount = Fmt.n(max(1, n)) + " × " + unit + " (" + weight(g) + ")"
        } else {
            amount = weight(g)
        }
        return ShoppingLine(id: f.id, name: name, amount: amount, category: categoryName(f))
    }

    static func weight(_ g: Double) -> String {
        if g >= 1000 { return Fmt.n((g / 250).rounded(.up) * 0.25, digits: 2) + " كغ" }
        if g >= 100 { return Fmt.n((g / 50).rounded(.up) * 50) + " غ" }
        return Fmt.n(max(10, (g / 10).rounded(.up) * 10)) + " غ"
    }

    static func volume(_ ml: Double) -> String {
        if ml >= 1000 { return Fmt.n((ml / 250).rounded(.up) * 0.25, digits: 2) + " لتر" }
        return Fmt.n((ml / 50).rounded(.up) * 50) + " مل"
    }

    /// The list as text, for sharing: what is not ticked yet.
    static func text(_ groups: [ShoppingGroup], state: ShoppingState, days: Int) -> String {
        var s = "قائمة التسوق لـ " + Fmt.int(days) + " أيام (رشاقة)\n"
        for g in groups {
            let lines = g.lines.filter { !state.checked.contains($0.id) }
            guard !lines.isEmpty else { continue }
            s += "\n" + g.name + ":\n"
            for l in lines { s += "• " + l.name + ": " + l.amount + "\n" }
        }
        let extras = state.extras.filter { !$0.checked }
        if !extras.isEmpty {
            s += "\nأخرى:\n"
            for e in extras { s += "• " + e.name + "\n" }
        }
        return s
    }
}

/// «قائمة التسوق» from the meal plan of the coming days, with ticks that are kept.
struct ShoppingListView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var newItem = ""

    private var state: ShoppingState { store.d.shopping }

    var body: some View {
        let days = state.days == 3 ? 3 : 7
        let groups = visible(ShoppingBuilder.groups(store, days: days))
        NavigationStack {
            List {
                Section {
                    Picker("المدة", selection: daysBinding) {
                        Text("3 أيام").tag(3)
                        Text("7 أيام").tag(7)
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text(gw("من جدولكِ الغذائي، من اليوم. الأرز والبرغل بوزنهما قبل الطبخ، واللحوم بوزنها النيّ تقريبًا.",
                            "من جدولك الغذائي، من اليوم. الأرز والبرغل بوزنهما قبل الطبخ، واللحوم بوزنها النيّ تقريبًا."))
                }
                ForEach(groups) { g in
                    Section(g.name) {
                        ForEach(g.lines) { l in
                            CheckRow(title: l.name, detail: l.amount, checked: state.checked.contains(l.id)) {
                                toggle(l.id)
                            }
                        }
                    }
                }
                extrasSection
                if !state.hidden.isEmpty {
                    Section {
                        Button("إظهار ما مُسح (" + Fmt.int(state.hidden.count) + ")") {
                            store.d.shopping.hidden = []
                        }
                    }
                }
            }
            .navigationTitle("قائمة التسوق")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } }
                ToolbarItemGroup(placement: .primaryAction) {
                    ShareLink(item: ShoppingBuilder.text(groups, state: state, days: days)) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    Menu {
                        Button { clearChecked() } label: { Label("مسح المحدد", systemImage: "checkmark.circle.badge.xmark") }
                        Button(role: .destructive) { startOver() } label: {
                            Label("بدء قائمة جديدة", systemImage: "arrow.counterclockwise")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .onAppear(perform: resetIfOld)
        }
    }

    private var extrasSection: some View {
        Section {
            ForEach(state.extras) { e in
                CheckRow(title: e.name, detail: nil, checked: e.checked) {
                    if let i = store.d.shopping.extras.firstIndex(where: { $0.id == e.id }) {
                        store.d.shopping.extras[i].checked.toggle()
                    }
                }
            }
            .onDelete { store.d.shopping.extras.remove(atOffsets: $0) }
            HStack {
                TextField(gw("أضيفي شيئًا آخر", "أضف شيئًا آخر"), text: $newItem)
                    .onSubmit(addExtra)
                Button(action: addExtra) { Image(systemName: "plus.circle.fill") }
                    .buttonStyle(.borderless)
                    .disabled(newItem.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        } header: {
            Text("أشياء أخرى")
        }
    }

    private func visible(_ groups: [ShoppingGroup]) -> [ShoppingGroup] {
        groups.compactMap { g in
            let lines = g.lines.filter { !state.hidden.contains($0.id) }
            return lines.isEmpty ? nil : ShoppingGroup(name: g.name, lines: lines)
        }
    }

    private var daysBinding: Binding<Int> {
        Binding(get: { state.days == 3 ? 3 : 7 }, set: { store.d.shopping.days = $0 })
    }

    private func toggle(_ id: String) {
        var s = store.d.shopping
        if s.checked.contains(id) { s.checked.removeAll { $0 == id } } else { s.checked.append(id) }
        if s.since == nil { s.since = Fmt.dayKey(Date()) }
        store.d.shopping = s
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private func addExtra() {
        let t = newItem.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        store.d.shopping.extras.append(ShoppingExtra(name: t))
        newItem = ""
    }

    /// «مسح المحدد»: ticked lines leave the list.
    private func clearChecked() {
        var s = store.d.shopping
        for id in s.checked where !s.hidden.contains(id) { s.hidden.append(id) }
        s.checked = []
        s.extras.removeAll { $0.checked }
        store.d.shopping = s
    }

    private func startOver() {
        var s = store.d.shopping
        s.checked = []
        s.hidden = []
        s.extras = []
        s.since = Fmt.dayKey(Date())
        store.d.shopping = s
    }

    /// A list ticked more than a week ago starts over (the extras stay).
    private func resetIfOld() {
        guard let since = store.d.shopping.since,
              since < Fmt.dayKey(Fmt.addDays(Date(), -7)) else { return }
        var s = store.d.shopping
        s.checked = []
        s.hidden = []
        s.since = nil
        store.d.shopping = s
    }
}

private struct CheckRow: View {
    let title: String
    let detail: String?
    let checked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(checked ? Theme.good : Color.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .strikethrough(checked)
                        .foregroundStyle(checked ? Color.secondary : Color.primary)
                    if let detail {
                        Text("\u{200F}" + detail).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
