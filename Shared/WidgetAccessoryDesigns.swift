import SwiftUI

// Lock-screen designs (iOS 16 accessory families). Shared by the widget extension and the app's
// gallery. The extension adds AccessoryWidgetBackground behind the circular ones; the gallery
// draws its own translucent disc.

/// Calories: a gauge filling as she eats, with the calories left inside.
struct WCaloriesCircular: View {
    let s: WidgetSnapshot

    var body: some View {
        if !s.hasData {
            WLaunchCircular()
        } else {
            Gauge(value: s.kcalProgress) {
                Image(systemName: "flame.fill")
            } currentValueLabel: {
                Text(WFmt.int(s.kcalOver > 0 ? s.kcalOver : s.kcalLeft))
                    .minimumScaleFactor(0.5)
            }
            .gaugeStyle(.accessoryCircular)
        }
    }
}

/// Steps toward the goal.
struct WStepsCircular: View {
    let s: WidgetSnapshot

    var body: some View {
        if !s.hasData {
            WSymbolCircular(icon: "figure.walk", title: "مشية")
        } else {
            Gauge(value: s.stepsProgress) {
                Image(systemName: "figure.walk")
            } currentValueLabel: {
                Text(WFmt.int(s.steps))
                    .minimumScaleFactor(0.5)
            }
            .gaugeStyle(.accessoryCircular)
        }
    }
}

/// Water toward the day's target, in litres.
struct WWaterCircular: View {
    let s: WidgetSnapshot

    var body: some View {
        if !s.hasData {
            WSymbolCircular(icon: "drop.fill", title: "+250")
        } else {
            Gauge(value: s.waterProgress) {
                Image(systemName: "drop.fill")
            } currentValueLabel: {
                Text(WFmt.litres(s.waterMl))
                    .minimumScaleFactor(0.5)
            }
            .gaugeStyle(.accessoryCircular)
        }
    }
}

/// The app as an icon: one tap opens it.
struct WLaunchCircular: View {
    var body: some View {
        VStack(spacing: 1) {
            Image(systemName: "figure.strengthtraining.functional")
                .font(.system(size: 20, weight: .semibold))
            Text("رشاقة")
                .font(wFont(10, .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }
}

/// A symbol with a word, for quick actions on the lock screen.
struct WSymbolCircular: View {
    let icon: String
    let title: String

    var body: some View {
        VStack(spacing: 1) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
            Text(title)
                .font(wFont(10, .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }
}

/// Calories left and protein.
struct WKcalRectangular: View {
    let s: WidgetSnapshot

    var body: some View {
        if !s.hasData {
            VStack(alignment: .leading, spacing: 1) {
                Label("رشاقة", systemImage: "figure.strengthtraining.functional")
                    .font(wFont(13, .heavy))
                Text(s.g("سجّلي وجبتكِ بلمسة", "سجّل وجبتك بلمسة"))
                    .font(wFont(12, .semibold))
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 3) {
                    Image(systemName: "flame.fill")
                    Text(s.kcalOver > 0 ? "زيادة" : "متبقٍ")
                }
                .font(wFont(12, .bold))
                .opacity(0.85)
                Text(WFmt.int(s.kcalOver > 0 ? s.kcalOver : s.kcalLeft) + " سعرة")
                    .font(wFont(20, .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text("بروتين " + WFmt.int(s.proteinEaten) + " / " + WFmt.int(s.proteinTarget) + " غ")
                    .font(wFont(12, .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The next workout.
struct WWorkoutRectangular: View {
    let s: WidgetSnapshot
    var now = Date()

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 3) {
                Image(systemName: s.hasWorkout ? "dumbbell.fill" : "moon.zzz.fill")
                Text(header)
            }
            .font(wFont(12, .bold))
            .opacity(0.85)
            Text(title)
                .font(wFont(18, .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(detail)
                .font(wFont(12, .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var header: String {
        if !s.hasData { return "التمارين" }
        if !s.hasWorkout { return "اليوم" }
        let d = s.workoutDayLabel(at: now)
        return d == "اليوم" ? "تمرين اليوم" : "التمرين · " + d
    }

    private var title: String {
        if !s.hasData { return s.g("برنامجكِ", "برنامجك") }
        return s.hasWorkout ? s.workoutTitle : "يوم راحة"
    }

    private var detail: String {
        if !s.hasData { return s.g("افتحي التمارين", "افتح التمارين") }
        if !s.hasWorkout { return "الراحة جزء من التقدم" }
        if s.workoutMinutes > 0 { return s.workoutSubtitle + " · " + WFmt.int(s.workoutMinutes) + " د" }
        return s.workoutSubtitle
    }
}

/// One line above the clock: «متبقٍ 820 سعرة · 6,420 خطوة».
struct WInlineText: View {
    let s: WidgetSnapshot

    var body: some View {
        Label(text, systemImage: "flame.fill")
    }

    var text: String { WInlineText.line(s) }

    static func line(_ s: WidgetSnapshot) -> String {
        guard s.hasData else { return s.g("رشاقة · سجّلي يومكِ", "رشاقة · سجّل يومك") }
        let kcal = s.kcalOver > 0 ? "زيادة " + WFmt.int(s.kcalOver) + " سعرة"
                                  : "متبقٍ " + WFmt.int(s.kcalLeft) + " سعرة"
        return kcal + " · " + WFmt.int(s.steps) + " خطوة"
    }
}
