import AppIntents
import Foundation

// Compiled into both the app and the widget extension: an intent that opens the app must be a
// member of the app target too, so iOS can run it in the app's process.

/// Opens Rashaqa at one of the rashaqa:// actions (WLink). Used by the iOS 18 controls
/// (Control Center and the Lock Screen's bottom buttons): the app opens, then the deep link
/// reaches the app's `.onOpenURL` (DeepLinkReceiver).
@available(iOS 18.0, *)
struct OpenRashaqaLinkIntent: AppIntent {
    static var title: LocalizedStringResource = "فتح رشاقة"
    static var openAppWhenRun: Bool = true
    static var isDiscoverable: Bool = false

    @Parameter(title: "الإجراء")
    var action: String

    init() {}

    init(action: String) {
        self.action = action
    }

    func perform() async throws -> some IntentResult & OpensIntent {
        .result(opensIntent: OpenURLIntent(WLink.url(action)))
    }
}
