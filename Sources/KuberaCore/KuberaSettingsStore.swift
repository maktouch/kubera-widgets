import Foundation
import Security

public struct KuberaSettings: Codable, Equatable, Sendable {
    public static let defaultCacheMinutes = 12 * 60
    public static let minimumCacheMinutes = 15
    public static let maximumCacheMinutes = 24 * 60
    private static let currentSettingsVersion = 2
    private static let legacyMaximumCacheMinutes = 240

    public var apiKey: String
    public var secret: String
    public var portfolioID: String?
    public var sectionName: String?
    public var cacheMinutes: Int
    public var showBuildNumber: Bool
    private var settingsVersion: Int

    public init(
        apiKey: String,
        secret: String,
        portfolioID: String? = nil,
        sectionName: String? = nil,
        cacheMinutes: Int = Self.defaultCacheMinutes,
        showBuildNumber: Bool = true
    ) {
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        self.secret = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        self.portfolioID = portfolioID?.nilIfBlank
        self.sectionName = sectionName?.nilIfBlank
        self.cacheMinutes = max(Self.minimumCacheMinutes, cacheMinutes)
        self.showBuildNumber = showBuildNumber
        self.settingsVersion = Self.currentSettingsVersion
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        apiKey = try container.decode(String.self, forKey: .apiKey).trimmingCharacters(in: .whitespacesAndNewlines)
        secret = try container.decode(String.self, forKey: .secret).trimmingCharacters(in: .whitespacesAndNewlines)
        portfolioID = try container.decodeIfPresent(String.self, forKey: .portfolioID)?.nilIfBlank
        sectionName = try container.decodeIfPresent(String.self, forKey: .sectionName)?.nilIfBlank

        let storedVersion = try container.decodeIfPresent(Int.self, forKey: .settingsVersion) ?? 1
        let storedCacheMinutes = try container.decodeIfPresent(Int.self, forKey: .cacheMinutes) ?? Self.defaultCacheMinutes
        if storedVersion < Self.currentSettingsVersion, storedCacheMinutes <= Self.legacyMaximumCacheMinutes {
            cacheMinutes = Self.defaultCacheMinutes
        } else {
            cacheMinutes = max(Self.minimumCacheMinutes, storedCacheMinutes)
        }
        showBuildNumber = try container.decodeIfPresent(Bool.self, forKey: .showBuildNumber) ?? true
        settingsVersion = Self.currentSettingsVersion
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(apiKey, forKey: .apiKey)
        try container.encode(secret, forKey: .secret)
        try container.encodeIfPresent(portfolioID, forKey: .portfolioID)
        try container.encodeIfPresent(sectionName, forKey: .sectionName)
        try container.encode(cacheMinutes, forKey: .cacheMinutes)
        try container.encode(showBuildNumber, forKey: .showBuildNumber)
        try container.encode(settingsVersion, forKey: .settingsVersion)
    }

    public var credentials: KuberaCredentials {
        KuberaCredentials(
            apiKey: apiKey,
            secret: secret,
            portfolioID: portfolioID,
            defaultSectionName: sectionName,
            cacheMinutes: cacheMinutes
        )
    }

    private enum CodingKeys: String, CodingKey {
        case apiKey
        case secret
        case portfolioID
        case sectionName
        case cacheMinutes
        case showBuildNumber
        case settingsVersion
    }
}

public final class KuberaSettingsStore: @unchecked Sendable {
    private let service = "com.maktouch.KuberaWidgets.KuberaSettings"
    private let account = "KuberaAPI"
    private let defaultsKey = "KuberaSettings"
    private let accessGroup: String?
    private let defaults: UserDefaults

    public init(accessGroup: String? = nil, defaults: UserDefaults? = nil) {
        self.accessGroup = (accessGroup ?? KuberaSettingsStore.bundleAccessGroup())?.nilIfBlank
        self.defaults = defaults ?? KuberaSharedDefaults.defaults
    }

    public func loadSettings() throws -> KuberaSettings? {
        guard accessGroup != nil else {
            return loadDefaultsSettings() ?? loadAppGroupDefaultsSettings()
        }

        do {
            if let settings = try loadKeychainSettings(accessGroup: accessGroup) {
                try? saveDefaultsSettings(settings)
                return settings
            }
        } catch KuberaSettingsStoreError.keychainStatus(errSecItemNotFound) {
            return loadDefaultsSettings() ?? loadAppGroupDefaultsSettings()
        } catch KuberaSettingsStoreError.keychainStatus(errSecMissingEntitlement) where accessGroup != nil {
            if let settings = try loadKeychainSettings(accessGroup: nil) {
                try? saveDefaultsSettings(settings)
                return settings
            }
        }

        return loadDefaultsSettings() ?? loadAppGroupDefaultsSettings()
    }

