import Foundation

/// One piece of a guide article. The text is Modern Standard Arabic, addressed to her.
enum GuideBlock {
    case heading(String)
    case paragraph(String)
    case bullets([String])
    /// A «نصيحة عملية» box.
    case tip(String)
    /// A «تنبيه» box (safety).
    case warning(String)
    /// A link card to another chapter, by its id.
    case see(String)
    /// A reference in English, shown left to right.
    case source(String)
}

struct GuideChapter: Identifiable {
    let id: String
    let title: String
    /// Short form for the navigation bar.
    let short: String
    let subtitle: String
    let icon: String
    let blocks: [GuideBlock]

    /// The headings, in order, with their index in `blocks` (for the contents list).
    var headings: [GuideHeadingRef] {
        var out: [GuideHeadingRef] = []
        for (i, b) in blocks.enumerated() {
            if case .heading(let t) = b { out.append(GuideHeadingRef(index: i, title: t)) }
        }
        return out
    }
}

struct GuideHeadingRef: Identifiable {
    let index: Int
    let title: String
    var id: Int { index }
}

enum GuideLibrary {
    static var basics: GuideChapter { GuideChapter(
        id: "basics",
        title: "أساسيات مشتركة",
        short: "أساسيات مشتركة",
        subtitle: "الطاقة والبروتين، التمرين، النوم، المكملات، وما يخص المرأة.",
        icon: "square.grid.2x2.fill",
        blocks: GuideBasics.blocks()) }

    static var lose: GuideChapter { GuideChapter(
        id: "lose",
        title: "دليل فقدان الوزن",
        short: "فقدان الوزن",
        subtitle: gw("عجز معتدل في السعرات، بروتين عالٍ، وتمرين مقاومة يحفظ عضلاتكِ.", "عجز معتدل في السعرات، بروتين عالٍ، وتمرين مقاومة يحفظ عضلاتك."),
        icon: "arrow.down.circle.fill",
        blocks: GuideLose.blocks()) }

    static var gain: GuideChapter { GuideChapter(
        id: "gain",
        title: "دليل زيادة الوزن مع الحفاظ على العضلات",
        short: "زيادة الوزن",
        subtitle: "فائض صغير في السعرات وتمرين متدرّج، لتزيد العضلات لا الدهون.",
        icon: "arrow.up.circle.fill",
        blocks: GuideGain.blocks()) }

    static var references: GuideChapter { GuideChapter(
        id: "refs",
        title: "المراجع",
        short: "المراجع",
        subtitle: "الدراسات والتوصيات العلمية التي بُني عليها الدليل.",
        icon: "books.vertical.fill",
        blocks: GuideReferences.blocks()) }

    static var all: [GuideChapter] { [lose, gain, basics, references] }

    static func chapter(_ id: String) -> GuideChapter? {
        all.first { $0.id == id }
    }
}
