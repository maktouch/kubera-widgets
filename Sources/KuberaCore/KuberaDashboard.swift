import Foundation

public struct KuberaDashboard: Equatable, Sendable {
    public var portfolioName: String
    public var currencyCode: String
    public var fetchedAt: Date
    public var netWorth: Double
    public var assetTotal: Double
    public var debtTotal: Double
    public var investable: Double
    public var oneDayNetWorthChange: KuberaValueChange?
    public var oneMonthNetWorthChange: KuberaValueChange?
    public var oneDayInvestableChange: KuberaValueChange?
    public var allocation: [KuberaAllocationSlice]
    public var tableSection: KuberaAssetSection
    public var netWorthTrend: [KuberaTrendPoint]
    public var cagr: KuberaCAGR?

    public init(
        portfolioName: String,
        currencyCode: String,
        fetchedAt: Date,
        netWorth: Double,
        assetTotal: Double,
        debtTotal: Double,
        investable: Double,
        oneDayNetWorthChange: KuberaValueChange?,
        oneMonthNetWorthChange: KuberaValueChange?,
        oneDayInvestableChange: KuberaValueChange?,
        allocation: [KuberaAllocationSlice],
        tableSection: KuberaAssetSection,
        netWorthTrend: [KuberaTrendPoint] = [],
        cagr: KuberaCAGR? = nil
    ) {
        self.portfolioName = portfolioName
        self.currencyCode = currencyCode
        self.fetchedAt = fetchedAt
        self.netWorth = netWorth
        self.assetTotal = assetTotal
        self.debtTotal = debtTotal
        self.investable = investable
        self.oneDayNetWorthChange = oneDayNetWorthChange
        self.oneMonthNetWorthChange = oneMonthNetWorthChange
        self.oneDayInvestableChange = oneDayInvestableChange
        self.allocation = allocation
        self.tableSection = tableSection
        self.netWorthTrend = netWorthTrend
        self.cagr = cagr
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
    public var rows: [KuberaAssetRow]
    public var total: Double
    public var dayChange: KuberaValueChange?
    public var monthChange: KuberaValueChange?
    public var trend: [KuberaTrendPoint]
}

public struct KuberaAssetRow: Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var ticker: String?
    public var value: Double
    public var dayChange: KuberaValueChange?
    public var monthChange: KuberaValueChange?
}

public enum KuberaSectionCatalog {
    private static let key = "KuberaSectionNames"

    public static func sectionNames(defaults: UserDefaults = KuberaSharedDefaults.defaults) -> [String] {
        if let names = defaults.stringArray(forKey: key), !names.isEmpty {
            return names
        }

        if let portfolio = KuberaPortfolioCacheStore(defaults: defaults).cachedPortfolio(maxAge: .infinity) {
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
        KuberaSharedDefaults.mirrorToWidgetContainer()
    }
}

public final class KuberaPortfolioService: @unchecked Sendable {
    private let credentials: KuberaCredentials
    private let apiClient: KuberaAPIClient
    private let cacheStore: KuberaPortfolioCacheStore
    private let snapshotStore: KuberaSnapshotStore

    public init(
        credentials: KuberaCredentials,
        apiClient: KuberaAPIClient? = nil,
        defaults: UserDefaults = KuberaSharedDefaults.defaults
    ) {
        self.credentials = credentials
        self.apiClient = apiClient ?? KuberaAPIClient(credentials: credentials)
        self.cacheStore = KuberaPortfolioCacheStore(defaults: defaults)
        self.snapshotStore = KuberaSnapshotStore(defaults: defaults)
    }

    public func dashboard(sectionName requestedSectionName: String? = nil, forceRefresh: Bool = false) async throws -> KuberaDashboard {
        let maxAge = TimeInterval(max(1, credentials.cacheMinutes) * 60)
        let portfolio: KuberaPortfolio

        if !forceRefresh, let cached = cacheStore.cachedPortfolio(maxAge: maxAge) {
            portfolio = cached
            KuberaSectionCatalog.save(cached)
        } else {
            portfolio = try await apiClient.fetchPortfolio()
            cacheStore.save(portfolio)
            snapshotStore.record(portfolio.snapshot(date: Date()))
        }

        return makeDashboard(from: portfolio, sectionName: requestedSectionName ?? credentials.defaultSectionName)
    }

