import SwiftUI
import UIKit

/// What happens to the food picked in the search.
enum PickMode {
    case log(meal: Meal, day: String)
    case edit(LogEntry)
    case pick((Food, Double) -> Void)

    var isLog: Bool { if case .log = self { return true } else { return false } }
}

struct FoodSearchView: View {
    let mode: PickMode
    var startScanning = false
    var initialQuery = ""

    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var category: String?
    @State private var picked: Food?
    @State private var added = false
    @State private var online = false
    @State private var custom = false
    @State private var scanning = false
    @State private var lookingUp = false
    @State private var notFound: String?
    @State private var customBarcode: String?
    /// The product's name when Open Food Facts knows the barcode but not its values.
    @State private var notFoundName: String?
    @State private var customName: String?
    @State private var didStart = false
    @State private var productHits: [Food] = []
    @State private var searchingProducts = false
    @State private var extraPick: ExtraFood?
    @State private var savedPick: SavedMeal?

    private struct SearchKey: Equatable {
        let query: String
        let category: String?
    }

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var wantsProducts: Bool {
        category == FoodDB.market || (category == nil && !trimmedQuery.isEmpty)
    }

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty && category == nil {
                    shortcuts
                    homeSections
                } else {
                    results
                }
            }
            .listStyle(.insetGrouped)
            .safeAreaInset(edge: .top, spacing: 0) {
                CategoryChips(selected: $category)
                    .padding(.top, 4)
                    .background(Color(.systemGroupedBackground))
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: gw("ابحثي: كبسة، بيض، لاتيه، تمر…", "ابحث: كبسة، بيض، لاتيه، تمر…"))
            .autocorrectionDisabled()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { scanning = true } label: { Image(systemName: "barcode.viewfinder") }
                }
            }
            .navigationDestination(isPresented: $online) {
                OnlineSearchView(query: query) { picked = $0 }
            }
            .sheet(item: $picked, onDismiss: { if added { dismiss() } }) { f in
                AmountSheet(food: f, mode: mode, onAdded: { added = true })
            }
            .sheet(item: $extraPick, onDismiss: { if added { dismiss() } }) { x in
                ExtraFoodSheet(extra: x, mode: mode, onAdded: { added = true })
            }
            .sheet(item: $savedPick, onDismiss: { if added { dismiss() } }) { saved in
                SavedMealLogSheet(saved: saved, day: logTarget.day, meal: logTarget.meal, onLogged: { added = true })
            }
            .sheet(isPresented: $custom) {
                CustomFoodView(initialName: customName ?? query, barcode: customBarcode) { f in
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { picked = f }
                }
            }
            .fullScreenCover(isPresented: $scanning) {
                ScannerScreen { code in
                    scanning = false
                    lookup(code)
                }
            }
            .overlay {
                if lookingUp {
                    ProgressView("نبحث عن المنتج…")
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                }
            }
            .alert(notFoundTitle, isPresented: Binding(get: { notFound != nil }, set: { if !$0 { notFound = nil } })) {
                Button("إضافته من صورة الملصق") {
                    customBarcode = notFound
                    customName = notFoundName
                    custom = true
                }
                Button("إلغاء", role: .cancel) {}
            } message: {
                Text(notFoundMessage)
            }
            .onAppear {
                guard !didStart else { return }
                didStart = true
                if !initialQuery.isEmpty { query = initialQuery }
                if startScanning { scanning = true }
            }
            .task(id: SearchKey(query: trimmedQuery, category: category)) {
                await searchProducts()
            }
        }
    }

    /// Searches the supermarket products a moment after typing stops.
    private func searchProducts() async {
        guard wantsProducts else {
            productHits = []
            searchingProducts = false
            return
        }
        searchingProducts = true
        try? await Task.sleep(nanoseconds: 200_000_000)
        guard !Task.isCancelled else { return }
        let hits = await ProductDB.shared.search(trimmedQuery, limit: trimmedQuery.isEmpty ? 100 : 60)
        guard !Task.isCancelled else { return }
        productHits = hits
        searchingProducts = false
    }

    /// The meal and day she is adding to (today and the current meal outside the log mode).
    private var logTarget: (meal: Meal, day: String) {
        if case .log(let meal, let day) = mode { return (meal, day) }
        return (store.currentMeal(), Fmt.dayKey(Date()))
    }

    private var title: String {
        switch mode {
        case .log(let meal, _): return "إضافة إلى " + store.mealTitle(meal)
        case .edit: return "تعديل"
        case .pick: return "اختيار صنف"
        }
    }

    // MARK: sections

    @ViewBuilder private var shortcuts: some View {
        Section {
            HStack(spacing: 10) {
                ShortcutButton(title: "باركود", icon: "barcode.viewfinder") { scanning = true }
                ShortcutButton(title: "سوبرماركت", icon: "cart.fill") { category = FoodDB.market }
                ShortcutButton(title: "أكلة جديدة", icon: "square.and.pencil") {
                    customBarcode = nil
                    customName = nil
                    custom = true
                }
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
        }
    }

    @ViewBuilder private var homeSections: some View {
        let favorites = store.d.favorites.compactMap { store.food($0) }
        let recents = store.d.recents.compactMap { store.food($0) }.filter { !store.isFavorite($0.id) }
        if mode.isLog {
            SavedMealsSearchSection { savedPick = $0 }
        }
        if !favorites.isEmpty {
            Section("المفضلة") { rows(favorites) }
        }
        if !recents.isEmpty {
            Section(gw("آخر ما سجّلتِه", "آخر ما سجّلته")) { rows(Array(recents.prefix(12))) }
        }
        if !store.d.customFoods.isEmpty {
            Section("أكلاتي") { rows(store.d.customFoods) }
        }
        Section("كل الأصناف (" + Fmt.int(FoodDB.shared.foods.count) + ")") {
            rows(FoodDB.shared.foods)
        }
    }

    @ViewBuilder private var results: some View {
        let found = category == FoodDB.market ? [] : FoodDB.search(query, in: store.allFoods, category: category)
        if !found.isEmpty {
            Section(localTitle(found.count)) {
                rows(found)
            }
        } else if !wantsProducts {
            Section { Text("لا توجد نتائج").foregroundStyle(.secondary) }
        }
        if category == nil && !trimmedQuery.isEmpty {
            if mode.isLog {
                SavedMealsSearchSection(query: trimmedQuery, matchAll: false) { savedPick = $0 }
            }
            ExtraFoodsResults(query: trimmedQuery, exclude: Set(found.map { $0.id })) { extraPick = $0 }
        }
        if wantsProducts {
            productsSection
        }
        if !query.isEmpty {
            Section {
                Button { online = true } label: {
                    Label(gw("ابحثي عن «", "ابحث عن «") + query + "» في المنتجات المعلبة", systemImage: "globe")
                }
                Button {
                    customBarcode = nil
                    customName = nil
                    custom = true
                } label: {
                    Label("إضافة «" + query + "» كأكلة جديدة", systemImage: "square.and.pencil")
                }
            } footer: {
                Text("المنتجات المعلبة من قاعدة Open Food Facts العالمية، وتحتاج إلى إنترنت.")
            }
        }
    }

    @ViewBuilder private var productsSection: some View {
        Section {
            if productHits.isEmpty {
                if searchingProducts {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("نبحث في منتجات السوبرماركت…").foregroundStyle(.secondary)
                    }
                } else {
                    Text(gw("لم نجد منتجًا بهذا الاسم. جرّبي اسم العلامة التجارية، أو امسحي الباركود.", "لم نجد منتجًا بهذا الاسم. جرّب اسم العلامة التجارية، أو امسح الباركود."))
                        .foregroundStyle(.secondary)
                }
            }
            rows(productHits)
        } header: {
            Text(productsTitle)
        } footer: {
            Text(gw("القيم من ملصقات المنتجات في قاعدة Open Food Facts، إلا ما كُتب عليه «قيم تقديرية». المشروبات بالمل. تأكدي من الملصق إذا بدا الرقم غريبًا.", "القيم من ملصقات المنتجات في قاعدة Open Food Facts، إلا ما كُتب عليه «قيم تقديرية». المشروبات بالمل. تأكد من الملصق إذا بدا الرقم غريبًا."))
        }
    }

    private func localTitle(_ count: Int) -> String {
        let n = Fmt.int(count)
        return wantsProducts ? "أكلات (" + n + ")" : n + " نتيجة"
    }

    private var productsTitle: String {
        if trimmedQuery.isEmpty { return "الأكثر استخداماً" }
        if productHits.isEmpty { return "منتجات السوبرماركت" }
        let count = productHits.count >= 60 ? "أكثر من " + Fmt.int(productHits.count) : Fmt.int(productHits.count)
        return "منتجات السوبرماركت (" + count + ")"
    }

    private func rows(_ foods: [Food]) -> some View {
        ForEach(foods) { f in
            Button { picked = f } label: { FoodRow(food: f) }
                .buttonStyle(.plain)
                .swipeActions(edge: .leading) {
                    Button { store.toggleFavorite(f.id) } label: {
                        Label("مفضلة", systemImage: store.isFavorite(f.id) ? "star.slash" : "star")
                    }
                    .tint(Theme.carbs)
                }
        }
    }

    private func lookup(_ code: String) {
        // a product she added herself with this barcode comes first
        if let mine = Self.customProduct(code, in: store.d.customFoods) {
            picked = mine
            return
        }
        lookingUp = true
        Task {
            let found = await findProduct(code)
            await MainActor.run {
                lookingUp = false
                if let food = found.food {
                    picked = food
                } else {
                    notFoundName = found.name
                    notFound = code
                }
            }
        }
    }

    private var notFoundTitle: String {
        notFoundName == nil ? "لم نجد هذا المنتج" : "المنتج بلا قيم غذائية"
    }

    private var notFoundMessage: String {
        var s = notFoundName.map { "وجدنا «" + $0 + "» لكن دون قيم غذائية. " } ?? "الباركود غير موجود في قاعدة المنتجات. "
        s += gw("صوّري جدول القيم الغذائية ليملأها المساعد، أو اكتبيها بنفسكِ. بعدها سيظهر لكِ المنتج مباشرةً كلما مسحتِ الباركود.", "صوّر جدول القيم الغذائية ليملأها المساعد، أو اكتبها بنفسك. بعدها سيظهر لك المنتج مباشرةً كلما مسحت الباركود.")
        return s
    }

    /// A food she saved with this barcode, whatever leading zeros the scanner added.
    static func customProduct(_ code: String, in foods: [Food]) -> Food? {
        let digits = String(code.filter { $0.isNumber }.drop(while: { $0 == "0" }))
        guard !digits.isEmpty else { return nil }
        return foods.first { f in
            f.id.hasPrefix("off-") && String(f.id.dropFirst(4).drop(while: { $0 == "0" })) == digits
        }
    }

    /// The bundled supermarket list first (works offline), then Open Food Facts. When Open
    /// Food Facts knows the product but has no values, its name comes back alone.
    private func findProduct(_ code: String) async -> (food: Food?, name: String?) {
        if let local = await ProductDB.shared.product(barcode: code) { return (local, nil) }
        guard let p = try? await OFF.raw(barcode: code) else { return (nil, nil) }
        return (OFF.food(from: p, code: code.filter { $0.isNumber }), OFF.displayName(p))
    }
}

