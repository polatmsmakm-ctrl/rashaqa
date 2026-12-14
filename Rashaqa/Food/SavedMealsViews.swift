import SwiftUI

// MARK: - The list

/// «وجباتي المعتادة»: her saved meals, to log with one tap, edit or delete.
struct SavedMealsView: View {
    let day: String
    var meal: Meal? = nil

    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var logging: SavedMeal?
    @State private var editing: SavedMeal?
    @State private var creating = false

    var body: some View {
        NavigationStack {
            List {
                if store.d.savedMeals.isEmpty {
                    Section {
                        SavedMealsEmptyNote()
                    }
                } else {
                    Section {
                        ForEach(store.d.savedMeals) { s in
                            Button { logging = s } label: { SavedMealRow(saved: s) }
                                .buttonStyle(.plain)
                                .swipeActions {
                                    Button(role: .destructive) { delete(s) } label: {
                                        Label("حذف", systemImage: "trash")
                                    }
                                    Button { editing = s } label: {
                                        Label("تعديل", systemImage: "pencil")
                                    }
                                    .tint(Theme.carbs)
                                }
                        }
                        .onMove { from, to in store.d.savedMeals.move(fromOffsets: from, toOffset: to) }
                    } footer: {
                        Text(gw("اضغطي على الوجبة لتسجيلها، واسحبيها لليسار للتعديل أو الحذف.",
                                "اضغط على الوجبة لتسجيلها، واسحبها لليسار للتعديل أو الحذف."))
                    }
                }
                Section {
                    Button { creating = true } label: {
                        Label("وجبة معتادة جديدة", systemImage: "plus.circle.fill")
                    }
                }
            }
            .navigationTitle("وجباتي المعتادة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { EditButton() }
            }
            .sheet(item: $logging) { s in
                SavedMealLogSheet(saved: s, day: day, meal: meal ?? s.meal ?? store.currentMeal())
            }
            .sheet(item: $editing) { s in
                SavedMealEditor(draft: s, isNew: false)
            }
            .sheet(isPresented: $creating) {
                SavedMealEditor(draft: SavedMeal(name: "", meal: meal, items: []), isNew: true)
            }
        }
    }

    private func delete(_ s: SavedMeal) {
        store.d.savedMeals.removeAll { $0.id == s.id }
    }
}

