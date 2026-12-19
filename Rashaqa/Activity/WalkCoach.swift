import AVFoundation
import UIKit
import UserNotifications

/// The walk's coach: the interval changes, the goal, the Arabic voice updates, the step rhythm
/// (metronome) and the lock-screen activity. It ticks every second while a walk runs. With the
/// voice or the rhythm on, an audio session keeps the app awake in the background; interval
/// changes and a time goal are also scheduled as notifications, so they ring with the screen off.
final class WalkCoach: NSObject {
    static let shared = WalkCoach()
    static let notePrefix = "walk-coach-"
    static let personKey = "walkPerson"

    private let speech = AVSpeechSynthesizer()
    private var timer: Timer?
    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var lastPhase: WalkIntervalPhase?
    private var nextVoiceSeconds: TimeInterval = 0
    private var nextVoiceMetres: Double = 1000
    private var halfwaySaid = false
    private var slowSince: Date?
    private var lastHint = Date.distantPast
    private var lastActivityUpdate = Date.distantPast

    /// Her body, for the calories; kept so a walk resumed after a relaunch still knows it.
    var person: WalkBody? {
        didSet {
            guard let p = person else { return }
            UserDefaults.standard.set([p.kg, p.cm, p.male ? 1 : 0], forKey: WalkCoach.personKey)
        }
    }

    private var body: WalkBody {
        if let p = person { return p }
        if let a = UserDefaults.standard.array(forKey: WalkCoach.personKey) as? [Double], a.count == 3 {
            return WalkBody(kg: a[0], cm: a[1], male: a[2] > 0)
        }
        return WalkBody(kg: 60, cm: 162, male: false)
    }

    // MARK: Walk events

    func walkStarted(_ t: WalkTracker) {
        lastPhase = nil
        halfwaySaid = false
        slowSince = nil
        nextVoiceSeconds = voiceStep(t.plan)
        nextVoiceMetres = 1000
        begin(t)
        if t.plan.voice {
            say(WalkCoach.opening(t.plan))
        }
        WalkLiveActivityBridge.start(t, numbers: numbers(t))
    }

    func walkResumed(_ t: WalkTracker) {
        let secs = t.activeSeconds(at: Date())
        nextVoiceSeconds = max(nextVoiceSeconds, (secs / voiceStep(t.plan)).rounded(.down) * voiceStep(t.plan) + voiceStep(t.plan))
        begin(t)
        if t.plan.voice && secs > 5 { say("نكمل المشي. يلا!") }
        WalkLiveActivityBridge.update(t, numbers: numbers(t))
    }

    func walkPaused(_ t: WalkTracker) {
        stopTimer()
        stopAudio(keepSession: t.plan.voice)
        cancelNotes()
        if t.plan.voice { say("وقفنا مؤقتًا. خذ راحتك، وكمّل متى ما تبي.") }
        WalkLiveActivityBridge.update(t, numbers: numbers(t))
    }

    func walkStopped(_ t: WalkTracker) {
        let n = numbers(t)
        stopTimer()
        stopAudio(keepSession: t.plan.voice)
        cancelNotes()
        if t.plan.voice {
            var text: String = "انتهت المشية. " + WalkCoach.minutesText(n.seconds) + "، "
            text += StepFmt.steps(t.steps) + " خطوة، وحرقت " + Fmt.n(n.kcal) + " سعرة. أحسنت!"
            say(text, endSession: true)
        }
        WalkLiveActivityBridge.end()
    }

    /// Called every second and on every new count.
    func tick(_ t: WalkTracker) {
        guard t.isRunning, !t.isPaused else { return }
        let n = numbers(t)
        let plan = t.plan
        if plan.mode == .intervals { intervals(t, seconds: n.seconds) }
        goal(t, n)
        voice(t, n)
        rhythm(t)
        if Date().timeIntervalSince(lastActivityUpdate) >= 10 {
            lastActivityUpdate = Date()
            WalkLiveActivityBridge.update(t, numbers: n)
        }
    }

