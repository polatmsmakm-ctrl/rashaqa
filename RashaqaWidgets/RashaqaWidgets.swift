import SwiftUI
import WidgetKit

// The widget extension: home-screen and lock-screen widgets (iOS 16+) and, on iOS 18, controls
// for Control Center and the Lock Screen. The designs are in Shared/ (also used by the app's
// gallery); the numbers come from the snapshot the app writes to the App Group (WidgetStore).

// MARK: - Entry point

/// Picks the bundle with the iOS 18 controls when the system has them.
@main
struct RashaqaWidgetsMain {
    static func main() {
        if #available(iOS 18.0, *) {
            RashaqaWidgetsBundleWithControls.main()
        } else if #available(iOS 16.1, *) {
            RashaqaWidgetsBundleWithLive.main()
        } else {
            RashaqaWidgetsBundle.main()
        }
    }
}

struct RashaqaWidgetsBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        WaterWidget()
        StepsWidget()
        WorkoutWidget()
        StreakWidget()
        QuickWidget()
    }
}

/// iOS 16.1 to 17: the widgets and the walk's Live Activity.
@available(iOS 16.1, *)
struct RashaqaWidgetsBundleWithLive: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        WaterWidget()
        StepsWidget()
        WorkoutWidget()
        StreakWidget()
        QuickWidget()
        WalkLiveActivityWidget()
    }
}

@available(iOS 18.0, *)
struct RashaqaWidgetsBundleWithControls: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        WaterWidget()
        StepsWidget()
        WorkoutWidget()
        StreakWidget()
        QuickWidget()
        RashaqaOpenControl()
        RashaqaWaterControl()
        RashaqaBarcodeControl()
        RashaqaWalkControl()
        WalkLiveActivityWidget()
    }
}

// MARK: - Timeline

struct RashaqaEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct RashaqaProvider: TimelineProvider {
    func placeholder(in context: Context) -> RashaqaEntry {
        RashaqaEntry(date: Date(), snapshot: RashaqaProvider.sample())
    }

    func getSnapshot(in context: Context, completion: @escaping (RashaqaEntry) -> Void) {
        let now = Date()
        if let stored = WidgetStore.load() {
            completion(RashaqaEntry(date: now, snapshot: stored.current(at: now)))
        } else if context.isPreview {
            // the widget picker: show the design with sample numbers
            completion(RashaqaEntry(date: now, snapshot: RashaqaProvider.sample()))
        } else {
            completion(RashaqaEntry(date: now, snapshot: WidgetSnapshot.empty))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RashaqaEntry>) -> Void) {
        let now = Date()
        let refresh = now.addingTimeInterval(30 * 60)
        guard let stored = WidgetStore.load() else {
            // nothing shared (yet): the quick-launch designs, checked again later
            let entry = RashaqaEntry(date: now, snapshot: WidgetSnapshot.empty)
            completion(Timeline(entries: [entry], policy: .after(now.addingTimeInterval(2 * 60 * 60))))
            return
        }
        var entries = [RashaqaEntry(date: now, snapshot: stored.current(at: now))]
        // at midnight the day's counts start over, even if the app is not opened
        let tomorrow = WFmt.calendar.startOfDay(for: now.addingTimeInterval(24 * 60 * 60))
        let midnight = tomorrow.addingTimeInterval(5)
        if midnight > now {
            entries.append(RashaqaEntry(date: midnight, snapshot: stored.current(at: midnight)))
        }
        completion(Timeline(entries: entries, policy: .after(min(refresh, midnight))))
    }

    /// Sample numbers without a name, for the placeholder and the widget picker.
    static func sample() -> WidgetSnapshot {
        var s = WidgetSnapshot.demo
        s.name = ""
        return s
    }
}

// MARK: - Backgrounds

extension View {
    /// A home-screen widget's background: containerBackground on iOS 17+, a padded background before.
    @ViewBuilder
    func homeBackground(_ style: WStyle) -> some View {
        if #available(iOSApplicationExtension 17.0, *) {
            self.containerBackground(for: .widget) { style.background }
        } else {
            self.padding(16).background { style.background }
        }
    }

    /// A lock-screen widget's background: the system's translucent disc, or nothing.
    @ViewBuilder
    func lockBackground(disc: Bool) -> some View {
        if #available(iOSApplicationExtension 17.0, *) {
            if disc {
                self.containerBackground(for: .widget) { AccessoryWidgetBackground() }
            } else {
                self.containerBackground(for: .widget) { Color.clear }
            }
        } else {
            if disc {
                ZStack {
                    AccessoryWidgetBackground()
                    self
                }
            } else {
                self
            }
        }
    }

    /// Arabic right-to-left, and links enabled inside medium and large widgets.
    func rashaqaWidgetEnvironment() -> some View {
        self
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.wLinksEnabled, true)
    }
}

