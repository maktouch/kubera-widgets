import Foundation

public struct KuberaPortfolioDescriptor: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var currency: String?
}

public struct KuberaPortfolio: Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var ticker: String?
    public var timestamp: Date?
    public var netWorth: Double
    public var assetTotal: Double
    public var debtTotal: Double
    public var investable: Double?
    public var assets: [KuberaAsset]
    public var debts: [KuberaAsset]
    public var allocationByAssetClass: [String: Double]
    public var cagr: KuberaCAGR?
    public var chart: KuberaPortfolioChart?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case ticker
        case timestamp
        case netWorth
        case assetTotal
        case debtTotal
        case investable
        case assets = "asset"
        case debts = "debt"
        case allocationByAssetClass
        case cagr
        case chart = "portfolioChart"
    }

    public init(
        id: String,
        name: String,
        ticker: String? = nil,
        timestamp: Date? = nil,
        netWorth: Double,
        assetTotal: Double,
        debtTotal: Double,
        investable: Double? = nil,
        assets: [KuberaAsset] = [],
        debts: [KuberaAsset] = [],
        allocationByAssetClass: [String: Double] = [:],
        cagr: KuberaCAGR? = nil,
        chart: KuberaPortfolioChart? = nil
    ) {
        self.id = id
        self.name = name
        self.ticker = ticker
        self.timestamp = timestamp
        self.netWorth = netWorth
        self.assetTotal = assetTotal
        self.debtTotal = debtTotal
        self.investable = investable
        self.assets = assets
        self.debts = debts
        self.allocationByAssetClass = allocationByAssetClass
        self.cagr = cagr
        self.chart = chart
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? ""
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Kubera"
        ticker = try container.decodeIfPresent(String.self, forKey: .ticker)
        timestamp = try container.decodeFlexibleDateIfPresent(forKey: .timestamp)
        netWorth = try container.decodeFlexibleDoubleIfPresent(forKey: .netWorth) ?? 0
        assetTotal = try container.decodeFlexibleDoubleIfPresent(forKey: .assetTotal) ?? 0
        debtTotal = try container.decodeFlexibleDoubleIfPresent(forKey: .debtTotal) ?? 0
        investable = try container.decodeFlexibleDoubleIfPresent(forKey: .investable)
        assets = try container.decodeIfPresent([KuberaAsset].self, forKey: .assets) ?? []
        debts = try container.decodeIfPresent([KuberaAsset].self, forKey: .debts) ?? []
        allocationByAssetClass = try container.decodeIfPresent([String: FlexibleDouble].self, forKey: .allocationByAssetClass)?
            .mapValues(\.value) ?? [:]
        cagr = try container.decodeIfPresent(KuberaCAGR.self, forKey: .cagr)
        // The chart only feeds the all-time change, so a shape we cannot read must not fail the whole portfolio.
        chart = try? container.decodeIfPresent(KuberaPortfolioChart.self, forKey: .chart)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(ticker, forKey: .ticker)
        // Epoch seconds, so the cached copy reads back through the same flexible date decoding as the API's ISO string.
        try container.encodeIfPresent(timestamp?.timeIntervalSince1970, forKey: .timestamp)
        try container.encode(netWorth, forKey: .netWorth)
        try container.encode(assetTotal, forKey: .assetTotal)
        try container.encode(debtTotal, forKey: .debtTotal)
        try container.encodeIfPresent(investable, forKey: .investable)
        try container.encode(assets, forKey: .assets)
        try container.encode(debts, forKey: .debts)
        try container.encode(allocationByAssetClass, forKey: .allocationByAssetClass)
        try container.encodeIfPresent(cagr, forKey: .cagr)
        try container.encodeIfPresent(chart, forKey: .chart)
    }
}

/// Net worth series behind the chart in the Kubera app. It starts at the portfolio start date, in the portfolio currency.
public struct KuberaPortfolioChart: Codable, Equatable, Sendable {
    public var granularity: String?
    public var points: [KuberaChartPoint]

