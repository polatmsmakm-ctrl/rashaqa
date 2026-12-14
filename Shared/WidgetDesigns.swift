import SwiftUI

// The home-screen widget designs. Shared by the widget extension (the real widgets) and the
// app's gallery (Rashaqa/Widgets/WidgetsGalleryView.swift), so the previews are the real designs.
// Each view draws only its content; its background is a WStyle (see WidgetPalette.swift).
// Sizes: small ≈ 130×130, medium ≈ 310×130, large ≈ 310×320 of content (inside the margins).

// MARK: - Quick launch (no data shared yet)

/// What a small widget shows before the app has shared its numbers (or when it cannot):
/// a tap still opens the matching part of the app.
struct WLauncherSmall: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                WAppMark(size: 30)
                Spacer()
                Text("رشاقة")
                    .font(wFont(12, .heavy))
                    .foregroundStyle(Color.white.opacity(0.9))
            }
            Spacer(minLength: 0)
            Image(systemName: icon)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(Color.white)
            Text(title)
                .font(wFont(16, .heavy))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(subtitle)
                .font(wFont(10, .semibold))
                .foregroundStyle(Color.white.opacity(0.85))
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Today

/// The calorie ring with the calories left in the middle.
struct WCalorieRing: View {
    let s: WidgetSnapshot
    var onColor = false
    var width: CGFloat = 11
    var numberSize: CGFloat = 24

    var body: some View {
        WRing(progress: s.kcalProgress,
              colors: onColor ? [Color.white.opacity(0.75), Color.white] : [WPalette.pink, WPalette.roseDeep],
              track: onColor ? Color.white.opacity(0.25) : WPalette.track,
              width: width) {
            VStack(spacing: 0) {
                Text(WFmt.int(s.kcalOver > 0 ? s.kcalOver : s.kcalLeft))
                    .font(wFont(numberSize, .heavy))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(s.kcalOver > 0 ? "سعرة زيادة" : "سعرة متبقية")
                    .font(wFont(max(8, numberSize * 0.36), .bold))
                    .opacity(0.8)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(onColor ? Color.white : WPalette.ink)
            .padding(.horizontal, width)
        }
    }
}

/// اليوم — small: the calorie ring on the rose gradient.
struct WTodaySmall: View {
    let s: WidgetSnapshot

    var body: some View {
        if !s.hasData {
            WLauncherSmall(icon: "flame.fill", title: "يومي",
                           subtitle: s.g("سجّلي وجباتكِ بلمسة", "سجّل وجباتك بلمسة"))
        } else {
            VStack(spacing: 4) {
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill").font(wFont(11, .bold))
                    Text("اليوم").font(wFont(12, .heavy))
                    Spacer(minLength: 0)
                    if s.streakDays > 1 {
                        WPill(text: WFmt.int(s.streakDays), icon: "bolt.heart.fill")
                    }
                }
                .foregroundStyle(Color.white)
                WCalorieRing(s: s, onColor: true, width: 10, numberSize: 22)
                    .frame(width: 92, height: 92)
                    .frame(maxWidth: .infinity)
                Text("من " + WFmt.int(s.kcalTarget) + " سعرة")
                    .font(wFont(10, .semibold))
                    .foregroundStyle(Color.white.opacity(0.85))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// The three bars of the today widgets.
struct WTodayBars: View {
    let s: WidgetSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            WTap(WLink.food) {
                WMetricRow(icon: "bolt.fill", title: "البروتين",
                           value: WFmt.int(s.proteinEaten) + " / " + WFmt.int(s.proteinTarget) + " غ",
                           progress: s.proteinProgress, color: WPalette.rose)
            }
            WTap(WLink.water) {
                WMetricRow(icon: "drop.fill", title: "الماء",
                           value: WFmt.litres(s.waterMl) + " / " + WFmt.litres(s.waterTarget) + " لتر",
                           progress: s.waterProgress, color: WPalette.water)
            }
            WTap(WLink.walk) {
                WMetricRow(icon: "figure.walk", title: "الخطوات",
                           value: WFmt.int(s.steps) + " / " + WFmt.int(s.stepGoal),
                           progress: s.stepsProgress, color: WPalette.steps)
            }
        }
    }
}

/// اليوم — medium: the ring and the protein, water and steps bars.
struct WTodayMedium: View {
    let s: WidgetSnapshot

