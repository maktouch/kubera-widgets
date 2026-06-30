import AppIntents
import SwiftUI
import WidgetKit

struct NetWorthWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "KuberaNetWorthWidget", provider: KuberaProvider()) { entry in
            MetricWidgetView(entry: entry, metric: .netWorth)
        }
        .configurationDisplayName("Kubera Net Worth")
        .description("Shows total net worth and recent changes.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct InvestableWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "KuberaInvestableWidget", provider: KuberaProvider()) { entry in
            MetricWidgetView(entry: entry, metric: .investable)
        }
        .configurationDisplayName("Kubera Investable")
        .description("Shows investable assets from Kubera.")
        .supportedFamilies([.systemSmall])
    }
}

struct AssetsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "KuberaAssetsWidget", provider: KuberaProvider()) { entry in
            MetricWidgetView(entry: entry, metric: .assets)
        }
        .configurationDisplayName("Kubera Assets")
        .description("Shows total assets and liabilities.")
        .supportedFamilies([.systemSmall])
    }
}

struct ChangeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "KuberaChangeWidget", provider: KuberaProvider()) { entry in
            ChangeWidgetView(entry: entry)
        }
        .configurationDisplayName("Kubera Changes")
        .description("Shows one-day and one-month net worth changes.")
        .supportedFamilies([.systemSmall])
    }
}

struct SummaryWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "KuberaSummaryWidget", provider: KuberaProvider()) { entry in
            SummaryWidgetView(entry: entry)
        }
        .configurationDisplayName("Kubera Summary")
        .description("Shows net worth, investable assets, assets, and changes.")
        .supportedFamilies([.systemMedium])
    }
}

struct AssetSectionTableWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "KuberaAssetSectionTableWidget", intent: KuberaSectionWidgetConfiguration.self, provider: KuberaSectionProvider()) { entry in
            AssetSectionTableWidgetView(entry: entry)
        }
        .configurationDisplayName("Kubera Asset Section")
        .description("Shows a Kubera section summary or table with values and changes.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
