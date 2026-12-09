import Foundation
import AppKit

public struct CalculatorResult: Equatable {
    public let expression: String
    public let formattedResult: String
    public let kind: String // "Math", "Unit", "Date & Time", "Timezone", "Color", "Currency"
    public let color: NSColor?

    public init(expression: String, formattedResult: String, kind: String, color: NSColor? = nil) {
        self.expression = expression
        self.formattedResult = formattedResult
        self.kind = kind
        self.color = color
    }
}

/// Evaluates math, unit conversions, date/time expressions, timezones, and color codes inline.
public final class CalculatorService: ObservableObject {
    public static let shared = CalculatorService()

    @Published public private(set) var history: [CalculatorHistoryItem] = []
    private let historyFile = "calculator_history.json"

    private init() {
        self.history = PersistenceStore.shared.load([CalculatorHistoryItem].self, from: historyFile, defaultValue: [])
    }

    public func recordHistory(_ result: CalculatorResult) {
        guard AppState.shared.settings.calculatorSaveHistory else { return }
        if history.first?.expression == result.expression && history.first?.result == result.formattedResult {
            return
        }
        history.insert(CalculatorHistoryItem(expression: result.expression, result: result.formattedResult, kind: result.kind), at: 0)
        if history.count > 100 {
            history = Array(history.prefix(100))
        }
        PersistenceStore.shared.saveAsync(history, to: historyFile)
    }

    public func clearHistory() {
        history.removeAll()
        PersistenceStore.shared.saveAsync(history, to: historyFile)
    }

    public func evaluate(_ raw: String) -> CalculatorResult? {
        let input = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { return nil }

        if let colorRes = evaluateColor(input) { return colorRes }
        if let dateRes = evaluateDateTime(input) { return dateRes }
        if let unitRes = evaluateUnitConversion(input) { return unitRes }
        if let mathRes = evaluateMath(input) { return mathRes }
        return nil
    }

    // MARK: - Color
    private func evaluateColor(_ input: String) -> CalculatorResult? {
        if input.hasPrefix("#") {
            let hex = String(input.dropFirst())
            guard hex.count == 6 || hex.count == 3, let val = UInt64(hex, radix: 16) else { return nil }
            let r, g, b: Int
            if hex.count == 6 {
                r = Int((val >> 16) & 0xFF)
                g = Int((val >> 8) & 0xFF)
                b = Int(val & 0xFF)
            } else {
                r = Int(((val >> 8) & 0xF) * 17)
                g = Int(((val >> 4) & 0xF) * 17)
                b = Int((val & 0xF) * 17)
            }
            let nsColor = NSColor(red: CGFloat(r)/255, green: CGFloat(g)/255, blue: CGFloat(b)/255, alpha: 1)
            return CalculatorResult(expression: input, formattedResult: "rgb(\(r), \(g), \(b))", kind: "Color", color: nsColor)
        }
        return nil
    }

