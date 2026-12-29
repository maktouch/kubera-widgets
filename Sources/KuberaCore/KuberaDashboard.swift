import Foundation

public struct KuberaDashboard: Equatable, Sendable {
    public var portfolioID: String
    public var portfolioName: String
    public var currencyCode: String
    public var fetchedAt: Date
    public var netWorth: Double
    public var assetTotal: Double
    public var debtTotal: Double
    public var investable: Double
    public var oneDayNetWorthChange: KuberaValueChange?
    public var oneMonthNetWorthChange: KuberaValueChange?
    /// Net worth change since the portfolio start date.
    public var allTimeNetWorthChange: KuberaValueChange?
    public var oneDayInvestableChange: KuberaValueChange?
    public var allocation: [KuberaAllocationSlice]
    public var tableSection: KuberaAssetSection
    public var netWorthTrend: [KuberaTrendPoint]
    public var cagr: KuberaCAGR?

    public init(
        portfolioID: String = "",
        portfolioName: String,
        currencyCode: String,
        fetchedAt: Date,
        netWorth: Double,
        assetTotal: Double,
        debtTotal: Double,
        investable: Double,
        oneDayNetWorthChange: KuberaValueChange?,
        oneMonthNetWorthChange: KuberaValueChange?,
        allTimeNetWorthChange: KuberaValueChange?,
        oneDayInvestableChange: KuberaValueChange?,
        allocation: [KuberaAllocationSlice],
        tableSection: KuberaAssetSection,
        netWorthTrend: [KuberaTrendPoint] = [],
        cagr: KuberaCAGR? = nil
    ) {
        self.portfolioID = portfolioID
        self.portfolioName = portfolioName
        self.currencyCode = currencyCode
        self.fetchedAt = fetchedAt
        self.netWorth = netWorth
        self.assetTotal = assetTotal
        self.debtTotal = debtTotal
        self.investable = investable
        self.oneDayNetWorthChange = oneDayNetWorthChange
        self.oneMonthNetWorthChange = oneMonthNetWorthChange
        self.allTimeNetWorthChange = allTimeNetWorthChange
        self.oneDayInvestableChange = oneDayInvestableChange
        self.allocation = allocation
        self.tableSection = tableSection
        self.netWorthTrend = netWorthTrend
        self.cagr = cagr
    }

    public var assetsURL: URL {
        URL(string: "https://app.kubera.com/assets")!
    }

    public var tableSectionURL: URL {
        guard !portfolioID.isEmpty, let sheetID = tableSection.sheetID, !sheetID.isEmpty else {
            return assetsURL
        }

        var components = URLComponents()
        components.scheme = "https"
        components.host = "app.kubera.com"
        components.path = "/assets"
        components.queryItems = [
            URLQueryItem(name: "portfolio_id", value: portfolioID)
        ]
        components.fragment = "sheet_id=\(sheetID)"
        return components.url ?? assetsURL
    }
}

public struct KuberaTrendPoint: Equatable, Sendable {
    public var date: Date
    public var value: Double
}

public struct KuberaAllocationSlice: Equatable, Sendable {
    public var name: String
    public var percent: Double
}

public struct KuberaAssetSection: Equatable, Sendable {
    public var name: String
    public var sheetID: String?
    public var rows: [KuberaAssetRow]
    public var total: Double
    public var totalCurrencyCode: String?
    public var dayChange: KuberaValueChange?
    public var monthChange: KuberaValueChange?
    /// Gain over cost basis for the assets that have one. Nil when no asset has a cost, or a cost is in another currency than its value.
    public var allTimeChange: KuberaValueChange?
    public var trend: [KuberaTrendPoint]

    public init(
        name: String,
        sheetID: String? = nil,
        rows: [KuberaAssetRow],
        total: Double,
        totalCurrencyCode: String? = nil,
        dayChange: KuberaValueChange?,
        monthChange: KuberaValueChange?,
        allTimeChange: KuberaValueChange?,
        trend: [KuberaTrendPoint]
    ) {
        self.name = name
        self.sheetID = sheetID
        self.rows = rows
        self.total = total
        self.totalCurrencyCode = totalCurrencyCode
        self.dayChange = dayChange
        self.monthChange = monthChange
        self.allTimeChange = allTimeChange
        self.trend = trend
    }
}

