import SwiftUI

enum RootTab: Hashable {
    case today, food, plan, workouts, profile
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @State private var tab: RootTab = Screens.initialTab

    var body: some View {
        if store.d.profile == nil {
            OnboardingView()
        } else {
            TabView(selection: $tab) {
                TodayView(tab: $tab)
                    .tabItem { Label("اليوم", systemImage: "house.fill") }
                    .tag(RootTab.today)
                FoodLogView()
                    .tabItem { Label("السعرات", systemImage: "flame.fill") }
                    .tag(RootTab.food)
                MealPlanView()
                    .tabItem { Label("الوجبات", systemImage: "fork.knife") }
                    .tag(RootTab.plan)
                WorkoutsView()
                    .tabItem { Label("التمارين", systemImage: "dumbbell.fill") }
                    .tag(RootTab.workouts)
                ProfileView()
                    .tabItem { Label("حسابي", systemImage: "person.crop.circle.fill") }
                    .tag(RootTab.profile)
            }
            .overlay(alignment: .bottomTrailing) { AssistantLauncher(tab: tab) }
            .modifier(MotivationRoot())
            .modifier(QuickActionRouter(store: store, tab: $tab))
        }
    }
}
