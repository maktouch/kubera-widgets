import SwiftUI
import WidgetKit

enum MetricKind {
    case netWorth
    case investable
    case assets
}

struct MetricWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KuberaEntry
    let metric: MetricKind

    var body: some View {
        WidgetShell(entry: entry) { dashboard in
            switch metric {
            case .netWorth:
                FinanceCardView(
                    title: "Net Worth",
                    refreshedAt: dashboard.fetchedAt,
                    value: dashboard.netWorth,
                    currencyCode: dashboard.currencyCode,
                    dayChange: dashboard.oneDayNetWorthChange,
                    monthChange: dashboard.oneMonthNetWorthChange,
                    allTimeChange: dashboard.allTimeNetWorthChange,
                    dayFallback: cagrFallback(.primary, from: dashboard.cagr),
                    monthFallback: cagrFallback(.secondary, from: dashboard.cagr),
                    allTimeFallback: cagrFallback(.allTime, from: dashboard.cagr),
                    trend: dashboard.netWorthTrend
                )
                .widgetURL(dashboard.assetsURL)
            case .investable, .assets:
                VStack(alignment: .leading, spacing: 8) {
                    HeaderView(title: title, systemImage: icon)
                    Spacer(minLength: 0)

                    Text(value(from: dashboard))
                        .font(.system(size: 27, weight: .bold))
                        .monospacedDigit()
                        .minimumScaleFactor(0.72)
                        .lineLimit(1)

                    if let change = change(from: dashboard) {
                        ChangeBadge(change: change, currencyCode: dashboard.currencyCode, compact: true)
                    } else {
                        Text("Baseline pending")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var title: String {
        switch metric {
        case .netWorth:
            return "Net Worth"
        case .investable:
            return "Investable"
        case .assets:
            return "Assets"
        }
    }

    private var icon: String {
        switch metric {
        case .netWorth:
            return "chart.line.uptrend.xyaxis"
        case .investable:
            return "building.columns"
        case .assets:
            return "tray.full"
        }
    }

    private func value(from dashboard: KuberaDashboard) -> String {
        switch metric {
        case .netWorth:
            return KuberaFormat.currency(dashboard.netWorth, code: dashboard.currencyCode)
        case .investable:
            return KuberaFormat.currency(dashboard.investable, code: dashboard.currencyCode)
        case .assets:
            return KuberaFormat.currency(dashboard.assetTotal, code: dashboard.currencyCode)
        }
    }

    private func change(from dashboard: KuberaDashboard) -> KuberaValueChange? {
        switch metric {
        case .netWorth:
            return dashboard.oneDayNetWorthChange
        case .investable:
            return dashboard.oneDayInvestableChange
        case .assets:
            return nil
        }
    }

    private enum CAGRFallbackSlot {
        case primary
        case secondary
        case allTime
    }

    private func cagrFallback(_ slot: CAGRFallbackSlot, from cagr: KuberaCAGR?) -> FinanceFallbackMetric? {
        guard let cagr else {
            return nil
        }

        let candidates: [(String, Double?)]
        switch slot {
        case .primary:
            candidates = [("QTD", cagr.qtdNetWorth), ("YTD", cagr.ytdNetWorth)]
        case .secondary:
            candidates = [("1Y", cagr.yearlyNetWorth)]
        case .allTime:
            candidates = [("All time", cagr.allTimeNetWorth)]
        }

        for (label, value) in candidates {
            if let value {
                return FinanceFallbackMetric(label: label, percentPoints: value)
            }
        }

        return nil
    }
}

struct ChangeWidgetView: View {
    let entry: KuberaEntry

    var body: some View {
        WidgetShell(entry: entry) { dashboard in
            VStack(alignment: .leading, spacing: 8) {
                HeaderView(title: "Changes", systemImage: "plus.forwardslash.minus")
                Spacer(minLength: 0)

                ChangeRow(label: "1D", change: dashboard.oneDayNetWorthChange, currencyCode: dashboard.currencyCode)
                ChangeRow(label: "1M", change: dashboard.oneMonthNetWorthChange, currencyCode: dashboard.currencyCode)
            }
        }
    }
}

struct SummaryWidgetView: View {
    let entry: KuberaEntry

    var body: some View {
        WidgetShell(entry: entry) { dashboard in
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    HeaderView(title: dashboard.portfolioName, systemImage: "chart.pie")
                    Spacer()
                    Text(dashboard.fetchedAt, style: .time)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 9) {
                    GridRow {
                        SummaryMetric(title: "Net worth", value: dashboard.netWorth, currencyCode: dashboard.currencyCode, change: dashboard.oneDayNetWorthChange)
                        SummaryMetric(title: "Investable", value: dashboard.investable, currencyCode: dashboard.currencyCode, change: dashboard.oneDayInvestableChange)
                    }
                    GridRow {
                        SummaryMetric(title: "Assets", value: dashboard.assetTotal, currencyCode: dashboard.currencyCode, change: nil)
                        SummaryMetric(title: "1 month", value: dashboard.oneMonthNetWorthChange?.amount, currencyCode: dashboard.currencyCode, change: dashboard.oneMonthNetWorthChange)
                    }
                }
            }
        }
    }
}

struct AssetSectionTableWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KuberaEntry

    var body: some View {
        WidgetShell(entry: entry) { dashboard in
            let sectionCurrencyCode = dashboard.tableSection.totalCurrencyCode
            let totalText = sectionCurrencyCode.map { KuberaFormat.currency(dashboard.tableSection.total, code: $0, compact: false) } ?? "Mixed"

            Group {
                if family == .systemLarge {
                    let rowLimit = 9

                    VStack(alignment: .leading, spacing: 9) {
                        HStack(alignment: .firstTextBaseline) {
                            HeaderView(title: dashboard.tableSection.name, systemImage: "tablecells")
                            Spacer()
                            Text(totalText)
                                .font(.caption.monospacedDigit().weight(.semibold))
                                .foregroundStyle(.secondary)
                        }

                        VStack(spacing: 6) {
                            TableHeader(showMonth: true)
                            ForEach(dashboard.tableSection.rows.prefix(rowLimit)) { row in
                                AssetTableRow(row: row, showMonth: true)
                            }
                        }

                        if dashboard.tableSection.rows.count > rowLimit {
                            Text("+\(dashboard.tableSection.rows.count - rowLimit) more")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                } else {
                    FinanceCardView(
                        title: dashboard.tableSection.name,
                        refreshedAt: dashboard.fetchedAt,
                        value: dashboard.tableSection.total,
                        currencyCode: sectionCurrencyCode ?? dashboard.currencyCode,
                        valueText: totalText,
                        dayChange: sectionCurrencyCode == nil ? nil : dashboard.tableSection.dayChange,
                        monthChange: sectionCurrencyCode == nil ? nil : dashboard.tableSection.monthChange,
                        allTimeChange: sectionCurrencyCode == nil ? nil : dashboard.tableSection.allTimeChange,
                        trend: sectionCurrencyCode == nil ? [] : dashboard.tableSection.trend
                    )
                }
            }
            .widgetURL(dashboard.tableSectionURL)
        }
    }
}

struct FinanceCardView: View {
    @Environment(\.widgetFamily) private var family
    let title: String
    let refreshedAt: Date
    let value: Double
    let currencyCode: String
    var valueText: String? = nil
    let dayChange: KuberaValueChange?
    let monthChange: KuberaValueChange?
    let allTimeChange: KuberaValueChange?
    var dayFallback: FinanceFallbackMetric? = nil
    var monthFallback: FinanceFallbackMetric? = nil
    var allTimeFallback: FinanceFallbackMetric? = nil
    let trend: [KuberaTrendPoint]

    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 5 : 7) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: family == .systemSmall ? 17 : 19, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                HStack(spacing: 0) {
                    Text("Last refresh: ")
                    Text(refreshedAt, style: .relative)
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.72))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
            }

            Text(valueText ?? KuberaFormat.currency(value, code: currencyCode, compact: false))
                .font(.system(size: family == .systemSmall ? 27 : 34, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.58)

            Spacer(minLength: 0)

            HStack(alignment: .bottom, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    FinanceChangeLine(label: dayChange == nil ? dayFallback?.label ?? "Today" : "Today", change: dayChange, fallback: dayFallback, currencyCode: currencyCode)
                    FinanceChangeLine(label: monthChange == nil ? monthFallback?.label ?? "Month" : "Month", change: monthChange, fallback: monthFallback, currencyCode: currencyCode)
                    // Unlike day and month, an all-time figure never arrives later from local snapshots, so the row is left out when there is nothing to show.
                    if allTimeChange != nil || allTimeFallback != nil {
                        FinanceChangeLine(label: "All time", change: allTimeChange, fallback: allTimeFallback, currencyCode: currencyCode)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                SparklineView(points: trend)
                    .frame(width: family == .systemSmall ? 54 : 92, height: family == .systemSmall ? 36 : 52)
            }
        }
    }
}