private struct ShortcutButton: View {
    let title: String
    let icon: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.title3)
                Text(title).font(.caption.weight(.semibold))
            }
            .foregroundStyle(Theme.primary)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(Theme.soft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct CategoryChips: View {
    @Binding var selected: String?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(title: "الكل", selected: selected == nil) { selected = nil }
                Chip(title: "سوبرماركت", icon: "cart.fill", selected: selected == FoodDB.market) {
                    selected = selected == FoodDB.market ? nil : FoodDB.market
                }
                ForEach(FoodDB.shared.categories) { c in
                    Chip(title: c.name, selected: selected == c.id) {
                        selected = selected == c.id ? nil : c.id
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
        }
    }
}

struct FoodRow: View {
    @EnvironmentObject var store: Store
    let food: Food

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(food.name).font(.body.weight(.medium)).lineLimit(2)
                    if store.isFavorite(food.id) {
                        Image(systemName: "star.fill").font(.caption2).foregroundStyle(Theme.carbs)
                    }
                }
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                if food.isEstimate { EstimateNote() }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 0) {
                Text(Fmt.n(food.macros(grams: food.portionGrams).kcal))
                    .font(.body.weight(.semibold)).monospacedDigit()
                Text("سعرة").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }

    private var subtitle: String {
        var parts = [food.portionLabel]
        parts.append("بروتين " + Fmt.n(food.macros(grams: food.portionGrams).p, digits: 1) + " غ")
        // the brand goes last: a number after an English word would be pulled to its side
        if let b = food.brand, !b.isEmpty, !food.name.localizedCaseInsensitiveContains(b) { parts.append(b) }
        return "\u{200F}" + parts.joined(separator: " · ")
    }
}

