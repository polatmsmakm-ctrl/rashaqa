import SwiftUI
import PhotosUI

// MARK: - Floating button

/// The round sparkles button above the tab bar (bottom left in right-to-left) that opens the assistant.
struct AssistantLauncher: View {
    /// The tab on screen. On the workouts tab the button sits higher, clear of the rest-timer bar.
    var tab: RootTab = .today
    @State private var show = false

    private var lift: CGFloat { tab == RootTab.workouts ? 80 : 0 }

    var body: some View {
        Button { show = true } label: {
            Image(systemName: "sparkles")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Color.white)
                .frame(width: 54, height: 54)
                .background(Theme.primary, in: Circle())
                .shadow(color: Color.black.opacity(0.18), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("المساعد")
        .padding(.trailing, 16)
        .padding(.bottom, 49 + 12 + lift)   // the tab bar is 49 pt above the safe area
        .animation(.easeInOut(duration: 0.2), value: lift)
        .ignoresSafeArea(.keyboard)
        .sheet(isPresented: $show) {
            AssistantView(model: AssistantModel.shared)
        }
        .onAppear {
            if Screens.take("assistant") || Screens.take("offline") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { show = true }
            }
        }
    }
}

// MARK: - Chat

enum AssistantSuggestions {
    static let photo = "صوّرتُ ملصق منتج، أضيفيه"
    static let all = [
        "كم تبقّى لي من السعرات اليوم؟",
        "سجّلي لي كوب حليب في الفطور",
        "أعدّي لي قائمة مشتريات الأسبوع",
        "استبدلي غداء اليوم بطبق فيه بروتين أكثر",
        photo,
        "ما تمريني اليوم؟",
    ]
}

struct AssistantView: View {
    @ObservedObject var model: AssistantModel
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var input = ""
    @State private var attachment: UIImage?
    @State private var showSettings = false
    @State private var showCamera = false
    @State private var showLibrary = false
    @State private var pickerItem: PhotosPickerItem?