    var body: some View {
        if !s.hasData {
            WQuickMedium(s: s)
        } else {
            HStack(spacing: 14) {
                WTap(WLink.food) {
                    VStack(spacing: 4) {
                        WCalorieRing(s: s, width: 11, numberSize: 24)
                            .frame(width: 104, height: 104)
                        Text("من " + WFmt.int(s.kcalTarget))
                            .font(wFont(10, .semibold))
                            .foregroundStyle(WPalette.inkSoft)
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 4) {
                        Image(systemName: "sparkles")
                            .font(wFont(11, .bold))
                            .foregroundStyle(WPalette.rose)
                        Text(WFmt.longDate(Date()))
                            .font(wFont(11, .heavy))
                            .foregroundStyle(WPalette.ink)
                            .lineLimit(1)
                    }
                    WTodayBars(s: s)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// اليوم — large: a greeting, the ring and bars, the next workout, the streak and quick actions.
struct WTodayLarge: View {
    let s: WidgetSnapshot
    var now = Date()

    var body: some View {
        if !s.hasData {
            VStack(spacing: 12) {
                WQuickMedium(s: s)
                WLargeHint(s: s)
            }
        } else {
            VStack(spacing: 10) {
                header
                HStack(spacing: 14) {
                    WTap(WLink.food) {
                        WCalorieRing(s: s, width: 11, numberSize: 22)
                            .frame(width: 100, height: 100)
                    }
                    WTodayBars(s: s)
                }
                .padding(10)
                .background(WPalette.tile.opacity(0.8), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                HStack(spacing: 8) {
                    WTap(WLink.workout) { WWorkoutTile(s: s, now: now) }
                    WTap(WLink.today) { WStreakTile(s: s) }
                }
                WQuickRow(s: s, compact: true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            WAppMark(size: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text(s.name.isEmpty ? "يومي في رشاقة" : "مرحبًا يا " + s.name)
                    .font(wFont(15, .heavy))
                    .foregroundStyle(WPalette.ink)
                    .lineLimit(1)
                Text(WFmt.longDate(now))
                    .font(wFont(10, .semibold))
                    .foregroundStyle(WPalette.inkSoft)
            }
            Spacer(minLength: 0)
        }
    }
}

private struct WLargeHint: View {
    let s: WidgetSnapshot

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.pie.fill")
                .font(.system(size: 34))
                .foregroundStyle(WPalette.rose)
            Text(s.g("افتحي رشاقة مرة لتظهر أرقام يومكِ هنا", "افتح رشاقة مرة لتظهر أرقام يومك هنا"))
                .font(wFont(12, .semibold))
                .foregroundStyle(WPalette.inkSoft)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(WPalette.tile.opacity(0.8), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// The next workout on a gradient tile (inside the large widget).
struct WWorkoutTile: View {
    let s: WidgetSnapshot
    var now = Date()

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            (s.hasWorkout ? WPalette.workout : WPalette.rest)
            Image(systemName: s.hasWorkout ? "dumbbell.fill" : "leaf.fill")
                .font(.system(size: 40, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.2))
                .rotationEffect(.degrees(-25))
                .offset(x: 6, y: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text(s.hasWorkout ? "التمرين · " + s.workoutDayLabel(at: now) : "يوم راحة")
                    .font(wFont(9, .bold))
                    .foregroundStyle(Color.white.opacity(0.85))
                Text(s.hasWorkout ? s.workoutTitle : "استشفاء")
                    .font(wFont(15, .heavy))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                Text(s.hasWorkout ? s.workoutSubtitle : "الراحة جزء من التقدم")
                    .font(wFont(9, .semibold))
                    .foregroundStyle(Color.white.opacity(0.85))
                    .lineLimit(1)
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(height: 70)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// The streak on a warm tile (inside the large widget).
struct WStreakTile: View {
    let s: WidgetSnapshot

    var body: some View {
        HStack(spacing: 4) {
            WFlame(size: 26)
            VStack(alignment: .leading, spacing: 0) {
                Text(WFmt.int(s.streakDays))
                    .font(wFont(20, .heavy))
                    .foregroundStyle(Color.white)
                Text(WFmt.daysWord(s.streakDays))
                    .font(wFont(9, .bold))
                    .foregroundStyle(Color.white.opacity(0.85))
            }
        }
        .frame(width: 92, height: 70)
        .background(WPalette.streakBG, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - Quick actions

/// One quick action: a coloured disc with an icon and a word.
struct WQuickButton: View {
    let icon: String
    let title: String
    let color: Color
    var compact = false

    var body: some View {
        VStack(spacing: compact ? 3 : 5) {
            ZStack {
                Circle().fill(color.opacity(0.16))
                Image(systemName: icon)
                    .font(.system(size: compact ? 15 : 18, weight: .bold))
                    .foregroundStyle(color)
            }
            .frame(width: compact ? 34 : 42, height: compact ? 34 : 42)
            Text(title)
                .font(wFont(compact ? 9 : 10, .bold))
                .foregroundStyle(WPalette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Water, barcode, walk and weight, each a link.
struct WQuickRow: View {
    let s: WidgetSnapshot
    var compact = false

    var body: some View {
        HStack(spacing: 6) {
            WTap(WLink.water) {
                WQuickButton(icon: "drop.fill", title: "+250 مل", color: WPalette.water, compact: compact)
            }
            WTap(WLink.barcode) {
                WQuickButton(icon: "barcode.viewfinder", title: "باركود", color: WPalette.rose, compact: compact)
            }
            WTap(WLink.walk) {
                WQuickButton(icon: "figure.walk", title: "مشية", color: WPalette.steps, compact: compact)
            }
            WTap(WLink.weight) {
                WQuickButton(icon: "scalemass.fill", title: "الوزن", color: WPalette.carbs, compact: compact)
            }
        }
    }
}

/// وصول سريع — medium: the app's mark and four quick actions.
struct WQuickMedium: View {
    let s: WidgetSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                WAppMark(size: 28)
                Text("رشاقة")
                    .font(wFont(15, .heavy))
                    .foregroundStyle(WPalette.ink)
                Spacer(minLength: 0)
                if s.hasData {
                    WPill(text: "متبقٍ " + WFmt.int(s.kcalLeft) + " سعرة", icon: "flame.fill",
                          fg: WPalette.rose, bg: WPalette.rose.opacity(0.12))
                } else {
                    Text("وصول سريع")
                        .font(wFont(10, .bold))
                        .foregroundStyle(WPalette.inkSoft)
                }
            }
            WQuickRow(s: s)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Water

/// الماء — small: a glass filling up, and +250 ml on a tap.
struct WWaterSmall: View {
    let s: WidgetSnapshot

    var body: some View {
        HStack(spacing: 10) {
            WWaterGlass(level: s.hasData ? s.waterProgress : 0.12)
                .frame(width: 50, height: 92)
                .padding(.top, 8)
            VStack(alignment: .leading, spacing: 2) {
                Text("الماء")
                    .font(wFont(12, .heavy))
                    .foregroundStyle(WPalette.water)
                Spacer(minLength: 0)
                if s.hasData {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(WFmt.litres(s.waterMl))
                            .font(wFont(26, .heavy))
                            .foregroundStyle(WPalette.ink)
                            .monospacedDigit()
                        Text("لتر")
                            .font(wFont(10, .bold))
                            .foregroundStyle(WPalette.inkSoft)
                    }
                    Text("من " + WFmt.litres(s.waterTarget) + " لتر")
                        .font(wFont(10, .semibold))
                        .foregroundStyle(WPalette.inkSoft)
                } else {
                    Text(s.g("اضغطي لتسجيل كوب", "اضغط لتسجيل كوب"))
                        .font(wFont(11, .bold))
                        .foregroundStyle(WPalette.ink)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                WPill(text: "+250 مل", icon: "plus", fg: .white, bg: WPalette.water)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Steps

/// الخطوات — small: a ring toward the step goal, and the distance.
struct WStepsSmall: View {
    let s: WidgetSnapshot

    var body: some View {
        if !s.hasData {
            WLauncherSmall(icon: "figure.walk", title: "مشية",
                           subtitle: s.g("ابدئي مشية واحسبي خطواتكِ", "ابدأ مشية واحسب خطواتك"))
        } else {
            VStack(spacing: 4) {
                HStack(spacing: 4) {
                    Image(systemName: "figure.walk").font(wFont(12, .bold))
                    Text("الخطوات").font(wFont(12, .heavy))
                    Spacer(minLength: 0)
                    Text(WFmt.int(s.stepsProgress * 100) + "%")
                        .font(wFont(10, .bold))
                        .monospacedDigit()
                }
                .foregroundStyle(WPalette.steps)
                WRing(progress: s.stepsProgress, colors: [WPalette.stepsBright, WPalette.steps],
                      track: WPalette.steps.opacity(0.15), width: 10) {
                    VStack(spacing: 0) {
                        Text(WFmt.int(s.steps))
                            .font(wFont(19, .heavy))
                            .foregroundStyle(WPalette.ink)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text("خطوة")
                            .font(wFont(9, .bold))
                            .foregroundStyle(WPalette.inkSoft)
                    }
                    .padding(.horizontal, 8)
                }
                .frame(width: 88, height: 88)
                HStack {
                    Text(WFmt.dec(s.distanceKm) + " كم")
                    Spacer(minLength: 0)
                    Text("الهدف " + WFmt.int(s.stepGoal))
                }
                .font(wFont(9, .bold))
                .foregroundStyle(WPalette.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: - Workout

/// The dumbbell art in the corner of the workout widgets.
struct WDumbbellArt: View {
    var size: CGFloat = 70
    var rest = false

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.12))
                .frame(width: size * 1.5, height: size * 1.5)
            Circle()
                .stroke(Color.white.opacity(0.18), lineWidth: 2)
                .frame(width: size * 1.15, height: size * 1.15)
            Image(systemName: rest ? "leaf.fill" : "dumbbell.fill")
                .font(.system(size: size * 0.62, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.9))
                .rotationEffect(.degrees(rest ? 0 : -30))
                .shadow(color: Color.black.opacity(0.18), radius: 4, y: 2)
        }
    }
}

/// تمرين اليوم — small.
struct WWorkoutSmall: View {
    let s: WidgetSnapshot
    var now = Date()

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            WDumbbellArt(size: 54, rest: !s.hasWorkout)
                .offset(x: 34, y: 30)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    WPill(text: dayText, icon: s.hasWorkout ? "calendar" : "moon.zzz.fill")
                    Spacer(minLength: 0)
                    if s.workoutDoneToday {
                        Image(systemName: "checkmark.seal.fill")
                            .font(wFont(14, .bold))
                            .foregroundStyle(Color.white)
                    }
                }
                Spacer(minLength: 0)
                Text(s.hasWorkout ? s.workoutTitle : "يوم راحة")
                    .font(wFont(22, .heavy))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(subtitle)
                    .font(wFont(10, .semibold))
                    .foregroundStyle(Color.white.opacity(0.88))
                    .lineLimit(2)
                if s.hasWorkout && s.workoutMinutes > 0 {
                    Label(WFmt.int(s.workoutMinutes) + " دقيقة", systemImage: "clock.fill")
                        .font(wFont(9, .bold))
                        .foregroundStyle(Color.white.opacity(0.85))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private var dayText: String {
        if !s.hasData { return "التمارين" }
        return s.hasWorkout ? s.workoutDayLabel(at: now) : "اليوم"
    }

    private var subtitle: String {
        if !s.hasData { return s.g("افتحي برنامجكِ", "افتح برنامجك") }
        if !s.hasWorkout { return "الراحة جزء من التقدم" }
        return s.workoutSubtitle
    }
}

/// تمرين اليوم — medium.
struct WWorkoutMedium: View {
    let s: WidgetSnapshot
    var now = Date()

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    WPill(text: headline, icon: s.hasWorkout ? "calendar" : "moon.zzz.fill")
                    if s.workoutDoneToday {
                        WPill(text: s.g("أنجزتِ تمرين اليوم", "أنجزت تمرين اليوم"), icon: "checkmark")
                    }
                }
                Spacer(minLength: 0)
                Text(s.hasWorkout ? s.workoutTitle : "يوم راحة")
                    .font(wFont(26, .heavy))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(s.hasWorkout ? s.workoutSubtitle : "الراحة جزء من التقدم، والعضلة تُبنى في التعافي")
                    .font(wFont(11, .semibold))
                    .foregroundStyle(Color.white.opacity(0.88))
                    .lineLimit(2)
                Spacer(minLength: 0)
                WTap(WLink.workout) {
                    HStack(spacing: 4) {
                        Image(systemName: s.hasWorkout ? "play.fill" : "figure.cooldown")
                        Text(buttonText)
                    }
                    .font(wFont(11, .heavy))
                    .foregroundStyle(WPalette.roseDeep)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.white, in: Capsule())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            WDumbbellArt(size: 62, rest: !s.hasWorkout)
                .frame(width: 100)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var headline: String {
        if !s.hasData { return "التمارين" }
        guard s.hasWorkout else { return "اليوم" }
        var t = "التمرين · " + s.workoutDayLabel(at: now)
        if s.workoutMinutes > 0 { t += " · " + WFmt.int(s.workoutMinutes) + " د" }
        return t
    }

    private var buttonText: String {
        if !s.hasWorkout { return "تمارين الإطالة" }
        return s.g("ابدئي التمرين", "ابدأ التمرين")
    }
}

// MARK: - Streak

/// السلسلة — small: a glowing flame and the days in a row.
struct WStreakSmall: View {
    let s: WidgetSnapshot

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text("السلسلة")
                    .font(wFont(12, .heavy))
                Spacer(minLength: 0)
                Image(systemName: "sparkles").font(wFont(11, .bold))
            }
            .foregroundStyle(Color.white.opacity(0.92))
            Spacer(minLength: 0)
            HStack(alignment: .center, spacing: 6) {
                WFlame(size: 40)
                VStack(alignment: .leading, spacing: -2) {
                    Text(WFmt.int(s.streakDays))
                        .font(wFont(34, .heavy))
                        .foregroundStyle(Color.white)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(WFmt.daysWord(s.streakDays))
                        .font(wFont(11, .bold))
                        .foregroundStyle(Color.white.opacity(0.88))
                }
            }
            Spacer(minLength: 0)
            Text(caption)
                .font(wFont(9, .bold))
                .foregroundStyle(Color.white.opacity(0.9))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            WWeekDots(filled: s.streakDays)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var caption: String {
        if !s.hasData || s.streakDays == 0 { return s.g("ابدئي سلسلتكِ اليوم", "ابدأ سلسلتك اليوم") }
        return s.g("لا تكسري السلسلة!", "لا تكسر السلسلة!")
    }
}