/// A small note for foods whose values are typical values for that kind of food, not from their label.
struct EstimateNote: View {
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "info.circle")
            Text("قيم تقديرية")
        }
        .font(.caption2.weight(.medium))
        .foregroundStyle(.secondary)
    }
}

// MARK: - Amount

struct AmountSheet: View {
    let food: Food
    let mode: PickMode
    var onAdded: () -> Void = {}

    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var useUnit: Bool
    @State private var qty: Double
    @State private var meal: Meal

    init(food: Food, mode: PickMode, initialGrams: Double? = nil, onAdded: @escaping () -> Void = {}) {
        self.food = food
        self.mode = mode
        self.onAdded = onAdded
        var unit = food.hasUnit
        var q: Double = food.hasUnit ? 1 : 100
        if let g = initialGrams {
            if food.hasUnit, let ug = food.unitG {
                let count = g / ug
                if abs((count * 2).rounded() / 2 - count) < 0.01 { q = count } else { unit = false; q = g }
            } else {
                unit = false
                q = g
            }
        }
        _useUnit = State(initialValue: unit)
        _qty = State(initialValue: q)
        switch mode {
        case .log(let m, _): _meal = State(initialValue: m)
        case .edit(let e): _meal = State(initialValue: e.meal)
        case .pick: _meal = State(initialValue: .lunch)
        }
    }