public struct KuberaAssetRow: Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var ticker: String?
    public var value: Double
    public var currencyCode: String
    public var dayChange: KuberaValueChange?
    public var monthChange: KuberaValueChange?

    public init(
        id: String,
        name: String,
        ticker: String?,
        value: Double,
        currencyCode: String = "USD",
        dayChange: KuberaValueChange?,
        monthChange: KuberaValueChange?
    ) {
        self.id = id
        self.name = name
        self.ticker = ticker
        self.value = value
        self.currencyCode = currencyCode
        self.dayChange = dayChange
        self.monthChange = monthChange
    }
}

public enum KuberaSectionCatalog {
    private static let key = "KuberaSectionNames"

    public static func sectionNames(defaults: UserDefaults = KuberaSharedDefaults.defaults) -> [String] {
        if let names = defaults.stringArray(forKey: key), !names.isEmpty {
            return names
        }

        if let portfolio = KuberaPortfolioCacheStore(defaults: defaults).cached(maxAge: .infinity)?.portfolio {
            let names = portfolio.availableSectionNames
            save(names, defaults: defaults)
            return names
        }

        return []
    }

    public static func save(_ portfolio: KuberaPortfolio, defaults: UserDefaults = KuberaSharedDefaults.defaults) {
        save(portfolio.availableSectionNames, defaults: defaults)
    }

    private static func save(_ names: [String], defaults: UserDefaults) {
        defaults.set(names, forKey: key)
        KuberaSharedDefaults.mirrorToWidgetContainer(from: defaults)
    }
}

public final class KuberaPortfolioService: @unchecked Sendable {
    private let credentials: KuberaCredentials
    private let apiClient: KuberaAPIClient
    private let cacheStore: KuberaPortfolioCacheStore
    private let snapshotStore: KuberaSnapshotStore
    private let itemHistoryStore: KuberaItemHistoryStore
    private let defaults: UserDefaults

    public init(
        credentials: KuberaCredentials,
        apiClient: KuberaAPIClient? = nil,
        defaults: UserDefaults = KuberaSharedDefaults.defaults
    ) {
        self.credentials = credentials
        self.apiClient = apiClient ?? KuberaAPIClient(credentials: credentials)
        self.cacheStore = KuberaPortfolioCacheStore(defaults: defaults)
        self.snapshotStore = KuberaSnapshotStore(defaults: defaults)
        self.itemHistoryStore = KuberaItemHistoryStore(defaults: defaults)
        self.defaults = defaults
    }

    /// - Parameter includeSectionHistory: Also load Kubera's value history for each asset in the section, one request per asset, so the section's day and month changes and its trend do not depend on local snapshots. Only worth it where the section is shown.
    public func dashboard(
        sectionName requestedSectionName: String? = nil,
        forceRefresh: Bool = false,
        includeSectionHistory: Bool = false
    ) async throws -> KuberaDashboard {
        let maxAge = TimeInterval(max(1, credentials.cacheMinutes) * 60)
        let portfolio: KuberaPortfolio
        let history: KuberaPortfolioHistory?
        let fetchedAt: Date

        if !forceRefresh, let cached = cacheStore.cached(maxAge: maxAge) {
            portfolio = cached.portfolio
            history = cached.history
            fetchedAt = cached.savedAt
            KuberaSectionCatalog.save(cached.portfolio, defaults: defaults)
        } else {
            portfolio = try await apiClient.fetchPortfolio()
            // History only supplies baselines, so a failure here must not cost the portfolio that was just fetched. The last series that did load still holds the older baselines.
            if let fetched = try? await apiClient.fetchNetWorthHistory(portfolioID: portfolio.id) {
                history = fetched
            } else if let previous = cacheStore.cached(maxAge: .infinity), previous.portfolio.id == portfolio.id {
                history = previous.history
            } else {
                history = nil
            }
            fetchedAt = Date()
            cacheStore.save(portfolio, history: history, savedAt: fetchedAt)
            snapshotStore.record(portfolio.snapshot(date: fetchedAt))
        }

        let sectionName = requestedSectionName ?? credentials.defaultSectionName
        let itemHistories = includeSectionHistory
            ? await sectionItemHistories(for: portfolio, sectionName: sectionName, portfolioFetchedAt: fetchedAt)
            : [:]

        return makeDashboard(from: portfolio, history: history, itemHistories: itemHistories, fetchedAt: fetchedAt, sectionName: sectionName)
    }

