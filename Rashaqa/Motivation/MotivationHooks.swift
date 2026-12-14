import Combine
import SwiftUI

/// Everything motivation needs on the root view, in one line: the celebration overlay, the
/// badge watcher and the screenshot screens. In RootView, on the TabView:
/// `.modifier(MotivationRoot())`.
struct MotivationRoot: ViewModifier {
    func body(content: Content) -> some View {
        content
            .overlay { CelebrationOverlay() }
            .modifier(AwardsWatcher())
            .modifier(MotivationScreens())
    }
}

/// Checks the badges 1.5 s after her data stops changing, and celebrates the new ones.
struct AwardsWatcher: ViewModifier {
    @EnvironmentObject var store: Store
    @StateObject private var model = AwardsWatchModel()

    func body(content: Content) -> some View {
        content.onAppear { model.attach(store) }
    }
}

final class AwardsWatchModel: ObservableObject {
    private var bag: AnyCancellable? = nil

    func attach(_ store: Store) {
        guard bag == nil else { return }
        bag = store.$d
            .debounce(for: .seconds(1.5), scheduler: RunLoop.main)
            .sink { [weak store] _ in
                guard let store = store else { return }
                AwardsEngine.check(store)
            }
    }
}

// MARK: - Screenshots

/// The sheets for the CI screenshots: `awards`, `monthly`, `measuregoals` and `slider`.
struct MotivationScreens: ViewModifier {
    @State private var sheet: MotivationSheet? = nil

    func body(content: Content) -> some View {
        content
            .sheet(item: $sheet) { s in
                MotivationSheetView(sheet: s)
            }
            .task {
                var which: MotivationSheet? = nil
                if Screens.take("awards") {
                    which = .awards
                } else if Screens.take("monthly") {
                    which = .monthly
                } else if Screens.take("measuregoals") {
                    which = .measureGoals
                } else if Screens.take("slider") {
                    which = .slider
                }
                guard let w = which else { return }
                try? await Task.sleep(nanoseconds: 600_000_000)
                sheet = w
            }
    }
}

enum MotivationSheet: String, Identifiable {
    case awards, monthly, measureGoals, slider
    var id: String { rawValue }
}

private struct MotivationSheetView: View {
    let sheet: MotivationSheet
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        switch sheet {
        case .awards:
            AwardsView()
        case .monthly:
            MonthlyReportView()
        case .measureGoals:
            MeasureGoalsScreen()
        case .slider:
            NavigationStack {
                ProgressPhotoCompare(startSlider: true)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } }
                    }
            }
        }
    }
}

// MARK: - Demo

/// Sample history for the screenshots, in memory only. Call from DemoData.make().
enum MotivationDemo {
    static let screens: Set<String> = ["awards", "monthly", "celebrate", "measuregoals", "slider"]

    static func fill(_ d: inout AppData) {
        guard let profile = d.profile else { return }
        d.awards.measureGoals = profile.goal == .gain
            ? MeasureGoals(waist: 64, hips: 96, thigh: 56, arm: 27)
            : MeasureGoals(waist: 64, hips: 92, thigh: 54, arm: nil)
        guard screens.contains(Screens.name) else { return }
        let now = Date()
        let today = Fmt.dayKey(now)

        // the same meals on the 12 days before today, and water on most of them
        let todays = d.log.filter { $0.day == today }
        for back in 1...12 {
            let key = Fmt.dayKey(Fmt.addDays(now, -back))
            guard !d.log.contains(where: { $0.day == key }) else { continue }
            for e in todays {
                var copy = e
                copy.id = UUID()
                copy.day = key
                d.log.append(copy)
            }
            if d.water[key] == nil { d.water[key] = back % 4 == 0 ? 1750 : 2500 }
        }

        // the program followed for five weeks, with the hip thrust going up
        for back in 3...35 {
            let date = Fmt.addDays(now, -back)
            let key = Fmt.dayKey(date)
            guard let id = d.schedule[String(Fmt.weekday(date))], !id.isEmpty,
                  let w = d.workouts.first(where: { $0.id == id }),
                  !d.sessions.contains(where: { $0.day == key }) else { continue }
            d.sessions.append(WorkoutSession(day: key, workoutId: id, title: w.title))
        }
        d.sessions.sort { $0.day < $1.day }
        let thrust: [(Int, String)] = [(35, "30"), (28, "32.5"), (21, "35"), (14, "37.5")]
        for x in thrust {
            let key = Fmt.dayKey(Fmt.addDays(now, -x.0))
            if d.setLogs[key] == nil {
                d.setLogs[key] = ["hip-thrust": Array(repeating: SetLog(weight: x.1, reps: "12", done: true), count: 4)]
            }
        }
        if d.activity.days.isEmpty { d.activity = ActivityDemo.log }

        // what she has earned, with the days she earned it
        let targets = Nutrition.targets(profile, adjust: d.kcalAdjust)
        let stats = AwardStats.make(d, targets: targets, stepGoal: StepGoal.standard, now: now)
        for a in AwardCatalog.all(stats) {
            if let day = a.reachedDay { d.awards.unlocked[a.id] = Fmt.date(day) ?? now }
        }
        d.awards.seeded = true
    }
}
