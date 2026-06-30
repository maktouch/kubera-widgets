import SwiftUI
import WidgetKit

@main
struct KuberaWidgetBundle: WidgetBundle {
    var body: some Widget {
        NetWorthWidget()
        InvestableWidget()
        AssetsWidget()
        ChangeWidget()
        SummaryWidget()
        AssetSectionTableWidget()
    }
}
