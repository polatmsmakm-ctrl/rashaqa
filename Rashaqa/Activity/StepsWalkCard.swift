import SwiftUI

/// «مشية جديدة»: a precise counter for one walk. «ابدأ المشي» opens the setup (kind, treadmill,
/// intervals, stairs, weight, goal, voice, rhythm, route); while it runs it shows the time, the
/// exact steps, the distance, the calories, the interval phase, the goal and the rhythm; stop keeps
/// the walk in her history (AppData.activity.walks), asks how it felt and suggests the next one.
/// It survives closing the app (WalkTracker).
struct StepsWalkCard: View {
    @EnvironmentObject var store: Store
    @ObservedObject var walk: WalkTracker
    let person: WalkBody
    @State private var setup: WalkPlanBox? = nil
    @State private var detail: WalkRecord? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            WalkCardHeader(running: walk.isRunning, paused: walk.isPaused)
            if let start = walk.start {
                WalkLivePanel(walk: walk, start: start, person: person)
                HStack(spacing: 10) {
                    if walk.isPaused {
                        Button(action: resumeWalk) {
                            Label("متابعة", systemImage: "play.fill")
                        }
                        .buttonStyle(FilledButton(color: Theme.good))
                    } else {
                        Button(action: pauseWalk) {
                            Label("إيقاف مؤقت", systemImage: "pause.fill")
                        }
                        .buttonStyle(FilledButton(color: Theme.carbs))
                    }
                    Button(action: stopWalk) {
                        Label(walk.stopping ? "نحسب مشيتك…" : "إنهاء", systemImage: "stop.fill")
                    }
                    .buttonStyle(FilledButton(color: Theme.primary))
                }
                .disabled(walk.stopping)
            } else {
                if let done = walk.finished {
                    WalkFinishedRow(walk: done, person: person, open: { detail = done }) { rating in
                        walk.rateFinished(rating, store: store)
                    }
                }
                Text(gw("اختاري نوع المشية وهدفها، ويحسب التطبيق خطواتها ومسافتها وحرقها بدقة حتى تُنهيها، ولو أغلقتِ التطبيق أثناءها.",
                        "اختر نوع المشية وهدفها، ويحسب التطبيق خطواتها ومسافتها وحرقها بدقة حتى تُنهيها، ولو أغلقت التطبيق أثناءها."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    setup = WalkPlanBox(plan: walk.lastPlan)
                } label: {
                    Label(gw("ابدئي المشي", "ابدأ المشي"), systemImage: "play.fill")
                }
                .buttonStyle(FilledButton(color: Theme.good))
            }
            WalkHistoryList(walks: history, person: person, open: { detail = $0 }) { id in
                ActivityRecorder.deleteWalk(id, store: store)
            }
        }
        .card()
        .onAppear {
            walk.begin(demo: store.demo)
            WalkCoach.shared.person = person
            if Screens.take("walksetup") { setup = WalkPlanBox(plan: WalkPlan.twelveThreeThirty) }
        }
        .onDisappear { walk.end() }
        .sheet(item: $setup) { box in
            WalkSetupSheet(plan: box.plan) { plan in
                startWalk(plan)
            }
        }
        .sheet(item: $detail) { w in
            WalkDetailView(walk: w, person: person)
                .environmentObject(store)
        }
    }

    /// Finished walks, newest first, without the one shown just above as finished.
    private var history: [WalkRecord] {
        let all: [WalkRecord] = store.demo ? walk.demoWalks + ActivityDemo.log.walks : store.d.activity.walks
        let shown = walk.finished?.id
        return all.filter { $0.id != shown }
    }

    private func startWalk(_ plan: WalkPlan) {
        WalkCoach.shared.person = person
        walk.startWalk(plan)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func pauseWalk() {
        walk.pauseWalk()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func resumeWalk() {
        walk.resumeWalk()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func stopWalk() {
        let store = self.store
        let person = self.person
        let before = WalkRecords.make(walks: history, log: store.d.activity, person: person)
        walk.stopWalk { record in
            ActivityRecorder.addWalk(record, store: store)
            WalkRecords.celebrate(record, before: before, person: person)
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

/// Lets a plan open a sheet with `.sheet(item:)`.
struct WalkPlanBox: Identifiable {
    let plan: WalkPlan
    let id = UUID()
}

private struct WalkCardHeader: View {
    let running: Bool
    let paused: Bool

    var body: some View {
        HStack {
            Label("مشية جديدة", systemImage: "figure.walk.motion")
                .font(.headline)
                .foregroundStyle(Theme.good)
            Spacer()
            if paused {
                WalkPausedBadge()
            } else if running {
                WalkRunningBadge()
            }
        }
    }
}

/// «استراحة»: shown instead of the running badge while the walk is paused.
struct WalkPausedBadge: View {
    var body: some View {
        Label("استراحة", systemImage: "pause.circle.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.carbs)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Theme.carbs.opacity(0.14), in: Capsule())
    }
}

// MARK: - The running walk

/// The running walk; the clock moves every second and stops during a rest.
private struct WalkLivePanel: View {
    @ObservedObject var walk: WalkTracker
    @ObservedObject private var route = WalkRouteRecorder.shared
    let start: Date
    let person: WalkBody

    var body: some View {
        TimelineView(.periodic(from: start, by: 1)) { context in
            WalkLiveContent(walk: walk, route: route, numbers: WalkCoach.shared.numbers(walk, at: context.date),
                            rest: walk.restSeconds(at: context.date))
        }
    }
}

private struct WalkLiveContent: View {
    @ObservedObject var walk: WalkTracker
    @ObservedObject var route: WalkRouteRecorder
    let numbers: WalkCoach.Numbers
    let rest: TimeInterval

    var body: some View {
        let n = numbers
        let progress: Double? = WalkCoach.shared.goalProgress(walk, n)
        return VStack(spacing: 12) {
            WalkModeLine(plan: walk.plan)
            WalkLiveNumbers(walk: walk, numbers: n)
            if walk.plan.mode == .intervals {
                WalkIntervalBanner(phase: WalkIntervalPhase.at(n.seconds, plan: walk.plan))
            }
            if let p = progress, let g = walk.plan.goal {
                WalkGoalBar(goal: g, progress: p, met: walk.goalMet)
            }
            if walk.plan.metronome {
                WalkRhythmLine(target: walk.plan.cadence, now: walk.cadence)
            }
            if walk.plan.mode == .free && walk.plan.route {
                WalkLiveRoute(points: route.points, denied: route.denied)
            }
            if walk.isPaused {
                WalkRestRow(rest: rest)
            } else if walk.pauses > 0 {
                Text(WalkRestRow.summary(pauses: walk.pauses, seconds: walk.pausedSeconds))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
    }
}

/// The kind of walk and its settings, under the header.
private struct WalkModeLine: View {
    let plan: WalkPlan

    var body: some View {
        HStack(spacing: 8) {
            Label(plan.mode.title, systemImage: plan.mode.icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(plan.mode.color)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(plan.mode.color.opacity(0.12), in: Capsule())
            Text(WalkModeLine.detail(plan))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 0)
            if plan.voice {
                Image(systemName: "speaker.wave.2.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    static func detail(_ plan: WalkPlan) -> String {
        var parts: [String] = []
        switch plan.mode {
        case .treadmill:
            parts.append("ميلان " + Fmt.n(plan.incline) + "%")
            parts.append(Fmt.n(plan.treadmillKmh, digits: 1) + " كم/س")
        case .intervals:
            let fast: String = String(plan.fastMinutes)
            let slow: String = String(plan.slowMinutes)
            parts.append(fast + "+" + slow + " × " + String(plan.sets))
        case .stairs, .free:
            break
        }
        if plan.loadKg > 0 { parts.append("+" + Fmt.n(plan.loadKg) + " كغ") }
        return parts.joined(separator: " · ")
    }
}

private struct WalkLiveNumbers: View {
    @ObservedObject var walk: WalkTracker
    let numbers: WalkCoach.Numbers

    var body: some View {
        let n = numbers
        let km: String = WalkFmt.km(n.metres)
        let last: (String, String) = WalkLiveNumbers.lastStat(walk, n)
        return VStack(spacing: 14) {
            VStack(spacing: 2) {
                Text(WalkFmt.clock(n.seconds))
                    .font(.system(size: 46, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                Text("مدة المشية")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            HStack(spacing: 8) {
                WalkStat(value: StepFmt.steps(walk.steps), unit: "خطوة")
                WalkStat(value: km, unit: "كم")
                WalkStat(value: WalkFmt.kcal(n.kcal), unit: "سعرة")
                WalkStat(value: last.0, unit: last.1)
            }
        }
        .padding(.vertical, 4)
    }

    /// Floors on stairs, speed on a treadmill, pace otherwise.
    static func lastStat(_ walk: WalkTracker, _ n: WalkCoach.Numbers) -> (String, String) {
        switch walk.plan.mode {
        case .stairs:
            let up: String = String(walk.floorsUp)
            let down: String = String(walk.floorsDown)
            return (up + "↑ " + down + "↓", "طوابق")
        case .treadmill:
            return (Fmt.n(walk.plan.treadmillKmh, digits: 1), "كم/س")
        case .free, .intervals:
            return (WalkFmt.pace(seconds: n.seconds, metres: n.metres), "دقيقة/كم")
        }
    }
}

private struct WalkStat: View {
    let value: String
    let unit: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.headline)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(unit)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 4)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// «سريع · الجولة 2 من 5 · 2:41»
private struct WalkIntervalBanner: View {
    let phase: WalkIntervalPhase

    var body: some View {
        let color: Color = phase.done ? Theme.good : (phase.fast ? Theme.carbs : Theme.fat)
        let title: String = phase.done ? "خلصت الجولات 🎉" : (phase.fast ? "سريع 🔥" : "بطيء 🌿")
        let set: String = String(phase.set)
        let sets: String = String(phase.sets)
        let round: String = phase.done ? "كمّل مشي هادي أو أنهِ المشية" : "الجولة " + set + " من " + sets
        return HStack(spacing: 12) {
            Image(systemName: phase.fast ? "hare.fill" : "tortoise.fill")
                .font(.title2)
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.title3.bold())
                    .foregroundStyle(color)
                Text(round)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if !phase.done {
                Text(WalkFmt.clock(phase.remaining))
                    .font(.title2.bold())
                    .monospacedDigit()
                    .foregroundStyle(color)
            }
        }
        .padding(12)
        .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct WalkGoalBar: View {
    let goal: WalkGoal
    let progress: Double
    let met: Bool

    var body: some View {
        let target: String = goal.kind.text(goal.value) + " " + goal.kind.unit
        let percent: String = Fmt.n(min(1, progress) * 100) + "%"
        let title: String = met ? "وصلت الهدف!" : "الهدف " + target
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(title, systemImage: met ? "checkmark.seal.fill" : "flag.checkered")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(met ? Theme.good : Theme.primary)
                Spacer()
                Text(percent)
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
            }
            ProgressView(value: min(1, max(0, progress)))
                .tint(met ? Theme.good : Theme.primary)
        }
    }
}

private struct WalkRhythmLine: View {
    let target: Int
    let now: Double?

    var body: some View {
        let current: String = now.map { Fmt.n($0) } ?? "—"
        let ok: Bool = (now ?? 0) >= Double(target) - 12
        let text: String = "إيقاعك " + current + " · الهدف " + String(target) + " خطوة/د"
        return HStack(spacing: 10) {
            Image(systemName: "metronome.fill")
                .foregroundStyle(Theme.primary)
            Text(text)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
            Spacer(minLength: 0)
            if now != nil {
                Image(systemName: ok ? "checkmark.circle.fill" : "arrow.up.circle.fill")
                    .foregroundStyle(ok ? Theme.good : Theme.carbs)
            }
        }
        .padding(10)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct WalkLiveRoute: View {
    let points: [WalkPoint]
    let denied: Bool

    var body: some View {
        if denied {
            Text("المسار متوقف: اسمح للتطبيق بالموقع من الإعدادات.")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else if points.count >= 2 {
            WalkRouteMap(points: points, interactive: false)
                .frame(height: 150)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        } else {
            Label("ننتظر إشارة الـ GPS لرسم المسار…", systemImage: "location.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

/// The rest in progress: how long so far, and that steps now do not count.
private struct WalkRestRow: View {
    let rest: TimeInterval

    static func summary(pauses: Int, seconds: TimeInterval) -> String {
        let count: String = pauses == 1 ? "استراحة واحدة" : (pauses == 2 ? "استراحتان" : String(pauses) + " استراحات")
        return count + " · " + WalkFmt.duration(seconds) + " خارج وقت المشي"
    }

    var body: some View {
        let clock: String = WalkFmt.clock(rest)
        let note: String = gw("المشية متوقفة. خطواتكِ الآن لا تُحسب حتى تضغطي «متابعة».",
                              "المشية متوقفة. خطواتك الآن لا تُحسب حتى تضغط «متابعة».")
        return HStack(spacing: 12) {
            Image(systemName: "cup.and.saucer.fill")
                .font(.title3)
                .foregroundStyle(Theme.carbs)
            VStack(alignment: .leading, spacing: 2) {
                Text("استراحة " + clock)
                    .font(.headline)
                    .monospacedDigit()
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Theme.carbs.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - After the walk

/// The walk she just ended, how it felt, and what to try next time.
private struct WalkFinishedRow: View {
    let walk: WalkRecord
    let person: WalkBody
    let open: () -> Void
    let rate: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(gw("انتهت مشيتك، أحسنتِ!", "انتهت مشيتك، أحسنت!"), systemImage: "checkmark.seal.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.good)
            WalkRow(walk: walk, person: person)
                .onTapGesture(perform: open)
            if let r = walk.rating {
                WalkAdviceView(walk: walk, rating: r)
            } else {
                Text("كيف كانت المشية؟")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ForEach(1...3, id: \.self) { r in
                        Button {
                            rate(r)
                        } label: {
                            Text(WalkAdvice.ratingTitle(r))
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 38)
                        }
                        .buttonStyle(SoftButton(color: WalkAdvice.ratingColor(r)))
                    }
                }
            }
        }
        .padding(12)
        .background(Theme.good.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct WalkAdviceView: View {
    let walk: WalkRecord
    let rating: Int
    @State private var applied = false

    var body: some View {
        let advice = WalkAdvice.suggest(walk, rating: rating)
        let buttonTitle: String = applied ? "تم، بتبدأ فيها المشية الجاية" : "طبّقها على المشية الجاية"
        return VStack(alignment: .leading, spacing: 8) {
            Label(advice.text, systemImage: "lightbulb.fill")
                .font(.footnote)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            if let next = advice.next {
                Button {
                    next.save(WalkPlan.lastKey)
                    applied = true
                } label: {
                    Label(buttonTitle, systemImage: applied ? "checkmark" : "arrow.turn.down.left")
                        .font(.footnote.weight(.semibold))
                }
                .buttonStyle(.borderless)
                .disabled(applied)
            }
        }
    }
}

/// The last finished walks (up to 5); a tap opens one, a long press deletes it.
private struct WalkHistoryList: View {
    let walks: [WalkRecord]
    let person: WalkBody
    let open: (WalkRecord) -> Void
    let delete: (UUID) -> Void

    var body: some View {
        if !walks.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Divider()
                Text("مشياتك الأخيرة")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                ForEach(Array(walks.prefix(5))) { w in
                    WalkRow(walk: w, person: person)
                        .onTapGesture { open(w) }
                        .contextMenu {
                            Button(role: .destructive) {
                                delete(w.id)
                            } label: {
                                Label("حذف المشية", systemImage: "trash")
                            }
                        }
                }
            }
        }
    }
}

/// One finished walk: when, how long, how far, the calories and the exact steps.
struct WalkRow: View {
    let walk: WalkRecord
    let person: WalkBody

    var body: some View {
        let mode: WalkMode = walk.plan?.mode ?? .free
        return HStack(spacing: 12) {
            Image(systemName: mode.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(mode.color)
                .frame(width: 34, height: 34)
                .background(mode.color.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(when)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .monospacedDigit()
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 0) {
                Text(StepFmt.steps(walk.steps))
                    .font(.headline)
                    .monospacedDigit()
                Text("خطوة")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }

    private var when: String {
        let day: String = WalkFmt.dayName(walk.start)
        let time: String = WalkFmt.time(walk.start)
        let mode: WalkMode = walk.plan?.mode ?? .free
        let kind: String = mode == .free ? "" : " · " + mode.title
        return day + " · " + time + kind
    }

    private var detail: String {
        let n = WalkSessionMath.record(walk, person: person)
        let paused: Double = walk.paused ?? 0
        let rest: String = paused >= 60 ? " (+" + WalkFmt.duration(paused) + " استراحة)" : ""
        let length: String = WalkFmt.duration(walk.seconds) + rest
        let km: String = WalkFmt.km(n.metres)
        let kcal: String = WalkFmt.kcal(n.kcal)
        let pace: String = n.kmh.map { " · " + WalkPace.of(kmh: $0).short } ?? ""
        return length + " · " + km + " كم · " + kcal + " سعرة" + pace
    }
}

// MARK: - Advice for the next walk

enum WalkAdvice {
    static func ratingTitle(_ r: Int) -> String {
        switch r {
        case 1: return "سهلة 😌"
        case 2: return "مناسبة 👌"
        default: return "صعبة 🥵"
        }
    }

    static func ratingColor(_ r: Int) -> Color {
        switch r {
        case 1: return Theme.fat
        case 2: return Theme.good
        default: return Theme.carbs
        }
    }

    /// What to try next time after a walk that felt easy, right or hard, and the plan for it.
    static func suggest(_ w: WalkRecord, rating: Int) -> (text: String, next: WalkPlan?) {
        var p = w.plan ?? WalkPlan()
        let minutes = Int((w.seconds / 60).rounded())
        switch rating {
        case 1:
            switch p.mode {
            case .treadmill:
                if p.incline < 15 {
                    p.incline += 1
                    let v: String = Fmt.n(p.incline)
                    return ("كانت سهلة: المرة الجاية زد الميلان إلى " + v + "% بنفس السرعة. الأرداف تحب الميلان.", p)
                }
                p.treadmillKmh = min(7.5, p.treadmillKmh + 0.2)
                let v: String = Fmt.n(p.treadmillKmh, digits: 1)
                return ("الميلان بالحد الأعلى: زد السرعة إلى " + v + " كم/س.", p)
            case .intervals:
                if p.sets < 8 {
                    p.sets += 1
                    let v: String = String(p.sets)
                    return ("كانت سهلة: زد جولة، " + v + " جولات المرة الجاية.", p)
                }
                p.fastMinutes = min(10, p.fastMinutes + 1)
                let v: String = String(p.fastMinutes)
                return ("زد دقيقة على السريع: " + v + " دقائق.", p)
            case .stairs:
                p.goal = WalkGoal(kind: .minutes, value: Double(minutes + 3))
                return ("كانت سهلة: زد 3 دقائق درج، أو اطلع درجتين درجتين.", p)
            case .free:
                p.metronome = true
                p.cadence = min(140, max(p.cadence, 115) + 5)
                p.goal = WalkGoal(kind: .minutes, value: Double(max(15, minutes + 5)))
                let v: String = String(p.cadence)
                return ("كانت سهلة: المرة الجاية 5 دقائق زيادة، وإيقاع " + v + " خطوة بالدقيقة عشان تصير مشي سريع.", p)
            }
        case 2:
            return ("ممتازة! كرّر نفس المشية 2–3 مرات هالأسبوع، وبعدها زد شوي. الثبات أهم من الزيادة السريعة.", nil)
        default:
            switch p.mode {
            case .treadmill:
                p.incline = max(0, p.incline - 2)
                let v: String = Fmt.n(p.incline)
                return ("كانت صعبة: نزّل الميلان إلى " + v + "%، وارجع ارفعه بالتدريج كل أسبوع.", p)
            case .intervals:
                p.fastMinutes = max(1, p.fastMinutes - 1)
                p.slowMinutes = min(10, p.slowMinutes + 1)
                let fast: String = String(p.fastMinutes)
                let slow: String = String(p.slowMinutes)
                return ("كانت صعبة: سريع " + fast + " وبطيء " + slow + " دقائق، لين تتعود.", p)
            case .stairs:
                return ("كانت صعبة: خذ نفس دقيقة بعد كل 3 طوابق، وامسك الدرابزين بالنزول.", nil)
            case .free:
                p.metronome = false
                p.goal = WalkGoal(kind: .minutes, value: Double(max(10, minutes - 5)))
                return ("كانت صعبة: خلّها أقصر 5 دقائق، وخذ استراحة دقيقة إذا احتجت. الأهم تمشي كل يوم.", p)
            }
        }
    }
}
