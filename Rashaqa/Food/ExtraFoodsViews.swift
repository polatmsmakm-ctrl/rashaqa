import SwiftUI

// MARK: - Picking an amount

/// Logs (or picks) one of the extra foods with a plate size, a number of items or servings.
struct ExtraFoodSheet: View {
    let extra: ExtraFood
    let mode: PickMode
    var onAdded: () -> Void = {}

    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var grams: Double
    @State private var meal: Meal

    init(extra: ExtraFood, mode: PickMode, meal: Meal = .lunch, onAdded: @escaping () -> Void = {}) {
        self.extra = extra
        self.mode = mode
        self.onAdded = onAdded
        let sizes = extra.sizes
        let start = sizes.indices.contains(extra.defaultSize) ? sizes[extra.defaultSize].grams : extra.food.portionGrams
        var m = meal
        var g = start
        switch mode {
        case .log(let lm, _): m = lm
        case .edit(let e):
            m = e.meal
            g = e.grams
        case .pick: break
        }
        _grams = State(initialValue: g)
        _meal = State(initialValue: m)
    }

    private var food: Food { extra.food }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(food.name).font(.title3.bold())
                        Text(extra.group).font(.subheadline).foregroundStyle(.secondary)
                        Text("لكل 100 " + food.amountUnit + ": " + Fmt.n(food.kcal) + " سعرة · بروتين "
                             + Fmt.n(food.p, digits: 1) + " غ")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        InfoPill(icon: "info.circle", text: extra.kind == .restaurant ? "تقريبي" : "قيم تقديرية")
                            .padding(.top, 2)
                    }
                    .padding(.vertical, 4)
                }
                Section("الحجم") {
                    HStack(spacing: 8) {
                        ForEach(extra.sizes, id: \.self) { s in
                            SizeButton(size: s, unit: food.amountUnit, selected: abs(grams - s.grams) < 0.5) {
                                grams = s.grams
                            }
                        }
                    }
                    .buttonStyle(.borderless)
                    HStack {
                        Text(gw("أو اكتبي الكمية", "أو اكتب الكمية"))
                        Spacer()
                        NumberField(placeholder: "0", value: $grams)
                            .multilineTextAlignment(.center)
                            .frame(width: 80)
                        Text(food.amountUnit).foregroundStyle(.secondary)
                    }
                }
                Section {
                    MacroSummary(m: food.macros(grams: grams))
                }
                if !mode.isPick {
                    Section("الوجبة") {
                        Picker("الوجبة", selection: $meal) {
                            ForEach(store.mealOrder) { Text(store.mealTitle($0)).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                }
                Section {
                    Button(action: confirm) { Text(confirmTitle) }
                        .buttonStyle(FilledButton())
                        .disabled(grams <= 0)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                } footer: {
                    Text("المصدر: " + extra.source)
                }
            }
            .navigationTitle("الكمية")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("تم") { hideKeyboard() }
                }
            }
        }
    }

    private var confirmTitle: String {
        switch mode {
        case .log: return "إضافة · " + Fmt.n(food.macros(grams: grams).kcal) + " سعرة"
        case .edit: return "حفظ التعديل"
        case .pick: return "اختيار"
        }
    }

    private func confirm() {
        guard grams > 0 else { return }
        switch mode {
        case .log(_, let day):
            store.log(food, grams: grams, meal: meal, day: day)
        case .edit(let e):
            store.update(e, food: food, grams: grams, meal: meal)
        case .pick(let callback):
            callback(food, grams)
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        onAdded()
        dismiss()
    }
}

