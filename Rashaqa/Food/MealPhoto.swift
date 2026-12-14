import SwiftUI
import UIKit

/// One food the photo estimate found, as she reviews it. The values are for `grams`.
struct MealPhotoItem: Identifiable, Equatable {
    var id = UUID()
    var name: String
    var grams: Double
    var liquid: Bool
    /// Values per gram (or ml) from the estimate, so a new amount changes them in proportion.
    var kcalPerG: Double
    var pPerG: Double
    var cPerG: Double
    var fPerG: Double
    /// A food of the app with the same name; its values are used instead.
    var matchId: String? = nil

    init(name: String, grams: Double, liquid: Bool, kcal: Double, p: Double, c: Double, f: Double) {
        self.name = name
        self.grams = grams
        self.liquid = liquid
        let g = max(grams, 1)
        kcalPerG = kcal / g
        pPerG = p / g
        cPerG = c / g
        fPerG = f / g
    }

    func macros(_ store: Store) -> Macros {
        if let id = matchId, let f = store.food(id) ?? FoodExtras.shared.food(id) { return f.macros(grams: grams) }
        return Macros(kcal: kcalPerG * grams, p: pPerG * grams, c: cPerG * grams, f: fPerG * grams)
    }

    static var demo: [MealPhotoItem] {
        [
            MealPhotoItem(name: "مچبوس دجاج", grams: 320, liquid: false, kcal: 540, p: 31, c: 54, f: 21),
            MealPhotoItem(name: "سلطة خضراء", grams: 120, liquid: false, kcal: 25, p: 1.5, c: 5, f: 0.3),
            MealPhotoItem(name: "دقوس", grams: 40, liquid: false, kcal: 15, p: 0.5, c: 3, f: 0.2),
            MealPhotoItem(name: "لبن", grams: 240, liquid: true, kcal: 110, p: 8, c: 11, f: 4),
        ]
    }
}

/// Estimates the foods in a meal photo with Gemini.
enum MealPhotoReader {
    enum Failure: Error { case noFood }

    static func message(for error: Error) -> String {
        if let e = error as? GeminiError {
            if case .noKey = e { return noKeyMessage }
            return e.message
        }
        if error is Failure {
            return gw("لم أجد طعامًا في الصورة. صوّري الصحن من الأعلى وبإضاءة جيدة.",
                      "لم أجد طعامًا في الصورة. صوّر الصحن من الأعلى وبإضاءة جيدة.")
        }
        return gw("حدث خطأ ولم أتمكن من تقدير الوجبة. حاولي مرة أخرى.", "حدث خطأ ولم أتمكن من تقدير الوجبة. حاول مرة أخرى.")
    }

    static var noKeyMessage: String {
        gw("تقدير الوجبة من الصورة يحتاج إلى مفتاح Gemini: أضيفيه من إعدادات المساعد ✨، أو سجّلي الأصناف بنفسكِ.",
           "تقدير الوجبة من الصورة يحتاج إلى مفتاح Gemini: أضفه من إعدادات المساعد ✨، أو سجّل الأصناف بنفسك.")
    }

    private static let prompt = """
    This photo shows a meal, possibly Kuwaiti or Gulf food. List each separate food or drink you can \
    see and estimate its portion. Return JSON only.
    - name: a short name in Modern Standard Arabic; use the usual Gulf name for Gulf dishes \
    (e.g. مجبوس دجاج، هريس، جريش، مرقوق، لقيمات).
    - grams: the estimated edible weight in grams (ml for drinks), as served in the photo.
    - liquid: true for drinks.
    - kcal, protein, carbs, fat: for that estimated portion (not per 100 g), with typical cooking oil.
    - Split a plate into parts when they are clearly separate (rice, chicken, salad); keep a mixed dish \
    as one item. At most 12 items. Do not add foods you cannot see.
    - food: false if the photo shows no food or drink.
    """

