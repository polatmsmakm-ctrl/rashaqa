import Foundation

/// Any JSON value. The Gemini requests and replies are built and read with it, so the
/// model's own content (with its `thoughtSignature` fields) goes back exactly as it came.
enum JSONValue: Codable, Equatable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case null
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() {
            self = .null
        } else if let b = try? c.decode(Bool.self) {
            self = .bool(b)
        } else if let n = try? c.decode(Double.self) {
            self = .number(n)
        } else if let s = try? c.decode(String.self) {
            self = .string(s)
        } else if let a = try? c.decode([JSONValue].self) {
            self = .array(a)
        } else if let o = try? c.decode([String: JSONValue].self) {
            self = .object(o)
        } else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Not a JSON value")
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .number(let n): try c.encode(n.isFinite ? n : 0)
        case .bool(let b): try c.encode(b)
        case .null: try c.encodeNil()
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        }
    }

    // MARK: reading

    subscript(key: String) -> JSONValue? {
        if case .object(let o) = self { return o[key] }
        return nil
    }

    subscript(index: Int) -> JSONValue? {
        if case .array(let a) = self, a.indices.contains(index) { return a[index] }
        return nil
    }

    var stringValue: String? {
        if case .string(let s) = self { return s }
        return nil
    }

    var doubleValue: Double? {
        switch self {
        case .number(let n): return n.isFinite ? n : nil
        case .string(let s):
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return Double(t) ?? Fmt.parse(t)
        default: return nil
        }
    }

    var intValue: Int? {
        guard let d = doubleValue, abs(d) < 1e12 else { return nil }
        return Int(d.rounded())
    }

    var boolValue: Bool? {
        switch self {
        case .bool(let b): return b
        case .string(let s):
            let t = s.lowercased()
            if t == "true" || t == "yes" { return true }
            if t == "false" || t == "no" { return false }
            return nil
        case .number(let n): return n != 0
        default: return nil
        }
    }

    var arrayValue: [JSONValue]? {
        if case .array(let a) = self { return a }
        return nil
    }

    var objectValue: [String: JSONValue]? {
        if case .object(let o) = self { return o }
        return nil
    }

    // MARK: building

    /// A number rounded to `digits` decimals (NaN and infinity become 0).
    static func num(_ x: Double, _ digits: Int = 0) -> JSONValue {
        guard x.isFinite else { return .number(0) }
        let f = pow(10, Double(digits))
        return .number((x * f).rounded() / f)
    }

    static func int(_ x: Int) -> JSONValue { .number(Double(x)) }

    static func text(_ s: String?) -> JSONValue {
        guard let s else { return .null }
        return .string(s)
    }

    static func list(_ items: [String]) -> JSONValue {
        .array(items.map { JSONValue.string($0) })
    }
}
