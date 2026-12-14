import SwiftUI

struct MealPlanView: View {
    @EnvironmentObject var store: Store
    @State private var dayIndex = Fmt.weekday(Date()) - 1
    @State private var editing: PlanTarget?
    @State private var confirmReset = false
    @State private var switchTo: String?
    @State private var shopping = false

    private var todayIndex: Int { Fmt.weekday(Date()) - 1 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    DayPicker(selected: $dayIndex, today: todayIndex)
                    RamadanPlanBanner()
                    if store.d.plan.indices.contains(dayIndex) {
                        let day = store.d.plan[dayIndex]
                        PlanTotals(day: day)
                        ForEach(day.meals) { meal in
                            PlanMealCard(meal: meal, canLog: dayIndex == todayIndex) {
                                editing = PlanTarget(day: dayIndex, meal: meal.id)
                            }
                        }
                    }
                    PlanTips(gain: store.plansForGain)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 84)   // room under the last card for the floating assistant button
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("الجدول الغذائي")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { shopping = true } label: { Image(systemName: "cart") }
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        if let t = store.targets {
                            Button {
                                store.scalePlan(to: t.kcal)
                            } label: {
                                Label("ضبط الكميات على هدفي (" + Fmt.n(t.kcal) + " سعرة)", systemImage: "scalemass")
                            }
                        }
                        Section("نوع الجدول") {
                            Button { if !store.plansForGain { switchTo = "gain" } } label: {
                                Label("زيادة الوزن والعضل", systemImage: store.plansForGain ? "checkmark" : "arrow.up.circle")
                            }
                            Button { if store.plansForGain { switchTo = "lose" } } label: {
                                Label("إنقاص الوزن", systemImage: store.plansForGain ? "arrow.down.circle" : "checkmark")
                            }
                        }
                        Button(role: .destructive) { confirmReset = true } label: {
                            Label("استرجاع الجدول الأصلي", systemImage: "arrow.counterclockwise")
                        }
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                }
            }
            .sheet(item: $editing) { t in PlanMealEditor(target: t) }
            .sheet(isPresented: $shopping) { ShoppingListView() }
            .onAppear { if Screens.take("shopping") { shopping = true } }
            .confirmationDialog(switchTo == "gain" ? "التبديل إلى جدول زيادة الوزن والعضل؟" : "التبديل إلى جدول إنقاص الوزن؟",
                                isPresented: Binding(get: { switchTo != nil }, set: { if !$0 { switchTo = nil } }),
                                titleVisibility: .visible) {
                Button("تبديل") {
                    if let k = switchTo { store.usePlan(k) }
                    switchTo = nil
                }
            } message: {
                Text(gw("سيُوضع جدول الأسبوع الجديد بكميات تناسب هدفكِ، وستُحذف تعديلاتكِ على الجدول الحالي.", "سيُوضع جدول الأسبوع الجديد بكميات تناسب هدفك، وستُحذف تعديلاتك على الجدول الحالي."))
            }
            .confirmationDialog("استرجاع الجدول الأصلي؟", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("استرجاع", role: .destructive) { store.resetPlan() }
            } message: {
                Text(gw("ستُحذف تعديلاتكِ على الوجبات وتعود الأصناف الأصلية بكميات تناسب هدفكِ.", "ستُحذف تعديلاتك على الوجبات وتعود الأصناف الأصلية بكميات تناسب هدفك."))
            }
        }
    }
}

struct PlanTarget: Identifiable, Hashable {
    let day: Int
    let meal: String
    var id: String { "\(day)-\(meal)" }
}

