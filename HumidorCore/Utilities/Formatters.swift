import Foundation

public enum MoneyFormat {
    private static let currency: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = "USD"
        f.maximumFractionDigits = 0
        return f
    }()

    private static let currencyPrecise: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = "USD"
        f.maximumFractionDigits = 2
        return f
    }()

    public static func dollars(_ cents: Int, precise: Bool = false) -> String {
        let value = NSNumber(value: Double(cents) / 100.0)
        return (precise ? currencyPrecise : currency).string(from: value) ?? "$0"
    }
}

public enum ConfidenceLabel {
    public static func text(for confidence: Double) -> String {
        switch confidence {
        case 0.85...: return "High confidence"
        case 0.65..<0.85: return "Good estimate"
        default: return "Sparse data"
        }
    }
}
