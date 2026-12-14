import SwiftUI
import WidgetKit

// «الودجات»: previews of every widget (the real designs from Shared/) with how to add them to
// the home screen, the lock screen and, on iOS 18, the lock screen's buttons.

// MARK: - Row and screenshot hook (ProfileView)

/// The row in the profile list that opens the gallery.
struct WidgetsGalleryRow: View {
    @State private var open = false

    var body: some View {
        Button {
            open = true
        } label: {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("الودجات وشاشة القفل")
                    Text(gw("أضيفي رشاقة إلى الشاشة الرئيسية وشاشة القفل للوصول السريع",
                            "أضف رشاقة إلى الشاشة الرئيسية وشاشة القفل للوصول السريع"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            } icon: {
                Image(systemName: "square.grid.2x2.fill")
            }
        }
        .sheet(isPresented: $open) { WidgetsGalleryView() }
    }
}

/// Opens the gallery for the CI screenshots `-screen widgets` (top) and `-screen lockwidgets`
/// (scrolled to the lock screen). Attach once to ProfileView.
@MainActor
struct WidgetsGalleryScreenHook: ViewModifier {
    @State private var open = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                if Screens.take("widgets") || Screens.take("lockwidgets") {
                    Task {
                        try? await Task.sleep(nanoseconds: 600_000_000)
                        open = true
                    }
                }
            }
            .sheet(isPresented: $open) { WidgetsGalleryView() }
    }
}

// MARK: - The gallery

@MainActor
struct WidgetsGalleryView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var refreshed = false

    private var snapshot: WidgetSnapshot {
        store.demo ? WidgetSnapshot.demo : WidgetPublisher.snapshot(store)
    }

    var body: some View {
        let s = snapshot
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        GalleryIntro()
                        SectionTitle(text: "الشاشة الرئيسية")
                        HomeWidgetPreviews(s: s)
                        GallerySteps(title: "إضافة ودجة إلى الشاشة الرئيسية", icon: "apps.iphone",
                                     steps: GalleryText.homeSteps)
                        SectionTitle(text: "شاشة القفل")
                            .id("lock")
                        LockScreenPreview(s: s)
                        GallerySteps(title: "إضافة ودجة إلى شاشة القفل", icon: "lock.iphone",
                                     steps: GalleryText.lockSteps)
                        SectionTitle(text: "أزرار شاشة القفل (iOS 18)")
                        ControlsPreview()
                        GallerySteps(title: "وضع زر رشاقة مكان المصباح أو الكاميرا", icon: "button.programmable",
                                     steps: GalleryText.controlSteps)
                        SharingStatus(demo: store.demo, refreshed: $refreshed)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                }
                .onAppear {
                    if Screens.name == "lockwidgets" {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { proxy.scrollTo("lock", anchor: .top) }
                    }
                }
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("الودجات")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } }
            }
        }
    }
}

// MARK: - Texts

private enum GalleryText {
    static var homeSteps: [String] {
        [
            gw("اضغطي مطولًا على مكان فارغ في الشاشة الرئيسية حتى تهتز الأيقونات.",
               "اضغط مطولًا على مكان فارغ في الشاشة الرئيسية حتى تهتز الأيقونات."),
            gw("اضغطي «تعديل» ثم «إضافة ودجة» (أو زر + في الأعلى)، وابحثي عن «رشاقة».",
               "اضغط «تعديل» ثم «إضافة ودجة» (أو زر + في الأعلى)، وابحث عن «رشاقة»."),
            gw("مرّري بين الودجات والأحجام، ثم اضغطي «إضافة ودجة» وضعيها حيث تشائين.",
               "مرّر بين الودجات والأحجام، ثم اضغط «إضافة ودجة» وضعها حيث تشاء."),
            gw("كل ودجة تفتح الجزء الخاص بها: كوب الماء يضيف 250 مل، والخطوات تفتح المشي، والتمرين يفتح برنامجكِ.",
               "كل ودجة تفتح الجزء الخاص بها: كوب الماء يضيف 250 مل، والخطوات تفتح المشي، والتمرين يفتح برنامجك.")
        ]
    }

