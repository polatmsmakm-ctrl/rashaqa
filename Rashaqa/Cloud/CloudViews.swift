import SwiftUI

/// «الحساب والنسخ الاحتياطي» in «حسابي».
@MainActor
struct CloudAccountSection: View {
    @ObservedObject var cloud: CloudSync

    init(cloud: CloudSync) {
        _cloud = ObservedObject(wrappedValue: cloud)
    }

    var body: some View {
        Section {
            if cloud.isSignedIn {
                signedIn
            } else if cloud.isAvailable {
                signedOut
            } else {
                notConfigured
            }
            statusRow
        } header: {
            Text("الحساب والنسخ الاحتياطي")
        } footer: {
            footer
        }
    }

    @ViewBuilder
    private var signedIn: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.icloud.fill")
                .font(.title2)
                .foregroundStyle(Theme.good)
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text(cloud.email ?? "")
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)
                lastBackup
            }
        }
        .padding(.vertical, 4)
        .id("account")
        if cloud.offer != nil && !cloud.offerOnPage && !cloud.offerInSheet {
            Button { cloud.offerOnPage = true } label: {
                Label(gw("لديكِ نسخة محفوظة في حسابكِ تنتظر قراركِ", "لديك نسخة محفوظة في حسابك تنتظر قرارك"), systemImage: "exclamationmark.icloud.fill")
                    .foregroundStyle(Theme.carbs)
            }
        }
        Button { cloud.startBackup() } label: {
            Label("نسخ احتياطي الآن", systemImage: "icloud.and.arrow.up")
        }
        .disabled(cloud.status.isBusy)
        Button { cloud.startRestore() } label: {
            Label("استرجاع من الحساب", systemImage: "icloud.and.arrow.down")
        }
        .disabled(cloud.status.isBusy)
        Button { cloud.confirmSignOut = true } label: {
            Label("تسجيل الخروج", systemImage: "rectangle.portrait.and.arrow.right")
        }
        .disabled(cloud.status.isBusy)
        Button(role: .destructive) { cloud.confirmDelete = true } label: {
            Label("حذف الحساب", systemImage: "person.crop.circle.badge.xmark")
        }
        .disabled(cloud.status.isBusy)
    }

    private var lastBackup: some View {
        let last = cloud.lastSync
        return TimelineView(.periodic(from: Date(), by: 30)) { context in
            Text(CloudFmt.lastBackup(last, now: context.date))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var signedOut: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(gw("احفظي تقدّمكِ في حساب", "احفظ تقدّمك في حساب")).font(.headline)
            } icon: {
                Image(systemName: "icloud.and.arrow.up").foregroundStyle(Theme.primary)
            }
            Text(gw("أنشئي حسابًا لكي يُحفظ تقدّمكِ كله: الأكل والأوزان والتمارين والقياسات، وتستعيديه على أي جهاز.", "أنشئ حسابًا لكي يُحفظ تقدّمك كله: الأكل والأوزان والتمارين والقياسات، وتستعيده على أي جهاز."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .id("account")
        Button { cloud.sheet = .signUp } label: {
            Label("إنشاء حساب", systemImage: "person.crop.circle.badge.plus")
        }
        Button { cloud.sheet = .signIn } label: {
            Label("تسجيل الدخول", systemImage: "person.crop.circle")
        }
    }

    @ViewBuilder
    private var notConfigured: some View {
        HStack(spacing: 12) {
            Image(systemName: "icloud.slash")
                .font(.title2)
                .foregroundStyle(.secondary)
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text("الحساب غير مفعّل بعد").font(.headline)
                Text(gw("يعمل حفظ تقدّمكِ في حساب بمجرد ربط التطبيق بالخادم.", "يعمل حفظ تقدّمك في حساب بمجرد ربط التطبيق بالخادم."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .id("account")
        Button { cloud.sheet = .server } label: {
            Label("إعدادات الخادم", systemImage: "server.rack")
        }
        .font(.subheadline)
    }

    @ViewBuilder
    private var statusRow: some View {
        if let text = cloud.status.busyText {
            HStack(spacing: 10) {
                ProgressView()
                Text(text).font(.subheadline).foregroundStyle(.secondary)
            }
        } else if let text = cloud.status.errorText {
            Label {
                Text(text)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
            }
            .font(.footnote)
            .foregroundStyle(Theme.carbs)
        } else if let text = cloud.status.doneText {
            Label {
                Text(text)
            } icon: {
                Image(systemName: "checkmark.circle.fill")
            }
            .font(.footnote)
            .foregroundStyle(Theme.good)
        }
    }

    @ViewBuilder
    private var footer: some View {
        if cloud.isAvailable {
            VStack(alignment: .leading, spacing: 6) {
                if cloud.isSignedIn {
                    Text(gw("يُحفظ تلقائيًا بعد كل تعديل، وكلما خرجتِ من التطبيق.", "يُحفظ تلقائيًا بعد كل تعديل، وكلما خرجت من التطبيق."))
                }
                Button("إعدادات الخادم") { cloud.sheet = .server }
                    .font(.caption)
            }
        }
    }
}

/// Shows the account sheets, the "restore or keep" question and the confirmations.
/// Attached once to each page that offers the account (حسابي and the first onboarding page).
@MainActor
struct CloudPresenter: ViewModifier {
    @ObservedObject var cloud: CloudSync
    @State private var deletePassword = ""

    init(cloud: CloudSync) {
        _cloud = ObservedObject(wrappedValue: cloud)
    }

    func body(content: Content) -> some View {
        content
            .sheet(item: $cloud.sheet) { which in
                switch which {
                case .signIn:
                    AccountView(cloud: cloud, signUp: false)
                case .signUp:
                    AccountView(cloud: cloud, signUp: true)
                case .server:
                    CloudServerView(cloud: cloud)
                }
            }
            .alert(gw("نسخة محفوظة في حسابكِ", "نسخة محفوظة في حسابك"), isPresented: $cloud.offerOnPage, presenting: cloud.offer) { offer in
                CloudPrompts.offerButtons(offer, cloud: cloud)
            } message: { offer in
                Text(CloudPrompts.offerMessage(offer))
            }
            .confirmationDialog("تسجيل الخروج؟", isPresented: $cloud.confirmSignOut, titleVisibility: .visible) {
                Button("تسجيل الخروج", role: .destructive) { cloud.finishAndSignOut() }
            } message: {
                Text(gw("تبقى بياناتكِ على هذا الجهاز، لكن لن تُحفظ نسخ جديدة حتى تسجّلي الدخول مرة أخرى.", "تبقى بياناتك على هذا الجهاز، لكن لن تُحفظ نسخ جديدة حتى تسجّل الدخول مرة أخرى."))
            }
            .alert("حذف الحساب نهائيًا؟", isPresented: $cloud.confirmDelete) {
                SecureField("كلمة السر", text: $deletePassword)
                Button("حذف الحساب", role: .destructive) {
                    let pw = deletePassword
                    deletePassword = ""
                    cloud.startDelete(password: pw)
                }
                Button("إلغاء", role: .cancel) { deletePassword = "" }
            } message: {
                Text(gw("سيُحذف حسابكِ ونسختكِ المحفوظة من الخادم نهائيًا، وتبقى البيانات التي على هذا الجهاز. اكتبي كلمة السر للتأكيد.", "سيُحذف حسابك ونسختك المحفوظة من الخادم نهائيًا، وتبقى البيانات التي على هذا الجهاز. اكتب كلمة السر للتأكيد."))
            }
    }
}

/// «عندي حساب — رجّعي بياناتي» under the start button of onboarding.
@MainActor
struct CloudOnboardingLink: View {
    @ObservedObject var cloud: CloudSync

    init(cloud: CloudSync) {
        _cloud = ObservedObject(wrappedValue: cloud)
    }

    var body: some View {
        if cloud.isAvailable && !cloud.demoLook {
            VStack(spacing: 4) {
                Button { cloud.restoreFromOnboarding() } label: {
                    HStack(spacing: 8) {
                        if cloud.status.isBusy {
                            ProgressView()
                        }
                        Text("لديّ حساب — استرجاع بياناتي")
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 40)
                }
                .foregroundStyle(Theme.primary)
                .disabled(cloud.status.isBusy)
                if let text = cloud.status.errorText ?? cloud.status.doneText {
                    Text(text)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 6)
            .frame(maxWidth: 560)
        }
    }
}

/// The advanced screen: which Firebase project the account uses, and a connection test.
@MainActor
struct CloudServerView: View {
    @ObservedObject var cloud: CloudSync
    @Environment(\.dismiss) private var dismiss
    @State private var apiKey = CloudConfig.apiKey
    @State private var projectId = CloudConfig.projectId
    @State private var testing = false
    @State private var checks: [CloudCheck] = []

    init(cloud: CloudSync) {
        _cloud = ObservedObject(wrappedValue: cloud)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    field("apiKey", placeholder: "AIzaSy…", text: $apiKey)
                    field("projectId", placeholder: "rashaqa-1a2b3", text: $projectId)
                } header: {
                    Text("مشروع Firebase")
                } footer: {
                    Text(gw("من Firebase console ← Project settings ← General ← Your apps ← تطبيق الويب: انسخي قيمة apiKey وقيمة projectId. القيمتان ليستا سرّيتين، والحماية تأتي من قواعد Firestore.", "من Firebase console ← Project settings ← General ← Your apps ← تطبيق الويب: انسخ قيمة apiKey وقيمة projectId. القيمتان ليستا سرّيتين، والحماية تأتي من قواعد Firestore."))
                }
                Section {
                    Button { test() } label: {
                        HStack {
                            Label("تجربة الاتصال", systemImage: "antenna.radiowaves.left.and.right")
                            Spacer()
                            if testing {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(testing)
                    ForEach(checks) { check in
                        Label {
                            Text(check.text).font(.subheadline)
                        } icon: {
                            Image(systemName: check.ok ? "checkmark.circle.fill" : "xmark.octagon.fill")
                                .foregroundStyle(check.ok ? Theme.good : Theme.carbs)
                        }
                    }
                }
                if CloudConfig.hasOverride && CloudConfig.hasBuiltIn {
                    Section {
                        Button("العودة إلى الإعدادات المدمجة في التطبيق") {
                            if CloudConfig.useBuiltIn() { cloud.configChanged() }
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle("إعدادات الخادم")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") { save() }
                }
            }
        }
    }

    private func field(_ title: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            TextField(placeholder, text: text)
                .font(.callout.monospaced())
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .environment(\.layoutDirection, .leftToRight)
        }
        .padding(.vertical, 2)
    }

    private func test() {
        hideKeyboard()
        testing = true
        checks = []
        let key = CloudConfig.clean(apiKey)
        let project = CloudConfig.clean(projectId)
        Task { @MainActor in
            let result = await CloudDiagnostics.run(apiKey: key, projectId: project)
            checks = result
            testing = false
        }
    }

    private func save() {
        hideKeyboard()
        if CloudConfig.save(apiKey: apiKey, projectId: projectId) {
            cloud.configChanged()
        }
        dismiss()
    }
}
