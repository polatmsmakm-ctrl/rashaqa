import SwiftUI

/// Above the input bar when there is no Gemini key: the assistant answers from saved answers.
struct AssistantOfflineBanner: View {
    var openSettings: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "tray.full.fill")
                .foregroundStyle(Theme.primary)
            Text(gw("أجيبكِ الآن من الإجابات المحفوظة. أضيفي مفتاح Gemini لمساعدة كاملة.",
                    "أجيبك الآن من الإجابات المحفوظة. أضف مفتاح Gemini لمساعدة كاملة."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(action: openSettings) {
                Text("إضافة المفتاح")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.borderless)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Theme.soft)
    }
}

/// The questions to tap next under a saved answer.
struct AssistantSuggestionChips: View {
    let items: [String]
    var onPick: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(items, id: \.self) { s in
                Button { onPick(s) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "questionmark.bubble")
                            .font(.caption)
                            .foregroundStyle(Theme.primary)
                        Text(s)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.primary)
                            .multilineTextAlignment(.leading)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Theme.card, in: Capsule())
                    .overlay(Capsule().stroke(Theme.primary.opacity(0.25), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