struct SavedMealsEmptyNote: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("لا توجد وجبات معتادة بعد", systemImage: "star.square.on.square")
                .font(.headline)
            Text(gw("سجّلي وجبة كما تأكلينها عادةً، ثم اضغطي «حفظها كوجبة معتادة» تحت الوجبة في السجل، أو أنشئي واحدة هنا.",
                    "سجّل وجبة كما تأكلها عادةً، ثم اضغط «حفظها كوجبة معتادة» تحت الوجبة في السجل، أو أنشئ واحدة هنا."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

struct SavedMealRow: View {
    let saved: SavedMeal

    var body: some View {
        let m = saved.macros
        HStack(spacing: 12) {
            Image(systemName: saved.meal?.icon ?? "star.fill")
                .foregroundStyle(Theme.primary)
                .frame(width: 34, height: 34)
                .background(Theme.soft, in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(saved.name).font(.body.weight(.medium)).lineLimit(1)
                Text(itemsLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 0) {
                Text(Fmt.n(m.kcal)).font(.body.weight(.semibold)).monospacedDigit()
                Text("بروتين " + Fmt.n(m.p) + " غ").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }

    private var itemsLine: String {
        saved.items.map { $0.name }.joined(separator: "، ")
    }
}

// MARK: - Logging one

/// Logs a saved meal: the meal, a quick scale (×0.5, ×1, ×1.5) and what goes in.
struct SavedMealLogSheet: View {
    let saved: SavedMeal
    let day: String
    var onLogged: () -> Void = {}

    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var meal: Meal
    @State private var scale = 1.0

    init(saved: SavedMeal, day: String, meal: Meal, onLogged: @escaping () -> Void = {}) {
        self.saved = saved
        self.day = day
        self.onLogged = onLogged
        _meal = State(initialValue: meal)
    }

    private let scales: [Double] = [0.5, 1, 1.5]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("الكمية", selection: $scale) {
                        ForEach(scales, id: \.self) { s in
                            Text("×" + Fmt.n(s, digits: 1)).tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                    ForEach(saved.items) { it in
                        HStack {
                            Text(it.name).font(.subheadline)
                            Spacer()
                            Text(Fmt.n(it.grams * scale) + (it.liquid ? " مل" : " غ"))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                } header: {
                    Text(saved.name)
                }
                Section {
                    MacroSummary(m: scaled)
                }
                Section("الوجبة") {
                    Picker("الوجبة", selection: $meal) {
                        ForEach(store.mealOrder) { Text(store.mealTitle($0)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    Button(action: logIt) {
                        Text("تسجيل · " + Fmt.n(scaled.kcal) + " سعرة")
                    }
                    .buttonStyle(FilledButton())
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }
            .navigationTitle("تسجيل وجبة معتادة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var scaled: Macros {
        let m = saved.macros
        return Macros(kcal: m.kcal * scale, p: m.p * scale, c: m.c * scale, f: m.f * scale)
    }

    private func logIt() {
        store.logSavedMeal(saved, scale: scale, meal: meal, day: day)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onLogged()
        dismiss()
    }
}

// MARK: - Saving the foods of a meal

/// Saves the entries of one meal of the log as a saved meal; she can leave some out.
struct SaveMealSheet: View {
    let meal: Meal
    let day: String

    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var left: Set<UUID> = []

    var body: some View {
        let entries = store.entries(day).filter { $0.meal == meal }
        NavigationStack {
            Form {
                Section("الاسم") {
                    TextField(store.mealTitle(meal) + " المعتاد", text: $name)
                }
                Section {
                    ForEach(entries) { e in
                        Button { toggle(e.id) } label: {
                            HStack(spacing: 10) {
                                Image(systemName: left.contains(e.id) ? "circle" : "checkmark.circle.fill")
                                    .foregroundStyle(left.contains(e.id) ? Color.secondary : Theme.primary)
                                EntryRow(entry: e)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("الأصناف")
                } footer: {
                    Text(gw("الأصناف المحددة تُحفظ بكمياتها، ويمكنكِ تسجيلها لاحقًا بضغطة.",
                            "الأصناف المحددة تُحفظ بكمياتها، ويمكنك تسجيلها لاحقًا بضغطة."))
                }
            }
            .navigationTitle("حفظها كوجبة معتادة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") { save(entries) }
                        .disabled(entries.allSatisfy { left.contains($0.id) })
                }
            }
        }
    }

    private func toggle(_ id: UUID) {
        if left.contains(id) { left.remove(id) } else { left.insert(id) }
    }

    private func save(_ entries: [LogEntry]) {
        let picked = entries.filter { !left.contains($0.id) }
        guard !picked.isEmpty else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = trimmed.isEmpty ? store.mealTitle(meal) + " المعتاد" : trimmed
        store.d.savedMeals.insert(store.savedMeal(name: title, meal: meal, entries: picked), at: 0)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}

// MARK: - Editing

/// Edits a saved meal: its name, usual meal, foods and amounts.
struct SavedMealEditor: View {
    @State var draft: SavedMeal
    let isNew: Bool

    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var adding = false
    @State private var fromToday = false

    var body: some View {
        NavigationStack {
            Form {
                Section("الاسم") {
                    TextField("مثال: فطوري المعتاد", text: $draft.name)
                    Picker("الوجبة المعتادة", selection: $draft.meal) {
                        Text("أي وجبة").tag(Meal?.none)
                        ForEach(store.mealOrder) { m in Text(store.mealTitle(m)).tag(Meal?.some(m)) }
                    }
                }
                Section {
                    ForEach($draft.items) { $it in
                        SavedItemRow(item: $it)
                    }
                    .onDelete { draft.items.remove(atOffsets: $0) }
                    Button { adding = true } label: {
                        Label("إضافة صنف", systemImage: "plus.circle.fill")
                    }
                    if !todayEntries.isEmpty {
                        Button { fromToday = true } label: {
                            Label("من سجل اليوم", systemImage: "list.bullet.rectangle")
                        }
                    }
                } header: {
                    Text("الأصناف")
                } footer: {
                    Text(gw("غيّري الكمية بالغرام، واسحبي الصنف لليسار لحذفه.",
                            "غيّر الكمية بالغرام، واسحب الصنف لليسار لحذفه."))
                }
                Section {
                    MacroSummary(m: draft.macros)
                }
            }
            .navigationTitle(isNew ? "وجبة معتادة جديدة" : "تعديل الوجبة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ", action: save).disabled(!canSave)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("تم") { hideKeyboard() }
                }
            }
            .sheet(isPresented: $adding) {
                FoodSearchView(mode: .pick({ food, grams in
                    store.remember(food)
                    let m = food.macros(grams: grams)
                    draft.items.append(SavedMealItem(foodId: food.id, name: food.name, grams: grams,
                                                     liquid: food.isLiquid, kcal: m.kcal, p: m.p, c: m.c, f: m.f))
                }))
            }
            .confirmationDialog("إضافة من سجل اليوم", isPresented: $fromToday, titleVisibility: .visible) {
                ForEach(todayEntries) { e in
                    Button(e.name + " · " + store.entryAmount(e)) {
                        draft.items.append(SavedMealItem(entry: e, liquid: store.food(for: e).isLiquid))
                    }
                }
            }
        }
    }

    private var todayEntries: [LogEntry] { store.entries(Fmt.dayKey(Date())) }

    private var canSave: Bool {
        !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !draft.items.isEmpty
    }

    private func save() {
        var s = draft
        s.name = s.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let i = store.d.savedMeals.firstIndex(where: { $0.id == s.id }) {
            store.d.savedMeals[i] = s
        } else {
            store.d.savedMeals.insert(s, at: 0)
        }
        dismiss()
    }
}

private struct SavedItemRow: View {
    @Binding var item: SavedMealItem

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.subheadline).lineLimit(2)
                Text(Fmt.n(item.kcal) + " سعرة · بروتين " + Fmt.n(item.p, digits: 1) + " غ")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 6)
            NumberField(placeholder: "0", value: gramsBinding)
                .multilineTextAlignment(.center)
                .frame(width: 64)
                .padding(.vertical, 6)
                .background(Theme.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            Text(item.liquid ? "مل" : "غ").font(.caption).foregroundStyle(.secondary)
        }
    }

    /// Changing the amount changes the values in proportion.
    private var gramsBinding: Binding<Double> {
        Binding(
            get: { item.grams },
            set: { g in
                guard g > 0 else { return }
                var it = item
                let k = it.grams > 0 ? g / it.grams : 1
                it.kcal *= k
                it.p *= k
                it.c *= k
                it.f *= k
                it.grams = g
                item = it
            }
        )
    }
}

// MARK: - On the food log and in the search

/// The saved meals as small chips, for the top of the food log. Hidden when there are none.
struct SavedMealsStrip: View {
    let day: String
    var showAll: () -> Void

    @EnvironmentObject var store: Store
    @State private var logging: SavedMeal?

    var body: some View {
        if !store.d.savedMeals.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("وجباتي المعتادة", systemImage: "star.square.on.square")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Button("الكل", action: showAll)
                        .font(.subheadline)
                        .buttonStyle(.borderless)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(store.d.savedMeals) { s in
                            Button { logging = s } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(s.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                                    Text(Fmt.n(s.macros.kcal) + " سعرة")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Theme.soft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.vertical, 4)
            .sheet(item: $logging) { s in
                SavedMealLogSheet(saved: s, day: day, meal: s.meal ?? store.currentMeal())
            }
        }
    }
}

/// «وجباتي المعتادة» in the add-food search (log mode only). The search view shows
/// `SavedMealLogSheet` for the one she picks.
struct SavedMealsSearchSection: View {
    var query = ""
    /// With no query: all of them (true) or none (false).
    var matchAll = true
    var pick: (SavedMeal) -> Void

    @EnvironmentObject var store: Store

    var body: some View {
        let list = matching
        if !list.isEmpty {
            Section("وجباتي المعتادة") {
                ForEach(list) { s in
                    Button { pick(s) } label: { SavedMealRow(saved: s) }
                        .buttonStyle(.plain)
                }
            }
        }
    }

    private var matching: [SavedMeal] {
        let q = FoodDB.norm(query).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return matchAll ? store.d.savedMeals : [] }
        return store.d.savedMeals.filter { FoodDB.norm($0.name).contains(q) }
    }
}
