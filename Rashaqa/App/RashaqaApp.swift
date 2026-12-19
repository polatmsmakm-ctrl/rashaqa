import SwiftUI

@main
struct RashaqaApp: App {
    @StateObject private var store = Store(demo: UserDefaults.standard.bool(forKey: "demo"))
    @Environment(\.scenePhase) private var phase
    /// Home-screen quick actions (Privacy/QuickActions.swift).
    @UIApplicationDelegateAdaptor(QuickActionsAppDelegate.self) private var quickActionsDelegate

    var body: some Scene {
        WindowGroup {
            RootView().foodNudges()
                .environmentObject(store)
                .environment(\.layoutDirection, .rightToLeft)
                .tint(Theme.primary)
                .onAppear { ProductDB.shared.preload { store.objectWillChange.send() } }
                .onAppear { CloudSync.shared.attach(store) }
                .onAppear {
                    WidgetPublisher.shared.attach(store)
                    WalkLiveActivityBridge.connect()
                    if !store.demo { WalkCoach.shared.person = WalkBody(store) }
                }
                .onAppear {
                    AppLock.shared.start(demo: store.demo)
                    QuickActions.install(demo: store.demo)
                }
                // rashaqa:// links (Widgets/DeepLinks.swift), else a coach share file opened with the app
                .onOpenURL { url in
                    if !DeepLinks.shared.open(url) { CoachStore.shared.open(url) }
                }
        }
        .onChange(of: phase) { p in
            if p != .active { store.saveNow() }
            AppLock.shared.phase(p)
            if p == .background { QuickActions.install(demo: store.demo) }
            if !store.demo && p != .inactive { WalkReminders.refreshSitting() }
        }
    }
}

/// Launch arguments used by the CI screenshots (`-demo YES -screen food`).
enum Screens {
    static let name = UserDefaults.standard.string(forKey: "screen") ?? ""
    static var shown = false

    static var initialTab: RootTab {
        switch name {
        case "food", "search", "market", "kdd", "savedmeals", "mealphoto", "kuwaiti", "restaurants", "recipes": return .food
        case "plan", "gain", "shopping": return .plan
        case "workouts", "workout", "home", "homeworkout", "stretch", "stretchsession", "pilates", "pilatessession", "records", "calendar", "plates", "alternatives": return .workouts
        case "profile", "body", "account", "reminders", "backup", "photos", "photogallery", "checkins", "report", "goal", "guide", "guidegain", "monthly", "measuregoals", "slider", "cycle", "bodyfat", "sleep", "coach", "widgets", "lockwidgets", "codegen", "subscription": return .profile
        default: return .today
        }
    }

    /// True once for the screen named in the launch arguments.
    static func take(_ screen: String) -> Bool {
        guard name == screen, !shown else { return false }
        shown = true
        return true
    }
}

func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}