    enum CodingKeys: String, CodingKey {
        case granularity
        case points
    }

    public init(granularity: String? = nil, points: [KuberaChartPoint]) {
        self.granularity = granularity
        self.points = points
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        granularity = try? container.decodeIfPresent(String.self, forKey: .granularity)
        points = (try container.decodeIfPresent([Lossy<KuberaChartPoint>].self, forKey: .points) ?? []).compactMap(\.value)
    }
}

/// Decodes to nil instead of throwing, so one unreadable point does not cost the whole series.
private struct Lossy<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: Decoder) throws {
        value = try? Value(from: decoder)
    }
}

public struct KuberaChartPoint: Codable, Equatable, Sendable {
    public var date: Date
    public var value: Double

    enum CodingKeys: String, CodingKey {
        case date
        case value
    }

    public init(date: Date, value: Double) {
        self.date = date
        self.value = value
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let date = try container.decodeFlexibleDateIfPresent(forKey: .date),
              let value = try container.decodeFlexibleDoubleIfPresent(forKey: .value)
        else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Expected a chart point with a date and a value")
            )
        }
        self.date = date
        self.value = value
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        // Epoch seconds, so the cached copy reads back through the same flexible date decoding as the API's `YYYY-MM-DD`.
        try container.encode(date.timeIntervalSince1970, forKey: .date)
        try container.encode(value, forKey: .value)
    }
}

public struct KuberaCAGR: Codable, Equatable, Sendable {
    public var ytdNetWorth: Double?
    public var qtdNetWorth: Double?
    public var yearlyNetWorth: Double?
    public var allTimeNetWorth: Double?
    public var ytdInvestable: Double?
    public var qtdInvestable: Double?
    public var yearlyInvestable: Double?
    public var allTimeInvestable: Double?

    enum CodingKeys: String, CodingKey {
        case ytdNetWorth = "ytd_networth"
        case qtdNetWorth = "qtd_networth"
        case yearlyNetWorth = "yearly_networth"
        case allTimeNetWorth = "alltime_networth"
        case ytdInvestable = "ytd_investable"
        case qtdInvestable = "qtd_investable"
        case yearlyInvestable = "yearly_investable"
        case allTimeInvestable = "alltime_investable"
    }

    public init(
        ytdNetWorth: Double? = nil,
        qtdNetWorth: Double? = nil,
        yearlyNetWorth: Double? = nil,
        allTimeNetWorth: Double? = nil,
        ytdInvestable: Double? = nil,
        qtdInvestable: Double? = nil,
        yearlyInvestable: Double? = nil,
        allTimeInvestable: Double? = nil
    ) {
        self.ytdNetWorth = ytdNetWorth
        self.qtdNetWorth = qtdNetWorth
        self.yearlyNetWorth = yearlyNetWorth
        self.allTimeNetWorth = allTimeNetWorth
        self.ytdInvestable = ytdInvestable
        self.qtdInvestable = qtdInvestable
        self.yearlyInvestable = yearlyInvestable
        self.allTimeInvestable = allTimeInvestable
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        ytdNetWorth = try container.decodeFlexibleDoubleIfPresent(forKey: .ytdNetWorth)
        qtdNetWorth = try container.decodeFlexibleDoubleIfPresent(forKey: .qtdNetWorth)
        yearlyNetWorth = try container.decodeFlexibleDoubleIfPresent(forKey: .yearlyNetWorth)
        allTimeNetWorth = try container.decodeFlexibleDoubleIfPresent(forKey: .allTimeNetWorth)
        ytdInvestable = try container.decodeFlexibleDoubleIfPresent(forKey: .ytdInvestable)
        qtdInvestable = try container.decodeFlexibleDoubleIfPresent(forKey: .qtdInvestable)
        yearlyInvestable = try container.decodeFlexibleDoubleIfPresent(forKey: .yearlyInvestable)
        allTimeInvestable = try container.decodeFlexibleDoubleIfPresent(forKey: .allTimeInvestable)
    }
}