    /// Histories for the section's assets, plus one exchange-rate reference per foreign currency among them. Whatever cannot be loaded is simply absent.
    private func sectionItemHistories(
        for portfolio: KuberaPortfolio,
        sectionName: String?,
        portfolioFetchedAt: Date
    ) async -> [String: KuberaItemHistory] {
        let assets = sectionSelection(in: portfolio, requestedSectionName: sectionName).assets
        let portfolioCurrency = portfolio.displayCurrencyCode
        var references = Set<String>()
        for asset in assets {
            guard let currency = asset.value.currency?.uppercased(), currency != portfolioCurrency else {
                continue
            }
            if let reference = KuberaSectionHistory.exchangeRateReference(for: currency, in: portfolio.assets) {
                references.insert(reference.id)
            } else if asset.value.amount != 0 {
                // Without a rate for this holding the section history cannot be built, so its requests would be wasted.
                return [:]
            }
        }

        var seen = Set<String>()
        let wanted = (assets.map(\.id) + references).filter { seen.insert($0).inserted }

        var histories = itemHistoryStore.histories(fetchedSince: portfolioFetchedAt).filter { wanted.contains($0.key) }
        let missing = wanted.filter { histories[$0] == nil }
        guard !missing.isEmpty else {
            return histories
        }

        // No day before the month baseline and its tolerance is ever asked for.
        let cutoff = KuberaPortfolioHistory.day(containing: Date()).addingTimeInterval(-45 * 24 * 60 * 60)
        var fetched: [String: KuberaItemHistory] = [:]
        // A few at a time: a large section should not open a connection per asset at once.
        for start in stride(from: 0, to: missing.count, by: 6) {
            guard !Task.isCancelled else {
                break
            }
            let batch = missing[start..<min(start + 6, missing.count)]
            await withTaskGroup(of: (String, KuberaItemHistory?).self) { group in
                for id in batch {
                    group.addTask { [apiClient] in
                        (id, try? await apiClient.fetchItemHistory(itemID: id))
                    }
                }
                for await (id, history) in group {
                    guard let history else {
                        continue
                    }
                    // A reference is kept whole: an older point carried into the window is converted at the rate of its own day.
                    fetched[id] = references.contains(id) ? history : history.trimmed(from: cutoff)
                }
            }
        }

        if !fetched.isEmpty {
            // Never earlier than the portfolio, even if the clock stepped back, or the entries would read as stale next time.
            itemHistoryStore.merge(fetched, fetchedAt: max(Date(), portfolioFetchedAt), keepingFetchedSince: portfolioFetchedAt)
            histories.merge(fetched) { _, new in new }
        }
        return histories
    }