    static var lockSteps: [String] {
        [
            gw("اضغطي مطولًا على شاشة القفل، ثم «تخصيص» واختاري «شاشة القفل».",
               "اضغط مطولًا على شاشة القفل، ثم «تخصيص» واختر «شاشة القفل»."),
            gw("اضغطي المساحة تحت الساعة وأضيفي ودجات رشاقة الدائرية أو المستطيلة.",
               "اضغط المساحة تحت الساعة وأضف ودجات رشاقة الدائرية أو المستطيلة."),
            gw("لسطر السعرات فوق الساعة اضغطي التاريخ واختاري «رشاقة».",
               "لسطر السعرات فوق الساعة اضغط التاريخ واختر «رشاقة»."),
            gw("أيقونة «رشاقة» الدائرية تفتح التطبيق بلمسة من شاشة القفل.",
               "أيقونة «رشاقة» الدائرية تفتح التطبيق بلمسة من شاشة القفل.")
        ]
    }

    static var controlSteps: [String] {
        [
            gw("يتطلب هذا iOS 18 أو أحدث. اضغطي مطولًا على شاشة القفل ثم «تخصيص» ثم «شاشة القفل».",
               "يتطلب هذا iOS 18 أو أحدث. اضغط مطولًا على شاشة القفل ثم «تخصيص» ثم «شاشة القفل»."),
            gw("اضغطي «−» على زر المصباح أو الكاميرا في أسفل الشاشة لإزالته، ثم اضغطي «+» مكانه.",
               "اضغط «−» على زر المصباح أو الكاميرا في أسفل الشاشة لإزالته، ثم اضغط «+» مكانه."),
            gw("ابحثي عن «رشاقة» واختاري: «رشاقة» أو «تسجيل ماء» أو «مسح باركود» أو «بدء مشية».",
               "ابحث عن «رشاقة» واختر: «رشاقة» أو «تسجيل ماء» أو «مسح باركود» أو «بدء مشية»."),
            gw("يمكنكِ إضافة الأزرار نفسها إلى مركز التحكم أيضًا.",
               "يمكنك إضافة الأزرار نفسها إلى مركز التحكم أيضًا.")
        ]
    }
}

// MARK: - Intro

