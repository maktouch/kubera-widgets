import AppIntents
import Foundation

struct KuberaSectionWidgetConfiguration: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Section"
    static var description = IntentDescription("Choose the Kubera asset section to display.")

    @Parameter(title: "Refresh Sections", default: false)
    var refreshSections: Bool

    @Parameter(title: "Section", optionsProvider: KuberaSectionOptionsProvider())
    var section: String?
}

struct KuberaSectionOptionsProvider: DynamicOptionsProvider {
    @IntentParameterDependency<KuberaSectionWidgetConfiguration>(
        \.$refreshSections
    )
    var configuration

    func results() async throws -> [String] {
        if configuration?.refreshSections == true {
            try await refreshSections()
        }

        return KuberaSectionCatalog.sectionNames()
    }

    private func refreshSections() async throws {
        let settingsStore = KuberaSettingsStore()
        guard let settings = try settingsStore.loadSettings() else {
            return
        }

        _ = try await KuberaPortfolioService(credentials: settings.credentials).dashboard(forceRefresh: true)
    }
}