    // MARK: Numbers

    struct Numbers {
        let seconds: TimeInterval
        let metres: Double
        let kcal: Double
        let kmh: Double?
    }

    func numbers(_ t: WalkTracker, at now: Date = Date()) -> Numbers {
        let secs = t.activeSeconds(at: now)
        let d = WalkSessionMath.distance(person: body, plan: t.plan, steps: t.steps, measured: t.metres, seconds: secs)
        let v = WalkSessionMath.kmh(plan: t.plan, metres: d.metres, seconds: secs)
        let k = WalkSessionMath.kcal(person: body, plan: t.plan, metres: d.metres, seconds: secs,
                                     floorsUp: t.floorsUp, floorsDown: t.floorsDown)
        return Numbers(seconds: secs, metres: d.metres, kcal: k, kmh: v)
    }

    /// How far into the walk's goal, 0…1+; nil without a goal.
    func goalProgress(_ t: WalkTracker, _ n: Numbers) -> Double? {
        guard let g = t.plan.goal, g.value > 0 else {
            if t.plan.mode == .intervals { return n.seconds / max(1, t.plan.intervalSeconds) }
            return nil
        }
        switch g.kind {
        case .minutes: return n.seconds / 60 / g.value
        case .km: return n.metres / 1000 / g.value
        case .kcal: return n.kcal / g.value
        case .steps: return Double(t.steps) / g.value
        }
    }

    // MARK: Intervals

    private func intervals(_ t: WalkTracker, seconds: TimeInterval) {
        let phase = WalkIntervalPhase.at(seconds, plan: t.plan)
        defer { lastPhase = phase }
        guard let last = lastPhase else {
            if seconds < 3 { announce(phase, plan: t.plan) }
            return
        }
        guard last.fast != phase.fast || last.set != phase.set || last.done != phase.done else { return }
        if phase.done {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            say("خلصت المشي المتقطع، " + String(t.plan.sets) + " جولات كاملة. أحسنت! تقدر توقف أو تكمل مشي هادي.")
            if !t.goalMet && t.plan.goal == nil {
                t.goalMet = true
                Celebrations.shared.show(Celebration(kind: .goal, title: "خلصت المشي المتقطع!",
                                                     subtitle: String(t.plan.sets) + " جولات سريع وبطيء", icon: "repeat.circle.fill"))
            }
        } else {
            announce(phase, plan: t.plan)
        }
    }

    private func announce(_ phase: WalkIntervalPhase, plan: WalkPlan) {
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        let round: String = "الجولة " + String(phase.set) + " من " + String(phase.sets)
        if phase.fast {
            let minutes: String = String(plan.fastMinutes)
            say("سريع! " + round + ". " + minutes + " دقائق مشي سريع، خطوات أوسع وذراعك تتحرك.")
        } else {
            say("بطيء. " + String(plan.slowMinutes) + " دقائق مشي هادي، خذ نفس.")
        }
    }

    // MARK: Goal

    private func goal(_ t: WalkTracker, _ n: Numbers) {
        guard let g = t.plan.goal, let p = goalProgress(t, n) else { return }
        if p >= 0.5 && !halfwaySaid && p < 1 {
            halfwaySaid = true
            if t.plan.voice { say("وصلت نص الهدف. كمّل!") }
        }
        guard p >= 1, !t.goalMet else { return }
        t.goalMet = true
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        let value: String = g.kind.text(g.value) + " " + g.kind.unit
        say("وصلت هدفك، " + value + ". أحسنت!")
        Celebrations.shared.show(Celebration(kind: .goal, title: "وصلت هدف المشية!", subtitle: value,
                                             icon: "flag.checkered"))
    }

    // MARK: Voice

    private func voiceStep(_ plan: WalkPlan) -> TimeInterval {
        plan.voiceEvery == .tenMinutes ? 600 : 300
    }

