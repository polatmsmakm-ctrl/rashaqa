import Foundation

/// Dates and numbers. Numbers are always shown with Western digits so that
/// grams and calories read the same everywhere; typing accepts both.
enum Fmt {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "ar")
        c.firstWeekday = 1
        return c
    }()

    static let weekdays = ["الأحد", "الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت"]
    static let weekdaysShort = ["أحد", "اثنين", "ثلاثاء", "أربعاء", "خميس", "جمعة", "سبت"]
    static let months = ["يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو",
                         "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر"]

    /// 1 = Sunday … 7 = Saturday
    static func weekday(_ d: Date) -> Int { calendar.component(.weekday, from: d) }

    static func dayKey(_ d: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 2000, c.month ?? 1, c.day ?? 1)
    }

    static func date(_ key: String) -> Date? {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12))
    }

    static func addDays(_ d: Date, _ n: Int) -> Date {
        calendar.date(byAdding: .day, value: n, to: d) ?? d
    }

    /// Sunday of the week that holds `d`.
    static func startOfWeek(_ d: Date) -> Date {
        addDays(calendar.startOfDay(for: d), -(weekday(d) - 1))
    }

    static func longDate(_ d: Date) -> String {
        let c = calendar.dateComponents([.weekday, .day, .month], from: d)
        return "\(weekdays[(c.weekday ?? 1) - 1]) \(c.day ?? 1) \(months[(c.month ?? 1) - 1])"
    }

    static func shortDate(_ d: Date) -> String {
        let c = calendar.dateComponents([.day, .month], from: d)
        return "\(c.day ?? 1) \(months[(c.month ?? 1) - 1])"
    }

    static func greeting(_ d: Date) -> String {
        let h = calendar.component(.hour, from: d)
        return h < 12 ? "صباح الخير" : "مساء الخير"
    }

    /// A number with up to `digits` decimals, Western digits, no trailing zeros.
    static func n(_ x: Double, digits: Int = 0) -> String {
        guard x.isFinite else { return "0" }
        if digits == 0 { return String(Int(x.rounded())) }
        let f = pow(10, Double(digits))
        let r = (x * f).rounded() / f
        if r == r.rounded() { return String(Int(r)) }
        var s = String(format: "%.\(digits)f", r)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }

    static func int(_ x: Int) -> String { String(x) }

    /// Reads "68.5", "68,5", "٦٨٫٥" or "۶۸.۵".
    static func parse(_ s: String) -> Double? {
        var out = ""
        for ch in s {
            if let v = ch.wholeNumberValue, v >= 0, v <= 9 {
                out += String(v)
            } else if ch == "." || ch == "," || ch == "٫" || ch == "،" {
                if !out.contains(".") { out += "." }
            }
        }
        if out == "." { return nil }
        return Double(out)
    }
}
