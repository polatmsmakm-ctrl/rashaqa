import SwiftUI

/// «وصفات»: simple high-protein recipes, to add to the log or to the meal plan.
struct RecipesView: View {
    let day: String

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(FoodExtras.shared.recipes) { r in
                        NavigationLink {
                            RecipeDetailView(recipe: r, day: day)
                        } label: {
                            RecipeRow(recipe: r)
                        }
                    }
                } footer: {
                    Text("القيم لكل حصة، محسوبة من أوزان المكونات (USDA). الأوزان للمكونات كما تُشترى إلا ما كُتب أنه مطبوخ.")
                }
            }
            .navigationTitle("وصفات غنية بالبروتين")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } }
            }
        }
    }
}

private struct RecipeRow: View {
    let recipe: Recipe

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "fork.knife")
                .foregroundStyle(Theme.primary)
                .frame(width: 34, height: 34)
                .background(Theme.soft, in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(recipe.food.name).font(.body.weight(.medium)).lineLimit(2)
                Text(Fmt.int(recipe.minutes) + " دقيقة · " + Fmt.int(recipe.servings) + " حصص · "
                     + recipe.tags.joined(separator: "، "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 0) {
                Text(Fmt.n(recipe.per.p) + " غ").font(.body.weight(.semibold)).foregroundStyle(Theme.protein)
                    .monospacedDigit()
                Text(Fmt.n(recipe.per.kcal) + " سعرة").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

struct RecipeDetailView: View {
    let recipe: Recipe
    let day: String

    @EnvironmentObject var store: Store
    @State private var logging: ExtraFood?
    @State private var planning = false

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(recipe.food.name).font(.title3.bold())
                    Text(Fmt.int(recipe.minutes) + " دقيقة · " + Fmt.int(recipe.servings) + " حصص · الحصة "
                         + Fmt.n(recipe.servingGrams) + " غ تقريبًا")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                MacroSummary(m: Macros(kcal: recipe.per.kcal, p: recipe.per.p, c: recipe.per.c, f: recipe.per.f))
            } footer: {
                Text("القيم لحصة واحدة.")
            }
            Section("المكونات (للوصفة كاملة)") {
                ForEach(Array(recipe.ingredients.enumerated()), id: \.offset) { _, ing in
                    HStack {
                        Text(ing.n).font(.subheadline)
                        Spacer()
                        Text(Fmt.n(ing.g) + " غ").font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
            }
            Section("الطريقة") {
                ForEach(Array(recipe.steps.enumerated()), id: \.offset) { i, step in
                    HStack(alignment: .top, spacing: 10) {
                        Text(Fmt.int(i + 1))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 22, height: 22)
                            .background(Theme.primary, in: Circle())
                        Text(step).font(.subheadline)
                    }
                    .padding(.vertical, 2)
                }
            }
            Section {
                Button {
                    logging = FoodExtras.shared.byId[recipe.id]
                } label: {
                    Label(gw("أضيفي إلى السجل", "أضف إلى السجل"), systemImage: "plus.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SoftButton())
                Button { planning = true } label: {
                    Label(gw("أضيفي إلى الجدول", "أضف إلى الجدول"), systemImage: "calendar.badge.plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SoftButton(color: Theme.fat))
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
        }
        .navigationTitle("الوصفة")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $logging) { x in
            ExtraFoodSheet(extra: x, mode: .log(meal: store.currentMeal(), day: day))
        }
        .sheet(isPresented: $planning) {
            AddToPlanSheet(food: recipe.food, grams: recipe.servingGrams)
        }
    }
}

/// Adds a food to one meal of the weekly plan.
struct AddToPlanSheet: View {
    let food: Food
    let grams: Double

    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var dayIndex = Fmt.weekday(Date()) - 1
    @State private var mealId = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("اليوم") {
                    Picker("اليوم", selection: $dayIndex) {
                        ForEach(0..<7, id: \.self) { i in Text(Fmt.weekdays[i]).tag(i) }
                    }
                }
                Section("الوجبة") {
                    ForEach(meals) { m in
                        Button { mealId = m.id } label: {
                            HStack {
                                Text(store.planMealTitle(m)).foregroundStyle(Color.primary)
                                Spacer()
                                if m.id == chosenId { Image(systemName: "checkmark").foregroundStyle(Theme.primary) }
                            }
                        }
                    }
                }
                Section {
                    Text(food.name + " · " + Fmt.n(grams) + " غ · " + Fmt.n(food.macros(grams: grams).kcal) + " سعرة")
                        .font(.subheadline)
                    Button(action: add) { Text(gw("أضيفيها إلى الجدول", "أضفها إلى الجدول")) }
                        .buttonStyle(FilledButton())
                        .disabled(chosenId.isEmpty)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }
            .navigationTitle(gw("أضيفي إلى الجدول", "أضف إلى الجدول"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
            }
        }
    }

    private var meals: [PlanMeal] {
        store.d.plan.indices.contains(dayIndex) ? store.d.plan[dayIndex].meals : []
    }

    /// Her choice, or the first meal of the day.
    private var chosenId: String {
        if meals.contains(where: { $0.id == mealId }) { return mealId }
        return meals.first?.id ?? ""
    }

    private func add() {
        let id = chosenId
        guard !id.isEmpty else { return }
        store.remember(food)   // so the plan finds it by id
        store.updatePlanMeal(day: dayIndex, mealId: id) { $0.items.append(PlanItem(food: food.id, grams: grams)) }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}
