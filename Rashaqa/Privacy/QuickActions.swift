import SwiftUI
import UIKit

// MARK: - Home-screen quick actions

/// The home-screen quick actions (long press on the app icon). They use the same action names as
/// the rashaqa:// links (Widgets/DeepLinks.swift) and only record the action in
/// `DeepLinks.shared.pending`; `QuickActionRouter` routes it.
enum QuickActions {
    static let typePrefix = "rashaqa.quick."

    /// Sets the dynamic shortcut items, worded for the person (call at launch and on background).
    static func install(demo: Bool) {
        guard !demo else { return }
        let items: [UIApplicationShortcutItem] = [
            item("water", gw("سجّلي ماء", "سجّل ماء"), "كوب 250 مل", "drop.fill"),
            item("barcode", gw("امسحي باركود", "امسح باركود"), nil, "barcode.viewfinder"),
            item("walk", gw("ابدئي مشية", "ابدأ مشية"), nil, "figure.walk"),
            item("weight", gw("سجّلي وزنكِ", "سجّل وزنك"), nil, "scalemass.fill"),
        ]
        UIApplication.shared.shortcutItems = items
    }

    private static func item(_ action: String, _ title: String, _ subtitle: String?, _ icon: String) -> UIApplicationShortcutItem {
        UIApplicationShortcutItem(type: typePrefix + action, localizedTitle: title, localizedSubtitle: subtitle,
                                  icon: UIApplicationShortcutIcon(systemImageName: icon), userInfo: nil)
    }

    /// Records a pressed shortcut. Returns false when it is not one of ours.
    @discardableResult
    static func receive(_ item: UIApplicationShortcutItem) -> Bool {
        guard item.type.hasPrefix(typePrefix) else { return false }
        let action = String(item.type.dropFirst(typePrefix.count))
        DispatchQueue.main.async { DeepLinks.shared.open(action: action) }
        return true
    }
}

/// `@UIApplicationDelegateAdaptor(QuickActionsAppDelegate.self)` in RashaqaApp: catches the quick
/// action that launched the app, and installs the scene delegate for the ones pressed later.
final class QuickActionsAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let item = options.shortcutItem { QuickActions.receive(item) }
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = QuickActionsSceneDelegate.self
        return config
    }
}

final class QuickActionsSceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        completionHandler(QuickActions.receive(shortcutItem))
    }
}

// MARK: - Routing

/// Routes `DeepLinks.shared.pending` (quick actions and rashaqa:// links, same names):
/// water → +250 ml on today with a short note; barcode → the food tab and the scanner;
/// walk → the steps screen with a new walk started; weight → a weight sheet;
/// today / workout / food → that tab. Waits while the app is locked or during onboarding.
/// Attach inside RootView to the TabView: `.modifier(QuickActionRouter(store: store, tab: $tab))`.
struct QuickActionRouter: ViewModifier {
    @ObservedObject var store: Store
    var tab: Binding<RootTab>?
    @ObservedObject private var links = DeepLinks.shared
    @ObservedObject private var lock = AppLock.shared
    @ObservedObject private var coach = CoachStore.shared
    @State private var sheet: QuickSheet? = nil
    @State private var note: String? = nil

    init(store: Store, tab: Binding<RootTab>? = nil) {
        self.store = store
        self.tab = tab
    }

    func body(content: Content) -> some View {
        content
            .onAppear { route() }
            .onChange(of: links.pending) { _ in route() }
            .onChange(of: lock.locked) { _ in route() }
            .onChange(of: coach.opened?.id) { id in
                // a coach share file opened with the app: show the coach mode with it
                guard id != nil else { return }
                coach.opened = nil
                present(.coach)
            }
            .sheet(item: $sheet) { s in
                sheetView(s)
                    .environmentObject(store)
                    .environment(\.layoutDirection, .rightToLeft)
            }
            .overlay(alignment: .top) {
                if let n = note {
                    Text(n)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Theme.water, in: Capsule())
                        .padding(.top, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
    }

    @ViewBuilder private func sheetView(_ s: QuickSheet) -> some View {
        switch s.kind {
        case .barcode:
            FoodSearchView(mode: .log(meal: Meal.current(), day: Fmt.dayKey(Date())), startScanning: true)
        case .walk:
            StepsView()
        case .weight:
            QuickWeightSheet()
        case .coach:
            CoachModeView()
        }
    }

    private func route() {
        guard links.pending != nil, !lock.locked, store.d.profile != nil else { return }
        guard let action = links.take() else { return }
        switch action {
        case "water":
            setTab(.today)
            let day = Fmt.dayKey(Date())
            store.setWater(store.water(day) + 250, day: day)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            show("أُضيف كوب ماء" + " · " + Fmt.n(Double(store.water(day)) / 1000, digits: 2) + " لتر اليوم")
        case "barcode":
            setTab(.food)
            present(.barcode)
        case "walk":
            present(.walk)
            if !store.demo && !WalkTracker.shared.isRunning {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { WalkTracker.shared.startWalk() }
            }
        case "weight":
            present(.weight)
        case "workout":
            setTab(.workouts)
        case "food":
            setTab(.food)
        default:
            setTab(.today)
        }
    }

    private func setTab(_ t: RootTab) {
        if let b = tab { b.wrappedValue = t }
    }

    /// Closes whatever sheet is open first, so the new one can show.
    private func present(_ kind: QuickSheet.Kind) {
        let top = QuickActionsPresenter.dismissAll()
        DispatchQueue.main.asyncAfter(deadline: .now() + (top ? 0.6 : 0.05)) {
            sheet = QuickSheet(kind: kind)
        }
    }

    private func show(_ text: String) {
        withAnimation { note = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            withAnimation { note = nil }
        }
    }
}

struct QuickSheet: Identifiable {
    enum Kind { case barcode, walk, weight, coach }
    let id = UUID()
    let kind: Kind
}

enum QuickActionsPresenter {
    /// Dismisses any presented screen of the main window. True when one was open.
    @MainActor
    static func dismissAll() -> Bool {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap { $0.windows }.filter { $0.windowLevel == .normal }
        guard let root = (windows.first(where: { $0.isKeyWindow }) ?? windows.first)?.rootViewController,
              root.presentedViewController != nil else { return false }
        root.dismiss(animated: true)
        return true
    }
}

/// Logging the weight from a quick action (the profile's own weight sheet is private).
struct QuickWeightSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var kg = 0.0
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NumberField(placeholder: "0", value: $kg)
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .padding(.vertical, 8)
                } footer: {
                    Text("كيلوغرام. أفضل وقت: الصباح بعد دخول الحمّام وقبل الفطور.")
                }
                Section {
                    DatePicker("التاريخ", selection: $date, in: ...Date(), displayedComponents: .date)
                }
            }
            .navigationTitle("تسجيل الوزن")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        store.addWeight(kg, day: Fmt.dayKey(date))
                        dismiss()
                    }
                    .disabled(kg < 25 || kg > 300)
                }
            }
            .onAppear { if kg == 0 { kg = store.d.weights.last?.kg ?? store.d.profile?.weight ?? 60 } }
        }
        .presentationDetents([.medium])
    }
}