    private func makeDashboard(from portfolio: KuberaPortfolio, sectionName requestedSectionName: String?) -> KuberaDashboard {
        let now = Date()
        let investable = portfolio.investable ?? portfolio.assets
            .filter { $0.investable == true && $0.hidden != true }
            .reduce(0) { $0 + $1.value.amount }

        let dayInterval: TimeInterval = 24 * 60 * 60
        let monthInterval: TimeInterval = 30 * 24 * 60 * 60
        let snapshots = snapshotStore.snapshots()

        let allocation = portfolio.allocationByAssetClass
            .filter { $0.value > 0 }
            .sorted { $0.value > $1.value }
            .map { KuberaAllocationSlice(name: $0.key, percent: $0.value) }

        return KuberaDashboard(
            portfolioName: portfolio.name,
            currencyCode: portfolio.ticker ?? portfolio.assets.first?.value.currency ?? "USD",
            fetchedAt: portfolio.timestamp ?? now,
            netWorth: portfolio.netWorth,
            assetTotal: portfolio.assetTotal,
            debtTotal: portfolio.debtTotal,
            investable: investable,
            oneDayNetWorthChange: snapshotStore.valueChange(current: portfolio.netWorth, metric: .netWorth, interval: dayInterval, now: now),
            oneMonthNetWorthChange: snapshotStore.valueChange(current: portfolio.netWorth, metric: .netWorth, interval: monthInterval, now: now),
            oneDayInvestableChange: snapshotStore.valueChange(current: investable, metric: .investable, interval: dayInterval, now: now),
            allocation: allocation,
            tableSection: makeSection(from: portfolio, requestedSectionName: requestedSectionName, dayInterval: dayInterval, monthInterval: monthInterval, now: now, snapshots: snapshots),
            netWorthTrend: trendPoints(from: snapshots, current: portfolio.netWorth, now: now) { $0.netWorth },
            cagr: portfolio.cagr
        )
    }

    private func makeSection(
        from portfolio: KuberaPortfolio,
        requestedSectionName: String?,
        dayInterval: TimeInterval,
        monthInterval: TimeInterval,
        now: Date,
        snapshots: [KuberaPortfolioSnapshot]
    ) -> KuberaAssetSection {
        let visibleAssets = portfolio.assets.filter { $0.hidden != true }
        let sectionName: String
        let sectionAssets: [KuberaAsset]

        if let requestedSectionName, !requestedSectionName.isEmpty {
            sectionName = requestedSectionName
            sectionAssets = visibleAssets.filter {
                $0.sectionName?.localizedCaseInsensitiveContains(requestedSectionName) == true ||
                $0.sheetName?.localizedCaseInsensitiveContains(requestedSectionName) == true
            }
        } else {
            let grouped = Dictionary(grouping: visibleAssets) { asset in
                asset.sectionName ?? asset.sheetName ?? "Assets"
            }
            let largest = grouped.max { lhs, rhs in
                lhs.value.reduce(0) { $0 + $1.value.amount } < rhs.value.reduce(0) { $0 + $1.value.amount }
            }
            sectionName = largest?.key ?? "Assets"
            sectionAssets = largest?.value ?? visibleAssets
        }

        let sortedAssets = sectionAssets.sorted { $0.value.amount > $1.value.amount }
        let assetIDs = sortedAssets.map(\.id)
        let rows = sortedAssets.map { asset in
            KuberaAssetRow(
                id: asset.id,
                name: asset.name,
                ticker: asset.ticker,
                value: asset.value.amount,
                dayChange: snapshotStore.assetChange(assetID: asset.id, current: asset.value.amount, interval: dayInterval, now: now),
                monthChange: snapshotStore.assetChange(assetID: asset.id, current: asset.value.amount, interval: monthInterval, now: now)
            )
        }

        return KuberaAssetSection(
            name: sectionName,
            rows: rows,
            total: sortedAssets.reduce(0) { $0 + $1.value.amount },
            dayChange: snapshotStore.assetGroupChange(assetIDs: assetIDs, current: sortedAssets.reduce(0) { $0 + $1.value.amount }, interval: dayInterval, now: now),
            monthChange: snapshotStore.assetGroupChange(assetIDs: assetIDs, current: sortedAssets.reduce(0) { $0 + $1.value.amount }, interval: monthInterval, now: now),
            trend: sectionTrendPoints(from: snapshots, assetIDs: assetIDs, current: sortedAssets.reduce(0) { $0 + $1.value.amount }, now: now)
        )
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

private struct KuberaPortfolioCache: Codable {
    var savedAt: Date
    var portfolio: KuberaPortfolio
}

private final class KuberaPortfolioCacheStore {
    private let defaults: UserDefaults
    private let key = "KuberaPortfolioCache"

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    func cachedPortfolio(maxAge: TimeInterval) -> KuberaPortfolio? {
        guard let data = defaults.data(forKey: key),
              let cache = try? JSONDecoder().decode(KuberaPortfolioCache.self, from: data),
              Date().timeIntervalSince(cache.savedAt) <= maxAge
        else {
            return nil
        }
        return cache.portfolio
    }

    func save(_ portfolio: KuberaPortfolio) {
        let cache = KuberaPortfolioCache(savedAt: Date(), portfolio: portfolio)
        if let data = try? JSONEncoder().encode(cache) {
            defaults.set(data, forKey: key)
            KuberaSectionCatalog.save(portfolio, defaults: defaults)
            KuberaSharedDefaults.mirrorToWidgetContainer()
        }
    }
}
