import Foundation

public enum KuberaFormat {
    public static func currency(_ value: Double, code: String, compact: Bool = true) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = code
        formatter.maximumFractionDigits = compact ? 1 : 2
        formatter.minimumFractionDigits = compact ? 0 : 2

        if compact {
            let absolute = abs(value)
            if absolute >= 1_000_000_000 {
                return formatter.string(from: NSNumber(value: value / 1_000_000_000)).map { "\($0)B" } ?? "\(value)"
            }
            if absolute >= 1_000_000 {
                return formatter.string(from: NSNumber(value: value / 1_000_000)).map { "\($0)M" } ?? "\(value)"
            }
            if absolute >= 1_000 {
                return formatter.string(from: NSNumber(value: value / 1_000)).map { "\($0)K" } ?? "\(value)"
            }
        }

        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    public static func signedCurrency(_ value: Double, code: String, compact: Bool = true) -> String {
        let formatted = currency(abs(value), code: code, compact: compact)
        return "\(value >= 0 ? "+" : "-")\(formatted)"
    }

    public static func percent(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .percent
        formatter.maximumFractionDigits = 1
        formatter.minimumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value)) ?? "\(value * 100)%"
    }

    public static func signedPercentPoints(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 1
        formatter.minimumFractionDigits = 0
        let formatted = formatter.string(from: NSNumber(value: abs(value))) ?? "\(abs(value))"
        return "\(value >= 0 ? "+" : "-")\(formatted)%"
    }
}
