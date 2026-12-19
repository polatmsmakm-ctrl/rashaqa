import SwiftUI

/// «مشية جديدة»: a precise counter for one walk. Start sets it to zero; while it runs it shows the
/// time, the exact steps since the start, the distance, the calories and the pace; stop keeps the
/// walk in her history (AppData.activity.walks). It survives closing the app (WalkTracker).
struct StepsWalkCard: View {
    @EnvironmentObject var store: Store
    @ObservedObject var walk: WalkTracker
    let person: WalkBody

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
                    WalkFinishedRow(walk: done, person: person)
                }
                Text(gw("يبدأ العدّ من الصفر لحظة الضغط، ويحسب خطوات هذه المشية ومسافتها وسعراتها بدقة حتى تُنهيها، ولو أغلقتِ التطبيق أثناءها.", "يبدأ العدّ من الصفر لحظة الضغط، ويحسب خطوات هذه المشية ومسافتها وسعراتها بدقة حتى تُنهيها، ولو أغلقت التطبيق أثناءها."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: startWalk) {
                    Label(gw("ابدئي المشي", "ابدأ المشي"), systemImage: "play.fill")
                }
                .buttonStyle(FilledButton(color: Theme.good))
            }
            WalkHistoryList(walks: history, person: person) { id in
                ActivityRecorder.deleteWalk(id, store: store)
            }
        }
        .card()
        .onAppear { walk.begin(demo: store.demo) }
        .onDisappear { walk.end() }
    }

    /// Finished walks, newest first, without the one shown just above as finished.
    private var history: [WalkRecord] {
        let all: [WalkRecord] = store.demo ? walk.demoWalks + ActivityDemo.log.walks : store.d.activity.walks
        let shown = walk.finished?.id
        return all.filter { $0.id != shown }
    }

    private func startWalk() {
        walk.startWalk()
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
        walk.stopWalk { record in
            ActivityRecorder.addWalk(record, store: store)
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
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

/// The running walk; the clock moves every second and stops during a rest.
private struct WalkLivePanel: View {
    @ObservedObject var walk: WalkTracker
    let start: Date
    let person: WalkBody

    var body: some View {
        TimelineView(.periodic(from: start, by: 1)) { context in
            VStack(spacing: 12) {
                WalkLiveNumbers(seconds: walk.activeSeconds(at: context.date), steps: walk.steps,
                                distance: person.distance(steps: walk.steps, measured: walk.metres), person: person)
                if walk.isPaused {
                    WalkRestRow(rest: walk.restSeconds(at: context.date), pauses: walk.pauses,
                                before: walk.pausedSeconds)
                } else if walk.pauses > 0 {
                    Text(WalkRestRow.summary(pauses: walk.pauses, seconds: walk.pausedSeconds))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

/// The rest in progress: how long so far, and that steps now do not count.
private struct WalkRestRow: View {
    let rest: TimeInterval
    let pauses: Int
    let before: TimeInterval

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

private struct WalkLiveNumbers: View {
    let seconds: TimeInterval
    let steps: Int
    let distance: WalkDistance
    let person: WalkBody

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 2) {
                Text(WalkFmt.clock(seconds))
                    .font(.system(size: 46, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                Text("مدة المشية")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            HStack(spacing: 8) {
                WalkStat(value: StepFmt.steps(steps), unit: "خطوة")
                WalkStat(value: WalkFmt.km(distance.metres), unit: distance.estimated ? "كم تقريباً" : "كم")
                WalkStat(value: WalkFmt.kcal(person.kcal(metres: distance.metres,
                                                         kmh: WalkEnergy.kmh(metres: distance.metres, seconds: seconds))),
                         unit: "سعرة")
                WalkStat(value: WalkFmt.pace(seconds: seconds, metres: distance.metres), unit: "دقيقة/كم")
            }
        }
        .padding(.vertical, 4)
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

/// The walk she just ended.
private struct WalkFinishedRow: View {
    let walk: WalkRecord
    let person: WalkBody

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(gw("انتهت مشيتك، أحسنتِ!", "انتهت مشيتك، أحسنت!"), systemImage: "checkmark.seal.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.good)
            WalkRow(walk: walk, person: person)
        }
        .padding(12)
        .background(Theme.good.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// The last finished walks (up to 5); a long press deletes one.
private struct WalkHistoryList: View {
    let walks: [WalkRecord]
    let person: WalkBody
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
        HStack(spacing: 12) {
            Image(systemName: "figure.walk")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.good)
                .frame(width: 34, height: 34)
                .background(Theme.good.opacity(0.12), in: Circle())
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
        return day + " · " + time
    }

    private var detail: String {
        let distance = person.distance(steps: walk.steps, measured: walk.metres)
        let rest: String = (walk.paused ?? 0) >= 60 ? " (+" + WalkFmt.duration(walk.paused ?? 0) + " استراحة)" : ""
        let length: String = WalkFmt.duration(walk.seconds) + rest
        let km: String = WalkFmt.km(distance.metres)
        let kmh: Double? = WalkEnergy.kmh(metres: distance.metres, seconds: walk.seconds)
        let kcal: String = WalkFmt.kcal(person.kcal(metres: distance.metres, kmh: kmh))
        let pace: String = kmh.map { " · " + WalkPace.of(kmh: $0).short } ?? ""
        return length + " · " + km + " كم · " + kcal + " سعرة" + pace
    }
}