    private var grams: Double { useUnit && food.hasUnit ? qty * (food.unitG ?? 100) : qty }
    private var step: Double { useUnit && food.hasUnit ? 0.5 : 10 }
    private var presets: [Double] {
        if useUnit && food.hasUnit { return [0.5, 1, 1.5, 2, 3] }
        return food.isLiquid ? [100, 200, 250, 330, 500] : [50, 100, 150, 200, 300]
    }

    /// "مشروبات · لكل 100 مل: 42 سعرة"
    private var perHundred: String {
        let cat = FoodDB.shared.categoryName(food.cat)
        return "\(cat) · لكل 100 \(food.amountUnit): \(Fmt.n(food.kcal)) سعرة"
    }

    /// Under the number: "كوب · 250 مل" when counting units, else "غرام" or "مل".
    private var amountCaption: String {
        guard useUnit && food.hasUnit else { return food.amountUnitWord }
        let u = food.unit ?? ""
        return "\(u) · \(Fmt.n(grams)) \(food.amountUnit)"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(food.name).font(.title3.bold())
                        if let b = food.brand, !b.isEmpty { Text(b).font(.subheadline).foregroundStyle(.secondary) }
                        Text(perHundred)
                            .font(.caption).foregroundStyle(.secondary)
                        if food.isEstimate {
                            InfoPill(icon: "info.circle", text: "قيم تقديرية، ليست من ملصق المنتج")
                                .padding(.top, 2)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("الكمية") {
                    if food.hasUnit {
                        Picker("الوحدة", selection: $useUnit) {
                            Text(food.unit ?? "").tag(true)
                            Text(food.amountUnitWord).tag(false)
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: useUnit) { unit in
                            let ug = food.unitG ?? 100
                            qty = unit ? max(0.5, (qty / ug * 2).rounded() / 2) : (qty * ug).rounded()
                        }
                    }
                    HStack(spacing: 12) {
                        Button { qty = max(step, qty - step) } label: {
                            Image(systemName: "minus").frame(width: 44, height: 44)
                        }
                        .buttonStyle(SoftButton())
                        VStack(spacing: 2) {
                            NumberField(placeholder: "0", value: $qty)
                                .font(.system(size: 30, weight: .bold, design: .rounded))
                                .multilineTextAlignment(.center)
                            Text(amountCaption)
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        Button { qty += step } label: {
                            Image(systemName: "plus").frame(width: 44, height: 44)
                        }
                        .buttonStyle(SoftButton())
                    }
                    .buttonStyle(.borderless)
                    HStack(spacing: 8) {
                        ForEach(presets, id: \.self) { v in
                            Button { qty = v } label: {
                                Text(Fmt.n(v, digits: 1))
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity, minHeight: 36)
                                    .background(qty == v ? Theme.primary : Theme.field, in: Capsule())
                                    .foregroundStyle(qty == v ? Color.white : Color.primary)
                            }
                            .buttonStyle(.borderless)
                        }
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
                    Button(action: confirm) {
                        Text(confirmTitle)
                    }
                    .buttonStyle(FilledButton())
                    .disabled(grams <= 0)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)

                    if let e = mode.entry {
                        Button(role: .destructive) {
                            store.delete(e.id)
                            dismiss()
                        } label: {
                            Label("حذف من السجل", systemImage: "trash")
                                .frame(maxWidth: .infinity)
                        }
                    }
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
        .presentationDetents([.large])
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

extension PickMode {
    var isPick: Bool { if case .pick = self { return true } else { return false } }
    var entry: LogEntry? { if case .edit(let e) = self { return e } else { return nil } }
}

struct MacroSummary: View {
    let m: Macros
    var body: some View {
        HStack(spacing: 0) {
            cell(Fmt.n(m.kcal), "سعرة", Theme.primary)
            Divider()
            cell(Fmt.n(m.p, digits: 1), "بروتين غ", Theme.protein)
            Divider()
            cell(Fmt.n(m.c, digits: 1), "نشويات غ", Theme.carbs)
            Divider()
            cell(Fmt.n(m.f, digits: 1), "دهون غ", Theme.fat)
        }
        .frame(minHeight: 56)
    }

    private func cell(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.bold()).foregroundStyle(color).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - A food of her own

struct CustomFoodView: View {
    var initialName = ""
    var barcode: String? = nil
    var onSave: (Food) -> Void

    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var perServing = false
    @State private var serving = 100.0
    @State private var unitName = "حصة"
    @State private var liquid = false
    @State private var kcal = 0.0
    @State private var p = 0.0
    @State private var c = 0.0
    @State private var f = 0.0
    @State private var choosingPhoto = false
    @State private var photoSource: UIImagePickerController.SourceType = .camera
    @State private var reading = false
    @State private var readNote: String?
    @State private var readFailed = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Menu {
                        Button { choosePhoto(.camera) } label: { Label("تصوير الملصق", systemImage: "camera") }
                        Button { choosePhoto(.photoLibrary) } label: { Label("اختيار صورة", systemImage: "photo") }
                    } label: {
                        HStack {
                            Label(reading ? "أقرأ الملصق…" : gw("اقرئي القيم من صورة الملصق", "اقرأ القيم من صورة الملصق"), systemImage: "text.viewfinder")
                            Spacer()
                            if reading { ProgressView() }
                        }
                    }
                    .disabled(reading)
                    if let readNote {
                        Text(readNote)
                            .font(.footnote)
                            .foregroundStyle(readFailed ? Color.red : Color.secondary)
                    }
                } footer: {
                    Text(gw("صوّري جدول القيم الغذائية، وسيملأ المساعد القيم لكل 100 غ أو 100 مل. راجعيها قبل الحفظ.", "صوّر جدول القيم الغذائية، وسيملأ المساعد القيم لكل 100 غ أو 100 مل. راجعها قبل الحفظ."))
                }
                Section("الاسم") {
                    TextField("مثال: سلطة الجرجير من المطعم", text: $name)
                    Toggle("مشروب (بالمل)", isOn: $liquid)
                        .tint(Theme.primary)
                }
                Section {
                    Picker("القيم مكتوبة", selection: $perServing) {
                        Text(liquid ? "لكل 100 مل" : "لكل 100 غ").tag(false)
                        Text("لكل حصة").tag(true)
                    }
                    .pickerStyle(.segmented)
                    if perServing {
                        LabeledRow(title: "اسم الحصة") { TextField("حصة، حبة، كوب…", text: $unitName).multilineTextAlignment(.trailing) }
                        LabeledRow(title: liquid ? "حجم الحصة (مل)" : "وزن الحصة (غ)") {
                            NumberField(placeholder: "100", value: $serving).multilineTextAlignment(.trailing)
                        }
                    }
                    LabeledRow(title: "السعرات") { NumberField(placeholder: "0", value: $kcal).multilineTextAlignment(.trailing) }
                    LabeledRow(title: "بروتين (غ)") { NumberField(placeholder: "0", value: $p).multilineTextAlignment(.trailing) }
                    LabeledRow(title: "نشويات (غ)") { NumberField(placeholder: "0", value: $c).multilineTextAlignment(.trailing) }
                    LabeledRow(title: "دهون (غ)") { NumberField(placeholder: "0", value: $f).multilineTextAlignment(.trailing) }
                } header: {
                    Text("القيم الغذائية")
                } footer: {
                    Text(gw("تجدينها في جدول القيم الغذائية على الملصق. تُحفظ الأكلة في «أكلاتي» ويمكنكِ استخدامها في كل مرة.", "تجدها في جدول القيم الغذائية على الملصق. تُحفظ الأكلة في «أكلاتي» ويمكنك استخدامها في كل مرة."))
                }
            }
            .navigationTitle("أكلة جديدة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ", action: save)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || kcal < 0 || (perServing && serving <= 0))
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("تم") { hideKeyboard() }
                }
            }
            .onAppear { if name.isEmpty { name = initialName } }
            .sheet(isPresented: $choosingPhoto) {
                AssistantCameraPicker(source: photoSource) { image in
                    choosingPhoto = false
                    if let image { readLabel(image) }
                }
                .ignoresSafeArea()
            }
        }
    }

    private func choosePhoto(_ source: UIImagePickerController.SourceType) {
        guard LabelReader.hasKey else {
            readFailed = true
            readNote = gw("قراءة الملصق تحتاج إلى مفتاح Gemini: افتحي المساعد ✨ ثم رمز الترس وأضيفي المفتاح، أو اكتبي القيم بنفسكِ.", "قراءة الملصق تحتاج إلى مفتاح Gemini: افتح المساعد ✨ ثم رمز الترس وأضف المفتاح، أو اكتب القيم بنفسك.")
            return
        }
        photoSource = source
        choosingPhoto = true
    }

    private func readLabel(_ image: UIImage) {
        reading = true
        readNote = nil
        readFailed = false
        Task {
            do {
                let v = try await LabelReader.read(image)
                await MainActor.run {
                    if name.trimmingCharacters(in: .whitespaces).isEmpty, !v.name.isEmpty { name = v.name }
                    liquid = v.liquid
                    perServing = false
                    kcal = v.kcal
                    p = v.p
                    c = v.c
                    f = v.f
                    reading = false
                    readFailed = false
                    readNote = "ملأتُ القيم من الملصق (لكل 100 " + (v.liquid ? "مل" : "غ") + gw("). راجعيها واضغطي حفظ.", "). راجعها واضغط حفظ.")
                }
            } catch {
                await MainActor.run {
                    reading = false
                    readFailed = true
                    readNote = LabelReader.message(for: error)
                }
            }
        }
    }

    private func save() {
        let k = perServing ? 100 / max(serving, 1) : 1
        let id = barcode.map { "off-" + $0 } ?? "custom-" + UUID().uuidString
        let food = Food(id: id, name: name.trimmingCharacters(in: .whitespaces), en: "", cat: "custom",
                        kcal: kcal * k, p: p * k, c: c * k, f: f * k,
                        unit: perServing ? unitName : nil, unitG: perServing ? serving : nil,
                        liquid: liquid ? true : nil)
        store.d.customFoods.removeAll { $0.id == id }
        store.d.customFoods.insert(food, at: 0)
        onSave(food)
        dismiss()
    }
}