public struct KuberaAsset: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var ticker: String?
    public var value: MoneyValue
    public var cost: MoneyValue?
    /// Units held. For an asset without a unit price this is the amount itself, in the asset's currency.
    public var quantity: Double?
    /// Present when the value is a quantity times a unit price.
    public var rate: KuberaAssetRate?
    public var sectionName: String?
    public var sheetName: String?
    public var sheetID: String?
    public var assetClass: String?
    public var category: String?
    public var liquidity: String?
    public var investable: Bool?
    public var hidden: Bool?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case ticker
        case value
        case cost
        case quantity
        case rate
        case sectionName
        case sheetName
        case sheetID = "sheetId"
        case assetClass
        case category
        case liquidity
        case investable
        case hidden
    }

    public init(
        id: String,
        name: String,
        ticker: String? = nil,
        value: MoneyValue,
        cost: MoneyValue? = nil,
        sectionName: String? = nil,
        sheetName: String? = nil,
        sheetID: String? = nil,
        assetClass: String? = nil,
        category: String? = nil,
        liquidity: String? = nil,
        investable: Bool? = nil,
        hidden: Bool? = nil,
        quantity: Double? = nil,
        rate: KuberaAssetRate? = nil
    ) {
        self.id = id
        self.name = name
        self.ticker = ticker
        self.value = value
        self.cost = cost
        self.quantity = quantity
        self.rate = rate
        self.sectionName = sectionName
        self.sheetName = sheetName
        self.sheetID = sheetID
        self.assetClass = assetClass
        self.category = category
        self.liquidity = liquidity
        self.investable = investable
        self.hidden = hidden
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Asset"
        ticker = try container.decodeIfPresent(String.self, forKey: .ticker)
        value = try container.decodeIfPresent(MoneyValue.self, forKey: .value) ?? MoneyValue(amount: 0)
        cost = try container.decodeIfPresent(MoneyValue.self, forKey: .cost)
        // Only used to find an exchange-rate reference for history, so an unexpected shape must not fail the asset.
        quantity = try? container.decodeFlexibleDoubleIfPresent(forKey: .quantity)
        rate = try? container.decodeIfPresent(KuberaAssetRate.self, forKey: .rate)
        sectionName = try container.decodeIfPresent(String.self, forKey: .sectionName)
        sheetName = try container.decodeIfPresent(String.self, forKey: .sheetName)
        sheetID = try container.decodeIfPresent(String.self, forKey: .sheetID)
        assetClass = try container.decodeIfPresent(String.self, forKey: .assetClass)
        category = try container.decodeIfPresent(String.self, forKey: .category)
        liquidity = try container.decodeIfPresent(String.self, forKey: .liquidity)
        investable = try container.decodeFlexibleBoolIfPresent(forKey: .investable)
        hidden = try container.decodeFlexibleBoolIfPresent(forKey: .hidden)
    }
}

/// Net worth series from `/portfolio/{id}/history`, in the portfolio currency. Kubera keeps one point a day for about the last month and one a week before that.
public struct KuberaPortfolioHistory: Codable, Equatable, Sendable {
    public var points: [KuberaHistoryPoint]

    enum CodingKeys: String, CodingKey {
        case points = "portfolioDataPoints"
    }

    public init(points: [KuberaHistoryPoint]) {
        self.points = points
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        points = (try container.decodeIfPresent([Lossy<KuberaHistoryPoint>].self, forKey: .points) ?? []).compactMap(\.value)
    }

    /// The calendar day `date` falls on, in the form history points use: midnight UTC of that day.
    /// Only the calendar's time zone is used. Kubera's dates are Gregorian, whatever calendar the device is set to.
    public static func day(containing date: Date, calendar: Calendar = .current) -> Date {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = calendar.timeZone
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let components = local.dateComponents([.year, .month, .day], from: date)
        return utc.date(from: components) ?? date
    }

