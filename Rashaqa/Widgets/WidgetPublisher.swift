import Combine
import SwiftUI
import UIKit
import WidgetKit

/// Writes today's summary (WidgetSnapshot) to the App Group for the widgets and asks WidgetKit
/// to redraw them: 2 s after the data or the step count settle, when the app goes to the
/// background, and at midnight. When the install has no shared container (the signer did not
/// grant the App Group) it writes nothing and the widgets keep their quick-launch design.
/// In demo mode it publishes the sample snapshot. Attach once: `WidgetPublisher.shared.attach(store)`.
final class WidgetPublisher {
    static let shared = WidgetPublisher()

    private weak var store: Store?
    private var bag = Set<AnyCancellable>()
    /// The last snapshot written, with its date cleared, to skip writes that change nothing.
    private var last: WidgetSnapshot?

    private init() {}

    func attach(_ store: Store) {
        if self.store === store { return }
        self.store = store
        bag.removeAll()
        last = nil

        store.$d
            .debounce(for: .seconds(2), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.publish() }
            .store(in: &bag)
        StepCounter.shared.$today
            .removeDuplicates()
            .debounce(for: .seconds(2), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.publish() }
            .store(in: &bag)
        let nc = NotificationCenter.default
        nc.publisher(for: UIApplication.didEnterBackgroundNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.publish() }
            .store(in: &bag)
        nc.publisher(for: UIApplication.significantTimeChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.publish(force: true) }
            .store(in: &bag)
    }

    /// Writes the snapshot now (main thread) and reloads the widgets when it changed.
    func publish(force: Bool = false) {
        guard let store = store else { return }
        let snap = store.demo ? WidgetSnapshot.demo : WidgetPublisher.snapshot(store)
        var key = snap
        key.date = Date(timeIntervalSince1970: 0)
        if !force, let last = last, last == key { return }
        guard WidgetStore.save(snap) else { return }
        last = key
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: - Building the snapshot

    /// Today's numbers from the store and the step counter. Also used by the in-app gallery.
    static func snapshot(_ store: Store, now: Date = Date()) -> WidgetSnapshot {
        var s = WidgetSnapshot()
        let day = Fmt.dayKey(now)
        s.date = now
        s.day = day
        s.hasData = store.d.profile != nil
        s.isMale = store.d.profile?.sex == .male
        s.name = store.d.profile?.name ?? ""

        let eaten = store.totals(day)
        s.kcalEaten = eaten.kcal
        s.proteinEaten = eaten.p
        if let t = store.targets {
            s.kcalTarget = t.kcal
            s.proteinTarget = t.protein
            s.waterTarget = max(250, Int(t.water))
        }
        s.waterMl = store.water(day)

        let counter = StepCounter.shared
        var steps = store.d.activity.days[day]?.steps ?? 0
        var measured: Double? = store.d.activity.days[day]?.metres
        if let last = counter.week.last, Fmt.calendar.isDate(last.date, inSameDayAs: now), counter.today >= steps {
            steps = counter.today
            measured = counter.distance
        }
        s.steps = steps
        let raw = UserDefaults.standard.integer(forKey: StepGoal.key)
        s.stepGoal = StepGoal.clamp(raw > 0 ? raw : StepGoal.standard)
        s.distanceKm = WalkBody(store).distance(steps: steps, measured: measured).metres / 1000

        fillWorkout(&s, store: store, now: now)
        s.streakDays = streak(store, now: now)
        return s
    }

    /// Today's workout when it is not done yet, else the next training day within a week.
    private static func fillWorkout(_ s: inout WidgetSnapshot, store: Store, now: Date) {
        let today = Fmt.dayKey(now)
        s.workoutDoneToday = store.trained(on: today)
        for offset in 0..<8 {
            let date = Fmt.addDays(now, offset)
            guard let w = store.workout(on: date) else { continue }
            if offset == 0 && store.isFinished(w.id, day: today) { continue }
            s.workoutTitle = w.title
            s.workoutSubtitle = w.subtitle
            s.workoutMinutes = w.minutes
            s.workoutDate = Fmt.calendar.date(bySettingHour: 12, minute: 0, second: 0, of: date) ?? date
            return
        }
    }

    /// Days in a row, ending today (or yesterday when today has nothing yet), with food or water
    /// logged or a workout finished.
    static func streak(_ store: Store, now: Date) -> Int {
        var days = Set<String>()
        for e in store.d.log { days.insert(e.day) }
        for s in store.d.sessions { days.insert(s.day) }
        for (k, ml) in store.d.water where ml > 0 { days.insert(k) }
        var date = now
        if !days.contains(Fmt.dayKey(date)) { date = Fmt.addDays(date, -1) }
        var n = 0
        while n < 3650 && days.contains(Fmt.dayKey(date)) {
            n += 1
            date = Fmt.addDays(date, -1)
        }
        return n
    }
}