private struct GalleryIntro: View {
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white.opacity(0.2))
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 4) {
                Text("رشاقة في لمحة")
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                Text(gw("ودجات للشاشة الرئيسية وشاشة القفل تعرض سعراتكِ وماءكِ وخطواتكِ وتمرينكِ، وتفتح التطبيق بلمسة.",
                        "ودجات للشاشة الرئيسية وشاشة القفل تعرض سعراتك وماءك وخطواتك وتمرينك، وتفتح التطبيق بلمسة."))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.hero, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

// MARK: - Home screen previews

private enum PreviewSize {
    case small, medium, large

    var size: CGSize {
        switch self {
        case .small: return CGSize(width: 160, height: 160)
        case .medium: return CGSize(width: 338, height: 160)
        case .large: return CGSize(width: 338, height: 354)
        }
    }
}

/// A widget drawn as on the home screen: rounded, with the widget's background and margins.
private struct WidgetPreviewTile<Content: View>: View {
    let size: PreviewSize
    let style: WStyle
    let caption: String
    let content: Content

    init(_ size: PreviewSize, style: WStyle, caption: String, @ViewBuilder content: () -> Content) {
        self.size = size
        self.style = style
        self.caption = caption
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 6) {
            content
                .padding(16)
                .frame(width: size.size.width, height: size.size.height)
                .background(style.background)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .shadow(color: Color.black.opacity(0.1), radius: 8, y: 3)
            Text(caption)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }
}

private struct HomeWidgetPreviews: View {
    let s: WidgetSnapshot

    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 14) {
                WidgetPreviewTile(.small, style: .hero, caption: "اليوم") { WTodaySmall(s: s) }
                WidgetPreviewTile(.small, style: .water, caption: "الماء") { WWaterSmall(s: s) }
            }
            WidgetPreviewTile(.medium, style: .light, caption: "اليوم · متوسطة") { WTodayMedium(s: s) }
            HStack(spacing: 14) {
                WidgetPreviewTile(.small, style: .steps, caption: "الخطوات") { WStepsSmall(s: s) }
                WidgetPreviewTile(.small, style: .streak, caption: "السلسلة") { WStreakSmall(s: s) }
            }
            WidgetPreviewTile(.medium, style: s.hasWorkout ? .workout : .rest, caption: "تمرين اليوم · متوسطة") {
                WWorkoutMedium(s: s)
            }
            HStack(spacing: 14) {
                WidgetPreviewTile(.small, style: s.hasWorkout ? .workout : .rest, caption: "تمرين اليوم") {
                    WWorkoutSmall(s: s)
                }
                WidgetPreviewTile(.small, style: .hero, caption: "وصول سريع") {
                    WLauncherSmall(icon: "barcode.viewfinder", title: "مسح باركود",
                                   subtitle: s.g("أضيفي منتجًا بكاميرا الهاتف", "أضف منتجًا بكاميرا الهاتف"))
                }
            }
            WidgetPreviewTile(.medium, style: .light, caption: "وصول سريع · متوسطة") { WQuickMedium(s: s) }
            WidgetPreviewTile(.large, style: .light, caption: "اليوم · كبيرة") { WTodayLarge(s: s) }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Lock screen preview

/// A lock screen drawn in the app: the inline line, the clock, the circular and rectangular widgets
/// and two of the iOS 18 buttons at the bottom.
private struct LockScreenPreview: View {
    let s: WidgetSnapshot

    var body: some View {
        VStack(spacing: 12) {
            Text(WInlineText.line(s))
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(LockScreenPreview.clock())
                .font(.system(size: 72, weight: .bold, design: .rounded))
                .monospacedDigit()
                .environment(\.layoutDirection, .leftToRight)
            LockCirclesRow(s: s)
            HStack(spacing: 10) {
                LockRect { WKcalRectangular(s: s) }
                LockRect { WWorkoutRectangular(s: s) }
            }
            Spacer(minLength: 24)
            HStack {
                LockControlButton(icon: "drop.fill")
                Spacer()
                LockControlButton(icon: "barcode.viewfinder")
            }
        }
        .foregroundStyle(.white)
        .tint(.white)
        .padding(.horizontal, 18)
        .padding(.top, 22)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity)
        .background(WPalette.lockWallpaper)
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .environment(\.colorScheme, .dark)
        .shadow(color: Color.black.opacity(0.15), radius: 10, y: 4)
    }

    /// The time now as on the lock screen ("9:41"), Western digits.
    static func clock() -> String {
        let c = WFmt.calendar.dateComponents([.hour, .minute], from: Date())
        var h = (c.hour ?? 9) % 12
        if h == 0 { h = 12 }
        return String(h) + ":" + String(format: "%02d", c.minute ?? 41)
    }
}

private struct LockCirclesRow: View {
    let s: WidgetSnapshot

    var body: some View {
        HStack(spacing: 12) {
            LockCircle(disc: !s.hasData) { WCaloriesCircular(s: s) }
            LockCircle(disc: !s.hasData) { WStepsCircular(s: s) }
            LockCircle(disc: !s.hasData) { WWaterCircular(s: s) }
            LockCircle(disc: true) { WLaunchCircular() }
        }
    }
}

private struct LockCircle<Content: View>: View {
    let disc: Bool
    let content: Content

