import SwiftUI
import WidgetKit

struct ContentView: View {
    private let settingsStore = KuberaSettingsStore()

    @State private var state: LoadState = .idle
    @State private var apiKey = ""
    @State private var secret = ""
    @State private var portfolioID = ""
    @State private var cacheMinutes = KuberaSettings.defaultCacheMinutes
    @State private var showBuildNumber = true

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.system(size: 34, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Kubera Widgets")
                        .font(.title2.weight(.semibold))
                    Text("Native macOS widgets backed by your Kubera Data API.")
                        .foregroundStyle(.secondary)
                    Text(versionLabel)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            settingsForm

            Group {
                switch state {
                case .idle:
                    statusRow(icon: "gearshape", title: "Ready", detail: "Save your Kubera API settings, then check the connection.")
                case .loading:
                    statusRow(icon: "arrow.triangle.2.circlepath", title: "Checking Kubera", detail: "Fetching the portfolio summary.")
                case .loaded(let dashboard):
                    dashboardPreview(dashboard)
                case .failed(let message):
                    statusRow(icon: "exclamationmark.triangle", title: "Setup needed", detail: message)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack {
                Button {
                    saveSettings()
                } label: {
                    Label("Save Settings", systemImage: "checkmark.circle")
                }
                .keyboardShortcut("s", modifiers: [.command])

                Button {
                    Task { await refresh() }
                } label: {
                    Label("Check Connection", systemImage: "arrow.clockwise")
                }

                Button {
                    WidgetCenter.shared.reloadAllTimelines()
                } label: {
                    Label("Reload Widgets", systemImage: "square.grid.2x2")
                }
            }

            Spacer()
        }
        .padding(28)
        .task {
            loadSettings()
        }
    }

    private var settingsForm: some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
            GridRow {
                Text("API Key")
                    .foregroundStyle(.secondary)
                TextField("Kubera API key", text: $apiKey)
                    .textFieldStyle(.roundedBorder)
            }

            GridRow {
                Text("API Secret")
                    .foregroundStyle(.secondary)
                SecureField("Kubera API secret", text: $secret)
                    .textFieldStyle(.roundedBorder)
            }

            GridRow {
                Text("Portfolio ID")
                    .foregroundStyle(.secondary)
                TextField("Optional", text: $portfolioID)
                    .textFieldStyle(.roundedBorder)
            }

            GridRow {
                Text("Cache")
                    .foregroundStyle(.secondary)
                Stepper(
                    value: $cacheMinutes,
                    in: KuberaSettings.minimumCacheMinutes...KuberaSettings.maximumCacheMinutes,
                    step: 15
                ) {
                    Text(cacheDurationLabel)
                        .monospacedDigit()
                }
            }

            GridRow {
                Text("Build Badge")
                    .foregroundStyle(.secondary)
                Toggle("Show build number on widgets", isOn: $showBuildNumber)
            }
        }
        .font(.callout)
    }

    private var cacheDurationLabel: String {
        if cacheMinutes >= 60, cacheMinutes % 60 == 0 {
            return "\(cacheMinutes / 60) hours"
        }
        return "\(cacheMinutes) minutes"
    }

    private var versionLabel: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info["CFBundleVersion"] as? String ?? "?"
        return "Version \(version) (\(build))"
    }

    private func dashboardPreview(_ dashboard: KuberaDashboard) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            statusRow(
                icon: "checkmark.circle",
                title: dashboard.portfolioName,
                detail: "Fetched \(dashboard.fetchedAt.formatted(date: .abbreviated, time: .shortened))"
            )

            Grid(alignment: .leading, horizontalSpacing: 28, verticalSpacing: 10) {
                GridRow {
                    metric("Net worth", dashboard.netWorth, dashboard.currencyCode)
                    metric("Investable", dashboard.investable, dashboard.currencyCode)
                }
                GridRow {
                    metric("Assets", dashboard.assetTotal, dashboard.currencyCode)
                    metric("Debt", dashboard.debtTotal, dashboard.currencyCode)
                }
            }
        }
    }

    private func metric(_ title: String, _ value: Double, _ currencyCode: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(KuberaFormat.currency(value, code: currencyCode))
                .font(.title3.monospacedDigit().weight(.semibold))
        }
    }

    private func statusRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .frame(width: 22)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                Text(detail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
    }

    @MainActor
    private func refresh() async {
        state = .loading
        do {
            let settings = currentSettings()
            try settingsStore.saveSettings(settings)
            WidgetCenter.shared.reloadAllTimelines()

            let credentials = settings.credentials
            let dashboard = try await KuberaPortfolioService(credentials: credentials).dashboard(forceRefresh: true)
            state = .loaded(dashboard)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    @MainActor
    private func loadSettings() {
        do {
            if let settings = try settingsStore.loadSettings() {
                apiKey = settings.apiKey
                secret = settings.secret
                portfolioID = settings.portfolioID ?? ""
                cacheMinutes = settings.cacheMinutes
                showBuildNumber = settings.showBuildNumber
                state = .idle
                return
            }

            state = .idle
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    @MainActor
    private func saveSettings() {
        do {
            try settingsStore.saveSettings(currentSettings())
            WidgetCenter.shared.reloadAllTimelines()
            state = .idle
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    private func currentSettings() -> KuberaSettings {
        KuberaSettings(
            apiKey: apiKey,
            secret: secret,
            portfolioID: portfolioID,
            sectionName: nil,
            cacheMinutes: cacheMinutes,
            showBuildNumber: showBuildNumber
        )
    }
}

private enum LoadState {
    case idle
    case loading
    case loaded(KuberaDashboard)
    case failed(String)
}
