import SwiftUI
import UIKit

// MARK: - The screen shown when the subscription has ended

/// Replaces the whole app until a renewal code is entered. The data stays on the phone.
struct SubscriptionEndedView: View {
    @ObservedObject var sub = Subscription.shared

    var body: some View {
        ZStack {
            Theme.hero.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 18) {
                    Image(systemName: "hourglass")
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .frame(width: 84, height: 84)
                        .background(Color.white.opacity(0.18), in: Circle())
                        .padding(.top, 40)
                    Text(sub.needsActivation ? "تفعيل التطبيق" : "انتهى الاشتراك")
                        .font(.largeTitle.bold())
                        .foregroundStyle(Color.white)
                    Text(sub.needsActivation
                         ? gw("أدخلي كود التفعيل الذي وصلكِ من المدرب. يعمل التطبيق شهرًا كاملًا من لحظة إدخال الكود.",
                              "أدخل كود التفعيل الذي وصلك من المدرب. يعمل التطبيق شهرًا كاملًا من لحظة إدخال الكود.")
                         : gw("انتهى شهركِ، ولا يمكنكِ استخدام التطبيق حتى تُدخلي كودًا جديدًا من المدرب.",
                              "انتهى شهرك، ولا يمكنك استخدام التطبيق حتى تُدخل كودًا جديدًا من المدرب."))
                        .font(.subheadline)
                        .foregroundStyle(Color.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                    if let e = sub.expiry {
                        Text("انتهى في " + Subscription.dateText(e))
                            .font(.footnote)
                            .foregroundStyle(Color.white.opacity(0.8))
                    }
                    RedeemBox()
                    .padding(18)
                    .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    Text(sub.needsActivation
                         ? gw("بياناتكِ محفوظة، وتبدئين مباشرة بعد التفعيل.", "بياناتك محفوظة، وتبدأ مباشرة بعد التفعيل.")
                         : gw("بياناتكِ محفوظة على هاتفكِ ولن تُحذف، وتعود كما هي بعد التجديد.",
                              "بياناتك محفوظة على هاتفك ولن تُحذف، وتعود كما هي بعد التجديد."))
                        .font(.footnote)
                        .foregroundStyle(Color.white.opacity(0.85))
                        .multilineTextAlignment(.center)
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }
}

// MARK: - Pieces

/// «رقم جهازك» with copy and share buttons.
struct DeviceIDBox: View {
    @ObservedObject var sub = Subscription.shared
    @State private var copied = false

    var body: some View {
        VStack(spacing: 10) {
            Text(gw("رقم جهازكِ", "رقم جهازك"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(sub.deviceID)
                .font(.system(size: 30, weight: .bold, design: .monospaced))
                .environment(\.layoutDirection, .leftToRight)
                .textSelection(.enabled)
            HStack(spacing: 10) {
                Button {
                    UIPasteboard.general.string = sub.deviceID
                    copied = true
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                } label: {
                    Label(copied ? "تم النسخ" : "نسخ", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                ShareLink(item: shareText) {
                    Label("إرسال", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var shareText: String {
        "رقم جهازي في تطبيق رشاقة: " + sub.deviceID
    }
}

/// Paste a renewal code and apply it.
struct RedeemBox: View {
    @ObservedObject var sub = Subscription.shared
    var done: (() -> Void)? = nil
    @State private var text = ""
    @State private var message: String? = nil
    @State private var ok = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(sub.needsActivation ? "كود التفعيل" : "الكود")
                .font(.headline)
            TextField("ABCD-EFGH", text: $text)
                .font(.title2.monospaced().weight(.semibold))
                .multilineTextAlignment(.center)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .environment(\.layoutDirection, .leftToRight)
                .submitLabel(.done)
                .onSubmit(apply)
                .padding(12)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            HStack(spacing: 10) {
                Button {
                    if let s = UIPasteboard.general.string { text = s }
                } label: {
                    Label("لصق", systemImage: "doc.on.clipboard")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                Button(action: apply) {
                    Text("تفعيل")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let m = message {
                Label(m, systemImage: ok ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(ok ? Theme.protein : Theme.carbs)
            }
        }
    }

    private func subtitle(_ days: Int) -> String {
        guard let e = sub.expiry else { return gw("أهلًا بكِ!", "أهلًا بك!") }
        let left = sub.daysLeft.map { "، بعد " + Subscription.daysText($0) } ?? ""
        return "ينتهي في " + Subscription.dateText(e) + left
    }

    private func apply() {
        hideKeyboard()
        switch sub.redeem(text) {
        case .success(let days):
            ok = true
            text = ""
            var m = "تم التفعيل! أُضيف " + Subscription.durationText(days)
            if let e = sub.expiry, let d = sub.daysLeft {
                m += ". ينتهي الاشتراك في " + Subscription.dateText(e) + "، بعد " + Subscription.daysText(d)
            }
            message = m + "."
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            Celebrations.shared.show(Celebration(kind: .achievement, title: "تم التفعيل",
                                                 subtitle: subtitle(days),
                                                 icon: "checkmark.seal.fill"))
            done?()
        case .failure(let e):
            ok = false
            message = e.text
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}

// MARK: - Profile

/// «الاشتراك» in the profile list. A long press on the status opens «وضع المدرب».
struct SubscriptionSection: View {
    @ObservedObject var sub = Subscription.shared
    @State private var redeeming = false
    @State private var adminKey = false
    @State private var generating = false

    var body: some View {
        Section {
            status
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onLongPressGesture(minimumDuration: 2.5) { adminKey = true }
            if sub.isAdmin {
                Button { generating = true } label: {
                    Label("إنشاء كود لهاتف معيّن", systemImage: "key.fill")
                }
            } else {
                Button { redeeming = true } label: {
                    Label("إدخال كود جديد", systemImage: "arrow.clockwise.circle.fill")
                }
            }
        } header: {
            Text("الاشتراك")
        } footer: {
            Text(sub.isAdmin
                 ? "وضع المدرب: هذا الهاتف لا ينتهي اشتراكه، ويُنشئ أكواد التجديد للعملاء."
                 : gw("كل كود يعطي شهرًا يبدأ من لحظة إدخاله، ويُضاف إلى ما تبقّى إن أدخلتِه قبل الانتهاء. الكود يُستخدم مرة واحدة فقط.",
                      "كل كود يعطي شهرًا يبدأ من لحظة إدخاله، ويُضاف إلى ما تبقّى إن أدخلته قبل الانتهاء. الكود يُستخدم مرة واحدة فقط."))
        }
        .sheet(isPresented: $redeeming) { RedeemSheet() }
        .sheet(isPresented: $adminKey) { AdminKeySheet() }
        .sheet(isPresented: $generating) { CodeGeneratorView() }
        .onAppear {
            if Screens.take("codegen") { generating = true }
        }
    }

    @ViewBuilder
    private var status: some View {
        if sub.isAdmin {
            Label("وضع المدرب · بلا انتهاء", systemImage: "crown.fill")
                .foregroundStyle(Theme.primary)
        } else if let e = sub.expiry, let d = sub.daysLeft {
            VStack(alignment: .leading, spacing: 4) {
                Label(sub.ended ? "منتهٍ" : "فعّال حتى " + Subscription.dateText(e),
                      systemImage: sub.ended ? "xmark.seal.fill" : "checkmark.seal.fill")
                    .foregroundStyle(sub.ended || sub.endingSoon ? Theme.carbs : Theme.protein)
                if !sub.ended {
                    Text("يتبقّى " + Subscription.daysText(d))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            Label("فعّال", systemImage: "checkmark.seal.fill")
                .foregroundStyle(Theme.protein)
        }
    }
}

struct RedeemSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                RedeemBox()
                    .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("إدخال كود")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } }
            }
        }
    }
}

// MARK: - Coach

/// Paste the coach key once to turn this phone into «وضع المدرب».
struct AdminKeySheet: View {
    @ObservedObject var sub = Subscription.shared
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var failed = false
    @State private var confirmRemove = false

    var body: some View {
        NavigationStack {
            Form {
                if sub.isAdmin {
                    Section {
                        Label("هذا الهاتف في وضع المدرب", systemImage: "crown.fill")
                        Button(role: .destructive) { confirmRemove = true } label: {
                            Label("إلغاء وضع المدرب من هذا الهاتف", systemImage: "xmark.circle")
                        }
                    } footer: {
                        Text("بعد الإلغاء يعود الهاتف كأي مستخدم، ويحتاج المفتاح لإعادة التفعيل.")
                    }
                } else {
                    Section {
                        TextField("RSQKEY-…", text: $text, axis: .vertical)
                            .lineLimit(2...4)
                            .font(.footnote.monospaced())
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button {
                            if let s = UIPasteboard.general.string { text = s }
                        } label: {
                            Label("لصق", systemImage: "doc.on.clipboard")
                        }
                        Button("تفعيل وضع المدرب") {
                            failed = !sub.setAdminKey(text)
                            if !failed {
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                                dismiss()
                            }
                        }
                        .disabled(text.isEmpty)
                        if failed {
                            Text("المفتاح غير صحيح لهذا التطبيق.")
                                .font(.footnote)
                                .foregroundStyle(Theme.carbs)
                        }
                    } header: {
                        Text("مفتاح المدرب")
                    } footer: {
                        Text("الصق نص ملف مفتاح المدرب. يُحفظ في Keychain على هذا الهاتف فقط. لا ترسل المفتاح لأحد: من يملكه يستطيع إنشاء أكواد اشتراك.")
                    }
                }
            }
            .navigationTitle("وضع المدرب")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } }
            }
            .confirmationDialog("إلغاء وضع المدرب؟", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("إلغاء وضع المدرب", role: .destructive) {
                    sub.removeAdminKey()
                    dismiss()
                }
            }
        }
    }
}

/// Makes a renewal code for a client's device number.
struct CodeGeneratorView: View {
    @ObservedObject var sub = Subscription.shared
    @Environment(\.dismiss) private var dismiss
    @State private var device = ""
    @State private var days = 30
    @State private var code: String? = nil
    @State private var copied = false

    private let durations = [30, 60, 90, 180, 365]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("مثال: 7KQ2-M9XD", text: $device)
                        .font(.title3.monospaced().weight(.semibold))
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .environment(\.layoutDirection, .leftToRight)
                        .onChange(of: device) { _ in code = nil; copied = false }
                    Button {
                        if let s = UIPasteboard.general.string { device = extractDevice(s) }
                    } label: {
                        Label("لصق رقم الجهاز", systemImage: "doc.on.clipboard")
                    }
                    if !device.isEmpty && SubCode.deviceBytes(device) == nil {
                        Text("رقم الجهاز 8 خانات، مثل 7KQ2-M9XD.")
                            .font(.footnote)
                            .foregroundStyle(Theme.carbs)
                    }
                } header: {
                    Text("رقم جهاز العميل")
                } footer: {
                    Text("يظهر للعميل في «حسابي ← الاشتراك»، وفي شاشة انتهاء الاشتراك.")
                }
                Section("المدة") {
                    Picker("المدة", selection: $days) {
                        ForEach(durations, id: \.self) { d in
                            Text(Subscription.durationText(d)).tag(d)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: days) { _ in code = nil; copied = false }
                }
                Section {
                    Button {
                        code = sub.makeCode(device: device, days: days)
                        copied = false
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    } label: {
                        Label("إنشاء الكود", systemImage: "key.fill")
                    }
                    .disabled(SubCode.deviceBytes(device) == nil)
                }
                if let c = code {
                    Section {
                        Text(c)
                            .font(.footnote.monospaced())
                            .textSelection(.enabled)
                            .environment(\.layoutDirection, .leftToRight)
                        Button {
                            UIPasteboard.general.string = message(c)
                            copied = true
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                        } label: {
                            Label(copied ? "تم النسخ" : "نسخ الرسالة", systemImage: copied ? "checkmark" : "doc.on.doc")
                        }
                        ShareLink(item: message(c)) {
                            Label("إرسال للعميل", systemImage: "square.and.arrow.up")
                        }
                    } header: {
                        Text("الكود")
                    } footer: {
                        Text("يعمل على هذا الجهاز فقط ولمرة واحدة، ويضيف " + Subscription.durationText(days) + " إلى اشتراك العميل من تاريخ انتهائه، أو من اليوم إن كان قد انتهى.")
                    }
                }
            }
            .navigationTitle("كود اشتراك")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } }
            }
            .onAppear {
                if (sub.demo || Screens.name == "codegen") && device.isEmpty {
                    device = "7KQ2-M9XD"
                    code = SubCode.demoCode
                }
            }
        }
    }

    private func message(_ c: String) -> String {
        "كود تجديد اشتراك رشاقة (" + Subscription.durationText(days) + "):\n"
            + "انسخ الرسالة كلها، ثم افتح التطبيق واضغط «لصق» ثم «تفعيل».\n\n" + c
    }

    /// The device number from a pasted message such as «رقم جهازي في تطبيق رشاقة: 7KQ2-M9XD».
    private func extractDevice(_ s: String) -> String {
        if let r = s.range(of: "[0-9A-Za-z]{4}-?[0-9A-Za-z]{4}", options: .regularExpression) {
            return String(s[r]).uppercased()
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    }
}

// MARK: - Today

/// A reminder on «اليوم» in the last days before the end.
struct SubscriptionReminderCard: View {
    @ObservedObject var sub = Subscription.shared
    @State private var redeeming = false

    var body: some View {
        if sub.endingSoon, let d = sub.daysLeft {
            Button { redeeming = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: "hourglass")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Theme.carbs)
                        .frame(width: 40, height: 40)
                        .background(Theme.carbs.opacity(0.14), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("يتبقّى " + Subscription.daysText(d) + " على انتهاء الاشتراك")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(gw("اطلبي كود التجديد من المدرب وأدخليه هنا.", "اطلب كود التجديد من المدرب وأدخله هنا."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.left")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .card(14)
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $redeeming) { RedeemSheet() }
        } else if !sub.isAdmin, !sub.ended, let e = sub.expiry, let d = sub.daysLeft {
            // A quiet line the rest of the month: when it ends and how many days are left.
            HStack(spacing: 6) {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundStyle(Theme.primary)
                Text("الاشتراك فعّال حتى " + Subscription.dateText(e) + " · يتبقّى " + Subscription.daysText(d))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .font(.caption)
            .padding(.horizontal, 4)
        }
    }
}