    private func makeDashboard(
        from portfolio: KuberaPortfolio,
        history: KuberaPortfolioHistory?,
        itemHistories: [String: KuberaItemHistory],
        fetchedAt: Date,
        sectionName requestedSectionName: String?
    ) -> KuberaDashboard {
        let now = Date()
        let investable = portfolio.investable ?? portfolio.assets
            .filter { $0.investable == true && $0.hidden != true }
            .reduce(0) { $0 + $1.value.amount }

        let dayInterval: TimeInterval = 24 * 60 * 60
        let monthInterval: TimeInterval = 30 * 24 * 60 * 60
        let snapshots = snapshotStore.snapshots()

        // Kubera's own series gives the previous close and the close a month back without waiting for local snapshots to build up.
        // A point further off than the tolerance is not the period the row is labelled with, so it is not used.
        let today = KuberaPortfolioHistory.day(containing: now)
        let dayBaseline = history?.point(onOrBefore: today.addingTimeInterval(-dayInterval), toleranceDays: 2)
        let monthBaseline = history?.point(onOrBefore: today.addingTimeInterval(-monthInterval), toleranceDays: 7)

        let allocation = portfolio.allocationByAssetClass
            .filter { $0.value > 0 }
            .sorted { $0.value > $1.value }
            .map { KuberaAllocationSlice(name: $0.key, percent: $0.value) }

        return KuberaDashboard(
            portfolioID: portfolio.id,
            portfolioName: portfolio.name,
            currencyCode: portfolio.displayCurrencyCode,
            fetchedAt: fetchedAt,
            netWorth: portfolio.netWorth,
            assetTotal: portfolio.assetTotal,
            debtTotal: portfolio.debtTotal,
            investable: investable,
            oneDayNetWorthChange: dayBaseline.map { KuberaValueChange(current: portfolio.netWorth, baseline: $0.netWorth, baselineDate: $0.date) }
                ?? snapshotStore.valueChange(current: portfolio.netWorth, metric: .netWorth, interval: dayInterval, now: now),
            oneMonthNetWorthChange: monthBaseline.map { KuberaValueChange(current: portfolio.netWorth, baseline: $0.netWorth, baselineDate: $0.date) }
                ?? snapshotStore.valueChange(current: portfolio.netWorth, metric: .netWorth, interval: monthInterval, now: now),
            allTimeNetWorthChange: allTimeNetWorthChange(from: portfolio),
            oneDayInvestableChange: dayBaseline.flatMap { point in
                point.investable.map { KuberaValueChange(current: investable, baseline: $0, baselineDate: point.date) }
            } ?? snapshotStore.valueChange(current: investable, metric: .investable, interval: dayInterval, now: now),
            allocation: allocation,
            tableSection: makeSection(from: portfolio, requestedSectionName: requestedSectionName, itemHistories: itemHistories, today: today, dayInterval: dayInterval, monthInterval: monthInterval, now: now, snapshots: snapshots),
            netWorthTrend: historyTrendPoints(from: history, today: today, current: portfolio.netWorth, now: now)
                ?? trendPoints(from: snapshots, current: portfolio.netWorth, now: now) { $0.netWorth },
            cagr: portfolio.cagr
        )
    }

    private func sectionSelection(in portfolio: KuberaPortfolio, requestedSectionName: String?) -> (name: String, assets: [KuberaAsset]) {
        let visibleAssets = portfolio.assets.filter { $0.hidden != true }

        if let requestedSectionName, !requestedSectionName.isEmpty {
            let assets = visibleAssets.filter {
                $0.sectionName?.localizedCaseInsensitiveContains(requestedSectionName) == true ||
                $0.sheetName?.localizedCaseInsensitiveContains(requestedSectionName) == true
            }
            return (requestedSectionName, assets)
        }

        let grouped = Dictionary(grouping: visibleAssets) { asset in
            asset.sectionName ?? asset.sheetName ?? "Assets"
        }
        // Ties go to the name that sorts first, so every call picks the same section.
        let largest = grouped.max { lhs, rhs in
            let lhsTotal = lhs.value.reduce(0) { $0 + $1.value.amount }
            let rhsTotal = rhs.value.reduce(0) { $0 + $1.value.amount }
            return lhsTotal == rhsTotal ? lhs.key > rhs.key : lhsTotal < rhsTotal
        }
        return (largest?.key ?? "Assets", largest?.value ?? visibleAssets)
    }

