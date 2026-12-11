import Foundation

public enum UnitCategory: String, CaseIterable, Identifiable {
    case mass, length, temperature
    public var id: String { rawValue }
    public var title: String {
        switch self { case .mass: return "Маса"; case .length: return "Довжина"; case .temperature: return "Температура" }
    }
    public var units: [AtlasUnit] {
        switch self { case .mass: return [.grain, .gram]; case .length: return [.millimeter, .inch, .centimeter]; case .temperature: return [.celsius, .fahrenheit] }
    }
}
public enum AtlasUnit: String, CaseIterable, Identifiable {
    case grain, gram, millimeter, inch, centimeter, celsius, fahrenheit
    public var id: String { rawValue }
    public var symbol: String {
        switch self { case .grain: return "gr"; case .gram: return "г"; case .millimeter: return "мм"
        case .inch: return "дюйм"; case .centimeter: return "см"; case .celsius: return "°C"; case .fahrenheit: return "°F" }
    }
    public var category: UnitCategory {
        switch self { case .grain, .gram: return .mass; case .millimeter, .inch, .centimeter: return .length
        case .celsius, .fahrenheit: return .temperature }
    }
    private var factor: Double {
        switch self { case .grain: return 0.06479891; case .inch: return 25.4; case .centimeter: return 10; default: return 1 }
    }
    public static func convert(_ value: Double, from: AtlasUnit, to: AtlasUnit) -> Double? {
        guard value.isFinite, from.category == to.category else { return nil }
        let result: Double
        if from.category == .temperature {
            let c = from == .fahrenheit ? (value - 32) * 5 / 9 : value
            guard c >= -273.15 else { return nil }
            result = to == .fahrenheit ? c * 9 / 5 + 32 : c
        } else {
            guard value >= 0 else { return nil }
            result = value * from.factor / to.factor
        }
        return result.isFinite ? result : nil
    }
}
public enum AtlasNumber {
    public static func parse(_ text: String) -> Double? {
        let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard !normalized.isEmpty, let value = Double(normalized), value.isFinite else { return nil }
        return value
    }
    public static func display(_ number: Double?, digits: Int = 3) -> String {
        guard let number, number.isFinite else { return "Не вказано" }
        let formatter = NumberFormatter(); formatter.locale = Locale(identifier: "uk_UA")
        formatter.numberStyle = .decimal; formatter.maximumFractionDigits = digits
        formatter.usesGroupingSeparator = false
        return formatter.string(from: NSNumber(value: number)) ?? "—"
    }
    public static func edit(_ number: Double?) -> String {
        guard let number else { return "" }; return String(number)
    }
}
