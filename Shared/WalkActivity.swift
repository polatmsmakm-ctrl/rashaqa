import ActivityKit
import AppIntents
import Foundation

// Compiled into both the app and the widget extension: the running walk on the Lock Screen and
// in the Dynamic Island, and the pause button there (it runs in the app's process).

@available(iOS 16.1, *)
struct WalkActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var steps: Int
        var km: Double
        var kcal: Int
        /// Walking time so far (rests left out).
        var seconds: Double
        /// While walking: when the clock would read 0:00, so the Lock Screen can count by itself.
        var clockStart: Date?
        var paused: Bool
        /// Interval walking: «سريع» or «بطيء», and when the phase ends.
        var phase: String?
        var phaseEnds: Date?
        /// 0…1 of the walk's goal.
        var goal: Double?
        var goalText: String?
    }

    /// «مشي حر», «مشاية بالميلان»…
    var mode: String
    var icon: String
}

/// The app sets this at launch; the Live Activity's button calls it in the app's process.
enum WalkIntentBridge {
    static var toggle: (() -> Void)?
}

@available(iOS 17.0, *)
struct WalkPauseIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "إيقاف المشية مؤقتًا أو متابعتها"
    static var isDiscoverable: Bool = false

    init() {}

    func perform() async throws -> some IntentResult {
        await MainActor.run { WalkIntentBridge.toggle?() }
        return .result()
    }
}