    static func read(_ image: UIImage) async throws -> [MealPhotoItem] {
        guard let key = Keychain.get(LabelReader.keyName), !key.isEmpty else { throw GeminiError.noKey }
        guard let jpeg = AssistantImage.jpeg(image, maxSide: 1280, quality: 0.75) else { throw Failure.noFood }

        let number: JSONValue = .object(["type": .string("NUMBER")])
        let item: JSONValue = .object([
            "type": .string("OBJECT"),
            "properties": .object([
                "name": .object(["type": .string("STRING")]),
                "grams": number,
                "liquid": .object(["type": .string("BOOLEAN")]),
                "kcal": number,
                "protein": number,
                "carbs": number,
                "fat": number,
            ]),
            "required": .array([.string("name"), .string("grams"), .string("liquid"), .string("kcal"),
                                .string("protein"), .string("carbs"), .string("fat")]),
        ])
        let schema: JSONValue = .object([
            "type": .string("OBJECT"),
            "properties": .object([
                "food": .object(["type": .string("BOOLEAN")]),
                "items": .object(["type": .string("ARRAY"), "items": item]),
            ]),
            "required": .array([.string("food"), .string("items")]),
        ])
        let photo: JSONValue = .object(["inlineData": .object([
            "mimeType": .string("image/jpeg"),
            "data": .string(jpeg.base64EncodedString()),
        ])])
        let body: JSONValue = .object([
            "contents": .array([.object([
                "role": .string("user"),
                "parts": .array([.object(["text": .string(prompt)]), photo]),
            ])]),
            "generationConfig": .object([
                "temperature": .number(1.0),
                "responseMimeType": .string("application/json"),
                "responseSchema": schema,
            ]),
        ])

        let client = GeminiClient(apiKey: key)
        let reply: JSONValue
        do {
            reply = try await client.generate(model: await client.resolveModel(), body: body)
        } catch GeminiError.modelNotFound {
            GeminiClient.clearModelCache()
            reply = try await client.generate(model: await client.resolveModel(forceRefresh: true), body: body)
        }

        let parts: [JSONValue] = reply["candidates"]?[0]?["content"]?["parts"]?.arrayValue ?? []
        var text = ""
        for part in parts where part["thought"]?.boolValue != true {
            text += part["text"]?.stringValue ?? ""
        }
        if let open = text.firstIndex(of: "{"), let close = text.lastIndex(of: "}"), open < close {
            text = String(text[open...close])
        }
        guard let data = text.data(using: .utf8),
              let json = try? JSONDecoder().decode(JSONValue.self, from: data) else {
            throw GeminiError.badReply
        }
        var out: [MealPhotoItem] = []
        for x in json["items"]?.arrayValue ?? [] {
            let name = (x["name"]?.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let grams = min(max(x["grams"]?.doubleValue ?? 0, 0), 3000)
            guard !name.isEmpty, grams > 0 else { continue }
            let p = max(x["protein"]?.doubleValue ?? 0, 0)
            let c = max(x["carbs"]?.doubleValue ?? 0, 0)
            let f = max(x["fat"]?.doubleValue ?? 0, 0)
            var kcal = max(x["kcal"]?.doubleValue ?? 0, 0)
            if kcal <= 0 { kcal = p * 4 + c * 4 + f * 9 }
            guard kcal < 4000 else { continue }
            out.append(MealPhotoItem(name: name, grams: grams.rounded(), liquid: x["liquid"]?.boolValue ?? false,
                                     kcal: kcal, p: p, c: c, f: f))
        }
        if out.isEmpty || json["food"]?.boolValue == false { throw Failure.noFood }
        return Array(out.prefix(12))
    }

    /// An app food with exactly this name (or synonym), when there is an obvious one.
    static func match(_ name: String, in foods: [Food]) -> Food? {
        let n = FoodDB.norm(name).trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return nil }
        for f in FoodDB.search(name, in: foods, category: nil).prefix(5) {
            if FoodDB.norm(f.name) == n { return f }
            let syns = FoodDB.norm(f.syn ?? "").split(separator: " ").map(String.init)
            if syns.contains(n) { return f }
        }
        return nil
    }
}

/// «صوّري وجبتكِ»: a photo of the meal, Gemini's estimate of each food, a review list she can
/// change, then the foods go into the log.
struct MealPhotoView: View {
    let day: String
    var startMeal: Meal = .lunch

    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var items: [MealPhotoItem] = []
    @State private var meal: Meal = .lunch
    @State private var picking = false
    @State private var source: UIImagePickerController.SourceType = .camera
    @State private var reading = false
    @State private var note: String?
    @State private var showSettings = false
    @State private var started = false

    var body: some View {
        NavigationStack {
            List {
                if items.isEmpty {
                    startSection
                } else {
                    reviewSections
                }
            }
            .navigationTitle(gw("صوّري وجبتكِ", "صوّر وجبتك"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("تم") { hideKeyboard() }
                }
            }
            .overlay {
                if reading {
                    ProgressView(gw("أقدّر وجبتكِ…", "أقدّر وجبتك…"))
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                }
            }
            .sheet(isPresented: $picking) {
                AssistantCameraPicker(source: source) { image in
                    picking = false
                    if let image { read(image) }
                }
                .ignoresSafeArea()
            }
            .sheet(isPresented: $showSettings) {
                AssistantSettingsView(model: AssistantModel.shared)
            }
            .onAppear {
                guard !started else { return }
                started = true
                meal = startMeal
                if store.demo { items = matched(MealPhotoItem.demo) }
            }
        }
    }

    // MARK: start

    @ViewBuilder private var startSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Label(gw("صوّري صحنكِ من الأعلى", "صوّر صحنك من الأعلى"), systemImage: "camera.viewfinder")
                    .font(.headline)
                Text(gw("سيقدّر المساعد الأصناف وكمياتها وسعراتها، ثم تراجعينها قبل التسجيل.",
                        "سيقدّر المساعد الأصناف وكمياتها وسعراتها، ثم تراجعها قبل التسجيل."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
            Button { choose(.camera) } label: { Label("التقاط صورة", systemImage: "camera.fill") }
            Button { choose(.photoLibrary) } label: { Label("اختيار من الصور", systemImage: "photo.on.rectangle") }
            if let note {
                Text(note).font(.footnote).foregroundStyle(Color.red)
                if !LabelReader.hasKey {
                    Button("فتح إعدادات المساعد") { showSettings = true }
                }
            }
        } footer: {
            Text(estimateNote)
        }
    }

