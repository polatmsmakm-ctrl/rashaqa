import SwiftUI

// MARK: - Entry points for ProfileView

/// A ready List row for «حسابي»: opens the guide.
struct GuideRow: View {
    var body: some View {
        NavigationLink(destination: GuideView()) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("الدليل")
                    Text("فقدان الوزن وزيادته بأسس علمية: الأكل والتمرين.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: "book.fill").foregroundStyle(Theme.primary)
            }
            .padding(.vertical, 2)
        }
    }
}

/// For ProfileView's List (inside its NavigationStack), like ProgressPhotosScreens: opens the
/// guide for the CI screenshots `-screen guide` and `-screen guidegain` (GuideView then opens
/// the gain chapter). A List row may never be built when it is off screen, so this lives on
/// the List itself.
struct GuideScreens: ViewModifier {
    @State private var open = false
    private static var handled = false

    func body(content: Content) -> some View {
        content
            .navigationDestination(isPresented: $open) { GuideView() }
            .task {
                guard !GuideScreens.handled else { return }
                let name = Screens.name
                guard name == "guide" || name == "guidegain" else { return }
                GuideScreens.handled = true
                if name == "guide" { _ = Screens.take("guide") }
                try? await Task.sleep(nanoseconds: 500_000_000)
                open = true
            }
    }
}

// MARK: - Landing

struct GuideView: View {
    @EnvironmentObject var store: Store
    @State private var showGain = false

    /// The chapter matching her current goal, if any.
    private var currentId: String? {
        guard let goal = store.d.profile?.goal else { return nil }
        if goal == .gain { return "gain" }
        if goal == .lose || goal == .loseSlow { return "lose" }
        return nil
    }

