import SwiftUI
import UIKit

/// One bubble in the chat.
struct ChatMessage: Identifiable {
    enum Role {
        case user, assistant, error
    }

    let id = UUID()
    var role: Role
    var text: String
    var image: UIImage? = nil
    var actions: [AssistantAction] = []
    /// For an error: what to send again.
    var retry: PendingRequest? = nil
    /// A saved answer from AssistantOffline (no key or no internet), labelled «إجابة محفوظة».
    var offline: Bool = false
    /// Questions to tap next, shown as chips under a saved answer.
    var suggestions: [String] = []
}

struct PendingRequest {
    var text: String
    var image: UIImage?
}

/// The conversation with Gemini. Kept in memory while the app runs, never saved.
@MainActor
final class AssistantModel: ObservableObject {
    static let shared = AssistantModel()
    static let keyName = "gemini.apiKey"
    /// Rounds of tool calls per message; the request after the last one must answer in text.
    static let maxToolRounds = 6
    private static let blockedReasons: Set<String> = [
        "SAFETY", "PROHIBITED_CONTENT", "BLOCKLIST", "SPII", "RECITATION", "IMAGE_SAFETY",
    ]

    @Published private(set) var messages: [ChatMessage] = []
    @Published private(set) var busy = false
    @Published private(set) var status = ""
    @Published private(set) var keyTail: String? = nil
    @Published private(set) var modelName: String
    @Published private(set) var keyCheck: String? = nil
    @Published private(set) var checkingKey = false

    /// The Gemini `contents`. Model turns are kept exactly as they came back.
    private var history: [JSONValue] = []
    /// Things she did outside the chat (undo) that the model should hear about.
    private var notes: [String] = []
    private var task: Task<Void, Never>?
    /// Changes with every new message or chat, so a stopped turn can't write into a newer one.
    private var generation = 0

    init() {
        modelName = GeminiClient.cachedModel ?? GeminiClient.fallbackModel
        let key = Keychain.get(AssistantModel.keyName) ?? ""
        keyTail = key.isEmpty ? nil : String(key.suffix(4))
    }

    var hasKey: Bool { keyTail != nil }

    // MARK: the key

    func saveKey(_ raw: String) {
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        Keychain.set(key, for: Self.keyName)
        keyTail = String(key.suffix(4))
        keyCheck = nil
        GeminiClient.clearModelCache()
        Task { await self.checkKey() }
    }

    func deleteKey() {
        Keychain.set(nil, for: Self.keyName)
        keyTail = nil
        keyCheck = nil
    }

    /// Reads the model list with the saved key: checks the key and picks the newest flash model.
    func checkKey() async {
        guard let key = Keychain.get(Self.keyName), !key.isEmpty else { return }
        checkingKey = true
        do {
            let found = try await GeminiClient(apiKey: key).newestFlash()
            if let m = found {
                GeminiClient.remember(model: m)
                modelName = m
            } else {
                modelName = GeminiClient.fallbackModel
            }
            keyCheck = "المفتاح يعمل ✓"
        } catch let e as GeminiError {
            keyCheck = e.message
        } catch {
            keyCheck = nil
        }
        checkingKey = false
    }

    // MARK: the chat

    func newChat() {
        task?.cancel()
        task = nil
        generation += 1
        messages = []
        history = []
        notes = []
        busy = false
        status = ""
    }

    func stop() {
        task?.cancel()
    }