    private var estimateNote: String {
        gw("هذا تقدير من الصورة وقد يختلف عن الحقيقة بنسبة كبيرة، خاصة الزيت والصلصات المخفية. عدّلي الكميات إن كنتِ تعرفينها.",
           "هذا تقدير من الصورة وقد يختلف عن الحقيقة بنسبة كبيرة، خاصة الزيت والصلصات المخفية. عدّل الكميات إن كنت تعرفها.")
    }

    // MARK: review

    @ViewBuilder private var reviewSections: some View {
        Section {
            ForEach($items) { $it in
                MealPhotoRow(item: $it)
            }
            .onDelete { items.remove(atOffsets: $0) }
        } header: {
            Text("الأصناف المقدّرة")
        } footer: {
            Text(gw("غيّري الاسم أو الكمية، واسحبي الصنف لليسار لحذفه. «من رشاقة» يعني أن القيم من قاعدة التطبيق.",
                    "غيّر الاسم أو الكمية، واسحب الصنف لليسار لحذفه. «من رشاقة» يعني أن القيم من قاعدة التطبيق."))
        }
        Section {
            MacroSummary(m: total)
            InfoPill(icon: "exclamationmark.triangle", text: "تقدير تقريبي من صورة")
        }
        Section("الوجبة") {
            Picker("الوجبة", selection: $meal) {
                ForEach(store.mealOrder) { Text(store.mealTitle($0)).tag($0) }
            }
            .pickerStyle(.segmented)
        }
        Section {
            Button(action: logAll) { Text("تسجيل · " + Fmt.n(total.kcal) + " سعرة") }
                .buttonStyle(FilledButton())
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            Button("صورة أخرى") {
                items = []
                note = nil
            }
            .frame(maxWidth: .infinity)
        } footer: {
            Text(estimateNote)
        }
    }

    private var total: Macros {
        items.reduce(Macros.zero) { $0 + $1.macros(store) }
    }

    // MARK: actions

    private func choose(_ s: UIImagePickerController.SourceType) {
        guard store.demo || LabelReader.hasKey else {
            note = MealPhotoReader.noKeyMessage
            return
        }
        if store.demo {
            items = matched(MealPhotoItem.demo)
            return
        }
        source = s
        picking = true
    }

    private func read(_ image: UIImage) {
        reading = true
        note = nil
        Task {
            do {
                let found = try await MealPhotoReader.read(image)
                await MainActor.run {
                    items = matched(found)
                    reading = false
                }
            } catch {
                await MainActor.run {
                    reading = false
                    note = MealPhotoReader.message(for: error)
                }
            }
        }
    }

    /// Uses the app's values for foods whose names match one of its foods exactly.
    private func matched(_ list: [MealPhotoItem]) -> [MealPhotoItem] {
        let foods = FoodDB.shared.foods + FoodExtras.shared.dishes.map { $0.food }
        return list.map { it in
            var x = it
            if let f = MealPhotoReader.match(it.name, in: foods), f.isLiquid == it.liquid {
                x.matchId = f.id
            }
            return x
        }
    }

    private func logAll() {
        for it in items where it.grams > 0 {
            if let id = it.matchId, let f = store.food(id) ?? FoodExtras.shared.food(id) {
                store.log(f, grams: it.grams, meal: meal, day: day, source: "photo")
            } else {
                store.logDirect(name: it.name, foodId: "photo-" + it.id.uuidString, grams: it.grams,
                                liquid: it.liquid, macros: it.macros(store), meal: meal, day: day, source: "photo")
            }
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}

private struct MealPhotoRow: View {
    @Binding var item: MealPhotoItem
    @EnvironmentObject var store: Store

    var body: some View {
        let m = item.macros(store)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                TextField("الاسم", text: nameBinding)
                    .font(.body.weight(.medium))
                if item.matchId != nil {
                    Text("من رشاقة")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Theme.good)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Theme.good.opacity(0.12), in: Capsule())
                }
            }
            HStack(spacing: 8) {
                NumberField(placeholder: "0", value: $item.grams)
                    .multilineTextAlignment(.center)
                    .frame(width: 70)
                    .padding(.vertical, 5)
                    .background(Theme.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text(item.liquid ? "مل" : "غ").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text(Fmt.n(m.kcal) + " سعرة · بروتين " + Fmt.n(m.p) + " غ")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(.vertical, 2)
    }

    /// A new name drops the match with an app food: the estimate's values are used again.
    private var nameBinding: Binding<String> {
        Binding(
            get: { item.name },
            set: { n in
                var x = item
                if x.name != n { x.matchId = nil }
                x.name = n
                item = x
            }
        )
    }
}