private struct SizeButton: View {
    let size: PortionSize
    let unit: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(size.name).font(.subheadline.weight(.semibold))
                Text(size.detail).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
                Text(Fmt.n(size.grams) + " " + unit).font(.caption2).monospacedDigit()
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .foregroundStyle(selected ? Color.white : Color.primary)
            .background(selected ? Theme.primary : Theme.field,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

/// A row for one of the extra foods: name, a line under it, and the calories of the usual portion.
struct ExtraFoodRow: View {
    let extra: ExtraFood

    var body: some View {
        let f = extra.food
        let size = extra.sizes.indices.contains(extra.defaultSize) ? extra.sizes[extra.defaultSize] : nil
        let grams = size?.grams ?? f.portionGrams
        let m = f.macros(grams: grams)
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(f.name).font(.body.weight(.medium)).lineLimit(2)
                Text("\u{200F}" + (size?.detail ?? f.portionLabel) + " · بروتين " + Fmt.n(m.p) + " غ · " + extra.group)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 0) {
                Text(Fmt.n(m.kcal)).font(.body.weight(.semibold)).monospacedDigit()
                Text("سعرة").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }
}

/// Kuwaiti dishes, restaurant meals and recipes that match the search, for the add-food search.
struct ExtraFoodsResults: View {
    let query: String
    /// Ids already shown in the results above.
    var exclude: Set<String> = []
    var pick: (ExtraFood) -> Void

    var body: some View {
        let found = FoodExtras.shared.search(query).filter { !exclude.contains($0.id) }
        if !found.isEmpty {
            Section {
                ForEach(found.prefix(40)) { x in
                    Button { pick(x) } label: { ExtraFoodRow(extra: x) }
                        .buttonStyle(.plain)
                }
            } header: {
                Text("أكلات كويتية ومطاعم ووصفات (" + Fmt.int(found.count) + ")")
            } footer: {
                Text("قيم تقريبية: الأطباق الكويتية محسوبة من وصفات منزلية، والمطاعم من بياناتها المنشورة.")
            }
        }
    }
}

// MARK: - Kuwaiti dishes

struct KuwaitiDishesView: View {
    let day: String
    var meal: Meal = .lunch

    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var picked: ExtraFood?

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty {
                    ForEach(FoodExtras.shared.dishGroups) { g in
                        Section(g.name) {
                            ForEach(g.dishes) { d in row(d) }
                        }
                    }
                } else {
                    let hits = FoodExtras.shared.dishes.filter { d in
                        FoodDB.search(query, in: [d.food], category: nil).isEmpty == false
                    }
                    Section { ForEach(hits) { d in row(d) } }
                }
                Section {
                    Text(FoodExtras.shared.dishNote + " " + gw("اختاري حجم الصحن عند الإضافة.", "اختر حجم الصحن عند الإضافة."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .searchable(text: $query, prompt: "مچبوس، هريس، لقيمات…")
            .navigationTitle("أكلات كويتية")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } }
            }
            .sheet(item: $picked) { x in
                ExtraFoodSheet(extra: x, mode: .log(meal: meal, day: day))
            }
        }
    }

    private func row(_ d: KuwaitiDish) -> some View {
        Button {
            picked = FoodExtras.shared.byId[d.id]
        } label: {
            DishRow(dish: d)
        }
        .buttonStyle(.plain)
    }
}

private struct DishRow: View {
    let dish: KuwaitiDish

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(dish.food.name).font(.body.weight(.semibold))
                Spacer()
                Text(Fmt.n(dish.food.kcal) + " سعرة / 100 غ")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            HStack(spacing: 6) {
                ForEach(dish.sizes, id: \.self) { s in
                    VStack(spacing: 1) {
                        Text(s.name + " · " + Fmt.n(s.grams) + " غ").font(.caption2)
                        Text(Fmt.n(dish.food.macros(grams: s.grams).kcal) + " سعرة")
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                    }
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background(Theme.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

// MARK: - Restaurants

struct RestaurantsView: View {
    let day: String
    var meal: Meal = .lunch

    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var chain: String?
    @State private var picked: ExtraFood?

    var body: some View {
        NavigationStack {
            List {
                ForEach(groups) { g in
                    Section(g.name) {
                        ForEach(g.items) { r in
                            Button { picked = FoodExtras.shared.byId[r.id] } label: { RestaurantRow(item: r) }
                                .buttonStyle(.plain)
                        }
                    }
                }
                Section {
                    Text(FoodExtras.shared.restaurantNote)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                chips.background(Color(.systemGroupedBackground))
            }
            .searchable(text: $query, prompt: "بيج ماك، زنجر، لاتيه…")
            .navigationTitle("المطاعم")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } }
            }
            .sheet(item: $picked) { x in
                ExtraFoodSheet(extra: x, mode: .log(meal: meal, day: day))
            }
        }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(title: "الكل", selected: chain == nil) { chain = nil }
                ForEach(FoodExtras.shared.chains) { c in
                    Chip(title: c.name, selected: chain == c.name) { chain = chain == c.name ? nil : c.name }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
        }
    }

    private var groups: [ChainGroup] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var out: [ChainGroup] = []
        for g in FoodExtras.shared.chains where chain == nil || g.name == chain {
            let items = q.isEmpty ? g.items : g.items.filter { !FoodDB.search(q, in: [$0.food], category: nil).isEmpty }
            if !items.isEmpty { out.append(ChainGroup(name: g.name, items: items)) }
        }
        return out
    }
}

private struct RestaurantRow: View {
    let item: RestaurantItem

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.food.name).font(.body.weight(.medium)).lineLimit(2)
                Text("\u{200F}" + "1 " + (item.food.unit ?? "حبة") + " · بروتين " + Fmt.n(item.item.p) + " غ · تقريبي")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 0) {
                Text(Fmt.n(item.item.kcal)).font(.body.weight(.semibold)).monospacedDigit()
                Text("سعرة").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }
}