    func send(_ text: String, image: UIImage?, store: Store) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !busy, !trimmed.isEmpty || image != nil else { return }
        let upload: Data? = image.flatMap { AssistantImage.jpeg($0) }
        let preview: UIImage? = upload.flatMap { UIImage(data: $0) } ?? image
        messages.append(ChatMessage(role: .user, text: trimmed, image: preview))
        start(PendingRequest(text: trimmed, image: image), upload: upload, store: store)
    }

    func retry(_ messageId: UUID, store: Store) {
        guard !busy, let i = messages.firstIndex(where: { $0.id == messageId }),
              let request = messages[i].retry else { return }
        messages.remove(at: i)
        let upload: Data? = request.image.flatMap { AssistantImage.jpeg($0) }
        start(request, upload: upload, store: store)
    }

    func undo(_ action: AssistantAction, in messageId: UUID, store: Store) {
        guard let mi = messages.firstIndex(where: { $0.id == messageId }),
              let ai = messages[mi].actions.firstIndex(where: { $0.id == action.id }),
              !messages[mi].actions[ai].undone,
              let u = messages[mi].actions[ai].undo else { return }
        store.assistantUndo(u)
        messages[mi].actions[ai].undone = true
        notes.append(gw("المستخدمة ضغطت «تراجع» عن: ", "المستخدم ضغط «تراجع» عن: ") + messages[mi].actions[ai].title)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func start(_ request: PendingRequest, upload: Data?, store: Store) {
        if store.demo {
            messages.append(ChatMessage(role: .assistant,
                                        text: gw("هذه نسخة العرض، لذا لا أتصل بالإنترنت هنا. في التطبيق أردّ عليكِ وأنفّذ لكِ ما تريدين.", "هذه نسخة العرض، لذا لا أتصل بالإنترنت هنا. في التطبيق أردّ عليك وأنفّذ لك ما تريد.")))
            return
        }
        guard let key = Keychain.get(Self.keyName), !key.isEmpty else {
            // No key: answer from the saved answers (AssistantOffline.swift).
            answerOffline(request.text, store: store, noKey: true)
            return
        }
        var parts: [JSONValue] = []
        let notesUsed = notes.count
        if !notes.isEmpty {
            let note = "(ملاحظة من التطبيق: " + notes.joined(separator: "، ") + ")"
            parts.append(.object(["text": .string(note)]))
        }
        if let data = upload {
            parts.append(.object(["inlineData": .object([
                "mimeType": .string("image/jpeg"),
                "data": .string(data.base64EncodedString()),
            ])]))
        }
        let text = request.text.isEmpty ? "انظري إلى هذه الصورة." : request.text
        parts.append(.object(["text": .string(text)]))
        let userContent: JSONValue = .object(["role": .string("user"), "parts": .array(parts)])

        generation += 1
        let gen = generation
        busy = true
        status = "أفكر…"
        task = Task { [weak self] in
            guard let self = self else { return }
            await self.runTurn(userContent, key: key, store: store, request: request,
                               notesUsed: notesUsed, generation: gen)
        }
    }

    /// One user message: calls Gemini, runs the tools it asks for, and repeats until it answers in text.
    private func runTurn(_ userContent: JSONValue, key: String, store: Store, request: PendingRequest,
                         notesUsed: Int, generation gen: Int) async {
        let client = GeminiClient(apiKey: key)
        let tools = AssistantTools(store: store)
        var h = compactedHistory()
        h.append(userContent)
        var actions: [AssistantAction] = []
        var texts: [String] = []
        var failure: GeminiError? = nil
        var cancelled = false
        var lastFinish = ""
        var rounds = 0
        var relisted = false
        var model = await client.resolveModel()
        if gen == generation { modelName = model }

        turn: while true {
            if Task.isCancelled {
                cancelled = true
                break turn
            }
            let finalRound = rounds >= Self.maxToolRounds
            let body = requestBody(h, store: store, finalRound: finalRound)
            let reply: JSONValue
            do {
                reply = try await client.generate(model: model, body: body)
            } catch let e as GeminiError {
                if case .modelNotFound = e, !relisted {
                    // the saved model is gone: read the list again, once
                    relisted = true
                    GeminiClient.clearModelCache()
                    model = await client.resolveModel(forceRefresh: true)
                    if gen == generation { modelName = model }
                    continue turn
                }
                failure = e
                break turn
            } catch {
                if error is CancellationError || Task.isCancelled {
                    cancelled = true
                } else {
                    failure = GeminiError.offline
                }
                break turn
            }
            if Task.isCancelled {
                cancelled = true
                break turn
            }

            guard let candidate = reply["candidates"]?[0] else {
                let blocked = reply["promptFeedback"]?["blockReason"] != nil
                failure = blocked ? GeminiError.blocked : GeminiError.badReply
                break turn
            }
            lastFinish = candidate["finishReason"]?.stringValue ?? ""
            let content = candidate["content"]
            let parts = content?["parts"]?.arrayValue ?? []
            var calls: [JSONValue] = []
            for p in parts {
                if let call = p["functionCall"] {
                    calls.append(call)
                } else if p["thought"]?.boolValue == true {
                    continue
                } else if let t = p["text"]?.stringValue, !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    texts.append(t)
                }
            }

            if calls.isEmpty || finalRound {
                if calls.isEmpty, !parts.isEmpty, let c = content {
                    h.append(Self.withModelRole(c))   // exactly as it came, signatures included
                } else {
                    // nothing usable, or tool calls we won't run: close the turn with plain text
                    let joined = texts.joined(separator: "\n\n")
                    h.append(Self.modelText(joined.isEmpty ? "تم." : joined))
                }
                break turn
            }

            if let c = content { h.append(Self.withModelRole(c)) }
            var responses: [JSONValue] = []
            for call in calls {
                let name = call["name"]?.stringValue ?? ""
                if gen == generation { status = AssistantToolSpec.status(name) }
                let out = await tools.run(name, call["args"]?.objectValue ?? [:])
                if let a = out.action { actions.append(a) }
                var response: [String: JSONValue] = ["name": .string(name), "response": out.response]
                if let id = call["id"], id != JSONValue.null { response["id"] = id }
                responses.append(.object(["functionResponse": .object(response)]))
            }
            h.append(.object(["role": .string("user"), "parts": .array(responses)]))
            rounds += 1
            if gen == generation { status = "أكتب الرد…" }
        }

        // A newer message or a new chat took over: drop this one quietly.
        guard gen == generation else { return }
        busy = false
        status = ""
        task = nil

        let replyText = texts.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
        if failure == nil && !cancelled && replyText.isEmpty && actions.isEmpty {
            failure = Self.blockedReasons.contains(lastFinish) ? GeminiError.blocked : GeminiError.badReply
        }

        if failure == nil && !cancelled {
            history = h
            notes.removeFirst(min(notesUsed, notes.count))
            var text = replyText.isEmpty ? "تم ✓" : replyText
            if lastFinish == "MAX_TOKENS" { text += "…" }
            if Self.blockedReasons.contains(lastFinish) { text += "\n\n" + GeminiError.blocked.message }
            messages.append(ChatMessage(role: .assistant, text: text, actions: actions))
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            return
        }

        let reason = cancelled ? gw("أوقفتِ الرد.", "أوقفت الرد.") : (failure ?? GeminiError.badReply).message
        if !actions.isEmpty {
            // Changes were made: keep them in the conversation so the model knows about them.
            if h.last?["role"]?.stringValue != "model" {
                h.append(Self.modelText(replyText.isEmpty ? "(انقطع الرد قبل أن أُكمله.)" : replyText))
            }
            history = h
            notes.removeFirst(min(notesUsed, notes.count))
            let text = replyText.isEmpty ? reason : replyText + "\n\n" + reason
            messages.append(ChatMessage(role: .assistant, text: text, actions: actions))
        } else if case .offline? = failure, !request.text.isEmpty,
                  AssistantOffline.reply(to: request.text, store: store, noKey: false).matched {
            // No internet: a saved answer instead of an error.
            answerOffline(request.text, store: store, noKey: false)
        } else {
            // Nothing changed: forget this message, so trying again starts clean.
            var retryable = true
            if case .blocked? = failure { retryable = false }
            messages.append(ChatMessage(role: .error, text: reason, retry: retryable ? request : nil))
        }
    }

    private func requestBody(_ contents: [JSONValue], store: Store, finalRound: Bool) -> JSONValue {
        let system: JSONValue = .object(["parts": .array([.object(["text": .string(AssistantPrompt.system(store: store))])])])
        let tools: JSONValue = .array([.object(["functionDeclarations": .array(AssistantToolSpec.declarations)])])
        var body: [String: JSONValue] = [
            "systemInstruction": system,
            "contents": .array(contents),
            "tools": tools,
            "generationConfig": .object(["temperature": .number(1.0)]),
        ]
        if finalRound {
            body["toolConfig"] = .object(["functionCallingConfig": .object(["mode": .string("NONE")])])
        }
        return .object(body)
    }

    /// The history to send: photos of earlier messages replaced by a note, and at most about
    /// 40 contents, cut at one of her own messages so tool calls keep their answers.
    private func compactedHistory() -> [JSONValue] {
        var h = history.map { Self.withoutImages($0) }
        if h.count > 40 {
            var cut = h.count - 40
            while cut < h.count && !Self.isUserMessage(h[cut]) { cut += 1 }
            h = cut < h.count ? Array(h[cut...]) : []
        }
        return h
    }

    private static func withoutImages(_ content: JSONValue) -> JSONValue {
        guard content["role"]?.stringValue == "user",
              let parts = content["parts"]?.arrayValue,
              parts.contains(where: { $0["inlineData"] != nil }) else { return content }
        let kept: [JSONValue] = parts.map { p -> JSONValue in
            if p["inlineData"] != nil { return JSONValue.object(["text": .string("(صورة أُرسلت سابقًا)")]) }
            return p
        }
        return .object(["role": .string("user"), "parts": .array(kept)])
    }

    private static func isUserMessage(_ content: JSONValue) -> Bool {
        guard content["role"]?.stringValue == "user",
              let parts = content["parts"]?.arrayValue else { return false }
        return !parts.contains(where: { $0["functionResponse"] != nil })
    }

    private static func withModelRole(_ content: JSONValue) -> JSONValue {
        guard case .object(var o) = content else { return content }
        if o["role"] == nil { o["role"] = .string("model") }
        return .object(o)
    }

    private static func modelText(_ text: String) -> JSONValue {
        .object(["role": .string("model"), "parts": .array([.object(["text": .string(text)])])])
    }

    // MARK: saved answers

    /// Answers from AssistantOffline, labelled «إجابة محفوظة», with questions to tap next.
    func answerOffline(_ text: String, store: Store, noKey: Bool) {
        let r = AssistantOffline.reply(to: text, store: store, noKey: noKey)
        var body = r.text
        if !noKey && r.matched {
            body = "لا يوجد اتصال بالإنترنت الآن، وهذه إجابة محفوظة:\n\n" + body
        }
        messages.append(ChatMessage(role: .assistant, text: body, offline: true, suggestions: r.suggestions))
    }

    // MARK: demo (CI screenshots)

    /// A sample conversation with numbers from the demo data. Never calls the network.
    func loadDemo(store: Store) {
        guard store.demo, messages.isEmpty else { return }
        if Screens.name == "offline" {
            // `-screen offline`: a saved answer, as without a key or internet
            let q = "كم ساعة أحتاج أن أنام؟"
            messages.append(ChatMessage(role: .user, text: q))
            answerOffline(q, store: store, noKey: true)
            return
        }
        let today = Fmt.dayKey(Date())
        let target = store.targets?.kcal ?? 2000
        let proteinTarget = store.targets?.protein ?? 110
        let waterTarget = store.targets?.water ?? 2000
        let eaten = store.totals(today)
        let left = max(0, target - eaten.kcal)
        let proteinLeft = max(0, proteinTarget - eaten.p)

        messages.append(ChatMessage(role: .user, text: "كم تبقّى لي من السعرات اليوم؟"))
        let first = gw("""
        تبقّى لكِ **\(Fmt.n(left)) سعرة** من هدفكِ \(Fmt.n(target)) اليوم.
        - أكلتِ حتى الآن \(Fmt.n(eaten.kcal)) سعرة
        - تبقّى لكِ من البروتين \(Fmt.n(proteinLeft)) غ، اجعلي في عشائكِ دجاجًا أو سمكًا
        - شربتِ \(store.water(today)) مل ماء من \(Fmt.n(waterTarget))
        """, """
        تبقّى لك **\(Fmt.n(left)) سعرة** من هدفك \(Fmt.n(target)) اليوم.
        - أكلت حتى الآن \(Fmt.n(eaten.kcal)) سعرة
        - تبقّى لك من البروتين \(Fmt.n(proteinLeft)) غ، اجعل في عشائك دجاجًا أو سمكًا
        - شربت \(store.water(today)) مل ماء من \(Fmt.n(waterTarget))
        """)
        messages.append(ChatMessage(role: .assistant, text: first))

        guard let milk = store.food("whole-milk") else { return }
        messages.append(ChatMessage(role: .user, text: "سجّلي لي كوب حليب في الفطور"))
        let entry = store.log(milk, grams: 250, meal: .breakfast, day: today)
        let leftAfter = max(0, target - store.totals(today).kcal)
        let amount = assistantAmountText(milk, 250)
        let title = "تسجيل: \(milk.name) \(amount) · \(Meal.breakfast.title) · \(Fmt.n(entry.kcal)) سعرة"
        let second = gw("تم ✓ سجّلتُ لكِ \(milk.name) \(amount) في الفطور.\nتبقّى لكِ الآن **\(Fmt.n(leftAfter)) سعرة**.", "تم ✓ سجّلتُ لك \(milk.name) \(amount) في الفطور.\nتبقّى لك الآن **\(Fmt.n(leftAfter)) سعرة**.")
        messages.append(ChatMessage(role: .assistant, text: second,
                                    actions: [AssistantAction(title: title, undo: .deleteLog(entry.id))]))
    }
}