    private func voice(_ t: WalkTracker, _ n: Numbers) {
        guard t.plan.voice else { return }
        switch t.plan.voiceEvery {
        case .kilometre:
            guard n.metres >= nextVoiceMetres else { return }
            let km = Int(n.metres / 1000)
            nextVoiceMetres = Double(km + 1) * 1000
            say(update(t, n, lead: "خلصت " + (km == 1 ? "أول كيلو" : String(km) + " كيلو") + ". "))
        case .fiveMinutes, .tenMinutes:
            guard n.seconds >= nextVoiceSeconds else { return }
            nextVoiceSeconds += voiceStep(t.plan)
            say(update(t, n, lead: "مرّت " + WalkCoach.minutesText(n.seconds) + ". "))
        }
    }

    private func update(_ t: WalkTracker, _ n: Numbers, lead: String) -> String {
        var text: String = lead + StepFmt.steps(t.steps) + " خطوة، "
        text += Fmt.n(n.metres / 1000, digits: 2) + " كيلو، وحرقت " + Fmt.n(n.kcal) + " سعرة."
        if let v = n.kmh {
            text += " سرعتك " + Fmt.n(v, digits: 1) + " كيلو بالساعة، " + WalkPace.of(kmh: v).title + "."
        }
        if let p = goalProgress(t, n), p < 1, t.plan.goal != nil {
            text += " باقي " + Fmt.n((1 - p) * 100) + " بالمية من هدفك."
        }
        return text
    }

    static func minutesText(_ seconds: TimeInterval) -> String {
        let m = Int((seconds / 60).rounded())
        if m == 1 { return "دقيقة" }
        if m == 2 { return "دقيقتين" }
        if m <= 10 { return String(m) + " دقائق" }
        return String(m) + " دقيقة"
    }

    static func opening(_ plan: WalkPlan) -> String {
        switch plan.mode {
        case .treadmill:
            let incline: String = Fmt.n(plan.incline)
            let speed: String = Fmt.n(plan.treadmillKmh, digits: 1)
            var text: String = "بدأنا على المشاية. ميلان " + incline + " بالمية"
            text += "، وسرعة " + speed + ". شد بطنك ولا تمسك اليدين."
            return text
        case .intervals:
            return "بدأنا المشي المتقطع، " + String(plan.sets) + " جولات. بنبدأ بالسريع."
        case .stairs:
            return "بدأنا الدرج. ضع رجلك كاملة على الدرجة، وادفع من الكعب عشان تشتغل الأرداف."
        case .free:
            return "بدأنا المشي. بالتوفيق!"
        }
    }

    // MARK: Step rhythm

    private func rhythm(_ t: WalkTracker) {
        guard Date().timeIntervalSince(lastHint) > 120 else { return }
        var slow = false
        if t.plan.metronome, let c = t.cadence {
            slow = c < Double(t.plan.cadence) - 12
        } else if t.plan.mode == .intervals, let phase = lastPhase, phase.fast, let c = t.cadence {
            slow = c < 110
        }
        guard slow else {
            slowSince = nil
            return
        }
        if slowSince == nil { slowSince = Date() }
        guard let since = slowSince, Date().timeIntervalSince(since) >= 30 else { return }
        lastHint = Date()
        slowSince = nil
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if t.plan.voice || t.plan.metronome {
            say(t.plan.metronome ? "سرّع خطواتك شوي، امشِ على الإيقاع." : "أسرع شوي، هذي الدقائق السريعة.")
        }
    }

    // MARK: Timer, audio and notifications