    // MARK: - Date & Time / Timezones
    private func evaluateDateTime(_ input: String) -> CalculatorResult? {
        let lower = input.lowercased()
        let df = DateFormatter()
        df.dateStyle = .full
        df.timeStyle = .short

        if lower == "now" || lower == "today" {
            return CalculatorResult(expression: input, formattedResult: df.string(from: Date()), kind: "Date & Time")
        }
        if lower == "tomorrow" {
            let d = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
            return CalculatorResult(expression: input, formattedResult: df.string(from: d), kind: "Date & Time")
        }
        if lower == "yesterday" {
            let d = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
            return CalculatorResult(expression: input, formattedResult: df.string(from: d), kind: "Date & Time")
        }

        // "5 days from now" / "3 weeks ago" / "2 months from now"
        let relPattern = #"^(\d+)\s+(day|days|week|weeks|month|months|year|years|hour|hours|minute|minutes)\s+(from now|ago)$"#
        if let regex = try? NSRegularExpression(pattern: relPattern, options: .caseInsensitive),
           let match = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
           let nRange = Range(match.range(at: 1), in: lower),
           let uRange = Range(match.range(at: 2), in: lower),
           let dirRange = Range(match.range(at: 3), in: lower),
           let n = Int(lower[nRange]) {
            let unit = String(lower[uRange])
            let sign = lower[dirRange] == "ago" ? -1 : 1
            var comp = DateComponents()
            if unit.hasPrefix("day") { comp.day = n * sign }
            else if unit.hasPrefix("week") { comp.day = n * 7 * sign }
            else if unit.hasPrefix("month") { comp.month = n * sign }
            else if unit.hasPrefix("year") { comp.year = n * sign }
            else if unit.hasPrefix("hour") { comp.hour = n * sign }
            else if unit.hasPrefix("minute") { comp.minute = n * sign }
            if let d = Calendar.current.date(byAdding: comp, to: Date()) {
                return CalculatorResult(expression: input, formattedResult: df.string(from: d), kind: "Date & Time")
            }
        }

        // "time in <city/tz>"
        if lower.hasPrefix("time in ") {
            let place = String(lower.dropFirst("time in ".count)).trimmingCharacters(in: .whitespaces)
            if let tz = resolveTimeZone(place) {
                let tf = DateFormatter()
                tf.timeZone = tz
                tf.dateFormat = "h:mm a, EEE MMM d (zzz)"
                return CalculatorResult(expression: input, formattedResult: tf.string(from: Date()), kind: "Timezone")
            }
        }

        // "unix 1700000000"
        if lower.hasPrefix("unix "), let ts = TimeInterval(lower.dropFirst(5).trimmingCharacters(in: .whitespaces)) {
            let d = Date(timeIntervalSince1970: ts)
            return CalculatorResult(expression: input, formattedResult: df.string(from: d), kind: "Date & Time")
        }

        return nil
    }

    private func resolveTimeZone(_ name: String) -> TimeZone? {
        let aliases: [String: String] = [
            "london": "Europe/London", "uk": "Europe/London", "gmt": "GMT", "utc": "UTC",
            "new york": "America/New_York", "nyc": "America/New_York", "est": "America/New_York",
            "san francisco": "America/Los_Angeles", "sf": "America/Los_Angeles", "la": "America/Los_Angeles", "pst": "America/Los_Angeles",
            "tokyo": "Asia/Tokyo", "japan": "Asia/Tokyo", "jst": "Asia/Tokyo",
            "paris": "Europe/Paris", "berlin": "Europe/Berlin", "cet": "Europe/Berlin",
            "india": "Asia/Kolkata", "ist": "Asia/Kolkata", "mumbai": "Asia/Kolkata", "delhi": "Asia/Kolkata",
            "sydney": "Australia/Sydney", "singapore": "Asia/Singapore", "dubai": "Asia/Dubai"
        ]
        if let id = aliases[name], let tz = TimeZone(identifier: id) {
            return tz
        }
        if let id = TimeZone.knownTimeZoneIdentifiers.first(where: { $0.lowercased().contains(name.replacingOccurrences(of: " ", with: "_")) }) {
            return TimeZone(identifier: id)
        }
        return nil
    }

