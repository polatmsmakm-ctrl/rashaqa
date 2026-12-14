import SwiftUI

/// Create an account or sign in with email and password.
@MainActor
struct AccountView: View {
    @ObservedObject var cloud: CloudSync
    @State private var signUp: Bool
    @State private var email = ""
    @State private var password = ""
    @State private var confirm = ""
    @State private var reveal = false
    @State private var working = false
    @State private var problem: String? = nil
    @State private var info: String? = nil
    /// Shown instead of the form once signed in, when there is something to tell her.
    @State private var notice: String? = nil
    @State private var noticeOK = true
    @FocusState private var focus: Field?

    private enum Field: Hashable {
        case email, password, confirm
    }

    init(cloud: CloudSync, signUp: Bool) {
        _cloud = ObservedObject(wrappedValue: cloud)
        _signUp = State(initialValue: signUp)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let notice {
                    noticeSections(notice)
                } else {
                    formSections
                }
            }
            .navigationTitle(signUp ? "إنشاء حساب" : "تسجيل الدخول")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(notice == nil ? "إلغاء" : "إغلاق") { close() }
                        .disabled(working)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("تم") { hideKeyboard() }
                }
            }
            .alert(gw("نسخة محفوظة في حسابكِ", "نسخة محفوظة في حسابك"), isPresented: $cloud.offerInSheet, presenting: cloud.offer) { offer in
                CloudPrompts.offerButtons(offer, cloud: cloud)
            } message: { offer in
                Text(CloudPrompts.offerMessage(offer))
            }
        }
        .interactiveDismissDisabled(working)
    }

    // MARK: the form

    @ViewBuilder
    private var formSections: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: signUp ? "person.crop.circle.badge.plus" : "person.crop.circle.badge.checkmark")
                    .font(.system(size: 40))
                    .foregroundStyle(Theme.primary)
                Text(signUp
                     ? gw("أنشئي حسابكِ ببريدكِ الإلكتروني وكلمة سر، وسيُحفظ تقدّمكِ كله تلقائيًا: الأكل والأوزان والتمارين والقياسات.", "أنشئ حسابك ببريدك الإلكتروني وكلمة سر، وسيُحفظ تقدّمك كله تلقائيًا: الأكل والأوزان والتمارين والقياسات.")
                     : gw("سجّلي الدخول بحسابكِ لنستعيد بياناتكِ المحفوظة على هذا الجهاز.", "سجّل الدخول بحسابك لنستعيد بياناتك المحفوظة على هذا الجهاز."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 6)
        }

        Section {
            TextField("البريد الإلكتروني", text: $email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focus, equals: Field.email)
                .submitLabel(SubmitLabel.next)
                .onSubmit { focus = Field.password }
            HStack(spacing: 10) {
                Group {
                    if reveal {
                        TextField("كلمة السر", text: $password)
                    } else {
                        SecureField("كلمة السر", text: $password)
                    }
                }
                .textContentType(signUp ? UITextContentType.newPassword : UITextContentType.password)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focus, equals: Field.password)
                .submitLabel(signUp ? SubmitLabel.next : SubmitLabel.go)
                .onSubmit {
                    if signUp { focus = Field.confirm } else { submit() }
                }
                Button { reveal.toggle() } label: {
                    Image(systemName: reveal ? "eye.slash" : "eye")
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(reveal ? "إخفاء كلمة السر" : "إظهار كلمة السر")
            }
            if signUp {
                Group {
                    if reveal {
                        TextField("تأكيد كلمة السر", text: $confirm)
                    } else {
                        SecureField("تأكيد كلمة السر", text: $confirm)
                    }
                }
                .textContentType(UITextContentType.newPassword)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focus, equals: Field.confirm)
                .submitLabel(SubmitLabel.go)
                .onSubmit { submit() }
            }
        } footer: {
            if signUp {
                Text("كلمة السر من 6 حروف أو أرقام على الأقل.")
            }
        }

        if let problem {
            Section {
                Label {
                    Text(problem)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                }
                .font(.subheadline)
                .foregroundStyle(Theme.carbs)
            }
        }

        if let info {
            Section {
                Label {
                    Text(info)
                } icon: {
                    Image(systemName: "envelope.fill")
                }
                .font(.subheadline)
                .foregroundStyle(Theme.good)
            }
        }

        Section {
            Button {
                submit()
            } label: {
                HStack(spacing: 8) {
                    if working {
                        ProgressView().tint(Color.white)
                    }
                    Text(signUp ? "إنشاء الحساب" : "دخول")
                }
            }
            .buttonStyle(FilledButton())
            .disabled(working)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }

        Section {
            if !signUp {
                Button(gw("نسيتِ كلمة السر؟", "نسيت كلمة السر؟")) { forgot() }
                    .disabled(working)
            }
            Button(signUp ? gw("لديكِ حساب؟ سجّلي الدخول", "لديك حساب؟ سجّل الدخول") : gw("ليس لديكِ حساب؟ أنشئي حسابًا جديدًا", "ليس لديك حساب؟ أنشئ حسابًا جديدًا")) {
                withAnimation { signUp.toggle() }
                problem = nil
                info = nil
                confirm = ""
            }
            .disabled(working)
        }
    }

    @ViewBuilder
    private func noticeSections(_ text: String) -> some View {
        Section {
            VStack(spacing: 14) {
                Image(systemName: noticeOK ? "checkmark.circle.fill" : "exclamationmark.icloud.fill")
                    .font(.system(size: 46))
                    .foregroundStyle(noticeOK ? Theme.good : Theme.carbs)
                Text(text)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
        }
        Section {
            Button("حسنًا") { close() }
                .buttonStyle(FilledButton())
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        }
    }

    // MARK: actions

    private func close() {
        cloud.sheet = nil
    }

    private func submit() {
        guard !working else { return }
        hideKeyboard()
        problem = nil
        info = nil
        let mail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard AccountView.looksLikeEmail(mail) else {
            problem = gw("اكتبي بريدًا إلكترونيًا صحيحًا.", "اكتب بريدًا إلكترونيًا صحيحًا.")
            return
        }
        if signUp {
            guard password.count >= 6 else {
                problem = "يجب أن تتكوّن كلمة السر من 6 حروف أو أرقام على الأقل."
                return
            }
            guard confirm == password else {
                problem = "تأكيد كلمة السر لا يطابق كلمة السر."
                return
            }
        } else if password.isEmpty {
            problem = gw("اكتبي كلمة السر.", "اكتب كلمة السر.")
            return
        }
        working = true
        let pw = password
        let creating = signUp
        let c = cloud
        Task { @MainActor in
            do {
                let outcome: CloudSync.Outcome
                if creating {
                    outcome = try await c.signUp(email: mail, password: pw)
                } else {
                    outcome = try await c.signIn(email: mail, password: pw)
                }
                working = false
                finish(outcome, creating: creating)
            } catch {
                working = false
                problem = CloudError.text(error)
            }
        }
    }

    private func finish(_ outcome: CloudSync.Outcome, creating: Bool) {
        password = ""
        confirm = ""
        switch outcome {
        case .restored, .backedUp:
            close()
        case .needsChoice:
            break  // the alert asks her which data to keep
        case .nothingYet:
            noticeOK = true
            notice = creating
                ? gw("أُنشئ حسابكِ! أكملي التسجيل وسيُحفظ تقدّمكِ تلقائيًا.", "أُنشئ حسابك! أكمل التسجيل وسيُحفظ تقدّمك تلقائيًا.")
                : gw("دخلتِ إلى حسابكِ، لكن لا توجد فيه نسخة محفوظة بعد. أكملي التسجيل وسيُحفظ تقدّمكِ تلقائيًا.", "دخلت إلى حسابك، لكن لا توجد فيه نسخة محفوظة بعد. أكمل التسجيل وسيُحفظ تقدّمك تلقائيًا.")
        case .failed(let message):
            noticeOK = false
            notice = (creating ? gw("أُنشئ حسابكِ", "أُنشئ حسابك") : gw("دخلتِ إلى حسابكِ", "دخلت إلى حسابك"))
                + "، لكن تعذّر الوصول إلى النسخة الاحتياطية الآن:\n" + message
                + "\nسنحاول مرة أخرى تلقائيًا."
        }
    }

    private func forgot() {
        hideKeyboard()
        problem = nil
        info = nil
        let mail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard AccountView.looksLikeEmail(mail) else {
            problem = gw("اكتبي بريدكِ الإلكتروني في الأعلى أولًا، ثم اضغطي «نسيتِ كلمة السر؟».", "اكتب بريدك الإلكتروني في الأعلى أولًا، ثم اضغط «نسيت كلمة السر؟».")
            return
        }
        working = true
        let c = cloud
        Task { @MainActor in
            do {
                try await c.resetPassword(email: mail)
                working = false
                info = "أرسلنا رابط تغيير كلمة السر إلى " + mail + gw(". تفقّدي بريدكِ، ومجلد Spam أيضًا.", ". تفقّد بريدك، ومجلد Spam أيضًا.")
            } catch {
                working = false
                problem = CloudError.text(error)
            }
        }
    }

    static func looksLikeEmail(_ s: String) -> Bool {
        let parts = s.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, !s.contains(" ") else { return false }
        let domain = parts[1]
        return domain.contains(".") && !domain.hasPrefix(".") && !domain.hasSuffix(".")
    }
}