    private var mainChapters: [GuideChapter] {
        currentId == "lose" ? [GuideLibrary.lose, GuideLibrary.gain] : [GuideLibrary.gain, GuideLibrary.lose]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(gw("دليل مختصر مبني على الأدلة العلمية لما يساعدكِ في الأكل والتمرين. اختاري دليل هدفكِ، وارجعي إلى الأساسيات المشتركة متى احتجتِ.", "دليل مختصر مبني على الأدلة العلمية لما يساعدك في الأكل والتمرين. اختر دليل هدفك، وارجع إلى الأساسيات المشتركة متى احتجت."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                ForEach(mainChapters) { c in
                    NavigationLink(destination: GuideArticleView(chapter: c)) {
                        GuideChapterCard(chapter: c, current: c.id == currentId, large: true)
                    }
                    .buttonStyle(.plain)
                }
                SectionTitle(text: "للجميع")
                NavigationLink(destination: GuideArticleView(chapter: GuideLibrary.basics)) {
                    GuideChapterCard(chapter: GuideLibrary.basics, current: false, large: false)
                }
                .buttonStyle(.plain)
                NavigationLink(destination: GuideArticleView(chapter: GuideLibrary.references)) {
                    GuideChapterCard(chapter: GuideLibrary.references, current: false, large: false)
                }
                .buttonStyle(.plain)
                Text(gw("للتثقيف العام وليس استشارة طبية. مع أي حالة صحية أو حمل أو رضاعة، استشيري الطبيب.", "للتثقيف العام وليس استشارة طبية. مع أي حالة صحية أو حمل أو رضاعة، استشر الطبيب."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle("الدليل")
        .navigationDestination(isPresented: $showGain) { GuideArticleView(chapter: GuideLibrary.gain) }
        .task {
            if Screens.take("guidegain") {
                try? await Task.sleep(nanoseconds: 500_000_000)
                showGain = true
            }
        }
    }
}

private struct GuideChapterCard: View {
    let chapter: GuideChapter
    let current: Bool
    let large: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: chapter.icon)
                .font(large ? Font.title2 : Font.title3)
                .foregroundStyle(.white)
                .frame(width: large ? 52 : 42, height: large ? 52 : 42)
                .background(GuideStyle.color(chapter.id), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 6) {
                if current {
                    Text(gw("هدفكِ الحالي", "هدفك الحالي"))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Theme.primary, in: Capsule())
                }
                Text(chapter.title)
                    .font(large ? Font.title3.bold() : Font.headline)
                    .foregroundStyle(Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(chapter.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward")
                .foregroundStyle(.tertiary)
                .padding(.top, 4)
        }
        .card(large ? 18 : 14)
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(current ? Theme.primary : Color.clear, lineWidth: 2)
        )
        .contentShape(Rectangle())
    }
}

enum GuideStyle {
    static func color(_ id: String) -> Color {
        switch id {
        case "lose": return Theme.fat
        case "gain": return Theme.primary
        case "basics": return Theme.carbs
        default: return Theme.water
        }
    }
}

// MARK: - Article

struct GuideArticleView: View {
    let chapter: GuideChapter

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    GuideArticleHeader(chapter: chapter)
                    GuideContents(items: chapter.headings) { index in
                        withAnimation { proxy.scrollTo(index, anchor: .top) }
                    }
                    ForEach(Array(chapter.blocks.enumerated()), id: \.offset) { pair in
                        GuideBlockView(block: pair.element)
                            .id(pair.offset)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle(chapter.short)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct GuideArticleHeader: View {
    let chapter: GuideChapter

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: chapter.icon)
                .font(.title)
                .foregroundStyle(.white)
            Text(chapter.title)
                .font(.title2.bold())
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            Text(chapter.subtitle)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.hero, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// «في هذا الفصل»: the headings; tapping one scrolls to it.
private struct GuideContents: View {
    let items: [GuideHeadingRef]
    var go: (Int) -> Void

    var body: some View {
        if items.count >= 3 {
            VStack(alignment: .leading, spacing: 8) {
                Text("في هذا الفصل")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.secondary)
                ForEach(items) { item in
                    Button { go(item.index) } label: {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "arrow.down.circle")
                                .foregroundStyle(Theme.primary)
                            Text(item.title)
                                .foregroundStyle(Color.primary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .font(.subheadline)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .card(14)
        }
    }
}

// MARK: - Blocks

struct GuideBlockView: View {
    let block: GuideBlock

    var body: some View {
        switch block {
        case .heading(let text):
            GuideHeadingText(text: text)
        case .paragraph(let text):
            GuideParagraph(text: text)
        case .bullets(let items):
            GuideBullets(items: items)
        case .tip(let text):
            GuideCallout(title: "نصيحة عملية", text: text, icon: "lightbulb.fill", color: Theme.good)
        case .warning(let text):
            GuideCallout(title: "تنبيه", text: text, icon: "exclamationmark.triangle.fill", color: Theme.carbs)
        case .see(let id):
            GuideSeeLink(id: id)
        case .source(let text):
            GuideSource(text: text)
        }
    }
}

private struct GuideHeadingText: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.title3.bold())
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 10)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct GuideParagraph: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.body)
            .lineSpacing(3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }
}

private struct GuideBullets: View {
    let items: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(items.enumerated()), id: \.offset) { pair in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("•")
                        .font(.body.bold())
                        .foregroundStyle(Theme.primary)
                    Text(pair.element)
                        .font(.body)
                        .lineSpacing(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
        }
        .card(14)
    }
}

private struct GuideCallout: View {
    let title: String
    let text: String
    let icon: String
    let color: Color

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .font(.headline)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(color)
                Text(text)
                    .font(.callout)
                    .lineSpacing(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct GuideSeeLink: View {
    let id: String

    var body: some View {
        if let chapter = GuideLibrary.chapter(id) {
            NavigationLink(destination: GuideArticleView(chapter: chapter)) {
                HStack(spacing: 10) {
                    Image(systemName: chapter.icon)
                        .foregroundStyle(GuideStyle.color(chapter.id))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(gw("اقرئي أيضًا", "اقرأ أيضًا"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(chapter.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.primary)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.forward")
                        .foregroundStyle(.tertiary)
                }
                .padding(14)
                .background(Theme.soft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// A reference, in English: laid out left to right.
private struct GuideSource: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.footnote)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
            .padding(12)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .environment(\.layoutDirection, .leftToRight)
    }
}