// MARK: - اليوم

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RashaqaToday", provider: RashaqaProvider()) { entry in
            TodayWidgetView(entry: entry)
        }
        .configurationDisplayName("اليوم")
        .description("السعرات المتبقية والبروتين والماء والخطوات في لمحة.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                            .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct TodayWidgetView: View {
    let entry: RashaqaEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .systemMedium:
            WTodayMedium(s: entry.snapshot)
                .rashaqaWidgetEnvironment()
                .homeBackground(.light)
                .widgetURL(WLink.url(WLink.today))
        case .systemLarge:
            WTodayLarge(s: entry.snapshot, now: entry.date)
                .rashaqaWidgetEnvironment()
                .homeBackground(.light)
                .widgetURL(WLink.url(WLink.today))
        case .accessoryCircular:
            WCaloriesCircular(s: entry.snapshot)
                .rashaqaWidgetEnvironment()
                .lockBackground(disc: !entry.snapshot.hasData)
                .widgetURL(WLink.url(WLink.food))
        case .accessoryRectangular:
            WKcalRectangular(s: entry.snapshot)
                .rashaqaWidgetEnvironment()
                .lockBackground(disc: false)
                .widgetURL(WLink.url(WLink.food))
        case .accessoryInline:
            WInlineText(s: entry.snapshot)
                .rashaqaWidgetEnvironment()
                .lockBackground(disc: false)
                .widgetURL(WLink.url(WLink.today))
        default:
            WTodaySmall(s: entry.snapshot)
                .rashaqaWidgetEnvironment()
                .homeBackground(.hero)
                .widgetURL(WLink.url(WLink.today))
        }
    }
}

// MARK: - الماء

struct WaterWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RashaqaWater", provider: RashaqaProvider()) { entry in
            WaterWidgetView(entry: entry)
        }
        .configurationDisplayName("الماء")
        .description("كوب يمتلئ مع كل شربة، ولمسة واحدة تضيف 250 مل.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

struct WaterWidgetView: View {
    let entry: RashaqaEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular:
            WWaterCircular(s: entry.snapshot)
                .rashaqaWidgetEnvironment()
                .lockBackground(disc: !entry.snapshot.hasData)
                .widgetURL(WLink.url(WLink.water))
        default:
            WWaterSmall(s: entry.snapshot)
                .rashaqaWidgetEnvironment()
                .homeBackground(.water)
                .widgetURL(WLink.url(WLink.water))
        }
    }
}

// MARK: - الخطوات

struct StepsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RashaqaSteps", provider: RashaqaProvider()) { entry in
            StepsWidgetView(entry: entry)
        }
        .configurationDisplayName("الخطوات")
        .description("الخطوات نحو هدف اليوم والمسافة المقطوعة.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

struct StepsWidgetView: View {
    let entry: RashaqaEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular:
            WStepsCircular(s: entry.snapshot)
                .rashaqaWidgetEnvironment()
                .lockBackground(disc: !entry.snapshot.hasData)
                .widgetURL(WLink.url(WLink.walk))
        default:
            WStepsSmall(s: entry.snapshot)
                .rashaqaWidgetEnvironment()
                .homeBackground(entry.snapshot.hasData ? .steps : .hero)
                .widgetURL(WLink.url(WLink.walk))
        }
    }
}

// MARK: - تمرين اليوم

struct WorkoutWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RashaqaWorkout", provider: RashaqaProvider()) { entry in
            WorkoutWidgetView(entry: entry)
        }
        .configurationDisplayName("تمرين اليوم")
        .description("التمرين القادم من البرنامج، ولمسة تفتحه.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct WorkoutWidgetView: View {
    let entry: RashaqaEntry
    @Environment(\.widgetFamily) private var family

    private var style: WStyle {
        entry.snapshot.hasData && !entry.snapshot.hasWorkout ? .rest : .workout
    }

    var body: some View {
        switch family {
        case .systemMedium:
            WWorkoutMedium(s: entry.snapshot, now: entry.date)
                .rashaqaWidgetEnvironment()
                .homeBackground(style)
                .widgetURL(WLink.url(WLink.workout))
        case .accessoryRectangular:
            WWorkoutRectangular(s: entry.snapshot, now: entry.date)
                .rashaqaWidgetEnvironment()
                .lockBackground(disc: false)
                .widgetURL(WLink.url(WLink.workout))
        default:
            WWorkoutSmall(s: entry.snapshot, now: entry.date)
                .rashaqaWidgetEnvironment()
                .homeBackground(style)
                .widgetURL(WLink.url(WLink.workout))
        }
    }
}

// MARK: - السلسلة

struct StreakWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RashaqaStreak", provider: RashaqaProvider()) { entry in
            StreakWidgetView(entry: entry)
        }
        .configurationDisplayName("السلسلة")
        .description("الأيام المتتالية من الالتزام بالتسجيل أو التمرين.")
        .supportedFamilies([.systemSmall])
    }
}

struct StreakWidgetView: View {
    let entry: RashaqaEntry

    var body: some View {
        WStreakSmall(s: entry.snapshot)
            .rashaqaWidgetEnvironment()
            .homeBackground(.streak)
            .widgetURL(WLink.url(WLink.today))
    }
}

// MARK: - وصول سريع

struct QuickWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RashaqaQuick", provider: RashaqaProvider()) { entry in
            QuickWidgetView(entry: entry)
        }
        .configurationDisplayName("وصول سريع")
        .description("اختصارات الماء والباركود والمشي والوزن، وأيقونة رشاقة لشاشة القفل.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
    }
}

struct QuickWidgetView: View {
    let entry: RashaqaEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .systemMedium:
            WQuickMedium(s: entry.snapshot)
                .rashaqaWidgetEnvironment()
                .homeBackground(.light)
                .widgetURL(WLink.url(WLink.today))
        case .accessoryCircular:
            WLaunchCircular()
                .rashaqaWidgetEnvironment()
                .lockBackground(disc: true)
                .widgetURL(WLink.url(WLink.today))
        default:
            WLauncherSmall(icon: "barcode.viewfinder", title: "مسح باركود",
                           subtitle: entry.snapshot.g("أضيفي منتجًا بكاميرا الهاتف", "أضف منتجًا بكاميرا الهاتف"))
                .rashaqaWidgetEnvironment()
                .homeBackground(.hero)
                .widgetURL(WLink.url(WLink.barcode))
        }
    }
}
