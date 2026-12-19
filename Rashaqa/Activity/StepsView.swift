import SwiftUI

/// «الخطوات»: the steps screen, a sheet opened from the steps card on Today (and StepsMiniCard).
/// Today's exact count, live; her goal; distance, calories, cadence and floors; a precise counter
/// for one walk; today hour by hour; the last 7 days and the last 30.
/// The count is CoreMotion's (the same motion chip the Health app reads); never in demo mode.
struct StepsView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var counter = StepCounter.shared
    @AppStorage(StepGoal.key) private var goal = StepGoal.standard
    @State private var editingGoal = false

    /// The walk card's scroll id (the `-screen walk` screenshot scrolls to it).
    static let walkAnchor = "walk"

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    StepsScreenContent(counter: counter, target: StepGoal.clamp(goal),
                                       person: WalkBody(store)) {
                        editingGoal = true
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
                .onAppear {
                    // CI screenshot `-screen walk`: a made-up walk, scrolled into view
                    let paused = Screens.take("walkpause")
                    if paused || Screens.take("walk") {
                        if store.demo {
                            if paused { WalkTracker.shared.startDemoPaused() } else { WalkTracker.shared.startDemo() }
                        }
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 600_000_000)
                            withAnimation { proxy.scrollTo(StepsView.walkAnchor, anchor: .top) }
                        }
                    }
                    // CI screenshots of the cards further down
                    for name in ["walkreal", "walkextras", "walkkuwait"] where Screens.take(name) {
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 900_000_000)
                            proxy.scrollTo(name, anchor: .top)
                        }
                    }
                }
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("الخطوات")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } }
            }
        }
        .sheet(isPresented: $editingGoal) { StepGoalSheet(goal: $goal) }
        .onAppear {
            counter.begin(demo: store.demo)
            counter.beginDetail()
        }
        .onDisappear {
            counter.endDetail()
            counter.end()
            ActivityRecorder.saveToday(counter, store: store)
        }
        .modifier(StepsRecorder(counter: counter))
    }
}

private struct StepsScreenContent: View {
    @EnvironmentObject var store: Store
    @ObservedObject var counter: StepCounter
    let target: Int
    let person: WalkBody
    let editGoal: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            switch counter.status {
            case .denied:
                StepsBlockedCard(denied: true)
            case .unavailable:
                StepsBlockedCard(denied: false)
            case .waiting, .ready:
                StepsHeroCard(steps: counter.today, target: target,
                              waiting: counter.status == .waiting, editGoal: editGoal)
                StepsTodayTiles(counter: counter, person: person)
                StepsPaceCard(counter: counter, person: person)
                StepsWalkCard(walk: WalkTracker.shared, person: person)
                    .id(StepsView.walkAnchor)
                StepsRealWalksCard(counter: counter, person: person)
                    .id("walkreal")
                WalkReportEntryCard(counter: counter, person: person)
                WalkChallengesCard(counter: counter, walk: WalkTracker.shared, person: person)
                    .id("walkextras")
                WalkRecordsCard(walk: WalkTracker.shared, person: person)
                WalkWeightChartCard(counter: counter)
                    .id("walkkuwait")
                WalkKuwaitCard()
                WalkRemindersCard()
                StepsHoursCard(hours: StepsHoursCard.live(counter.hours, today: counter.today))
                StepsHistorySection(counter: counter, target: target, person: person)
            }
            StepsAboutCard()
        }
    }
}

/// The last 7 days and the last 30, from the phone and the saved days (demo: made up, in memory).
private struct StepsHistorySection: View {
    @EnvironmentObject var store: Store
    @ObservedObject var counter: StepCounter
    let target: Int
    let person: WalkBody

    var body: some View {
        let log: ActivityLog = store.demo ? ActivityDemo.log : store.d.activity
        let month: [StepHistoryDay] = StepHistory.days(30, counter: counter, log: log)
        let week: [StepHistoryDay] = Array(month.suffix(7))
        VStack(spacing: 16) {
            StepsWeekCard(days: week, target: target, person: person)
            StepsMonthCard(days: month, target: target, person: person)
        }
    }
}

// MARK: - Today

private struct StepsHeroCard: View {
    let steps: Int
    let target: Int
    let waiting: Bool
    let editGoal: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Ring(progress: Double(steps) / Double(max(target, 1)), color: Theme.good, width: 18)
                VStack(spacing: 4) {
                    Image(systemName: "figure.walk")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Theme.good)
                    StepsLiveNumber(steps: steps, waiting: waiting)
                    Text("خطوة اليوم")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 30)
            }
            .frame(width: 220, height: 220)
            .padding(.top, 4)

            StepsGoalMessage(steps: steps, target: target, waiting: waiting)
            StepsGoalRow(steps: steps, target: target, editGoal: editGoal)
        }
        .frame(maxWidth: .infinity)
        .card(20)
    }
}

/// The exact count, rolling to each new number.
private struct StepsLiveNumber: View {
    let steps: Int
    let waiting: Bool