struct FinanceFallbackMetric {
    let label: String
    let percentPoints: Double
}

struct WidgetShell<Content: View>: View {
    let entry: KuberaEntry
    @ViewBuilder var content: (KuberaDashboard) -> Content

    var body: some View {
        ZStack {
            switch entry.state {
            case .loaded(let dashboard):
                content(dashboard)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            case .failed(let message):
                VStack(alignment: .leading, spacing: 8) {
                    HeaderView(title: "Kubera", systemImage: "exclamationmark.triangle")
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(5)
                        .minimumScaleFactor(0.78)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }

            if shouldShowBuildLabel {
                VStack {
                    HStack {
                        Spacer()
                        Text(widgetBuildLabel)
                            .font(.system(size: 8, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.66))
                    }
                    Spacer()
                }
            }
        }
        .foregroundStyle(.white)
        .containerBackground(for: .widget) {
            KuberaWidgetBackground()
        }
    }

    private var widgetBuildLabel: String {
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "b\(build)"
    }

    private var shouldShowBuildLabel: Bool {
        do {
            return try KuberaSettingsStore().loadSettings()?.showBuildNumber ?? true
        } catch {
            return true
        }
    }
}

struct KuberaWidgetBackground: View {
    var body: some View {
        LinearGradient(
            colors: [
                Color(red: 0.02, green: 0.23, blue: 0.36),
                Color(red: 0.02, green: 0.33, blue: 0.48),
                Color(red: 0.04, green: 0.17, blue: 0.29)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

struct HeaderView: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }
}

struct ChangeBadge: View {
    let change: KuberaValueChange
    let currencyCode: String
    var compact = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: change.amount >= 0 ? "arrow.up.right" : "arrow.down.right")
            Text(KuberaFormat.signedCurrency(change.amount, code: currencyCode, compact: compact))
                .monospacedDigit()
            if let percent = change.percent {
                Text(KuberaFormat.percent(percent))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(change.amount >= 0 ? .green : .red)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }
}

struct ChangeRow: View {
    let label: String
    let change: KuberaValueChange?
    let currencyCode: String

