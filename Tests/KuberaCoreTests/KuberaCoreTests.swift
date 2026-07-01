import XCTest
@testable import KuberaCore

final class KuberaCoreTests: XCTestCase {
    func testPortfolioDecodesKuberaShape() throws {
        let json = """
        {
          "data": {
            "id": "portfolio-1",
            "name": "Main",
            "ticker": "USD",
            "timestamp": "2026-06-30T20:05:58.401Z",
            "netWorth": 1234567.89,
            "assetTotal": "1300000.00",
            "debtTotal": 65432.11,
            "investable": 900000,
            "allocationByAssetClass": {
              "Stocks": 61.5,
              "Cash": "8.5"
            },
            "cagr": {
              "qtd_networth": 4.2,
              "ytd_networth": null,
              "alltime_networth": "12.4",
              "isActivePortfolio": true
            },
            "asset": [
              {
                "id": "asset-1",
                "name": "Index Fund",
                "ticker": "VTI",
                "value": { "amount": 500000, "currency": "USD" },
                "cost": { "amount": "400000", "currency": "USD" },
                "sectionName": "Brokerage",
                "sheetName": "Investments",
                "sheetId": "sheet-1",
                "investable": "investable_cash",
                "hidden": 1
              }
            ],
            "debt": []
          }
        }
        """.data(using: .utf8)!

        let envelope = try JSONDecoder().decode(KuberaPortfolioEnvelope.self, from: json)

        XCTAssertEqual(envelope.data.name, "Main")
        XCTAssertEqual(envelope.data.netWorth, 1_234_567.89)
        XCTAssertEqual(envelope.data.assetTotal, 1_300_000)
        XCTAssertEqual(envelope.data.investable, 900_000)
        XCTAssertEqual(envelope.data.assets.first?.value.currency, "USD")
        XCTAssertEqual(envelope.data.assets.first?.sectionName, "Brokerage")
        XCTAssertEqual(envelope.data.assets.first?.sheetID, "sheet-1")
        XCTAssertEqual(envelope.data.assets.first?.investable, true)
        XCTAssertEqual(envelope.data.assets.first?.hidden, true)
        XCTAssertEqual(envelope.data.allocationByAssetClass["Cash"], 8.5)
        XCTAssertEqual(envelope.data.cagr?.qtdNetWorth, 4.2)
        XCTAssertEqual(envelope.data.cagr?.ytdNetWorth, nil)
        XCTAssertEqual(envelope.data.cagr?.allTimeNetWorth, 12.4)
    }

    func testSignerMatchesKnownHMAC() {
        let signature = KuberaSigner.signature(
            apiKey: "key",
            secret: "secret",
            timestamp: "1710000000",
            method: "GET",
            path: "/api/v3/data/portfolio",
            body: ""
        )

        XCTAssertEqual(signature, "ea83f75e18d54fd6bac8c58f690b0ed5b25c97beed3b2060905922b8dc1b5597")
    }

    func testDashboardCarriesAssetCurrenciesFromPortfolioCache() async throws {
        struct CachedPortfolio: Codable {
            var savedAt: Date
            var portfolio: KuberaPortfolio
        }

        let suiteName = "KuberaDashboardCurrencyTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let portfolio = KuberaPortfolio(
            id: "portfolio",
            name: "Main",
            ticker: "CAD",
            netWorth: 1_000,
            assetTotal: 1_000,
            debtTotal: 0,
            assets: [
                KuberaAsset(id: "cad", name: "CAD Cash", value: MoneyValue(amount: 100, currency: "CAD"), sectionName: "Brokerage", sheetID: "sheet-123"),
                KuberaAsset(id: "usd", name: "USD Cash", value: MoneyValue(amount: 200, currency: "USD"), sectionName: "Brokerage", sheetID: "sheet-123")
            ]
        )
        let cache = CachedPortfolio(savedAt: Date(), portfolio: portfolio)
        defaults.set(try JSONEncoder().encode(cache), forKey: "KuberaPortfolioCache")

        let service = KuberaPortfolioService(
            credentials: KuberaCredentials(apiKey: "key", secret: "secret"),
            defaults: defaults
        )
        let dashboard = try await service.dashboard(sectionName: "Brokerage")