    // MARK: - Unit & Currency Conversion
    private func evaluateUnitConversion(_ input: String) -> CalculatorResult? {
        let pattern = #"^([+-]?\d+(?:\.\d+)?)\s*([a-zA-Z°]+)\s+(?:to|in)\s+([a-zA-Z°]+)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: input, range: NSRange(input.startIndex..., in: input)),
              let valRange = Range(match.range(at: 1), in: input),
              let fromRange = Range(match.range(at: 2), in: input),
              let toRange = Range(match.range(at: 3), in: input),
              let value = Double(input[valRange]) else {
            return nil
        }

        let from = input[fromRange].lowercased()
        let to = input[toRange].lowercased()

        // Temperature
        if let temp = convertTemperature(value, from: from, to: to) {
            return CalculatorResult(expression: input, formattedResult: formatNumber(temp) + " \(to.uppercased())", kind: "Unit")
        }

        // Length (base: meters)
        let lengthToMeters: [String: Double] = [
            "m": 1, "meter": 1, "meters": 1,
            "km": 1000, "kilometer": 1000, "kilometers": 1000,
            "cm": 0.01, "mm": 0.001,
            "mi": 1609.344, "mile": 1609.344, "miles": 1609.344,
            "yd": 0.9144, "yard": 0.9144, "yards": 0.9144,
            "ft": 0.3048, "foot": 0.3048, "feet": 0.3048,
            "in": 0.0254, "inch": 0.0254, "inches": 0.0254
        ]
        if let f = lengthToMeters[from], let t = lengthToMeters[to] {
            return CalculatorResult(expression: input, formattedResult: formatNumber(value * f / t) + " \(to)", kind: "Unit")
        }

        // Mass (base: grams)
        let massToGrams: [String: Double] = [
            "g": 1, "gram": 1, "grams": 1,
            "kg": 1000, "kilogram": 1000, "kilograms": 1000,
            "mg": 0.001,
            "lb": 453.59237, "lbs": 453.59237, "pound": 453.59237, "pounds": 453.59237,
            "oz": 28.349523125, "ounce": 28.349523125, "ounces": 28.349523125
        ]
        if let f = massToGrams[from], let t = massToGrams[to] {
            return CalculatorResult(expression: input, formattedResult: formatNumber(value * f / t) + " \(to)", kind: "Unit")
        }

        // Data (base: bytes)
        let dataToBytes: [String: Double] = [
            "b": 1, "byte": 1, "bytes": 1,
            "kb": 1024, "mb": 1024 * 1024, "gb": pow(1024, 3), "tb": pow(1024, 4)
        ]
        if let f = dataToBytes[from], let t = dataToBytes[to] {
            return CalculatorResult(expression: input, formattedResult: formatNumber(value * f / t) + " \(to.uppercased())", kind: "Unit")
        }

        // Time (base: seconds)
        let timeToSeconds: [String: Double] = [
            "s": 1, "sec": 1, "second": 1, "seconds": 1,
            "min": 60, "mins": 60, "minute": 60, "minutes": 60,
            "h": 3600, "hr": 3600, "hrs": 3600, "hour": 3600, "hours": 3600,
            "d": 86400, "day": 86400, "days": 86400,
            "wk": 604800, "week": 604800, "weeks": 604800
        ]
        if let f = timeToSeconds[from], let t = timeToSeconds[to] {
            return CalculatorResult(expression: input, formattedResult: formatNumber(value * f / t) + " \(to)", kind: "Unit")
        }

        // Currency (offline reference rates relative to USD)
        let usdRates: [String: Double] = [
            "usd": 1.0, "eur": 0.92, "gbp": 0.79, "inr": 84.5, "jpy": 154.0,
            "cad": 1.40, "aud": 1.54, "chf": 0.88, "cny": 7.25, "sgd": 1.34
        ]
        if let f = usdRates[from], let t = usdRates[to] {
            let converted = value / f * t
            return CalculatorResult(expression: input, formattedResult: formatNumber(converted) + " \(to.uppercased())", kind: "Currency")
        }

        return nil
    }

    private func convertTemperature(_ value: Double, from: String, to: String) -> Double? {
        func norm(_ s: String) -> String? {
            if ["c", "°c", "celsius"].contains(s) { return "c" }
            if ["f", "°f", "fahrenheit"].contains(s) { return "f" }
            if ["k", "kelvin"].contains(s) { return "k" }
            return nil
        }
        guard let f = norm(from), let t = norm(to) else { return nil }
        let celsius: Double
        switch f {
        case "c": celsius = value
        case "f": celsius = (value - 32) * 5 / 9
        case "k": celsius = value - 273.15
        default: return nil
        }
        switch t {
        case "c": return celsius
        case "f": return celsius * 9 / 5 + 32
        case "k": return celsius + 273.15
        default: return nil
        }
    }