    var body: some View {
        Text(waiting ? "—" : StepFmt.steps(steps))
            .font(.system(size: 46, weight: .bold, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .contentTransition(.numericText())
            .animation(.easeOut(duration: 0.3), value: steps)
    }
}

private struct StepsGoalMessage: View {
    let steps: Int
    let target: Int
    let waiting: Bool

    var body: some View {
        Group {
            if waiting {
                Text("نقرأ خطواتك من الهاتف…")
                    .foregroundStyle(.secondary)
            } else if steps >= target {
                VStack(spacing: 4) {
                    Label(gw("وصلتِ إلى هدفك اليوم، أحسنتِ!", "وصلت إلى هدفك اليوم، أحسنت!"), systemImage: "checkmark.seal.fill")
                        .foregroundStyle(Theme.good)
                    if steps > target {
                        Text(gw("تجاوزتِ الهدف بـ ", "تجاوزت الهدف بـ ") + StepFmt.steps(steps - target) + " خطوة")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                Text(gw("تبقّى لكِ ", "تبقّى لك ") + StepFmt.steps(target - steps) + " خطوة")
            }
        }
        .font(.headline)
        .monospacedDigit()
        .multilineTextAlignment(.center)
    }
}

private struct StepsGoalRow: View {
    let steps: Int
    let target: Int
    let editGoal: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("هدفك: " + StepFmt.steps(target) + " خطوة")
                    .font(.subheadline.weight(.semibold))
                Text(percentText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .monospacedDigit()
            Spacer(minLength: 0)
            Button(action: editGoal) {
                Label("تعديل الهدف", systemImage: "pencil")
            }
            .buttonStyle(SoftButton(color: Theme.good))
        }
    }

    private var percentText: String {
        let percent = Int((Double(steps) * 100 / Double(max(target, 1))).rounded(.down))
        return String(percent) + "% من الهدف"
    }
}

private struct StepsTodayTiles: View {
    @ObservedObject var counter: StepCounter
    let person: WalkBody

    var body: some View {
        let distance = person.distance(steps: counter.today, measured: counter.distance)
        let kcal = person.kcal(metres: distance.metres, kmh: counter.todayKmh)
        let paceNote: String = counter.todayKmh.map { WalkPace.of(kmh: $0).title + " · " + String(format: "%.1f", $0) + " كم/س" }
            ?? "تقدير لما أحرقه المشي"
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                StepsTile(icon: "map.fill", color: Theme.water, title: "المسافة",
                          value: WalkFmt.km(distance.metres), unit: "كم",
                          note: distance.estimated ? "تقريبية، من طول خطوتك" : "يقيسها الهاتف")
                StepsTile(icon: "flame.fill", color: Theme.carbs, title: "السعرات المحروقة",
                          value: WalkFmt.kcal(kcal), unit: "سعرة",
                          note: paceNote)
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                StepsCadenceTile(counter: counter)
                StepsFloorsTile(counter: counter)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Steps per minute while she walks («الإيقاع»); "—" when she has not walked in the last seconds.
private struct StepsCadenceTile: View {
    @ObservedObject var counter: StepCounter

    var body: some View {
        TimelineView(.periodic(from: Date(), by: 5)) { context in
            StepsCadenceValue(cadence: counter.cadenceNow(at: context.date))
        }
    }
}

private struct StepsCadenceValue: View {
    let cadence: Double?

    var body: some View {
        if let c = cadence {
            StepsTile(icon: "speedometer", color: Theme.primary, title: "الإيقاع",
                      value: Fmt.n(c), unit: "خطوة/د", note: "خطواتك في الدقيقة الآن")
        } else {
            StepsTile(icon: "speedometer", color: Theme.primary, title: "الإيقاع",
                      value: "—", unit: "", note: "يظهر أثناء المشي")
        }
    }
}

/// Floors climbed today (barometer); without one, the walking time estimated from the steps.
private struct StepsFloorsTile: View {
    @ObservedObject var counter: StepCounter

    var body: some View {
        if counter.canCountFloors {
            StepsTile(icon: "stairs", color: Theme.upper, title: "الطوابق",
                      value: Fmt.int(counter.floors ?? 0), unit: "", note: gw("صعدتِها اليوم", "صعدتها اليوم"))
        } else {
            StepsTile(icon: "clock", color: Theme.upper, title: "وقت المشي",
                      value: "≈ " + Fmt.int(counter.today / 100), unit: "دقيقة",
                      note: "تقريبي: 100 خطوة في الدقيقة")
        }
    }
}

/// One number of the steps screen, in a small card of its own.
struct StepsTile: View {
    let icon: String
    let color: Color
    let title: String
    let value: String
    let unit: String
    let note: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Text(note)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

// MARK: - About

private struct StepsAboutCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("عن العدّ", systemImage: "info.circle")
                .font(.headline)
                .foregroundStyle(Theme.good)
            Text("يأتي العدّ من مستشعر الحركة في هاتفك، وهي الأرقام نفسها التي يعرضها تطبيق «صحتي». "
                 + gw("لكي يكون العدّ دقيقاً، أبقي الهاتف معكِ في جيبك أو في يدك أثناء المشي.", "لكي يكون العدّ دقيقاً، أبقِ الهاتف معك في جيبك أو في يدك أثناء المشي."))
            Text("يقيس الهاتف المسافة ويضبطها من مشياتك التي يُسجَّل فيها الموقع، وإن لم يقِسها قدّرناها "
                 + "من طولك. أما السعرات فتقدير لما أحرقه المشي وحده: نحو نصف سعرة لكل كيلوغرام من وزنك في كل كيلومتر.")
            Text("الخطوات لا تُضاف إلى سعراتك؛ نشاطك محسوب ضمن الهدف.")
                .fontWeight(.semibold)
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .card()
    }
}