    /// The latest point on or before `day`, looking back at most `toleranceDays` further.
    public func point(onOrBefore day: Date, toleranceDays: Int) -> KuberaHistoryPoint? {
        let earliest = day.addingTimeInterval(-Double(toleranceDays) * 86_400)
        return points
            .filter { $0.date <= day && $0.date >= earliest }
            .max { $0.date < $1.date }
    }
}

public struct KuberaHistoryPoint: Codable, Equatable, Sendable {
    /// Midnight UTC of the calendar day the point stands for.
    public var date: Date
    public var netWorth: Double
    public var investable: Double?

    enum CodingKeys: String, CodingKey {
        case date
        case netWorth = "value"
        case investable = "investibleTotal"
    }

    public init(date: Date, netWorth: Double, investable: Double? = nil) {
        self.date = date
        self.netWorth = netWorth
        self.investable = investable
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let date = try container.decodeFlexibleDateIfPresent(forKey: .date),
              let netWorth = try container.decodeFlexibleDoubleIfPresent(forKey: .netWorth)
        else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Expected a history point with a date and a value")
            )
        }
        self.date = date
        self.netWorth = netWorth
        investable = try? container.decodeFlexibleDoubleIfPresent(forKey: .investable)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        // Epoch seconds, for the same reason as `KuberaChartPoint`.
        try container.encode(date.timeIntervalSince1970, forKey: .date)
        try container.encode(netWorth, forKey: .netWorth)
        try container.encodeIfPresent(investable, forKey: .investable)
    }
}

public struct KuberaAssetRate: Codable, Equatable, Sendable {
    public var currency: String?

    public init(currency: String? = nil) {
        self.currency = currency
    }
}

/// Value series for one asset from `/item/{id}/history`, on the same days as the portfolio history.
/// `value` is in `currency`, which Kubera sets to the portfolio currency whatever currency the asset itself is in.
public struct KuberaItemHistory: Codable, Equatable, Sendable {
    public var currency: String?
    public var points: [KuberaItemHistoryPoint]

    enum CodingKeys: String, CodingKey {
        case currency = "itemCurrency"
        case points = "itemDataPoints"
    }

    public init(currency: String? = nil, points: [KuberaItemHistoryPoint]) {
        self.currency = currency
        self.points = points
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        currency = try? container.decodeIfPresent(String.self, forKey: .currency)
        points = (try container.decodeIfPresent([Lossy<KuberaItemHistoryPoint>].self, forKey: .points) ?? []).compactMap(\.value)
    }

    /// Drops the points before `cutoff`, except the latest of them: a later day with no point of its own takes its value from there.
    func trimmed(from cutoff: Date) -> KuberaItemHistory {
        var kept = points.filter { $0.date >= cutoff }
        if let anchor = points.filter({ $0.date < cutoff }).max(by: { $0.date < $1.date }) {
            kept.insert(anchor, at: 0)
        }
        return KuberaItemHistory(currency: currency, points: kept)
    }
}

public struct KuberaItemHistoryPoint: Codable, Equatable, Sendable {
    /// Midnight UTC of the calendar day the point stands for.
    public var date: Date
    public var value: Double
    public var quantity: Double?

    enum CodingKeys: String, CodingKey {
        case date
        case value
        case quantity
    }

    public init(date: Date, value: Double, quantity: Double? = nil) {
        self.date = date
        self.value = value
        self.quantity = quantity
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let date = try container.decodeFlexibleDateIfPresent(forKey: .date),
              let value = try container.decodeFlexibleDoubleIfPresent(forKey: .value)
        else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Expected an item history point with a date and a value")
            )
        }
        self.date = date
        self.value = value
        quantity = try? container.decodeFlexibleDoubleIfPresent(forKey: .quantity)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        // Epoch seconds, for the same reason as `KuberaChartPoint`.
        try container.encode(date.timeIntervalSince1970, forKey: .date)
        try container.encode(value, forKey: .value)
        try container.encodeIfPresent(quantity, forKey: .quantity)
    }
}