    // MARK: - Math Evaluator
    private func evaluateMath(_ input: String) -> CalculatorResult? {
        // Handle "X% of Y"
        let pctOf = #"^([+-]?\d+(?:\.\d+)?)\s*%\s*of\s+([+-]?\d+(?:\.\d+)?)$"#
        if let regex = try? NSRegularExpression(pattern: pctOf, options: .caseInsensitive),
           let m = regex.firstMatch(in: input, range: NSRange(input.startIndex..., in: input)),
           let r1 = Range(m.range(at: 1), in: input),
           let r2 = Range(m.range(at: 2), in: input),
           let p = Double(input[r1]), let base = Double(input[r2]) {
            return CalculatorResult(expression: input, formattedResult: formatNumber((p / 100.0) * base), kind: "Math")
        }

        // Only evaluate if it looks like a math expression (contains digit + operator/function/hex)
        let lower = input.lowercased()
        if lower.hasPrefix("0x"), let hexVal = UInt64(lower.dropFirst(2), radix: 16) {
            return CalculatorResult(expression: input, formattedResult: "\(hexVal)", kind: "Math")
        }
        if lower.hasPrefix("0b"), let binVal = UInt64(lower.dropFirst(2), radix: 2) {
            return CalculatorResult(expression: input, formattedResult: "\(binVal)", kind: "Math")
        }

        let hasOperator = input.contains(where: { "+-*/^%()".contains($0) }) || lower.contains("sqrt") || lower.contains("sin") || lower.contains("cos") || lower.contains("tan") || lower.contains("log")
        guard hasOperator, input.contains(where: \.isNumber) || lower.contains("pi") else { return nil }

        // Preprocess ^ to ** not supported by NSExpression directly -> use custom recursive descent parser for full accuracy!
        if let val = MathParser.evaluate(input), val.isFinite {
            return CalculatorResult(expression: input, formattedResult: formatNumber(val), kind: "Math")
        }
        return nil
    }

    private func formatNumber(_ val: Double) -> String {
        if val.truncatingRemainder(dividingBy: 1) == 0 && abs(val) < 1e15 {
            let nf = NumberFormatter()
            nf.numberStyle = .decimal
            nf.maximumFractionDigits = 0
            return nf.string(from: NSNumber(value: val)) ?? String(format: "%.0f", val)
        }
        let nf = NumberFormatter()
        nf.numberStyle = .decimal
        nf.maximumFractionDigits = 6
        nf.minimumFractionDigits = 0
        return nf.string(from: NSNumber(value: val)) ?? String(val)
    }
}

