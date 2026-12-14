import SwiftUI

enum RootTab: Hashable {
    case today, food, plan, workouts, profile
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @State private var tab: RootTab = Screens.initialTab
    @ObservedObject private var sub = Subscription.shared
    @Environment(\.scenePhase) private var phase
    private let clock = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    var body: some View {
        content
            .onAppear { sub.start(demo: store.demo, hasProfile: store.d.profile != nil) }
            .onChange(of: store.d.profile == nil) { none in sub.start(demo: store.demo, hasProfile: !none) }
            .onChange(of: phase) { p in if p == .active { sub.refresh() } }
            .onReceive(clock) { _ in sub.refresh() }
    }

    @ViewBuilder
    private var content: some View {
        if store.d.profile == nil {
            OnboardingView()
        } else if sub.ended {
            SubscriptionEndedView()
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
