import SwiftUI

struct FoodLogView: View {
    @EnvironmentObject var store: Store
    @State private var date = Date()
    @State private var adding: AddRequest?
    @State private var editing: LogEntry?
    @State private var tool: FoodTool?
    @State private var saving: Meal?

    private var day: String { Fmt.dayKey(date) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    DayStepper(date: $date)
                    DaySummary(day: day)
                }
                FoodToolsSection(day: day) { tool = $0 }
                ForEach(store.mealOrder) { meal in
                    MealSection(meal: meal, day: day,
                                add: { adding = AddRequest(meal: meal, scan: false) },
                                edit: { editing = $0 },
                                save: { saving = meal })
                }
                Section {
                    Text("القيم تقريبية لكل 100 غرام من الطعام المطبوخ، وللمشروبات لكل 100 مل. قيم المنتجات المعلبة من ملصقاتها في قاعدة Open Food Facts، وما كُتب عليه «قيم تقديرية» لا يتوفر لدينا ملصقه، فقيمه تقريبية.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("حاسبة السعرات")
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button { adding = AddRequest(meal: store.currentMeal(), scan: true) } label: {
                        Image(systemName: "barcode.viewfinder")
                    }
                    Button { adding = AddRequest(meal: store.currentMeal(), scan: false) } label: {
                        Image(systemName: "plus.circle.fill")
                    }
                }
            }
            .sheet(item: $adding) { r in
                FoodSearchView(mode: .log(meal: r.meal, day: day), startScanning: r.scan, initialQuery: r.query)
            }
            .sheet(item: $editing) { e in
                AmountSheet(food: store.food(for: e), mode: .edit(e), initialGrams: e.grams)
            }
            .sheet(item: $tool) { t in FoodToolSheet(tool: t, day: day) }
            .sheet(item: $saving) { m in SaveMealSheet(meal: m, day: day) }
            .foodNudges()
            .onAppear {
                if let t = FoodTool.fromScreens() { tool = t }
                if Screens.take("search") { adding = AddRequest(meal: .lunch, scan: false) }
                if Screens.take("market") { adding = AddRequest(meal: .breakfast, scan: false, query: "حليب المراعي") }
                if Screens.take("kdd") { adding = AddRequest(meal: .breakfast, scan: false, query: "كي دي دي") }
            }
        }
    }
}

struct AddRequest: Identifiable {
    let id = UUID()
    let meal: Meal
    let scan: Bool
    var query = ""
}

private struct MealSection: View {
    @EnvironmentObject var store: Store
    let meal: Meal
    let day: String
    var add: () -> Void
    var edit: (LogEntry) -> Void
    var save: () -> Void = {}

    var body: some View {
        let items = store.entries(day).filter { $0.meal == meal }
        let kcal = items.reduce(0) { $0 + $1.kcal }
        Section {
            ForEach(items) { e in
                Button { edit(e) } label: { EntryRow(entry: e) }
                    .buttonStyle(.plain)
                    .swipeActions {
                        Button(role: .destructive) { store.delete(e.id) } label: {
                            Label("حذف", systemImage: "trash")
                        }
                    }
            }
            Button(action: add) {
                Label("إضافة إلى " + store.mealTitle(meal), systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.semibold))
            }
            if items.count >= 2 {
                SaveMealButton(action: save)
            }
        } header: {
            HStack {
                Label(store.mealTitle(meal), systemImage: store.ramadanActive ? meal.ramadanIcon : meal.icon)
                Spacer()
                Text(Fmt.n(kcal) + " سعرة").monospacedDigit()
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Color.primary)
            .textCase(nil)
        }
    }
}

struct EntryRow: View {
    @EnvironmentObject var store: Store
    let entry: LogEntry
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.name).font(.body.weight(.medium)).lineLimit(2)
                Text(store.entryAmount(entry) + " · بروتين " + Fmt.n(entry.p) + " غ")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 0) {
                Text(Fmt.n(entry.kcal)).font(.body.weight(.semibold)).monospacedDigit()
                Text("سعرة").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }
}

private struct DayStepper: View {
    @Binding var date: Date

    var body: some View {
        let isToday = Fmt.dayKey(date) == Fmt.dayKey(Date())
        let isYesterday = Fmt.dayKey(date) == Fmt.dayKey(Fmt.addDays(Date(), -1))
        HStack {
            Button { date = Fmt.addDays(date, -1) } label: {
                Image(systemName: "chevron.backward").frame(width: 44, height: 36)
            }
            Spacer()
            VStack(spacing: 2) {
                Text(isToday ? "اليوم" : (isYesterday ? "أمس" : Fmt.weekdays[Fmt.weekday(date) - 1]))
                    .font(.headline)
                Text(Fmt.shortDate(date)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button { date = Fmt.addDays(date, 1) } label: {
                Image(systemName: "chevron.forward").frame(width: 44, height: 36)
            }
            .disabled(isToday)
        }
        .buttonStyle(.borderless)
    }
}

private struct DaySummary: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var counter = StepCounter.shared
    @AppStorage(WalkBonus.key) private var addWalk = true
    let day: String

    var body: some View {
        let t = store.targets
        let m = store.totals(day)
        let walk: Double = addWalk && day == Fmt.dayKey(Date()) ? WalkBonus.today(counter, person: WalkBody(store)) : 0
        let target = (t?.kcal ?? 2000) + walk
        let left = target - m.kcal
        VStack(spacing: 14) {
            HStack(spacing: 16) {
                ZStack {
                    Ring(progress: m.kcal / max(target, 1), color: left >= 0 ? Theme.primary : Theme.carbs, width: 10)
                    VStack(spacing: 0) {
                        Text(Fmt.n(m.kcal)).font(.title3.bold()).monospacedDigit()
                        Text("سعرة").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 92, height: 92)
                VStack(alignment: .leading, spacing: 6) {
                    Text(goalText(target, walk: walk))
                        .font(.subheadline.weight(.semibold))
                    Text(left >= 0 ? gw("تبقّى لكِ ", "تبقّى لك ") + Fmt.n(left) + " سعرة" : gw("زدتِ ", "زدت ") + Fmt.n(-left) + gw(" سعرة عن هدفكِ", " سعرة عن هدفك"))
                        .font(.subheadline)
                        .foregroundStyle(left >= 0 ? Theme.good : Theme.carbs)
                }
                Spacer(minLength: 0)
            }
            MacroRow(title: "بروتين", value: m.p, target: t?.protein ?? 100, color: Theme.protein)
            MacroRow(title: "نشويات", value: m.c, target: t?.carbs ?? 200, color: Theme.carbs)
            MacroRow(title: "دهون", value: m.f, target: t?.fat ?? 60, color: Theme.fat)
        }
        .padding(.vertical, 6)
    }

    private func goalText(_ target: Double, walk: Double) -> String {
        let base: String = "الهدف " + Fmt.n(target) + " سعرة"
        guard walk > 0 else { return base }
        return base + " (+" + Fmt.n(walk) + " مشي)"
    }
}