    var body: some View {
        HStack {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(width: 24, alignment: .leading)
            if let change {
                ChangeBadge(change: change, currencyCode: currencyCode, compact: true)
            } else {
                Text("Baseline pending")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct FinanceChangeLine: View {
    let label: String
    let change: KuberaValueChange?
    let fallback: FinanceFallbackMetric?
    let currencyCode: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: 42, alignment: .leading)

            if let change {
                Text(KuberaFormat.signedCurrency(change.amount, code: currencyCode, compact: false))
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(changeColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                if let percent = change.percent {
                    Text("(\(KuberaFormat.percent(percent)))")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(changeColor.opacity(0.9))
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }
            } else if let fallback {
                Text(KuberaFormat.signedPercentPoints(fallback.percentPoints))
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(fallbackColor(for: fallback.percentPoints))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                Text("CAGR")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.68))
            } else {
                Text("Baseline pending")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.white.opacity(0.68))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
        }
    }

    private var changeColor: Color {
        guard let change else {
            return .white.opacity(0.78)
        }
        return change.amount >= 0
            ? Color(red: 0.72, green: 0.92, blue: 0.95)
            : Color(red: 1.0, green: 0.72, blue: 0.70)
    }

    private func fallbackColor(for value: Double) -> Color {
        value >= 0
            ? Color(red: 0.72, green: 0.92, blue: 0.95)
            : Color(red: 1.0, green: 0.72, blue: 0.70)
    }
}

struct SparklineView: View {
    let points: [KuberaTrendPoint]