    private func makeSection(
        from portfolio: KuberaPortfolio,
        requestedSectionName: String?,
        itemHistories: [String: KuberaItemHistory],
        today: Date,
        dayInterval: TimeInterval,
        monthInterval: TimeInterval,
        now: Date,
        snapshots: [KuberaPortfolioSnapshot]
    ) -> KuberaAssetSection {
        let (sectionName, sectionAssets) = sectionSelection(in: portfolio, requestedSectionName: requestedSectionName)

        let sortedAssets = sectionAssets.sorted { $0.value.amount > $1.value.amount }
        let assetIDs = sortedAssets.map(\.id)
        let total = sortedAssets.reduce(0) { $0 + $1.value.amount }

        // Same baselines as net worth, rebuilt from the assets' own histories. Without them, local snapshots are the only source.
        let sectionHistory = KuberaSectionHistory(
            assets: sortedAssets,
            allAssets: portfolio.assets,
            histories: itemHistories,
            portfolioCurrency: portfolio.displayCurrencyCode
        )
        let dayBaseline = sectionHistory?.day(onOrBefore: today.addingTimeInterval(-dayInterval), toleranceDays: 2)
        let monthBaseline = sectionHistory?.day(onOrBefore: today.addingTimeInterval(-monthInterval), toleranceDays: 7)

        func assetChange(_ asset: KuberaAsset, since baseline: Date?, interval: TimeInterval) -> KuberaValueChange? {
            guard let sectionHistory, let baseline else {
                return snapshotStore.assetChange(assetID: asset.id, current: asset.value.amount, interval: interval, now: now)
            }
            // An asset that did not exist on the baseline day has no change to show; a snapshot from some other day is not a substitute.
            return sectionHistory.value(of: asset.id, on: baseline).map {
                KuberaValueChange(current: asset.value.amount, baseline: $0, baselineDate: baseline)
            }
        }

        func sectionChange(since baseline: Date?, interval: TimeInterval) -> KuberaValueChange? {
            guard let sectionHistory, let baseline else {
                return snapshotStore.assetGroupChange(assetIDs: assetIDs, current: total, interval: interval, now: now)
            }
            return KuberaValueChange(current: total, baseline: sectionHistory.total(on: baseline), baselineDate: baseline)
        }
        let sectionCurrencies = Set(sortedAssets.compactMap { $0.value.currency?.uppercased() })
        let sectionCurrencyCode = sectionCurrencies.count == 1 ? sectionCurrencies.first : (sortedAssets.isEmpty ? portfolio.displayCurrencyCode : nil)
        let sectionSheetIDs = Set(sortedAssets.compactMap { $0.sheetID?.nilIfBlank })
        let sectionSheetID = sectionSheetIDs.count == 1 ? sectionSheetIDs.first : nil
        let rows = sortedAssets.map { asset in
            KuberaAssetRow(
                id: asset.id,
                name: asset.name,
                ticker: asset.ticker,
                value: asset.value.amount,
                currencyCode: asset.value.currency?.uppercased() ?? portfolio.displayCurrencyCode,
                dayChange: assetChange(asset, since: dayBaseline, interval: dayInterval),
                monthChange: assetChange(asset, since: monthBaseline, interval: monthInterval)
            )
        }

        return KuberaAssetSection(
            name: sectionName,
            sheetID: sectionSheetID,
            rows: rows,
            total: total,
            totalCurrencyCode: sectionCurrencyCode,
            dayChange: sectionChange(since: dayBaseline, interval: dayInterval),
            monthChange: sectionChange(since: monthBaseline, interval: monthInterval),
            allTimeChange: costBasisChange(for: sortedAssets, portfolioCurrency: portfolio.displayCurrencyCode),
            trend: sectionHistoryTrendPoints(from: sectionHistory, today: today, current: total, now: now)
                ?? sectionTrendPoints(from: snapshots, assetIDs: assetIDs, current: total, now: now)
        )
    }

    private func allTimeNetWorthChange(from portfolio: KuberaPortfolio) -> KuberaValueChange? {
        guard let start = portfolio.chart?.points.min(by: { $0.date < $1.date }) else {
            return nil
        }
        return KuberaValueChange(current: portfolio.netWorth, baseline: start.value, baselineDate: start.date)
    }