    private func begin(_ t: WalkTracker) {
        stopTimer()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self, weak t] _ in
            guard let self = self, let t = t else { return }
            self.tick(t)
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        if t.plan.voice || t.plan.metronome {
            startAudio(bpm: t.plan.metronome ? t.plan.cadence : nil)
        }
        scheduleNotes(t)
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func activateSession() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .spokenAudio, options: [.mixWithOthers, .duckOthers])
        try? s.setActive(true)
    }

    /// The step rhythm's click (or silence, which keeps the app awake for the voice).
    private func startAudio(bpm: Int?) {
        stopAudio(keepSession: true)
        activateSession()
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        engine.attach(player)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1) else { return }
        engine.connect(player, to: engine.mainMixerNode, format: format)
        let beat: Double = bpm.map { 60 / Double(max(60, min(200, $0))) } ?? 1
        let frames = AVAudioFrameCount(44100 * beat)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let channel = buffer.floatChannelData?[0] else { return }
        buffer.frameLength = frames
        let click = bpm == nil ? 0 : Int(44100 * 0.03)
        for i in 0..<Int(frames) {
            if i < click {
                let x = Double(i) / 44100
                channel[i] = Float(sin(2 * Double.pi * 1600 * x) * exp(-x / 0.006) * 0.8)
            } else {
                channel[i] = 0
            }
        }
        do {
            try engine.start()
            player.scheduleBuffer(buffer, at: nil, options: .loops)
            player.play()
            self.engine = engine
            self.player = player
        } catch {
            self.engine = nil
            self.player = nil
        }
    }

    private func stopAudio(keepSession: Bool) {
        player?.stop()
        engine?.stop()
        player = nil
        engine = nil
        if !keepSession && !speech.isSpeaking {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    private var endAfterSpeech = false

    private func say(_ text: String, endSession: Bool = false) {
        activateSession()
        speech.delegate = self
        endAfterSpeech = endSession
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "ar-SA")
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 0.98
        speech.speak(u)
    }

    /// Interval changes and a time goal, as notifications from now (they ring with the screen off).
    private func scheduleNotes(_ t: WalkTracker) {
        cancelNotes()
        guard !t.isDemo else { return }
        let plan = t.plan
        let secs = t.activeSeconds(at: Date())
        var notes: [(TimeInterval, String, String)] = []
        if plan.mode == .intervals {
            let changes = WalkIntervalPhase.changes(after: secs, plan: plan)
            for c in changes {
                let p = WalkIntervalPhase.at(c + 1, plan: plan)
                if p.done {
                    notes.append((c - secs, "خلصت المشي المتقطع 🎉", "أحسنت! " + String(plan.sets) + " جولات كاملة."))
                } else if p.fast {
                    var body: String = "الجولة " + String(p.set) + " من " + String(p.sets)
                    body += " · " + String(plan.fastMinutes) + " دقائق"
                    notes.append((c - secs, "مشي سريع 🔥", body))
                } else {
                    notes.append((c - secs, "مشي بطيء 🌿", "خذ نفس · " + String(plan.slowMinutes) + " دقائق"))
                }
            }
        }
        if let g = plan.goal, g.kind == .minutes, !t.goalMet {
            let left = g.value * 60 - secs
            if left > 5 { notes.append((left, "وصلت هدف المشية 🎯", Fmt.n(g.value) + " دقيقة مشي. أحسنت!")) }
        }
        guard !notes.isEmpty else { return }
        Notifier.requestAuth { _ in
            let center = UNUserNotificationCenter.current()
            for (i, n) in notes.enumerated() where n.0 > 1 {
                let c = UNMutableNotificationContent()
                c.title = n.1
                c.body = n.2
                c.sound = .default
                c.interruptionLevel = .timeSensitive
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: n.0, repeats: false)
                center.add(UNNotificationRequest(identifier: WalkCoach.notePrefix + String(i), content: c, trigger: trigger))
            }
        }
    }

    private func cancelNotes() {
        let ids = (0..<40).map { WalkCoach.notePrefix + String($0) }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }
}

extension WalkCoach: AVSpeechSynthesizerDelegate {
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        guard endAfterSpeech, !synthesizer.isSpeaking else { return }
        endAfterSpeech = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