    var body: some View {
        GeometryReader { proxy in
            let values = normalizedValues
            let line = sparklinePath(values: values, size: proxy.size)
            let fill = sparklineFillPath(values: values, size: proxy.size)

            ZStack {
                fill
                    .fill(
                        LinearGradient(
                            colors: [.white.opacity(0.34), .white.opacity(0.03)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                line
                    .stroke(.white.opacity(0.88), style: StrokeStyle(lineWidth: 1.35, lineCap: .round, lineJoin: .round))
            }
        }
        .opacity(points.count > 1 ? 1 : 0.45)
    }

    private var normalizedValues: [Double] {
        let values = points.map(\.value)
        guard values.count > 1 else {
            return [0.5, 0.5]
        }

        guard let minValue = values.min(), let maxValue = values.max(), minValue != maxValue else {
            return values.map { _ in 0.5 }
        }

        return values.map { ($0 - minValue) / (maxValue - minValue) }
    }

    private func sparklinePath(values: [Double], size: CGSize) -> Path {
        var path = Path()
        guard !values.isEmpty else {
            return path
        }

        for index in values.indices {
            let point = point(for: index, value: values[index], count: values.count, size: size)
            if index == values.startIndex {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }

        return path
    }

    private func sparklineFillPath(values: [Double], size: CGSize) -> Path {
        var path = sparklinePath(values: values, size: size)
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.addLine(to: CGPoint(x: 0, y: size.height))
        path.closeSubpath()
        return path
    }

    private func point(for index: Int, value: Double, count: Int, size: CGSize) -> CGPoint {
        let progress = count <= 1 ? 0 : CGFloat(index) / CGFloat(count - 1)
        let x = progress * size.width
        let y = (1 - CGFloat(value)) * (size.height * 0.78) + size.height * 0.1
        return CGPoint(x: x, y: y)
    }
}

struct SummaryMetric: View {
    let title: String
    let value: Double?
    let currencyCode: String
    let change: KuberaValueChange?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value.map { KuberaFormat.currency($0, code: currencyCode) } ?? "Pending")
                .font(.system(size: 18, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            if let change {
                ChangeBadge(change: change, currencyCode: currencyCode, compact: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TableHeader: View {
    let showMonth: Bool

    var body: some View {
        HStack {
            Text("Asset")
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("Value")
                .frame(width: 78, alignment: .trailing)
            Text("1D")
                .frame(width: 62, alignment: .trailing)
            if showMonth {
                Text("1M")
                    .frame(width: 62, alignment: .trailing)
            }
        }
        .font(.caption2.weight(.medium))
        .foregroundStyle(.secondary)
    }
}

struct AssetTableRow: View {
    let row: KuberaAssetRow
    let showMonth: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(row.name)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                if let ticker = row.ticker, !ticker.isEmpty {
                    Text(ticker)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(KuberaFormat.currency(row.value, code: row.currencyCode, compact: false))
                .font(.caption.monospacedDigit().weight(.semibold))
                .frame(width: 78, alignment: .trailing)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Text(row.dayChange.map { KuberaFormat.signedCurrency($0.amount, code: row.currencyCode, compact: false) } ?? "...")
                .font(.caption2.monospacedDigit().weight(.medium))
                .foregroundStyle((row.dayChange?.amount ?? 0) >= 0 ? .green : .red)
                .frame(width: 62, alignment: .trailing)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            if showMonth {
                Text(row.monthChange.map { KuberaFormat.signedCurrency($0.amount, code: row.currencyCode, compact: false) } ?? "...")
                    .font(.caption2.monospacedDigit().weight(.medium))
                    .foregroundStyle((row.monthChange?.amount ?? 0) >= 0 ? .green : .red)
                    .frame(width: 62, alignment: .trailing)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .font(.caption)
    }
}
