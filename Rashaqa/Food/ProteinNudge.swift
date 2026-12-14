import SwiftUI
import UserNotifications

/// The evening protein nudge and the Ramadan water reminders.
///
/// A notification's text is fixed when it is scheduled, so the nudge is scheduled again each
/// time the log changes and when the app goes to the background: today's (non-repeating) one
/// says how much protein is left and is left out when the goal is met; the next six days get a
/// general one, rewritten whenever she opens the app on those days.
///
/// `Notifier.apply` (Store/Services.swift) never removes these identifiers ("proteinNudge-N",
/// "ramadanWater-N"); it removes its own "water-*" ones and re-adds them, and `applyMore`
/// (Activity/MoreReminders.swift) then calls `refreshSoon()`, which takes them off again while
/// Ramadan moves the water reminders to the night.
enum FoodNudges {
    /// The store, once a view with `.foodNudges()` has appeared.
    static var store: Store?
    private static var pending: DispatchWorkItem?

    static var isAttached: Bool { store != nil }

    static let proteinIds: [String] = (0..<7).map { "proteinNudge-" + String($0) }
    static let ramadanWaterIds: [String] = (0..<5).map { "ramadanWater-" + String($0) }
    /// The usual water reminders (Notifier.apply).
    static let waterIds: [String] = (0..<24).map { "water-" + String($0) }
    private static let ramadanFlag = "food.ramadanWaterScheduled"

    static func attach(_ s: Store) { store = s }

    /// Schedules again a moment later; several calls in a row schedule once.
    static func refreshSoon() {
        DispatchQueue.main.async {
            pending?.cancel()
            let work = DispatchWorkItem {
                if let s = FoodNudges.store { FoodNudges.refresh(s) }
            }
            pending = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
        }
    }

    /// Schedules the protein nudges and the Ramadan water reminders now. Never in demo mode.
    static func refresh(_ s: Store) {
        store = s
        guard !s.demo else { return }
        scheduleProtein(s)
        scheduleRamadanWater(s)
    }

    /// Changes whenever the nudges would be scheduled differently.
    static func key(_ s: Store) -> String {
        let day = Fmt.dayKey(Date())
        let t = s.d.reminders[.protein]
        let eaten = Int(s.totals(day).p.rounded())
        let r = s.d.ramadan
        return "\(day)|\(eaten)|\(t.on)|\(t.hour):\(t.minute)|\(Int(s.targets?.protein ?? 0))|\(s.d.reminders.water)"
            + "|\(r.on)|\(r.range.start)|\(r.range.end)|\(r.iftarHour):\(r.iftarMinute)|\(r.suhoorHour):\(r.suhoorMinute)|\(r.moveWater)"
    }

    // MARK: protein

    /// What to eat for the protein that is left.
    static func suggestion(_ left: Double) -> String {
        if left <= 15 { return "زبادي يوناني" }
        if left <= 30 { return "زبادي يوناني وتونة" }
        return "صدر دجاج وزبادي يوناني"
    }

    /// «تبقّى لكِ 45 غ بروتين اليوم: جرّبي زبادي يوناني وتونة.»
    static func leftText(_ left: Double) -> String {
        gw("تبقّى لكِ ", "تبقّى لك ") + Fmt.n(left) + " غ بروتين اليوم: "
            + gw("جرّبي ", "جرّب ") + suggestion(left) + "."
    }

    private static func generalText(_ target: Double) -> String {
        gw("هدفكِ اليوم ", "هدفك اليوم ") + Fmt.n(target) + " غ بروتين. "
            + gw("إن تبقّى منه شيء، فزبادي يوناني أو بيضتان أو علبة تونة تُكمله.",
                 "إن تبقّى منه شيء، فزبادي يوناني أو بيضتان أو علبة تونة تُكمله.")
    }

    private static func scheduleProtein(_ s: Store) {
        let center = Notifier.center
        center.removePendingNotificationRequests(withIdentifiers: proteinIds + ["protein"])
        let t = s.d.reminders[.protein]
        guard t.on, let target = s.targets?.protein, target > 0 else { return }
        let now = Date()
        let eaten = s.totals(Fmt.dayKey(now)).p
        for offset in 0..<7 {
            let date = Fmt.addDays(now, offset)
            guard let fire = Fmt.calendar.date(bySettingHour: t.hour, minute: t.minute, second: 0, of: date),
                  fire > now else { continue }
            let body: String
            if offset == 0 {
                let left = target - eaten
                if left < 5 { continue }   // goal met: no nudge today
                body = leftText(left)
            } else {
                body = generalText(target)
            }
            let c = UNMutableNotificationContent()
            c.title = "بروتين اليوم 💪"
            c.body = body
            c.sound = .default
            c.threadIdentifier = "protein"
            let comps = Fmt.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            center.add(UNNotificationRequest(identifier: proteinIds[offset], content: c, trigger: trigger))
        }
    }

    // MARK: Ramadan water