        XCTAssertEqual(dashboard.currencyCode, "CAD")
        XCTAssertEqual(dashboard.portfolioID, "portfolio")
        XCTAssertEqual(dashboard.tableSection.sheetID, "sheet-123")
        XCTAssertEqual(dashboard.assetsURL.absoluteString, "https://app.kubera.com/assets")
        XCTAssertEqual(dashboard.tableSectionURL.absoluteString, "https://app.kubera.com/assets?portfolio_id=portfolio#sheet_id=sheet-123")
        XCTAssertEqual(dashboard.tableSection.totalCurrencyCode, nil)
        XCTAssertEqual(
            Dictionary(uniqueKeysWithValues: dashboard.tableSection.rows.map { ($0.id, $0.currencyCode) }),
            ["cad": "CAD", "usd": "USD"]
        )
    }

    func testDashboardSectionURLFallsBackForMixedSheets() async throws {
        struct CachedPortfolio: Codable {
            var savedAt: Date
            var portfolio: KuberaPortfolio
        }

        let suiteName = "KuberaDashboardMixedSheetTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let portfolio = KuberaPortfolio(
            id: "portfolio",
            name: "Main",
            ticker: "USD",
            netWorth: 1_000,
            assetTotal: 1_000,
            debtTotal: 0,
            assets: [
                KuberaAsset(id: "a", name: "A", value: MoneyValue(amount: 100, currency: "USD"), sectionName: "Brokerage", sheetID: "sheet-a"),
                KuberaAsset(id: "b", name: "B", value: MoneyValue(amount: 200, currency: "USD"), sectionName: "Brokerage", sheetID: "sheet-b")
            ]
        )
        let cache = CachedPortfolio(savedAt: Date(), portfolio: portfolio)
        defaults.set(try JSONEncoder().encode(cache), forKey: "KuberaPortfolioCache")

        let dashboard = try await KuberaPortfolioService(
            credentials: KuberaCredentials(apiKey: "key", secret: "secret"),
            defaults: defaults
        ).dashboard(sectionName: "Brokerage")

        XCTAssertNil(dashboard.tableSection.sheetID)
        XCTAssertEqual(dashboard.tableSectionURL, dashboard.assetsURL)
    }

    func testNonCompactCurrencyDoesNotAbbreviateThousands() {
        let formatted = KuberaFormat.currency(83_400, code: "USD", compact: false)

        XCTAssertFalse(formatted.localizedCaseInsensitiveContains("K"))
        XCTAssertEqual(formatted.filter(\.isWholeNumber), "8340000")
    }

    func testSnapshotStoreCalculatesDayAndMonthChanges() {
        let suiteName = "KuberaCoreTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = KuberaSnapshotStore(defaults: defaults)
        let now = Date(timeIntervalSince1970: 2_000_000)
        store.record(KuberaPortfolioSnapshot(
            date: now.addingTimeInterval(-31 * 24 * 60 * 60),
            netWorth: 80,
            investable: 50,
            assetTotal: 90,
            assetValues: ["a": 10]
        ))
        store.record(KuberaPortfolioSnapshot(
            date: now.addingTimeInterval(-25 * 60 * 60),
            netWorth: 100,
            investable: 70,
            assetTotal: 120,
            assetValues: ["a": 15]
        ))

        let day = store.valueChange(current: 125, metric: .netWorth, interval: 24 * 60 * 60, now: now)
        let month = store.valueChange(current: 125, metric: .netWorth, interval: 30 * 24 * 60 * 60, now: now)
        let asset = store.assetChange(assetID: "a", current: 20, interval: 24 * 60 * 60, now: now)
        let assetGroup = store.assetGroupChange(assetIDs: ["a", "missing"], current: 22, interval: 24 * 60 * 60, now: now)

        XCTAssertEqual(day?.amount, 25)
        XCTAssertEqual(month?.amount, 45)
        XCTAssertEqual(asset?.amount, 5)
        XCTAssertEqual(assetGroup?.amount, 7)
    }

    func testSettingsStoreDefaultsFallbackRoundTrips() throws {
        let suiteName = "KuberaSettingsTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = KuberaSettingsStore(accessGroup: nil, defaults: defaults)
        let settings = KuberaSettings(
            apiKey: "api-key",
            secret: "secret",
            portfolioID: "portfolio",
            sectionName: "Brokerage",
            cacheMinutes: 45,
            showBuildNumber: false
        )

        try store.saveDefaultsSettings(settings)

        XCTAssertEqual(store.loadDefaultsSettings(), settings)
    }

    func testSettingsStoreUsesPreferencesFallbackWithoutKeychainAccessGroup() throws {
        let suiteName = "KuberaSettingsPreferencesTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = KuberaSettingsStore(accessGroup: nil, defaults: defaults)
        let settings = KuberaSettings(apiKey: "api-key", secret: "secret")

        try store.saveSettings(settings)

        XCTAssertTrue(store.isUsingPreferencesFallback)
        XCTAssertEqual(try store.loadSettings(), settings)
    }

    func testSettingsDefaultCacheIsTwelveHours() {
        let settings = KuberaSettings(apiKey: "api-key", secret: "secret")

        XCTAssertEqual(settings.cacheMinutes, 12 * 60)
        XCTAssertEqual(settings.credentials.cacheMinutes, 12 * 60)
        XCTAssertTrue(settings.showBuildNumber)
    }

    func testLegacySettingsCacheMigratesFromOldUiRangeToTwelveHours() throws {
        let json = """
        {
          "apiKey": "api-key",
          "secret": "secret",
          "cacheMinutes": 30
        }
        """.data(using: .utf8)!

        let settings = try JSONDecoder().decode(KuberaSettings.self, from: json)

        XCTAssertEqual(settings.cacheMinutes, 12 * 60)
    }

    func testSectionCatalogStoresVisibleSections() {
        let suiteName = "KuberaSectionCatalogTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let portfolio = KuberaPortfolio(
            id: "portfolio",
            name: "Main",
            netWorth: 100,
            assetTotal: 100,
            debtTotal: 0,
            assets: [
                KuberaAsset(id: "a", name: "Brokerage", value: MoneyValue(amount: 60), sectionName: "Brokerage"),
                KuberaAsset(id: "b", name: "Cash", value: MoneyValue(amount: 40), sectionName: "Cash"),
                KuberaAsset(id: "c", name: "Hidden", value: MoneyValue(amount: 10), sectionName: "Private", hidden: true)
            ]
        )

        KuberaSectionCatalog.save(portfolio, defaults: defaults)

        XCTAssertEqual(KuberaSectionCatalog.sectionNames(defaults: defaults), ["Brokerage", "Cash"])
    }
}