public struct MoneyValue: Codable, Equatable, Sendable {
    public var amount: Double
    public var currency: String?

    public init(amount: Double, currency: String? = nil) {
        self.amount = amount
        self.currency = currency
    }

    public init(from decoder: Decoder) throws {
        if let value = try? FlexibleDouble(from: decoder) {
            amount = value.value
            currency = nil
            return
        }

        let container = try decoder.container(keyedBy: CodingKeys.self)
        amount = try container.decodeFlexibleDoubleIfPresent(forKey: .amount) ?? 0
        currency = try container.decodeIfPresent(String.self, forKey: .currency)
    }
}

public struct KuberaPortfolioEnvelope: Decodable, Sendable {
    public var data: KuberaPortfolio
}

public struct KuberaPortfolioListEnvelope: Decodable, Sendable {
    public var data: [KuberaPortfolioDescriptor]
}

public struct KuberaPortfolioHistoryEnvelope: Decodable, Sendable {
    public var data: KuberaPortfolioHistory
}

public struct KuberaItemHistoryEnvelope: Decodable, Sendable {
    public var data: KuberaItemHistory
}

public struct FlexibleDouble: Codable, Equatable, Sendable {
    public var value: Double

    public init(_ value: Double) {
        self.value = value
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Double.self) {
            self.value = value
        } else if let value = try? container.decode(Int.self) {
            self.value = Double(value)
        } else if let value = try? container.decode(String.self),
                  let number = Double(value.replacingOccurrences(of: ",", with: "")) {
            self.value = number
        } else {
            throw DecodingError.typeMismatch(
                Double.self,
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Expected a numeric value")
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}

public struct FlexibleBool: Codable, Equatable, Sendable {
    public var value: Bool

    public init(_ value: Bool) {
        self.value = value
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Bool.self) {
            self.value = value
            return
        }

        if let value = try? container.decode(Int.self) {
            self.value = value != 0
            return
        }

        if let rawValue = try? container.decode(String.self) {
            let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if ["true", "yes", "y", "1", "investable", "investable_cash", "investable_easy_convert"].contains(value) {
                self.value = true
                return
            }
            if ["false", "no", "n", "0", "non_investable", "none"].contains(value) {
                self.value = false
                return
            }
        }

        throw DecodingError.typeMismatch(
            Bool.self,
            DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Expected a flexible boolean value")
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}

extension KeyedDecodingContainer {
    func decodeFlexibleDoubleIfPresent(forKey key: Key) throws -> Double? {
        try decodeIfPresent(FlexibleDouble.self, forKey: key)?.value
    }

    func decodeFlexibleBoolIfPresent(forKey key: Key) throws -> Bool? {
        try decodeIfPresent(FlexibleBool.self, forKey: key)?.value
    }

    func decodeFlexibleDateIfPresent(forKey key: Key) throws -> Date? {
        if let seconds = try? decodeFlexibleDoubleIfPresent(forKey: key) {
            let normalized = seconds > 10_000_000_000 ? seconds / 1_000 : seconds
            return Date(timeIntervalSince1970: normalized)
        }

        guard let raw = try decodeIfPresent(String.self, forKey: key) else {
            return nil
        }

        if let seconds = Double(raw) {
            let normalized = seconds > 10_000_000_000 ? seconds / 1_000 : seconds
            return Date(timeIntervalSince1970: normalized)
        }

        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: raw) ?? ISO8601DateFormatter().date(from: raw) {
            return date
        }

        // The date-only formatter also accepts the date at the start of a longer string, so it is only tried on a bare `YYYY-MM-DD`.
        guard raw.count == 10 else {
            return nil
        }
        let dateOnly = ISO8601DateFormatter()
        dateOnly.formatOptions = [.withFullDate]
        return dateOnly.date(from: raw)
    }
}