struct LabeledRow<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        HStack {
            Text(title)
            Spacer()
            content.frame(maxWidth: 160)
        }
    }
}

// MARK: - Packaged products online

struct OnlineSearchView: View {
    let query: String
    var onPick: (Food) -> Void

    @State private var results: [Food] = []
    @State private var loading = true
    @State private var failed = false

    var body: some View {
        List {
            if loading {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("نبحث في المنتجات…").foregroundStyle(.secondary)
                }
            } else if failed {
                Text(gw("تعذّر الوصول إلى القاعدة. تأكدي من اتصال الإنترنت وحاولي مرة أخرى.", "تعذّر الوصول إلى القاعدة. تأكد من اتصال الإنترنت وحاول مرة أخرى.")).foregroundStyle(.secondary)
                Button("إعادة المحاولة") { Task { await load() } }
            } else if results.isEmpty {
                Text(gw("لا توجد منتجات بهذا الاسم. جرّبي الاسم بالإنجليزية أو اسم العلامة التجارية، أو امسحي الباركود.", "لا توجد منتجات بهذا الاسم. جرّب الاسم بالإنجليزية أو اسم العلامة التجارية، أو امسح الباركود."))
                    .foregroundStyle(.secondary)
            } else {
                Section {
                    ForEach(results) { f in
                        Button { onPick(f) } label: { FoodRow(food: f) }.buttonStyle(.plain)
                    }
                } footer: {
                    Text("المصدر: Open Food Facts. القيم من ملصقات المنتجات.")
                }
            }
        }
        .navigationTitle("«" + query + "»")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        loading = true
        failed = false
        do {
            let r = try await OFF.search(query)
            results = r
        } catch {
            failed = true
        }
        loading = false
    }
}
