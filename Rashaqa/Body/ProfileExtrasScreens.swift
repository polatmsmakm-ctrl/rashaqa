import SwiftUI

/// The CI screenshots of the profile sections added here (cycle, body fat, sleep, coach).
/// Call from ProfileView's `.onAppear` with its ScrollViewReader proxy:
/// `ProfileExtrasScreens.scroll(proxy)`.
enum ProfileExtrasScreens {
    @MainActor
    static func scroll(_ proxy: ScrollViewProxy) {
        for name in ["cycle", "bodyfat", "sleep"] where Screens.take(name) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { proxy.scrollTo(name, anchor: .top) }
        }
        // The coach row takes its own screen name once it is on screen and opens the coach mode.
        if Screens.name == "coach" && !Screens.shown {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { proxy.scrollTo("coach", anchor: .center) }
        }
    }
}
