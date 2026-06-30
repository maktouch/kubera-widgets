import Foundation

public struct KuberaCredentials: Equatable, Sendable {
    public var apiKey: String
    public var secret: String
    public var portfolioID: String?
    public var defaultSectionName: String?
    public var cacheMinutes: Int

    public init(
        apiKey: String,
        secret: String,
        portfolioID: String? = nil,
        defaultSectionName: String? = nil,
        cacheMinutes: Int = KuberaSettings.defaultCacheMinutes
    ) {
        self.apiKey = apiKey
        self.secret = secret
        self.portfolioID = portfolioID?.nilIfBlank
        self.defaultSectionName = defaultSectionName?.nilIfBlank
        self.cacheMinutes = max(KuberaSettings.minimumCacheMinutes, cacheMinutes)
    }

    public static func fromRuntimeSettings() throws -> KuberaCredentials {
        if let settings = try KuberaSettingsStore().loadSettings() {
            return settings.credentials
        }
        throw KuberaConfigurationError.missingCredentials
    }
}

public enum KuberaConfigurationError: LocalizedError {
    case missingCredentials

    public var errorDescription: String? {
        switch self {
        case .missingCredentials:
            return "Open Kubera Widgets and enter your Kubera API key and secret."
        }
    }
}

private extension String {
    var nilIfBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
