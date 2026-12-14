import SwiftUI

/// The guided stretching mode: every hold of every side and round as a timed step of
/// GuidedSessionView (a «استعدّي» pause before each, no rest in between).
struct StretchSessionView: View {
    let title: String
    let stretches: [Stretch]

    init(title: String, stretches: [Stretch]) {
        self.title = title
        self.stretches = stretches
    }

    var body: some View {
        GuidedSessionView(title: title, steps: StretchSessionView.steps(stretches), color: Theme.upper,
                          workLabel: gw("اثبتي وتنفسي", "اثبت وتنفس"), summary: summary,
                          prepSeconds: StretchLibrary.prepSeconds)
    }

    private var summary: [String] {
        var lines: [String] = []
        if !stretches.isEmpty {
            lines.append(gw("أنهيتِ ", "أنهيت ") + StretchLibrary.countText(stretches.count) + " في نحو "
                         + StretchLibrary.minutesText(StretchLibrary.minutes(stretches)) + ".")
        }
        lines.append(gw("اشربي ماءً، وكرريها متى شعرتِ بالشد.", "اشرب ماءً، وكرّرها متى شعرت بالشد."))
        return lines
    }

    static func steps(_ stretches: [Stretch]) -> [GuidedStep] {
        var out: [GuidedStep] = []
        for s in stretches {
            let rounds = max(s.rounds, 1)
            for r in 1...rounds {
                let round: String? = rounds > 1 ? "الجولة " + Fmt.int(r) + " من " + Fmt.int(rounds) : nil
                let sides: [String?] = s.sides ? ["الجهة اليمنى", "الجهة اليسرى"] : [nil]
                for side in sides {
                    let parts: [String] = [side, round].compactMap { $0 }
                    out.append(GuidedStep(group: s.id, title: s.name,
                                          detail: parts.isEmpty ? nil : parts.joined(separator: " · "),
                                          tip: s.tip, video: s.video, seconds: max(s.hold, 1), reps: nil,
                                          restBefore: 0))
                }
            }
        }
        return out
    }
}