    private func costBasisChange(for assets: [KuberaAsset], portfolioCurrency: String) -> KuberaValueChange? {
        var value = 0.0
        var cost = 0.0
        var currencies = Set<String>()

        for asset in assets {
            guard let assetCost = asset.cost else {
                continue
            }

            let valueCurrency = asset.value.currency?.uppercased() ?? portfolioCurrency
            let costCurrency = assetCost.currency?.uppercased() ?? valueCurrency
            // Kubera can report a cost in the portfolio currency for an asset valued in another one, and the API has no exchange rate to bridge them.
            guard costCurrency == valueCurrency else {
                return nil
            }

            currencies.insert(valueCurrency)
            value += asset.value.amount
            cost += assetCost.amount
        }

        guard currencies.count == 1 else {
            return nil
        }
        // A cost basis has no single purchase date.
        return KuberaValueChange(current: value, baseline: cost, baselineDate: .distantPast)
    }

    /// The last 30 days of closes followed by the live value, or nil when the series has no close in that window.
    private func historyTrendPoints(from history: KuberaPortfolioHistory?, today: Date, current: Double, now: Date) -> [KuberaTrendPoint]? {
        let cutoff = today.addingTimeInterval(-30 * 24 * 60 * 60)
        // Today's point is left out: the live value stands in for it.
        let closes = (history?.points ?? [])
            .filter { $0.date >= cutoff && $0.date < today }
            .sorted { $0.date < $1.date }
            .map { KuberaTrendPoint(date: $0.date, value: $0.netWorth) }

        guard !closes.isEmpty else {
            return nil
        }
        return closes + [KuberaTrendPoint(date: now, value: current)]
    }

    private func sectionHistoryTrendPoints(from history: KuberaSectionHistory?, today: Date, current: Double, now: Date) -> [KuberaTrendPoint]? {
        let cutoff = today.addingTimeInterval(-30 * 24 * 60 * 60)
        guard let history else {
            return nil
        }

        let closes = history.days
            .filter { $0 >= cutoff && $0 < today }
            .map { KuberaTrendPoint(date: $0, value: history.total(on: $0)) }
        guard !closes.isEmpty else {
            return nil
        }
        return closes + [KuberaTrendPoint(date: now, value: current)]
    }

    private func trendPoints(
        from snapshots: [KuberaPortfolioSnapshot],
        current: Double,
        now: Date,
        value: (KuberaPortfolioSnapshot) -> Double
    ) -> [KuberaTrendPoint] {
        let cutoff = now.addingTimeInterval(-30 * 24 * 60 * 60)
        var points = snapshots
            .filter { $0.date >= cutoff }
            .map { KuberaTrendPoint(date: $0.date, value: value($0)) }

        appendCurrentPoint(to: &points, current: current, now: now)
        return points
    }

    private func sectionTrendPoints(from snapshots: [KuberaPortfolioSnapshot], assetIDs: [String], current: Double, now: Date) -> [KuberaTrendPoint] {
        let cutoff = now.addingTimeInterval(-30 * 24 * 60 * 60)
        var points = snapshots.compactMap { snapshot -> KuberaTrendPoint? in
            guard snapshot.date >= cutoff else {
                return nil
            }

            let values = assetIDs.compactMap { snapshot.assetValues[$0] }
            guard !values.isEmpty else {
                return nil
            }

            return KuberaTrendPoint(date: snapshot.date, value: values.reduce(0, +))
        }

        appendCurrentPoint(to: &points, current: current, now: now)
        return points
    }

    private func appendCurrentPoint(to points: inout [KuberaTrendPoint], current: Double, now: Date) {
        if let latest = points.last, now.timeIntervalSince(latest.date) < 20 * 60 {
            points[points.count - 1] = KuberaTrendPoint(date: now, value: current)
        } else {
            points.append(KuberaTrendPoint(date: now, value: current))
        }
    }
}

private extension KuberaPortfolio {
    var displayCurrencyCode: String {
        ticker?.uppercased() ?? assets.first?.value.currency?.uppercased() ?? "USD"
    }

    var availableSectionNames: [String] {
        let names = assets
            .filter { $0.hidden != true }
            .compactMap { asset in
                (asset.sectionName ?? asset.sheetName)?.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty }

        return Array(Set(names)).sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
    }