    public func loadDefaultsSettings() -> KuberaSettings? {
        guard let data = defaults.data(forKey: defaultsKey) else {
            return nil
        }
        return try? JSONDecoder().decode(KuberaSettings.self, from: data)
    }

    public func saveDefaultsSettings(_ settings: KuberaSettings) throws {
        let data = try JSONEncoder().encode(settings)
        defaults.set(data, forKey: defaultsKey)
        KuberaSharedDefaults.mirrorToWidgetContainer(from: defaults)
    }

    public func loadAppGroupDefaultsSettings() -> KuberaSettings? {
        guard let data = KuberaSharedDefaults.appGroupDefaults.data(forKey: defaultsKey),
              let settings = try? JSONDecoder().decode(KuberaSettings.self, from: data)
        else {
            return nil
        }
        try? saveDefaultsSettings(settings)
        return settings
    }

    public func deleteDefaultsSettings() {
        defaults.removeObject(forKey: defaultsKey)
        KuberaSharedDefaults.mirrorToWidgetContainer(from: defaults)
    }

    public var isUsingSharedKeychainGroup: Bool {
        accessGroup != nil
    }

    public var isUsingPreferencesFallback: Bool {
        accessGroup == nil
    }

    public func loadKeychainSettingsForDiagnostics() throws -> KuberaSettings? {
        do {
            return try loadKeychainSettings(accessGroup: accessGroup)
        } catch KuberaSettingsStoreError.keychainStatus(errSecMissingEntitlement) where accessGroup != nil {
            return try loadKeychainSettings(accessGroup: nil)
        }
    }

    public func saveSettings(_ settings: KuberaSettings) throws {
        guard !settings.apiKey.isEmpty, !settings.secret.isEmpty else {
            throw KuberaSettingsStoreError.missingRequiredFields
        }

        guard accessGroup != nil else {
            try saveDefaultsSettings(settings)
            return
        }

        do {
            try saveKeychainSettings(settings, accessGroup: accessGroup)
            deleteDefaultsSettings()
        } catch KuberaSettingsStoreError.keychainStatus(errSecMissingEntitlement) where accessGroup != nil {
            try saveKeychainSettings(settings, accessGroup: nil)
            try saveDefaultsSettings(settings)
        } catch {
            try saveDefaultsSettings(settings)
        }
    }

    public func deleteSettings() throws {
        guard accessGroup != nil else {
            deleteDefaultsSettings()
            return
        }

        try deleteKeychainSettings(accessGroup: accessGroup)
        try? deleteKeychainSettings(accessGroup: nil)
        deleteDefaultsSettings()
    }

    private func loadKeychainSettings(accessGroup: String?) throws -> KuberaSettings? {
        var query = baseQuery(accessGroup: accessGroup)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess else {
            throw KuberaSettingsStoreError.keychainStatus(status)
        }
        guard let data = result as? Data else {
            throw KuberaSettingsStoreError.invalidStoredData
        }
        return try JSONDecoder().decode(KuberaSettings.self, from: data)
    }

    private func saveKeychainSettings(_ settings: KuberaSettings, accessGroup: String?) throws {
        let data = try JSONEncoder().encode(settings)
        try? deleteKeychainSettings(accessGroup: accessGroup)

        var query = baseQuery(accessGroup: accessGroup)
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock

        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KuberaSettingsStoreError.keychainStatus(status)
        }
    }

    private func deleteKeychainSettings(accessGroup: String?) throws {
        let status = SecItemDelete(baseQuery(accessGroup: accessGroup) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KuberaSettingsStoreError.keychainStatus(status)
        }
    }

    private func baseQuery(accessGroup: String?) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        if let accessGroup, !accessGroup.isEmpty {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        return query
    }

    private static func bundleAccessGroup() -> String? {
        let rawValue = Bundle.main.infoDictionary?["KUBERA_KEYCHAIN_ACCESS_GROUP"] as? String
        guard let trimmed = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty,
              !trimmed.hasPrefix("$(")
        else {
            return nil
        }
        return trimmed
    }
}

public enum KuberaSettingsStoreError: LocalizedError, Equatable {
    case missingRequiredFields
    case invalidStoredData
    case keychainStatus(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .missingRequiredFields:
            return "Enter both the Kubera API key and API secret."
        case .invalidStoredData:
            return "The saved Kubera settings could not be read."
        case .keychainStatus(let status):
            return "Keychain returned status \(status) while saving Kubera settings."
        }
    }
}

private extension String {
    var nilIfBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