/// The "restore or keep" question, shared by the account sheet and the pages under it.
@MainActor
enum CloudPrompts {
    static func offerMessage(_ offer: CloudRestoreOffer) -> String {
        var s = gw("لديكِ نسخة محفوظة", "لديك نسخة محفوظة")
        if let d = offer.backup.updated { s += " بتاريخ " + CloudFmt.stamp(d) }
        s += gw("، هل تريدين استرجاعها؟ (ستُستبدل البيانات التي على الجهاز)", "، هل تريد استرجاعها؟ (ستُستبدل البيانات التي على الجهاز)")
        if offer.kind == .afterSignIn {
            s += gw("\n\nوإذا أبقيتِ بيانات هذا الجهاز، فستُحفظ هي في حسابكِ بدلًا من النسخة القديمة.", "\n\nوإذا أبقيت بيانات هذا الجهاز، فستُحفظ هي في حسابك بدلًا من النسخة القديمة.")
        }
        return s
    }

    @ViewBuilder
    static func offerButtons(_ offer: CloudRestoreOffer, cloud: CloudSync) -> some View {
        if offer.kind == .afterSignIn {
            Button("استرجاع النسخة المحفوظة", role: .destructive) { cloud.acceptOffer() }
            Button("إبقاء بيانات هذا الجهاز", role: .cancel) { cloud.declineOffer() }
        } else {
            Button("استرجاع", role: .destructive) { cloud.acceptOffer() }
            Button("إلغاء", role: .cancel) { cloud.declineOffer() }
        }
    }
}
