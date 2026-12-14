import SwiftUI

@main
struct RashaqaApp: App {
    @StateObject private var store = Store(demo: UserDefaults.standard.bool(forKey: "demo"))
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environment(\.layoutDirection, .rightToLeft)
                .tint(Theme.primary)
                .onAppear { ProductDB.shared.preload { store.objectWillChange.send() } }
                .onAppear { CloudSync.shared.attach(store) }
        }
        .onChange(of: phase) { p in
            if p != .active { store.saveNow() }
        }
    }
}

/// Launch arguments used by the CI screenshots (`-demo YES -screen food`).
enum Screens {
    static let name = UserDefaults.standard.string(forKey: "screen") ?? ""
    static var shown = false

    static var initialTab: RootTab {
        switch name {
        case "food", "search", "market", "kdd": return .food
        case "plan", "gain": return .plan
        case "workouts", "workout", "home", "homeworkout", "stretch", "stretchsession", "pilates", "pilatessession": return .workouts
        case "profile", "body", "account", "reminders", "backup", "photos", "photogallery", "checkins", "report", "goal", "guide", "guidegain": return .profile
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
