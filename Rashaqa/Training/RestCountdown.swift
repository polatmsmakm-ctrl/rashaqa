import SwiftUI
import UserNotifications

/// The rest countdown of the workout screen. Like RestTimer (Store/Services.swift), and it also
/// rings with a local notification when the rest ends while the app is in the background.
final class WorkoutRestTimer: ObservableObject {
    @Published private(set) var end: Date?
    @Published private(set) var remaining = 0
    @Published private(set) var total = 0
    @Published private(set) var label = ""
    private var timer: Timer?
    private var notify = true

    var active: Bool { end != nil }

    /// `notify` is false in the demo screenshots: nothing is scheduled then.
    func start(_ seconds: Int, label: String, notify: Bool = true) {
        guard seconds > 0 else { return }
        total = seconds
        self.label = label
        self.notify = notify
        let e = Date().addingTimeInterval(TimeInterval(seconds))
        end = e
        tick()
        timer?.invalidate()
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        if notify { RestAlert.schedule(at: e, exercise: label) }
    }

    func add(_ seconds: Int) {
        guard let e = end else { return }
        let n = e.addingTimeInterval(TimeInterval(seconds))
        end = n
        total = max(1, total + seconds)
        tick()
        if notify && end != nil { RestAlert.schedule(at: n, exercise: label) }
    }

    /// Skipped, finished in the app, or the workout ended: the notification is cancelled.
    func stop() {
        timer?.invalidate()
        timer = nil
        end = nil
        remaining = 0
        RestAlert.cancel()
    }

    private func tick() {
        guard let e = end else { return }
        let r = Int(ceil(e.timeIntervalSinceNow))
        if r <= 0 {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            stop()
        } else {
            remaining = r
        }
    }

    deinit { timer?.invalidate() }
}

/// The "rest is over" notification. Its identifier is its own ("training-rest"), so
/// Notifier.apply, which removes only the water and workout reminders, leaves it alone.
enum RestAlert {
    static let id = "training-rest"
    /// The end the pending request was made for; a late answer for an older rest is dropped.
    private static var wanted: Date?

    /// Must be called on the main thread. Asks for permission the first time, the way the
    /// reminders do (Notifier.requestAuth).
    static func schedule(at end: Date, exercise: String) {
        cancel()
        wanted = end
        let title = "انتهت الراحة"
        let body = gw("انتهت الراحة، هيا إلى الجولة التالية 💪", "انتهت الراحة، هيا إلى الجولة التالية 💪")
            + (exercise.isEmpty ? "" : "\n" + exercise)
        Notifier.center.getNotificationSettings { s in
            let status = s.authorizationStatus
            DispatchQueue.main.async {
                switch status {
                case .authorized, .provisional, .ephemeral:
                    RestAlert.add(end: end, title: title, body: body)
                case .notDetermined:
                    Notifier.requestAuth { ok in
                        if ok { RestAlert.add(end: end, title: title, body: body) }
                    }
                default:
                    break
                }
            }
        }
    }

    /// Main thread.
    private static func add(end: Date, title: String, body: String) {
        guard RestAlert.wanted == end else { return }
        let seconds = end.timeIntervalSinceNow
        guard seconds >= 1 else { return }
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = .default
        let t = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        Notifier.center.add(UNNotificationRequest(identifier: id, content: c, trigger: t))
    }

    static func cancel() {
        wanted = nil
        Notifier.center.removePendingNotificationRequests(withIdentifiers: [id])
        Notifier.center.removeDeliveredNotificationRequests(withIdentifiers: [id])
        Notifier.cancelRest()  // the older "rest" request, if one is still pending
    }
}
