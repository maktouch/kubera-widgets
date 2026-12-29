import AppIntents
import SwiftUI
import WidgetKit

struct KuberaEntry: TimelineEntry {
    let date: Date
    let state: KuberaWidgetState

    static let placeholder = KuberaEntry(
        date: Date(),
        state: .loaded(.placeholder)
    )
}

enum KuberaWidgetState {
    case loaded(KuberaDashboard)
    case failed(String)
}

struct KuberaProvider: TimelineProvider {
    func placeholder(in context: Context) -> KuberaEntry {
        KuberaWidgetDiagnostics.log("placeholder")
        return .placeholder
    }

    func getSnapshot(in context: Context, completion: @escaping (KuberaEntry) -> Void) {
        KuberaWidgetDiagnostics.log("getSnapshot begin")
        Task {
            let entry = await Self.loadEntry()
            KuberaWidgetDiagnostics.log("getSnapshot complete: \(entry.state.diagnosticLabel)")
            completion(entry)
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<KuberaEntry>) -> Void) {
        KuberaWidgetDiagnostics.log("getTimeline begin")
        Task {
            let entry = await Self.loadEntry()
            let refreshMinutes = Self.refreshMinutes()
            let nextRefresh = Calendar.current.date(byAdding: .minute, value: refreshMinutes, to: Date()) ?? Date().addingTimeInterval(TimeInterval(refreshMinutes * 60))
            KuberaWidgetDiagnostics.log("getTimeline complete: \(entry.state.diagnosticLabel), refreshMinutes=\(refreshMinutes)")
            completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
        }
    }

    static func loadEntry(sectionName: String? = nil, includeSectionHistory: Bool = false) async -> KuberaEntry {
        do {
            let credentials = try KuberaCredentials.fromRuntimeSettings()
            let service = KuberaPortfolioService(credentials: credentials)
            let dashboard = try await service.dashboard(sectionName: sectionName, includeSectionHistory: includeSectionHistory)
            KuberaWidgetDiagnostics.log("loadEntry loaded \(dashboard.portfolioName)")
            return KuberaEntry(date: Date(), state: .loaded(dashboard))
        } catch {
            KuberaWidgetDiagnostics.log("loadEntry failed: \(error.localizedDescription)")
            return KuberaEntry(date: Date(), state: .failed(error.localizedDescription))
        }
    }

    static func refreshMinutes() -> Int {
        do {
            if let settings = try KuberaSettingsStore().loadSettings() {
                return max(KuberaSettings.minimumCacheMinutes, settings.cacheMinutes)
            }
        } catch {
            return KuberaSettings.defaultCacheMinutes
        }
        return KuberaSettings.defaultCacheMinutes
    }
}

struct KuberaSectionProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> KuberaEntry {
        KuberaWidgetDiagnostics.log("section placeholder")
        return .placeholder
    }

    func snapshot(for configuration: KuberaSectionWidgetConfiguration, in context: Context) async -> KuberaEntry {
        let sectionName = Self.requestedSectionName(from: configuration)
        KuberaWidgetDiagnostics.log("section snapshot begin: \(sectionName.isEmpty ? "largest" : sectionName)")
        let entry = await KuberaProvider.loadEntry(sectionName: sectionName, includeSectionHistory: true)
        KuberaWidgetDiagnostics.log("section snapshot complete: \(entry.state.diagnosticLabel)")
        return entry
    }

    func timeline(for configuration: KuberaSectionWidgetConfiguration, in context: Context) async -> Timeline<KuberaEntry> {
        let sectionName = Self.requestedSectionName(from: configuration)
        KuberaWidgetDiagnostics.log("section timeline begin: \(sectionName.isEmpty ? "largest" : sectionName)")
        let entry = await KuberaProvider.loadEntry(sectionName: sectionName, includeSectionHistory: true)
        let refreshMinutes = KuberaProvider.refreshMinutes()
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: refreshMinutes, to: Date()) ?? Date().addingTimeInterval(TimeInterval(refreshMinutes * 60))
        KuberaWidgetDiagnostics.log("section timeline complete: \(entry.state.diagnosticLabel), refreshMinutes=\(refreshMinutes)")
        return Timeline(entries: [entry], policy: .after(nextRefresh))
    }

    private static func requestedSectionName(from configuration: KuberaSectionWidgetConfiguration) -> String {
        configuration.section?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
}