    /// Five times between iftar and suhoor, as minutes after midnight (may pass 24 h).
    static func ramadanWaterTimes(_ r: RamadanSettings) -> [Int] {
        let iftar = r.iftarHour * 60 + r.iftarMinute
        var suhoor = r.suhoorHour * 60 + r.suhoorMinute
        if suhoor <= iftar { suhoor += 24 * 60 }
        let candidates = [iftar + 30, iftar + 105, iftar + 180, iftar + 270, suhoor - 30]
        var out: [Int] = []
        for m in candidates where m > iftar && m < suhoor {
            if let last = out.last, m - last < 45 { continue }
            out.append(m)
        }
        return out
    }

    private static func scheduleRamadanWater(_ s: Store) {
        let center = Notifier.center
        let defaults = UserDefaults.standard
        let r = s.d.ramadan
        let now = Date()
        let wanted = s.d.reminders.water && r.moveWater && (r.isActive(now) || r.isActive(Fmt.addDays(now, 1)))
        center.removePendingNotificationRequests(withIdentifiers: ramadanWaterIds)
        guard wanted else {
            if defaults.bool(forKey: ramadanFlag) {
                // Ramadan is over (or the switch is off): bring back the usual water reminders.
                defaults.set(false, forKey: ramadanFlag)
                Notifier.apply(s.d.reminders, schedule: s.d.schedule, workouts: s.d.workouts,
                               plan: s.d.plan, food: { s.food($0) })
            }
            return
        }
        center.removePendingNotificationRequests(withIdentifiers: waterIds)
        for (i, minutes) in ramadanWaterTimes(r).enumerated() where i < ramadanWaterIds.count {
            let m = minutes % (24 * 60)
            let c = UNMutableNotificationContent()
            c.title = "كوب ماء 💧"
            c.body = gw("كوب ماء الآن يقرّبكِ من 8 أكواب بين الإفطار والسحور.",
                        "كوب ماء الآن يقرّبك من 8 أكواب بين الإفطار والسحور.")
            c.sound = .default
            c.threadIdentifier = "water"
            let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: m / 60, minute: m % 60),
                                                        repeats: true)
            center.add(UNNotificationRequest(identifier: ramadanWaterIds[i], content: c, trigger: trigger))
        }
        defaults.set(true, forKey: ramadanFlag)
    }
}

// MARK: - Hook

/// Keeps the protein nudge and the Ramadan water reminders up to date: when the log or the
/// settings change, and when the app goes to the background. Attach once near the root:
/// `RootView().foodNudges()` (inside `.environmentObject(store)`).
struct FoodNudgesModifier: ViewModifier {
    @EnvironmentObject var store: Store
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .onAppear {
                FoodNudges.attach(store)
                FoodNudges.refreshSoon()
            }
            .onChange(of: phase) { p in
                if p != .active { FoodNudges.refresh(store) }
            }
            .onChange(of: FoodNudges.key(store)) { _ in
                FoodNudges.refreshSoon()
            }
    }
}

extension View {
    func foodNudges() -> some View { modifier(FoodNudgesModifier()) }
}

// MARK: - Today card

/// On Today in the evening (from the protein reminder's time, 18:00 by default) when protein
/// is still short: how much is left, with one-tap additions.
struct ProteinEveningCard: View {
    @EnvironmentObject var store: Store

    private struct Quick: Identifiable {
        let id: String
        let grams: Double
        let title: String
    }

    private let quick: [Quick] = [
        Quick(id: "greek-yogurt-nonfat", grams: 170, title: "زبادي يوناني"),
        Quick(id: "canned-tuna-in-water", grams: 120, title: "علبة تونة"),
        Quick(id: "boiled-egg", grams: 100, title: "بيضتان"),
        Quick(id: "grilled-chicken-breast", grams: 120, title: "صدر دجاج"),
    ]

    var body: some View {
        if let left = leftToShow {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("بروتين المساء", systemImage: "bolt.heart.fill")
                        .font(.headline)
                        .foregroundStyle(Theme.protein)
                    Spacer()
                    Text(Fmt.n(left) + " غ متبقية")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
                Text(FoodNudges.leftText(left))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                quickButtons
            }
            .card()
        }
    }

    private var quickButtons: some View {
        let day = Fmt.dayKey(Date())
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(quick) { q in
                    if let f = FoodDB.shared.byId[q.id] {
                        Button {
                            store.log(f, grams: q.grams, meal: store.currentMeal(), day: day)
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                        } label: {
                            Text("+ " + q.title + " · " + Fmt.n(f.macros(grams: q.grams).p) + " غ")
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                        }
                        .buttonStyle(SoftButton(color: Theme.protein))
                    }
                }
            }
        }
    }

    /// The protein left, when the card should show.
    private var leftToShow: Double? {
        guard let target = store.targets?.protein else { return nil }
        let now = Date()
        let left = target - store.totals(Fmt.dayKey(now)).p
        if store.demo && Screens.name == "proteinnudge" { return max(left, 35) }
        let t = store.d.reminders[.protein]
        let start = t.on ? t.hour * 60 + t.minute : 18 * 60
        let minutes = Fmt.calendar.component(.hour, from: now) * 60 + Fmt.calendar.component(.minute, from: now)
        guard minutes >= start, left >= 10 else { return nil }
        return left
    }
}
