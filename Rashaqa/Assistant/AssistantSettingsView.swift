import SwiftUI

/// The Gemini key, how to get one, the model in use and what is sent to Google.
struct AssistantSettingsView: View {
    @ObservedObject var model: AssistantModel
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var keyInput = ""

    private var trimmedInput: String { keyInput.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                if store.demo {
                    Section {
                        Text("وضع العرض: المساعدة لا تتصل بالإنترنت هنا.")
                            .foregroundStyle(.secondary)
                    }
                }
                keySection
                stepsSection
                modelSection
                Section {
                    Label {
                        Text(AssistantCopy.privacy)
                    } icon: {
                        Image(systemName: "lock.shield.fill").foregroundStyle(Theme.primary)
                    }
                    Label {
                        Text(gw("لا تُحفظ المحادثة في التطبيق: تُمسح عندما تغلقين التطبيق أو تبدئين محادثة جديدة.", "لا تُحفظ المحادثة في التطبيق: تُمسح عندما تغلق التطبيق أو تبدأ محادثة جديدة."))
                    } icon: {
                        Image(systemName: "bubble.left.and.bubble.right.fill").foregroundStyle(Theme.primary)
                    }
                } header: {
                    Text("الخصوصية")
                }
            }
            .navigationTitle("إعدادات المساعد")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                }
            }
        }
    }

    private var keySection: some View {
        Section {
            if let tail = model.keyTail {
                HStack {
                    Label("المفتاح محفوظ", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(Theme.good)
                    Spacer()
                    Text("••••" + tail)
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .environment(\.layoutDirection, .leftToRight)
                }
                if model.checkingKey {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("جارٍ التحقق من المفتاح…").foregroundStyle(.secondary)
                    }
                } else if let check = model.keyCheck {
                    Text(check)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            SecureField(model.hasKey ? gw("الصقي مفتاح جديد لتغييره", "الصق مفتاحًا جديدًا لتغييره") : gw("الصقي المفتاح هنا", "الصق المفتاح هنا"), text: $keyInput)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            HStack {
                Button {
                    if let s = UIPasteboard.general.string {
                        keyInput = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                } label: {
                    Label("لصق", systemImage: "doc.on.clipboard")
                }
                .buttonStyle(.borderless)
                Spacer()
                Button {
                    model.saveKey(keyInput)
                    keyInput = ""
                    hideKeyboard()
                } label: {
                    Text("حفظ").font(.body.weight(.semibold))
                }
                .buttonStyle(.borderless)
                .disabled(trimmedInput.isEmpty)
            }
            if model.hasKey {
                Button(role: .destructive) {
                    model.deleteKey()
                } label: {
                    Label("حذف المفتاح", systemImage: "trash")
                }
            }
        } header: {
            Text("مفتاح Gemini")
        } footer: {
            Text(gw("يُحفظ المفتاح في Keychain على جهازكِ فقط، ولا يُرسَل إلا إلى Google.", "يُحفظ المفتاح في Keychain على جهازك فقط، ولا يُرسَل إلا إلى Google."))
        }
    }

    private var stepsSection: some View {
        Section {
            step(1, gw("افتحي Google AI Studio من الرابط أدناه، وسجّلي الدخول بحساب Google.", "افتح Google AI Studio من الرابط أدناه، وسجّل الدخول بحساب Google."))
            step(2, gw("اضغطي «Create API key» (إنشاء مفتاح).", "اضغط «Create API key» (إنشاء مفتاح)."))
            step(3, gw("انسخي المفتاح (يبدأ بـ AIza)، ثم عودي إلى هنا والصقيه واضغطي «حفظ».", "انسخ المفتاح (يبدأ بـ AIza)، ثم عد إلى هنا والصقه واضغط «حفظ»."))
            if let url = URL(string: "https://aistudio.google.com/apikey") {
                Link(destination: url) {
                    Label("فتح Google AI Studio", systemImage: "arrow.up.forward.square")
                }
            }
        } header: {
            Text("طريقة الحصول على مفتاح مجاني")
        } footer: {
            Text(gw("المفتاح مجاني، لكن له حد يومي للاستخدام. إذا بلغتِه، فحاولي بعد قليل أو غدًا.", "المفتاح مجاني، لكن له حد يومي للاستخدام. إذا بلغته، فحاول بعد قليل أو غدًا."))
        }
    }

    private var modelSection: some View {
        Section {
            HStack {
                Text("النموذج")
                Spacer()
                Text(model.modelName)
                    .foregroundStyle(.secondary)
                    .environment(\.layoutDirection, .leftToRight)
            }
            if model.hasKey && !store.demo {
                Button {
                    Task { await model.checkKey() }
                } label: {
                    Label("تحديث وفحص المفتاح", systemImage: "arrow.clockwise")
                }
                .disabled(model.checkingKey)
            }
        } header: {
            Text("Gemini")
        } footer: {
            Text("نختار تلقائيًا أحدث نسخة Flash من Gemini، ونراجع القائمة مرة في اليوم.")
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(String(n))
                .font(.caption.bold())
                .foregroundStyle(Color.white)
                .frame(width: 22, height: 22)
                .background(Theme.primary, in: Circle())
            Text(text)
                .font(.subheadline)
        }
        .padding(.vertical, 2)
    }
}