    private var ready: Bool { model.hasKey || store.demo }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                chat
                if !model.hasKey && (!store.demo || Screens.name == "offline") {
                    // without a key the assistant answers from its saved answers
                    AssistantOfflineBanner { showSettings = true }
                }
                inputBar
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("المساعد")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إغلاق") { dismiss() }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button { model.newChat() } label: {
                        Label("محادثة جديدة", systemImage: "square.and.pencil")
                    }
                    .disabled(model.messages.isEmpty)
                    Button { showSettings = true } label: {
                        Label("الإعدادات", systemImage: "gearshape")
                    }
                }
            }
            .sheet(isPresented: $showSettings) {
                AssistantSettingsView(model: model)
            }
            .fullScreenCover(isPresented: $showCamera) {
                AssistantCameraPicker { image in
                    if let image { attachment = image }
                    showCamera = false
                }
                .ignoresSafeArea()
            }
            .photosPicker(isPresented: $showLibrary, selection: $pickerItem, matching: .images)
            .onChange(of: pickerItem) { item in
                loadPicked(item)
            }
            .onAppear {
                model.loadDemo(store: store)
            }
        }
    }

    private var chat: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 14) {
                    if model.messages.isEmpty {
                        AssistantWelcome { pick($0) }
                    }
                    ForEach(model.messages) { m in
                        AssistantMessageRow(message: m,
                                            onUndo: { a in model.undo(a, in: m.id, store: store) },
                                            onRetry: { model.retry(m.id, store: store) },
                                            onSuggest: { s in model.send(s, image: nil, store: store) })
                            .id(m.id)
                    }
                    if model.busy {
                        AssistantTypingRow(status: model.status)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: model.messages.count) { _ in scrollDown(proxy) }
            .onChange(of: model.busy) { _ in scrollDown(proxy) }
            .onAppear { scrollDown(proxy, animated: false) }
        }
    }

    private func scrollDown(_ proxy: ScrollViewProxy, animated: Bool = true) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            if animated {
                withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo("bottom", anchor: .bottom) }
            } else {
                proxy.scrollTo("bottom", anchor: .bottom)
            }
        }
    }

    // MARK: input

    private var canSend: Bool {
        !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || attachment != nil
    }

    private var inputBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let img = attachment {
                ZStack(alignment: .topLeading) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Button { attachment = nil } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Color.white)
                            .frame(width: 22, height: 22)
                            .background(Color.black.opacity(0.6), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .offset(x: -6, y: -6)
                    .accessibilityLabel("حذف الصورة")
                }
                .padding(.top, 6)
            }
            HStack(alignment: .bottom, spacing: 8) {
                photoMenu
                TextField(gw("اكتبي رسالتكِ…", "اكتب رسالتك…"), text: $input, axis: .vertical)
                    .lineLimit(1...5)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                sendButton
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private var photoMenu: some View {
        Menu {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button { showCamera = true } label: {
                    Label("الكاميرا", systemImage: "camera")
                }
            }
            Button { showLibrary = true } label: {
                Label("من الصور", systemImage: "photo.on.rectangle")
            }
        } label: {
            Image(systemName: "camera.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.primary)
                .frame(width: 40, height: 40)
                .background(Theme.soft, in: Circle())
        }
        .disabled(model.busy)
        .accessibilityLabel("إرفاق صورة")
    }

    private var sendButton: some View {
        Button {
            if model.busy { model.stop() } else { send() }
        } label: {
            Image(systemName: model.busy ? "stop.fill" : "arrow.up")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Color.white)
                .frame(width: 40, height: 40)
                .background(model.busy || canSend ? Theme.primary : Color.gray.opacity(0.4), in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(!model.busy && !canSend)
        .accessibilityLabel(model.busy ? "إيقاف" : "إرسال")
    }

    private func send() {
        let text = input
        let image = attachment
        input = ""
        attachment = nil
        model.send(text, image: image, store: store)
    }

    private func pick(_ suggestion: String) {
        if suggestion == AssistantSuggestions.photo && !ready {
            showSettings = true
            return
        }
        if suggestion == AssistantSuggestions.photo && !store.demo {
            input = suggestion
            showLibrary = true
        } else {
            model.send(suggestion, image: nil, store: store)
        }
    }

    private func loadPicked(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            let data = try? await item.loadTransferable(type: Data.self)
            if let d = data, let img = UIImage(data: d) { attachment = img }
            pickerItem = nil
        }
    }
}

// MARK: - Pieces

struct AssistantAvatar: View {
    var body: some View {
        Image(systemName: "sparkles")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Theme.primary)
            .frame(width: 30, height: 30)
            .background(Theme.soft, in: Circle())
    }
}

struct AssistantWelcome: View {
    var onPick: (String) -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(Theme.primary)
                .frame(width: 70, height: 70)
                .background(Theme.soft, in: Circle())
                .padding(.top, 12)
            Text(gw("مرحبًا! أنا مساعدتكِ في رشاقة", "مرحبًا! أنا مساعدتك في رشاقة"))
                .font(.title3.bold())
            Text(gw("أسجّل طعامكِ، وأبحث لكِ عن منتجات السوبرماركت، وأرتّب جدولكِ وقائمة مشترياتكِ، وأخبركِ بتمرين اليوم.", "أسجّل طعامك، وأبحث لك عن منتجات السوبرماركت، وأرتّب جدولك وقائمة مشترياتك، وأخبرك بتمرين اليوم."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(AssistantSuggestions.all, id: \.self) { s in
                    Button { onPick(s) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "sparkles")
                                .font(.caption)
                                .foregroundStyle(Theme.primary)
                            Text(s)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(Color.primary)
                                .multilineTextAlignment(.leading)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Theme.card, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 6)
        }
    }
}

struct AssistantSetupCard: View {
    var openSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(gw("فعّلي المساعدة", "فعّل المساعدة"), systemImage: "key.fill")
                .font(.headline)
                .foregroundStyle(Theme.primary)
            Text(gw("تعمل المساعدة بـ Google Gemini، وتحتاجين إلى مفتاح مجاني يستغرق دقيقة واحدة.", "تعمل المساعدة بـ Google Gemini، وتحتاج إلى مفتاح مجاني يستغرق دقيقة واحدة."))
                .font(.subheadline)
            Button(action: openSettings) {
                Text("إضافة المفتاح")
            }
            .buttonStyle(FilledButton())
            Text(AssistantCopy.privacy)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .card()
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

struct AssistantMessageRow: View {
    let message: ChatMessage
    var onUndo: (AssistantAction) -> Void
    var onRetry: () -> Void
    var onSuggest: (String) -> Void = { _ in }