    init(disc: Bool, @ViewBuilder content: () -> Content) {
        self.disc = disc
        self.content = content()
    }

    var body: some View {
        ZStack {
            if disc {
                Circle().fill(Color.white.opacity(0.18))
            }
            content
        }
        .frame(width: 62, height: 62)
    }
}

private struct LockRect<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
            .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct LockControlButton: View {
    let icon: String

    var body: some View {
        ZStack {
            Circle().fill(Color.black.opacity(0.35))
            Image(systemName: icon)
                .font(.system(size: 20, weight: .semibold))
        }
        .frame(width: 50, height: 50)
    }
}

// MARK: - iOS 18 controls

private struct ControlsPreview: View {
    private struct Item: Identifiable {
        let id: String
        let icon: String
        let title: String
    }

    private let items: [Item] = [
        Item(id: "open", icon: "figure.strengthtraining.functional", title: "رشاقة"),
        Item(id: "water", icon: "drop.fill", title: "تسجيل ماء"),
        Item(id: "barcode", icon: "barcode.viewfinder", title: "مسح باركود"),
        Item(id: "walk", icon: "figure.walk", title: "بدء مشية")
    ]

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(items) { item in
                VStack(spacing: 8) {
                    ZStack {
                        Circle().fill(Theme.hero)
                        Image(systemName: item.icon)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 58, height: 58)
                    Text(item.title)
                        .font(.caption.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .card()
    }
}

// MARK: - Steps and status

private struct GallerySteps: View {
    let title: String
    let icon: String
    let steps: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon)
                .font(.headline)
                .foregroundStyle(Theme.primary)
            ForEach(Array(steps.enumerated()), id: \.offset) { pair in
                HStack(alignment: .top, spacing: 10) {
                    Text(String(pair.offset + 1))
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(Theme.primary, in: Circle())
                    Text(pair.element)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .card()
    }
}

private struct SharingStatus: View {
    let demo: Bool
    @Binding var refreshed: Bool

    private var connected: Bool { demo || WidgetStore.isAvailable }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(connected ? "الودجات متصلة ببيانات التطبيق" : "الودجات تعمل كاختصارات",
                  systemImage: connected ? "checkmark.seal.fill" : "info.circle.fill")
                .font(.headline)
                .foregroundStyle(connected ? Theme.good : Theme.carbs)
            Text(connected ? connectedText : fallbackText)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if connected && !demo {
                Button {
                    WidgetPublisher.shared.publish(force: true)
                    refreshed = true
                } label: {
                    Label(refreshed ? "تم تحديث الودجات" : "تحديث الودجات الآن",
                          systemImage: refreshed ? "checkmark" : "arrow.clockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SoftButton())
            }
        }
        .card()
    }

    private var connectedText: String {
        gw("تتحدث الأرقام تلقائيًا بعد كل تسجيل وعند الخروج من التطبيق، وتبدأ من الصفر عند منتصف الليل. قد يؤخر النظام تحديث الودجة قليلًا.",
           "تتحدث الأرقام تلقائيًا بعد كل تسجيل وعند الخروج من التطبيق، وتبدأ من الصفر عند منتصف الليل. قد يؤخر النظام تحديث الودجة قليلًا.")
    }

    private var fallbackText: String {
        gw("طريقة التثبيت الحالية لم تمنح التطبيق مساحة مشتركة مع الودجات (App Group)، لذلك تظهر الودجات بتصميم الوصول السريع وتفتح كل منها الجزء الخاص بها. عند إعادة التثبيت بطريقة تدعم App Groups ستظهر أرقام يومكِ.",
           "طريقة التثبيت الحالية لم تمنح التطبيق مساحة مشتركة مع الودجات (App Group)، لذلك تظهر الودجات بتصميم الوصول السريع وتفتح كل منها الجزء الخاص بها. عند إعادة التثبيت بطريقة تدعم App Groups ستظهر أرقام يومك.")
    }
}
