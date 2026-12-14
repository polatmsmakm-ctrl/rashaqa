import Foundation
import UIKit

/// Values read from a nutrition label, per 100 g (or per 100 ml for drinks).
struct LabelValues {
    var name: String
    var liquid: Bool
    var kcal: Double
    var p: Double
    var c: Double
    var f: Double
}

enum LabelError: Error {
    case unreadable
}

/// Reads a photo of a nutrition label with Gemini, for the new-food form.
enum LabelReader {
    /// The same Keychain entry as the assistant's key (AssistantModel.keyName).
    static let keyName = "gemini.apiKey"
    static var hasKey: Bool { !(Keychain.get(LabelReader.keyName) ?? "").isEmpty }

    static func message(for error: Error) -> String {
        if let e = error as? GeminiError { return e.message }
        if error is LabelError {
            return gw("لم أتمكن من قراءة القيم من الصورة. صوّري جدول القيم الغذائية عن قرب وبإضاءة جيدة، أو اكتبيها بنفسكِ.", "لم أتمكن من قراءة القيم من الصورة. صوّر جدول القيم الغذائية عن قرب وبإضاءة جيدة، أو اكتبها بنفسك.")
        }
        return gw("حدث خطأ ولم أتمكن من قراءة الملصق. حاولي مرة أخرى.", "حدث خطأ ولم أتمكن من قراءة الملصق. حاول مرة أخرى.")
    }

    private static let prompt = """
    This photo shows a food or drink product, ideally its nutrition facts table. Read the label and \
    return JSON only.
    - Give every value per 100 g, or per 100 ml for drinks and liquids. If the label gives values \
    only per serving, divide by the serving size in g/ml and multiply by 100.
    - kcal: energy in kcal; if only kJ is printed, divide by 4.184.
    - carbs: total carbohydrates. protein and fat in grams.
    - name: the product name as printed, in Arabic if Arabic is printed, with the brand.
    - liquid: true for drinks and liquids sold by volume (ml or L), e.g. juice, milk, lemon juice.
    - readable: false if no nutrition values can be read from the photo. Never invent numbers that \
    are not on the label; use 0 for a value the label shows as 0 or leaves out.
    """

    static func read(_ image: UIImage) async throws -> LabelValues {
        guard let key = Keychain.get(LabelReader.keyName), !key.isEmpty else { throw GeminiError.noKey }
        guard let jpeg = AssistantImage.jpeg(image, maxSide: 1536, quality: 0.75) else { throw LabelError.unreadable }

        let number: JSONValue = .object(["type": .string("NUMBER")])
        let schema: JSONValue = .object([
            "type": .string("OBJECT"),
            "properties": .object([
                "readable": .object(["type": .string("BOOLEAN")]),
                "name": .object(["type": .string("STRING")]),
                "liquid": .object(["type": .string("BOOLEAN")]),
                "kcal": number,
                "protein": number,
                "carbs": number,
                "fat": number,
            ]),
            "required": .array([.string("readable"), .string("name"), .string("liquid"),
                                .string("kcal"), .string("protein"), .string("carbs"), .string("fat")]),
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
        // keep only the JSON object, in case it came inside a code block
        if let open = text.firstIndex(of: "{"), let close = text.lastIndex(of: "}"), open < close {
            text = String(text[open...close])
        }
        guard let data = text.data(using: .utf8),
              let json = try? JSONDecoder().decode(JSONValue.self, from: data) else {
            throw GeminiError.badReply
        }
        if json["readable"]?.boolValue == false { throw LabelError.unreadable }

        func grams(_ key: String) -> Double {
            let v = json[key]?.doubleValue ?? 0
            return min(max(v, 0), 100)
        }
        let p = grams("protein")
        let c = grams("carbs")
        let f = grams("fat")
        var kcal = json["kcal"]?.doubleValue ?? 0
        if kcal <= 0 { kcal = p * 4 + c * 4 + f * 9 }
        guard kcal >= 0, kcal <= 900 else { throw LabelError.unreadable }
        let name = (json["name"]?.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return LabelValues(name: name, liquid: json["liquid"]?.boolValue ?? false,
                           kcal: (kcal * 10).rounded() / 10, p: (p * 10).rounded() / 10,
                           c: (c * 10).rounded() / 10, f: (f * 10).rounded() / 10)
    }
}