private extension KuberaWidgetState {
    var diagnosticLabel: String {
        switch self {
        case .loaded:
            return "loaded"
        case .failed(let message):
            return "failed: \(message)"
        }
    }
}

extension KuberaDashboard {
    static let placeholder = KuberaDashboard(
        portfolioID: "portfolio",
        portfolioName: "Kubera",
        currencyCode: "USD",
        fetchedAt: Date(),
        netWorth: 1_247_500,
        assetTotal: 1_340_100,
        debtTotal: 92_600,
        investable: 856_200,
        oneDayNetWorthChange: KuberaValueChange(current: 1_247_500, baseline: 1_241_200, baselineDate: Date().addingTimeInterval(-86_400)),
        oneMonthNetWorthChange: KuberaValueChange(current: 1_247_500, baseline: 1_205_000, baselineDate: Date().addingTimeInterval(-30 * 86_400)),
        allTimeNetWorthChange: KuberaValueChange(current: 1_247_500, baseline: 912_000, baselineDate: Date().addingTimeInterval(-3 * 365 * 86_400)),
        oneDayInvestableChange: KuberaValueChange(current: 856_200, baseline: 852_000, baselineDate: Date().addingTimeInterval(-86_400)),
        allocation: [
            KuberaAllocationSlice(name: "Stocks", percent: 62),
            KuberaAllocationSlice(name: "Cash", percent: 12),
            KuberaAllocationSlice(name: "Crypto", percent: 9)
        ],
        tableSection: KuberaAssetSection(
            name: "Investments",
            sheetID: "sheet",
            rows: [
                KuberaAssetRow(id: "1", name: "Index Fund", ticker: "VTI", value: 428_400, dayChange: KuberaValueChange(current: 428_400, baseline: 425_000, baselineDate: Date()), monthChange: nil),
                KuberaAssetRow(id: "2", name: "Treasury Bills", ticker: nil, value: 128_000, dayChange: KuberaValueChange(current: 128_000, baseline: 128_000, baselineDate: Date()), monthChange: nil),
                KuberaAssetRow(id: "3", name: "Cash", ticker: nil, value: 52_100, dayChange: KuberaValueChange(current: 52_100, baseline: 51_900, baselineDate: Date()), monthChange: nil)
            ],
            total: 608_500,
            totalCurrencyCode: "USD",
            dayChange: KuberaValueChange(current: 608_500, baseline: 604_900, baselineDate: Date().addingTimeInterval(-86_400)),
            monthChange: KuberaValueChange(current: 608_500, baseline: 586_000, baselineDate: Date().addingTimeInterval(-30 * 86_400)),
            allTimeChange: KuberaValueChange(current: 608_500, baseline: 471_300, baselineDate: .distantPast),
            trend: [
                KuberaTrendPoint(date: Date().addingTimeInterval(-30 * 86_400), value: 586_000),
                KuberaTrendPoint(date: Date().addingTimeInterval(-21 * 86_400), value: 594_200),
                KuberaTrendPoint(date: Date().addingTimeInterval(-14 * 86_400), value: 590_600),
                KuberaTrendPoint(date: Date().addingTimeInterval(-7 * 86_400), value: 602_100),
                KuberaTrendPoint(date: Date(), value: 608_500)
            ]
        ),
        netWorthTrend: [
            KuberaTrendPoint(date: Date().addingTimeInterval(-30 * 86_400), value: 1_205_000),
            KuberaTrendPoint(date: Date().addingTimeInterval(-21 * 86_400), value: 1_218_400),
            KuberaTrendPoint(date: Date().addingTimeInterval(-14 * 86_400), value: 1_211_600),
            KuberaTrendPoint(date: Date().addingTimeInterval(-7 * 86_400), value: 1_231_000),
            KuberaTrendPoint(date: Date(), value: 1_247_500)
        ],
        cagr: KuberaCAGR(qtdNetWorth: 5.8, allTimeNetWorth: 12.4)
    )
}
