import SwiftUI

/// Links that open the app at one place: rashaqa://today, water, barcode, walk, weight, workout, food.
/// The widgets, the iOS 18 controls (and the home-screen quick actions, which use the same action
/// names) end up here. This only records what was asked; the root view routes `pending` and sets
/// it back to nil once handled.
final class DeepLinks: ObservableObject {
    static let shared = DeepLinks()

    /// The action names, exactly as the quick actions use them.
    static let actions: [String] = ["today", "water", "barcode", "walk", "weight", "workout", "food"]

    /// The action waiting to be handled ("water", "barcode", …); nil when there is none.
    @Published var pending: String?

    private init() {}

    /// The action of a rashaqa:// link, or nil when the link is not ours.
    /// Accepts rashaqa://water, rashaqa:water and rashaqa:///water; an unknown action opens today.
    static func action(for url: URL) -> String? {
        guard url.scheme?.lowercased() == WLink.scheme else { return nil }
        var name = (url.host ?? "").lowercased()
        if name.isEmpty {
            name = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        }
        if name.isEmpty {
            // rashaqa:water has neither a host nor a path on some systems
            let text = url.absoluteString
            if let colon = text.firstIndex(of: ":") {
                name = String(text[text.index(after: colon)...])
                    .trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
            }
        }
        if let slash = name.firstIndex(of: "/") { name = String(name[..<slash]) }
        if let query = name.firstIndex(of: "?") { name = String(name[..<query]) }
        return actions.contains(name) ? name : "today"
    }

    /// Records the link's action. Returns false when the link is not a rashaqa:// link.
    @discardableResult
    func open(_ url: URL) -> Bool {
        guard let a = DeepLinks.action(for: url) else { return false }
        pending = a
        return true
    }

    /// Records an action by name (for the quick actions); unknown names are ignored.
    func open(action: String) {
        let a = action.lowercased()
        guard DeepLinks.actions.contains(a) else { return }
        pending = a
    }

    /// Takes the pending action and clears it.
    func take() -> String? {
        let a = pending
        pending = nil
        return a
    }
}
