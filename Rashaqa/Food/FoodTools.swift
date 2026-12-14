import SwiftUI

/// The screens the food log opens from its tools row.
enum FoodTool: String, Identifiable {
    case photo, saved, kuwaiti, restaurants, recipes, ramadan
    var id: String { rawValue }

    /// The tool a screenshot name opens (CI `-screen`), taken once.
    static func fromScreens() -> FoodTool? {
        if Screens.take("savedmeals") { return .saved }
        if Screens.take("mealphoto") { return .photo }
        if Screens.take("kuwaiti") { return .kuwaiti }
        if Screens.take("restaurants") { return .restaurants }
        if Screens.take("recipes") { return .recipes }
        return nil
    }
}

/// A row of tools at the top of the food log, and the saved meals under it.
struct FoodToolsSection: View {
    let day: String
    var open: (FoodTool) -> Void

    var body: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    tool(gw("صوّري وجبتكِ", "صوّر وجبتك"), "camera.fill", .photo)
                    tool("وجباتي المعتادة", "star.square.on.square", .saved)
                    tool("أكلات كويتية", "fork.knife", .kuwaiti)
                    tool("المطاعم", "takeoutbag.and.cup.and.straw.fill", .restaurants)
                    tool("وصفات", "book.fill", .recipes)
                    tool("رمضان", "moon.haze.fill", .ramadan)
                }
                .padding(.vertical, 2)
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
            SavedMealsStrip(day: day) { open(.saved) }
        }
    }

    private func tool(_ title: String, _ icon: String, _ t: FoodTool) -> some View {
        Button { open(t) } label: {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.title3)
                Text(title).font(.caption.weight(.semibold)).lineLimit(1)
            }
            .foregroundStyle(Theme.primary)
            .frame(width: 92, height: 64)
            .background(Theme.soft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// The sheet of one tool.
struct FoodToolSheet: View {
    let tool: FoodTool
    let day: String

    @EnvironmentObject var store: Store

    var body: some View {
        switch tool {
        case .photo: MealPhotoView(day: day, startMeal: store.currentMeal())
        case .saved: SavedMealsView(day: day)
        case .kuwaiti: KuwaitiDishesView(day: day, meal: store.currentMeal())
        case .restaurants: RestaurantsView(day: day, meal: store.currentMeal())
        case .recipes: RecipesView(day: day)
        case .ramadan: RamadanSettingsView(inSheet: true)
        }
    }
}

/// A small button under a meal of the log: saves its foods as a saved meal.
struct SaveMealButton: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("حفظها كوجبة معتادة", systemImage: "star.square.on.square")
                .font(.subheadline)
        }
    }
}