    var body: some View {
        switch message.role {
        case .user:
            userBubble
        case .assistant:
            assistantBubble
        case .error:
            errorBubble
        }
    }

    // Her messages sit on the trailing side (the left in Arabic), the assistant's on the leading side.
    private var userBubble: some View {
        HStack {
            Spacer(minLength: 48)
            VStack(alignment: .trailing, spacing: 6) {
                if let img = message.image {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 200, maxHeight: 220)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                if !message.text.isEmpty {
                    Text(message.text)
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Theme.primary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .textSelection(.enabled)
                }
            }
        }
    }

    private var assistantBubble: some View {
        HStack(alignment: .top, spacing: 8) {
            AssistantAvatar()
            VStack(alignment: .leading, spacing: 8) {
                if message.offline {
                    Label(AssistantOffline.label, systemImage: "tray.full.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                if !message.text.isEmpty {
                    Text(AssistantMarkdown.render(message.text))
                        .foregroundStyle(Color.primary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .textSelection(.enabled)
                }
                ForEach(message.actions) { a in
                    AssistantActionChip(action: a) { onUndo(a) }
                }
                if !message.suggestions.isEmpty {
                    AssistantSuggestionChips(items: message.suggestions, onPick: onSuggest)
                }
            }
            Spacer(minLength: 24)
        }
    }

    private var errorBubble: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Theme.carbs)
                .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 8) {
                Text(message.text)
                    .font(.subheadline)
                if message.retry != nil {
                    Button(action: onRetry) {
                        Label("إعادة المحاولة", systemImage: "arrow.clockwise")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.borderless)
                }
            }
            .padding(12)
            .background(Theme.carbs.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            Spacer(minLength: 24)
        }
    }
}

/// "✓ تسجيل: حليب كامل الدسم 250 مل · 155 سعرة" with an undo button.
struct AssistantActionChip: View {
    let action: AssistantAction
    var onUndo: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: action.undone ? "arrow.uturn.backward.circle.fill" : "checkmark.circle.fill")
                .foregroundStyle(action.undone ? Color.secondary : Theme.good)
            Text(action.title)
                .font(.caption.weight(.semibold))
                .strikethrough(action.undone)
                .foregroundStyle(action.undone ? Color.secondary : Color.primary)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if action.undone {
                Text("تم التراجع")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else if action.undo != nil {
                Button(action: onUndo) {
                    Text("تراجع")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Theme.primary.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Theme.soft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct AssistantTypingRow: View {
    let status: String
    @State private var on = false

    var body: some View {
        HStack(spacing: 8) {
            AssistantAvatar()
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { i in
                    Circle()
                        .fill(Theme.primary)
                        .frame(width: 7, height: 7)
                        .opacity(on ? 1 : 0.3)
                        .scaleEffect(on ? 1 : 0.7)
                        .animation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true).delay(Double(i) * 0.18),
                                   value: on)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .background(Theme.card, in: Capsule())
            if !status.isEmpty {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .onAppear { on = true }
    }
}

/// The assistant's markdown: bold and italics inline, list lines shown as plain bullets.
enum AssistantMarkdown {
    static func render(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        if let a = try? AttributedString(markdown: prepare(text), options: options) { return a }
        return AttributedString(text)
    }

    static func prepare(_ text: String) -> String {
        let lines = text.components(separatedBy: "\n").map { line -> String in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("#") {
                let title = String(trimmed.drop(while: { $0 == "#" })).trimmingCharacters(in: .whitespaces)
                return title.isEmpty ? "" : "**" + title + "**"
            }
            if trimmed.hasPrefix("* ") || trimmed.hasPrefix("- ") || trimmed.hasPrefix("+ ") {
                let indent = String(line.prefix(while: { $0 == " " }))
                return indent + "• " + String(trimmed.dropFirst(2))
            }
            return line
        }
        return lines.joined(separator: "\n")
    }
}