/// Safe recursive-descent math parser supporting +, -, *, /, %, ^, parentheses, pi, e, sqrt, sin, cos, tan, log, ln, abs.
private enum MathParser {
    static func evaluate(_ expr: String) -> Double? {
        var idx = expr.startIndex
        let cleaned = expr.replacingOccurrences(of: ",", with: "")
        idx = cleaned.startIndex

        func skipWS() {
            while idx < cleaned.endIndex && cleaned[idx].isWhitespace {
                idx = cleaned.index(after: idx)
            }
        }

        func parseExpression() -> Double? {
            guard var left = parseTerm() else { return nil }
            while true {
                skipWS()
                guard idx < cleaned.endIndex else { break }
                let ch = cleaned[idx]
                if ch == "+" || ch == "-" {
                    idx = cleaned.index(after: idx)
                    guard let right = parseTerm() else { return nil }
                    left = (ch == "+") ? (left + right) : (left - right)
                } else {
                    break
                }
            }
            return left
        }

        func parseTerm() -> Double? {
            guard var left = parsePower() else { return nil }
            while true {
                skipWS()
                guard idx < cleaned.endIndex else { break }
                let ch = cleaned[idx]
                if ch == "*" || ch == "/" || ch == "%" {
                    idx = cleaned.index(after: idx)
                    guard let right = parsePower() else { return nil }
                    if ch == "*" { left *= right }
                    else if ch == "/" {
                        if right == 0 { return nil }
                        left /= right
                    } else {
                        if right == 0 { return nil }
                        left = left.truncatingRemainder(dividingBy: right)
                    }
                } else {
                    break
                }
            }
            return left
        }

        func parsePower() -> Double? {
            guard let base = parseUnary() else { return nil }
            skipWS()
            if idx < cleaned.endIndex && cleaned[idx] == "^" {
                idx = cleaned.index(after: idx)
                guard let exp = parsePower() else { return nil }
                return pow(base, exp)
            }
            return base
        }

        func parseUnary() -> Double? {
            skipWS()
            guard idx < cleaned.endIndex else { return nil }
            if cleaned[idx] == "-" {
                idx = cleaned.index(after: idx)
                return parseUnary().map { -$0 }
            }
            if cleaned[idx] == "+" {
                idx = cleaned.index(after: idx)
                return parseUnary()
            }
            return parsePrimary()
        }

        func parsePrimary() -> Double? {
            skipWS()
            guard idx < cleaned.endIndex else { return nil }
            if cleaned[idx] == "(" {
                idx = cleaned.index(after: idx)
                guard let val = parseExpression() else { return nil }
                skipWS()
                guard idx < cleaned.endIndex && cleaned[idx] == ")" else { return nil }
                idx = cleaned.index(after: idx)
                return val
            }

            if cleaned[idx].isLetter {
                let start = idx
                while idx < cleaned.endIndex && cleaned[idx].isLetter {
                    idx = cleaned.index(after: idx)
                }
                let ident = cleaned[start..<idx].lowercased()
                if ident == "pi" { return Double.pi }
                if ident == "e" { return M_E }
                skipWS()
                guard idx < cleaned.endIndex && cleaned[idx] == "(" else { return nil }
                idx = cleaned.index(after: idx)
                guard let arg = parseExpression() else { return nil }
                skipWS()
                guard idx < cleaned.endIndex && cleaned[idx] == ")" else { return nil }
                idx = cleaned.index(after: idx)
                switch ident {
                case "sqrt": return arg >= 0 ? sqrt(arg) : nil
                case "sin": return sin(arg)
                case "cos": return cos(arg)
                case "tan": return tan(arg)
                case "log": return arg > 0 ? log10(arg) : nil
                case "ln": return arg > 0 ? log(arg) : nil
                case "abs": return abs(arg)
                case "round": return round(arg)
                case "floor": return floor(arg)
                case "ceil": return ceil(arg)
                default: return nil
                }
            }

            let start = idx
            var seenDot = false
            while idx < cleaned.endIndex && (cleaned[idx].isNumber || (cleaned[idx] == "." && !seenDot)) {
                if cleaned[idx] == "." { seenDot = true }
                idx = cleaned.index(after: idx)
            }
            guard start < idx, let num = Double(cleaned[start..<idx]) else { return nil }
            // Optional k / m / b suffix
            if idx < cleaned.endIndex {
                let suffix = cleaned[idx].lowercased()
                if suffix == "k" { idx = cleaned.index(after: idx); return num * 1_000 }
                if suffix == "m" { idx = cleaned.index(after: idx); return num * 1_000_000 }
                if suffix == "b" { idx = cleaned.index(after: idx); return num * 1_000_000_000 }
            }
            return num
        }

        guard let result = parseExpression() else { return nil }
        skipWS()
        return idx == cleaned.endIndex ? result : nil
    }
}