private struct DayPicker: View {
    @Binding var selected: Int
    let today: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { i in
                Button { selected = i } label: {
                    VStack(spacing: 4) {
                        Text(Fmt.weekdaysShort[i])
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Circle()
                            .fill(i == today ? (selected == i ? Color.white : Theme.primary) : Color.clear)
                            .frame(width: 5, height: 5)
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(selected == i ? Color.white : Color.primary)
                    .background(selected == i ? Theme.primary : Theme.card,
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct PlanTotals: View {
    @EnvironmentObject var store: Store
    let day: PlanDay

    var body: some View {
        let m = store.planMacros(day)
        let t = store.targets
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(Fmt.weekdays[day.day]).font(.title2.bold())
                Spacer()
                Text(Fmt.n(m.kcal)).font(.title2.bold()).monospacedDigit()
                Text("سعرة").font(.subheadline).foregroundStyle(.secondary)
            }
            if let t {
                let diff = m.kcal - t.kcal
                Text(status(diff, t.kcal))
                    .font(.subheadline)
                    .foregroundStyle(abs(diff) < 60 ? Theme.good : Theme.carbs)
                MacroRow(title: "بروتين", value: m.p, target: t.protein, color: Theme.protein)
                MacroRow(title: "نشويات", value: m.c, target: t.carbs, color: Theme.carbs)
                MacroRow(title: "دهون", value: m.f, target: t.fat, color: Theme.fat)
            }
        }
        .card()
    }

    private func status(_ diff: Double, _ target: Double) -> String {
        if abs(diff) < 60 { return "مطابق لهدفك اليومي (" + Fmt.n(target) + " سعرة)" }
        let side = diff > 0 ? "أعلى من هدفك بـ " : "أقل من هدفك بـ "
        return side + Fmt.n(abs(diff)) + " سعرة"
    }
}

private struct PlanMealCard: View {
    @EnvironmentObject var store: Store
    let meal: PlanMeal
    let canLog: Bool
    var edit: () -> Void

    var body: some View {
        let m = store.planMacros(meal)
        VStack(alignment: .leading, spacing: 12) {
            header(m)
            VStack(spacing: 8) {
                ForEach(meal.items) { it in PlanItemRow(item: it) }
            }
            Text(macroLine(m))
                .font(.caption)
                .foregroundStyle(.secondary)
            PlanMealActions(meal: meal, canLog: canLog, edit: edit)
        }
        .card()
    }

    private func header(_ m: Macros) -> some View {
        HStack(spacing: 8) {
            Image(systemName: meal.kind.icon)
                .foregroundStyle(Theme.primary)
                .frame(width: 30, height: 30)
                .background(Theme.soft, in: Circle())
            Text(store.planMealTitle(meal)).font(.headline)
            Spacer()
            Text(Fmt.n(m.kcal) + " سعرة").font(.subheadline.weight(.semibold)).monospacedDigit()
        }
    }

    private func macroLine(_ m: Macros) -> String {
        let parts: [String] = [
            "بروتين " + Fmt.n(m.p) + " غ",
            "نشويات " + Fmt.n(m.c) + " غ",
            "دهون " + Fmt.n(m.f) + " غ",
        ]
        return parts.joined(separator: " · ")
    }
}

private struct PlanMealActions: View {
    @EnvironmentObject var store: Store
    let meal: PlanMeal
    let canLog: Bool
    var edit: () -> Void

    var body: some View {
        let today = Fmt.dayKey(Date())
        let logged = store.isLogged(meal, day: today)
        HStack(spacing: 10) {
            if canLog {
                Button {
                    toggle(logged: logged, day: today)
                } label: {
                    Label(logged ? "مسجّلة في يومك" : gw("أكلتها، سجّليها", "أكلتها، سجّلها"),
                          systemImage: logged ? "checkmark.circle.fill" : "plus.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SoftButton(color: logged ? Theme.good : Theme.primary))
            }
            Button(action: edit) {
                if canLog {
                    Label("تعديل", systemImage: "pencil")
                } else {
                    Label("تعديل", systemImage: "pencil").frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(SoftButton(color: Color.secondary))
        }
    }

    private func toggle(logged: Bool, day: String) {
        if logged {
            store.unlogPlanMeal(meal, day: day)
        } else {
            store.logPlanMeal(meal, day: day)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }
}

struct PlanItemRow: View {
    @EnvironmentObject var store: Store
    let item: PlanItem

    var body: some View {
        if let f = store.food(item.food) {
            HStack(spacing: 8) {
                Circle().fill(Theme.primary.opacity(0.35)).frame(width: 6, height: 6)
                Text(f.name).font(.subheadline)
                Spacer(minLength: 6)
                Text(Store.amountLabel(f, item.grams))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(Fmt.n(f.macros(grams: item.grams).kcal))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .frame(minWidth: 34, alignment: .trailing)
            }
        } else {
            Text("صنف محذوف").font(.subheadline).foregroundStyle(.secondary)
        }
    }
}

private struct PlanTips: View {
    let gain: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("نصائح الجدول", systemImage: "lightbulb.fill")
                .font(.headline)
                .foregroundStyle(Theme.carbs)
            if gain {
                tip(gw("لا تفوّتي أي وجبة: الزيادة تأتي من مجموع اليوم كله، لا من وجبة كبيرة.", "لا تفوّت أي وجبة: الزيادة تأتي من مجموع اليوم كله، لا من وجبة كبيرة."))
                tip(gw("اجعلي وجبة العصر الخفيفة قبل التمرين بساعة أو بعده، ففيها نشويات وبروتين.", "اجعل وجبة العصر الخفيفة قبل التمرين بساعة أو بعده، ففيها نشويات وبروتين."))
                tip(gw("زِني نفسكِ كل أسبوع. إذا لم يزد وزنكِ بعد أسبوعين، فزيدي الأرز أو الخبز قليلًا.", "زن نفسك كل أسبوع. إذا لم يزد وزنك بعد أسبوعين، فزد الأرز أو الخبز قليلًا."))
                tip(gw("يمكنكِ استبدال أي صنف بصنف من النوع نفسه: دجاج بسمك، أرز ببرغل، تفاح ببرتقال.", "يمكنك استبدال أي صنف بصنف من النوع نفسه: دجاج بسمك، أرز ببرغل، تفاح ببرتقال."))
                tip(gw("الكميات للطعام المطبوخ. استخدمي ميزان مطبخ في أول أسبوعين حتى تعتادي على الحصص.", "الكميات للطعام المطبوخ. استخدم ميزان مطبخ في أول أسبوعين حتى تعتاد على الحصص."))
            } else {
                tip(gw("الخضار الورقية والخيار والطماطم مفتوحة، فكلي منها كما تشائين.", "الخضار الورقية والخيار والطماطم مفتوحة، فكل منها كما تشاء."))
                tip(gw("يمكنكِ استبدال أي صنف بصنف من النوع نفسه: دجاج بسمك، أرز ببرغل، تفاح ببرتقال.", "يمكنك استبدال أي صنف بصنف من النوع نفسه: دجاج بسمك، أرز ببرغل، تفاح ببرتقال."))
                tip(gw("الكميات للطعام المطبوخ. استخدمي ميزان مطبخ في أول أسبوعين حتى تعتادي على الحصص.", "الكميات للطعام المطبوخ. استخدم ميزان مطبخ في أول أسبوعين حتى تعتاد على الحصص."))
                tip("كوب ماء قبل كل وجبة يساعد على الشبع.")
            }
        }
        .card()
    }

    private func tip(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(Theme.good).padding(.top, 3)
            Text(text).font(.subheadline)
        }
    }
}

// MARK: - Editing one meal

private struct PlanMealEditor: View {
    let target: PlanTarget
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var adding = false
    @State private var editingItem: PlanItem?

    private var meal: PlanMeal? {
        guard store.d.plan.indices.contains(target.day) else { return nil }
        return store.d.plan[target.day].meals.first { $0.id == target.meal }
    }

    var body: some View {
        NavigationStack {
            List {
                if let meal {
                    Section {
                        ForEach(meal.items) { it in
                            Button { editingItem = it } label: { PlanItemRow(item: it) }
                                .buttonStyle(.plain)
                        }
                        .onDelete { offsets in
                            store.updatePlanMeal(day: target.day, mealId: target.meal) { $0.items.remove(atOffsets: offsets) }
                        }
                        .onMove { from, to in
                            store.updatePlanMeal(day: target.day, mealId: target.meal) { $0.items.move(fromOffsets: from, toOffset: to) }
                        }
                    } footer: {
                        Text(gw("اضغطي على الصنف لتغيير الكمية، واسحبيه لليسار للحذف.", "اضغط على الصنف لتغيير الكمية، واسحبه لليسار للحذف."))
                    }
                    Section {
                        Button { adding = true } label: {
                            Label("إضافة صنف", systemImage: "plus.circle.fill")
                        }
                    }
                    Section {
                        MacroSummary(m: store.planMacros(meal))
                    }
                }
            }
            .navigationTitle(meal.map { Fmt.weekdays[target.day] + " · " + store.planMealTitle($0) } ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } }
                ToolbarItem(placement: .cancellationAction) { EditButton() }
            }
            .sheet(isPresented: $adding) {
                FoodSearchView(mode: .pick({ food, grams in
                    store.remember(food)
                    store.updatePlanMeal(day: target.day, mealId: target.meal) {
                        $0.items.append(PlanItem(food: food.id, grams: grams))
                    }
                }))
            }
            .sheet(item: $editingItem) { it in
                if let f = store.food(it.food) {
                    AmountSheet(food: f, mode: .pick({ _, grams in
                        store.updatePlanMeal(day: target.day, mealId: target.meal) { m in
                            if let i = m.items.firstIndex(where: { $0.id == it.id }) { m.items[i].grams = grams }
                        }
                    }), initialGrams: it.grams)
                }
            }
        }
    }
}