    func snapshot(date: Date) -> KuberaPortfolioSnapshot {
        let investableTotal = investable ?? assets
            .filter { $0.investable == true && $0.hidden != true }
            .reduce(0) { $0 + $1.value.amount }

        return KuberaPortfolioSnapshot(
            date: date,
            netWorth: netWorth,
            investable: investableTotal,
            assetTotal: assetTotal,
            assetValues: Dictionary(uniqueKeysWithValues: assets.map { ($0.id, $0.value.amount) })
        )
    }
}

private extension String {
    var nilIfBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// Day-by-day values for a group of assets, each in its own currency, rebuilt from Kubera's item histories.
///
/// Kubera reports an item's history in the portfolio currency. For an asset held in another currency, each day's value is converted back
/// with that day's exchange rate, which is read off a reference asset in the same currency whose quantity is its amount (cash, typically):
/// for such an asset, value divided by quantity is the rate Kubera used that day.
struct KuberaSectionHistory {
    /// Days on which every asset has a usable value, oldest first.
    let days: [Date]
    /// Converted values, by asset and day. A point that could not be converted has no entry.
    private let values: [String: [Date: Double]]
    /// Every day each asset has a point, convertible or not, oldest first.
    private let pointDays: [String: [Date]]

    /// Nil when any asset's history is missing, or a foreign currency with a balance among them has no exchange-rate reference.
    init?(assets: [KuberaAsset], allAssets: [KuberaAsset], histories: [String: KuberaItemHistory], portfolioCurrency: String) {
        var values: [String: [Date: Double]] = [:]
        var pointDays: [String: [Date]] = [:]
        var exchangeRates: [String: [Date: Double]] = [:]

        for asset in assets {
            guard let history = histories[asset.id] else {
                return nil
            }

            let assetCurrency = asset.value.currency?.uppercased() ?? portfolioCurrency
            let historyCurrency = history.currency?.uppercased() ?? portfolioCurrency
            var assetValues: [Date: Double] = [:]
            if historyCurrency == assetCurrency {
                for point in history.points {
                    assetValues[point.date] = point.value
                }
            } else {
                guard historyCurrency == portfolioCurrency else {
                    return nil
                }
                // An empty position is zero at any rate, so it must not hold up a section for want of a reference.
                let needsRate = history.points.contains { $0.value != 0 }
                if needsRate, exchangeRates[assetCurrency] == nil {
                    // The reference's value over quantity is only the rate if its series is in the portfolio currency too.
                    guard let reference = Self.exchangeRateReference(for: assetCurrency, in: allAssets),
                          let referenceHistory = histories[reference.id],
                          (referenceHistory.currency?.uppercased() ?? portfolioCurrency) == portfolioCurrency
                    else {
                        return nil
                    }
                    exchangeRates[assetCurrency] = Self.exchangeRates(from: referenceHistory)
                }

                let rates = exchangeRates[assetCurrency] ?? [:]
                for point in history.points {
                    if point.value == 0 {
                        assetValues[point.date] = 0
                    } else if let rate = rates[point.date] {
                        assetValues[point.date] = point.value / rate
                    }
                }
            }
            values[asset.id] = assetValues
            pointDays[asset.id] = history.points.map(\.date).sorted()
        }

        // A day is usable when, for every asset, the point its value comes from (that day's, or the latest earlier one) could be converted.
        // Carrying a value past a later point that could not be converted would present a stale figure as that day's.
        let days = Set(pointDays.values.joined()).sorted().filter { day in
            pointDays.allSatisfy { id, assetDays in
                guard let source = assetDays.last(where: { $0 <= day }) else {
                    return true
                }
                return values[id]?[source] != nil
            }
        }
        guard !days.isEmpty else {
            return nil
        }

        self.days = days
        self.values = values
        self.pointDays = pointDays
    }

    /// The asset's value on `day`, carried from its latest earlier point when that day has none. Nil before its first point: it was not held yet.
    func value(of assetID: String, on day: Date) -> Double? {
        guard let source = pointDays[assetID]?.last(where: { $0 <= day }) else {
            return nil
        }
        return values[assetID]?[source]
    }

