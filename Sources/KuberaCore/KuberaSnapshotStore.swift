import Foundation

public struct KuberaValueChange: Codable, Equatable, Sendable {
    public var amount: Double
    public var percent: Double?
    public var baselineDate: Date

    public init(current: Double, baseline: Double, baselineDate: Date) {
        amount = current - baseline
        percent = baseline == 0 ? nil : (current - baseline) / abs(baseline)
        self.baselineDate = baselineDate
    }
}

public struct KuberaPortfolioSnapshot: Codable, Equatable, Sendable {
    public var date: Date
    public var netWorth: Double
    public var investable: Double
    public var assetTotal: Double
    public var assetValues: [String: Double]

    public init(date: Date, netWorth: Double, investable: Double, assetTotal: Double, assetValues: [String: Double]) {
        self.date = date
        self.netWorth = netWorth
        self.investable = investable
        self.assetTotal = assetTotal
        self.assetValues = assetValues
    }
}

public final class KuberaSnapshotStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private let key: String
    private let maxAge: TimeInterval

    public init(defaults: UserDefaults = KuberaSharedDefaults.defaults, key: String = "KuberaPortfolioSnapshots", maxAge: TimeInterval = 95 * 24 * 60 * 60) {
        self.defaults = defaults
        self.key = key
        self.maxAge = maxAge
    }

    public func snapshots() -> [KuberaPortfolioSnapshot] {
        guard let data = defaults.data(forKey: key),
              let snapshots = try? JSONDecoder().decode([KuberaPortfolioSnapshot].self, from: data)
        else {
            return []
        }
        return snapshots.sorted { $0.date < $1.date }
    }

    public func record(_ snapshot: KuberaPortfolioSnapshot) {
        let cutoff = snapshot.date.addingTimeInterval(-maxAge)
        var values = snapshots().filter { $0.date >= cutoff }

        if let latest = values.last, snapshot.date.timeIntervalSince(latest.date) < 20 * 60 {
            values[values.count - 1] = snapshot
        } else {
            values.append(snapshot)
        }

        if let data = try? JSONEncoder().encode(values) {
            defaults.set(data, forKey: key)
            KuberaSharedDefaults.mirrorToWidgetContainer(from: defaults)
        }
    }

    public func valueChange(current: Double, metric: SnapshotMetric, interval: TimeInterval, now: Date = Date()) -> KuberaValueChange? {
        guard let baseline = referenceSnapshot(interval: interval, now: now) else {
            return nil
        }

        let baselineValue: Double
        switch metric {
        case .netWorth:
            baselineValue = baseline.netWorth
        case .investable:
            baselineValue = baseline.investable
        case .assetTotal:
            baselineValue = baseline.assetTotal
        }

        return KuberaValueChange(current: current, baseline: baselineValue, baselineDate: baseline.date)
    }

    public func assetChange(assetID: String, current: Double, interval: TimeInterval, now: Date = Date()) -> KuberaValueChange? {
        guard let baseline = referenceSnapshot(interval: interval, now: now),
              let baselineValue = baseline.assetValues[assetID]
        else {
            return nil
        }
        return KuberaValueChange(current: current, baseline: baselineValue, baselineDate: baseline.date)
    }

    public func assetGroupChange(assetIDs: [String], current: Double, interval: TimeInterval, now: Date = Date()) -> KuberaValueChange? {
        guard let baseline = referenceSnapshot(interval: interval, now: now) else {
            return nil
        }

        let values = assetIDs.compactMap { baseline.assetValues[$0] }
        guard !values.isEmpty else {
            return nil
        }

        return KuberaValueChange(current: current, baseline: values.reduce(0, +), baselineDate: baseline.date)
    }

    private func referenceSnapshot(interval: TimeInterval, now: Date) -> KuberaPortfolioSnapshot? {
        let cutoff = now.addingTimeInterval(-interval)
        return snapshots()
            .filter { $0.date <= cutoff }
            .max { $0.date < $1.date }
    }
}

public enum SnapshotMetric: Sendable {
    case netWorth
    case investable
    case assetTotal
}
