import AppIntents
import Foundation

struct KuberaSectionWidgetConfiguration: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Section"
    static var description = IntentDescription("Choose the Kubera asset section to display.")

    @Parameter(title: "Section", optionsProvider: KuberaSectionOptionsProvider())
    var section: String?
}

struct KuberaSectionOptionsProvider: DynamicOptionsProvider {
    func results() async throws -> [String] {
        KuberaSectionCatalog.sectionNames()
    }
}