    func total(on day: Date) -> Double {
        values.keys.reduce(0) { $0 + (value(of: $1, on: day) ?? 0) }
    }

    /// The latest usable day on or before `day`, looking back at most `toleranceDays` further.
    func day(onOrBefore day: Date, toleranceDays: Int) -> Date? {
        let earliest = day.addingTimeInterval(-Double(toleranceDays) * 86_400)
        return days.last { $0 <= day && $0 >= earliest }
    }

    /// The largest holding in `currency` whose quantity is its amount, so that its history's value over quantity is the exchange rate.
    static func exchangeRateReference(for currency: String, in assets: [KuberaAsset]) -> KuberaAsset? {
        let currency = currency.uppercased()
        return assets
            .filter { asset in
                guard asset.value.currency?.uppercased() == currency,
                      asset.rate == nil,
                      asset.value.amount > 0,
                      let quantity = asset.quantity
                else {
                    return false
                }
                return abs(quantity - asset.value.amount) <= asset.value.amount * 1e-6
            }
            .max { $0.value.amount < $1.value.amount }
    }

    private static func exchangeRates(from history: KuberaItemHistory) -> [Date: Double] {
        var rates: [Date: Double] = [:]
        for point in history.points {
            if let quantity = point.quantity, quantity > 0, point.value > 0 {
                rates[point.date] = point.value / quantity
            }
        }
        return rates
    }
}

private struct KuberaItemHistoryCache: Codable {
    struct Entry: Codable {
        var fetchedAt: Date
        var history: KuberaItemHistory
    }

    var entries: [String: Entry] = [:]
}

private final class KuberaItemHistoryStore {
    // Section widgets refresh side by side in one process; without this their read-merge-write cycles would drop each other's entries.
    private static let lock = NSLock()
    private let defaults: UserDefaults
    private let key = "KuberaItemHistoryCache"

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// Histories fetched at or after `date`. An entry from before the current portfolio was fetched may be missing its latest closes.
    func histories(fetchedSince date: Date) -> [String: KuberaItemHistory] {
        Self.lock.withLock {
            load().entries.filter { $0.value.fetchedAt >= date }.mapValues(\.history)
        }
    }

    func merge(_ histories: [String: KuberaItemHistory], fetchedAt: Date, keepingFetchedSince date: Date) {
        Self.lock.withLock {
            var cache = load()
            cache.entries = cache.entries.filter { $0.value.fetchedAt >= date }
            for (id, history) in histories {
                cache.entries[id] = KuberaItemHistoryCache.Entry(fetchedAt: fetchedAt, history: history)
            }
            if let data = try? JSONEncoder().encode(cache) {
                defaults.set(data, forKey: key)
            }
        }
    }

    private func load() -> KuberaItemHistoryCache {
        guard let data = defaults.data(forKey: key),
              let cache = try? JSONDecoder().decode(KuberaItemHistoryCache.self, from: data)
        else {
            return KuberaItemHistoryCache()
        }
        return cache
    }
}

private struct KuberaPortfolioCache: Codable {
    var savedAt: Date
    var portfolio: KuberaPortfolio
    var history: KuberaPortfolioHistory?
}

private final class KuberaPortfolioCacheStore {
    private let defaults: UserDefaults
    private let key = "KuberaPortfolioCache"

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    func cached(maxAge: TimeInterval) -> KuberaPortfolioCache? {
        guard let data = defaults.data(forKey: key),
              let cache = try? JSONDecoder().decode(KuberaPortfolioCache.self, from: data),
              Date().timeIntervalSince(cache.savedAt) <= maxAge
        else {
            return nil
        }
        return cache
    }

    func save(_ portfolio: KuberaPortfolio, history: KuberaPortfolioHistory?, savedAt: Date) {
        let cache = KuberaPortfolioCache(savedAt: savedAt, portfolio: portfolio, history: history)
        if let data = try? JSONEncoder().encode(cache) {
            defaults.set(data, forKey: key)
            KuberaSectionCatalog.save(portfolio, defaults: defaults)
            KuberaSharedDefaults.mirrorToWidgetContainer(from: defaults)
        }
    }
}
