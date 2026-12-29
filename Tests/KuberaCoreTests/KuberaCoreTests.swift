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
            "portfolioChart": {
              "granularity": "Monthly",
              "points": [
                { "date": "2026-01-01", "value": 1000000 },
                { "date": "2026-01-31", "value": null },
                { "date": "2026-06-30", "value": "1234567.89" }
              ]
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
        XCTAssertEqual(try XCTUnwrap(envelope.data.timestamp).timeIntervalSince1970, 1782849958.401, accuracy: 0.001)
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
        XCTAssertEqual(envelope.data.chart?.granularity, "Monthly")
        XCTAssertEqual(envelope.data.chart?.points.map(\.value), [1_000_000, 1_234_567.89])
        XCTAssertEqual(envelope.data.chart?.points.first?.date, Date(timeIntervalSince1970: 1_767_225_600))
    }

    func testPortfolioDecodesWithUnreadableChart() throws {
        let json = """
        { "data": { "id": "portfolio-1", "netWorth": 10, "portfolioChart": "unavailable" } }
        """.data(using: .utf8)!

        let envelope = try JSONDecoder().decode(KuberaPortfolioEnvelope.self, from: json)

        XCTAssertEqual(envelope.data.netWorth, 10)
        XCTAssertNil(envelope.data.chart)
    }

    func testPortfolioTimestampSurvivesTheCacheRoundTrip() throws {
        let timestamp = Date(timeIntervalSince1970: 1_782_849_958)
        let portfolio = KuberaPortfolio(id: "portfolio", name: "Main", timestamp: timestamp, netWorth: 1, assetTotal: 1, debtTotal: 0)

        let decoded = try JSONDecoder().decode(KuberaPortfolio.self, from: JSONEncoder().encode(portfolio))

        XCTAssertEqual(decoded.timestamp, timestamp)
    }

    func testDashboardReportsWhenCachedDataWasFetched() async throws {
        let savedAt = Date().addingTimeInterval(-2 * 60 * 60)
        let portfolio = KuberaPortfolio(id: "portfolio", name: "Main", timestamp: Date(timeIntervalSince1970: 0), netWorth: 1, assetTotal: 1, debtTotal: 0)

        let dashboard = try await dashboard(fromCached: portfolio, sectionName: "Brokerage", savedAt: savedAt)

        XCTAssertEqual(dashboard.fetchedAt.timeIntervalSince1970, savedAt.timeIntervalSince1970, accuracy: 0.001)
    }

    func testHistoryDecodesKuberaShapeAndSkipsUnreadablePoints() throws {
        let json = """
        {
          "data": {
            "portfolioId": "portfolio-1",
            "portfolioStartDate": "2026-01-01",
            "portfolioDataPoints": [
              { "date": "2026-12-27", "value": 1000, "investibleTotal": 600, "assetTotal": 1200, "debtTotal": 200 },
              { "date": "2026-12-28", "value": null, "investibleTotal": 610 },
              { "date": "2026-12-29", "value": "1100.5" }
            ]
          },
          "errorCode": 0
        }
        """.data(using: .utf8)!

        let history = try JSONDecoder().decode(KuberaPortfolioHistoryEnvelope.self, from: json).data

        XCTAssertEqual(history.points, [
            KuberaHistoryPoint(date: Date(timeIntervalSince1970: 1_798_329_600), netWorth: 1_000, investable: 600),
            KuberaHistoryPoint(date: Date(timeIntervalSince1970: 1_798_502_400), netWorth: 1_100.5)
        ])
        XCTAssertEqual(try JSONDecoder().decode(KuberaPortfolioHistory.self, from: JSONEncoder().encode(history)), history)
    }

    func testHistoryDayFollowsTheLocalCalendar() {
        var toronto = Calendar(identifier: .gregorian)
        toronto.timeZone = TimeZone(identifier: "America/Toronto")!
        // 2026-12-29 02:40 UTC is still the evening of the 28th in Toronto.
        let evening = Date(timeIntervalSince1970: 1_798_512_000)

        XCTAssertEqual(KuberaPortfolioHistory.day(containing: evening, calendar: toronto), Date(timeIntervalSince1970: 1_798_416_000))
    }

    func testHistoryPointLookupStaysWithinTolerance() {
        let day = Date(timeIntervalSince1970: 1_798_416_000)
        let history = KuberaPortfolioHistory(points: [
            KuberaHistoryPoint(date: day.addingTimeInterval(-9 * 86_400), netWorth: 1),
            KuberaHistoryPoint(date: day.addingTimeInterval(-2 * 86_400), netWorth: 2),
            KuberaHistoryPoint(date: day.addingTimeInterval(86_400), netWorth: 3)
        ])

        XCTAssertEqual(history.point(onOrBefore: day, toleranceDays: 2)?.netWorth, 2)
        XCTAssertNil(history.point(onOrBefore: day, toleranceDays: 1))
        XCTAssertEqual(history.point(onOrBefore: day.addingTimeInterval(-3 * 86_400), toleranceDays: 7)?.netWorth, 1)
    }

    func testDashboardTakesNetWorthBaselinesFromHistory() async throws {
        let today = KuberaPortfolioHistory.day(containing: Date())
        func point(daysAgo: Double, _ netWorth: Double, investable: Double? = nil) -> KuberaHistoryPoint {
            KuberaHistoryPoint(date: today.addingTimeInterval(-daysAgo * 86_400), netWorth: netWorth, investable: investable)
        }
        let portfolio = KuberaPortfolio(id: "portfolio", name: "Main", ticker: "USD", netWorth: 1_500, assetTotal: 1_500, debtTotal: 0, investable: 900)
        let history = KuberaPortfolioHistory(points: [
            point(daysAgo: 0, 1_490, investable: 890),
            point(daysAgo: 1, 1_400, investable: 800),
            point(daysAgo: 2, 1_300),
            point(daysAgo: 33, 1_000),
            point(daysAgo: 40, 900)
        ])

        let dashboard = try await dashboard(fromCached: portfolio, history: history, sectionName: "Brokerage")

        XCTAssertEqual(dashboard.oneDayNetWorthChange?.amount, 100)
        XCTAssertEqual(dashboard.oneDayNetWorthChange?.baselineDate, today.addingTimeInterval(-86_400))
        XCTAssertEqual(dashboard.oneDayInvestableChange?.amount, 100)
        // No close exactly 30 days back, so the nearest earlier one within a week stands in.
        XCTAssertEqual(dashboard.oneMonthNetWorthChange?.amount, 500)
        // Closes from the last 30 days, then the live value in place of today's point.
        XCTAssertEqual(dashboard.netWorthTrend.map(\.value), [1_300, 1_400, 1_500])
    }

    func testDashboardIgnoresHistoryPointsTooFarFromThePeriod() async throws {
        let today = KuberaPortfolioHistory.day(containing: Date())
        let portfolio = KuberaPortfolio(id: "portfolio", name: "Main", ticker: "USD", netWorth: 1_500, assetTotal: 1_500, debtTotal: 0)
        let history = KuberaPortfolioHistory(points: [
            KuberaHistoryPoint(date: today, netWorth: 1_490),
            KuberaHistoryPoint(date: today.addingTimeInterval(-5 * 86_400), netWorth: 1_300),
            KuberaHistoryPoint(date: today.addingTimeInterval(-45 * 86_400), netWorth: 900)
        ])

        let dashboard = try await dashboard(fromCached: portfolio, history: history, sectionName: "Brokerage")

        XCTAssertNil(dashboard.oneDayNetWorthChange)
        XCTAssertNil(dashboard.oneMonthNetWorthChange)
    }

    func testItemHistoryDecodesKuberaShape() throws {
        let json = """
        {
          "data": {
            "itemId": "asset-1",
            "itemCurrency": "CAD",
            "itemDataPoints": [
              { "date": "2026-12-27", "value": 140.5, "quantity": 100 },
              { "date": "2026-12-28", "quantity": 100 },
              { "date": "2026-12-29", "value": "150" }
            ]
          },
          "errorCode": 0
        }
        """.data(using: .utf8)!

        let history = try JSONDecoder().decode(KuberaItemHistoryEnvelope.self, from: json).data

        XCTAssertEqual(history, KuberaItemHistory(currency: "CAD", points: [
            KuberaItemHistoryPoint(date: Date(timeIntervalSince1970: 1_798_329_600), value: 140.5, quantity: 100),
            KuberaItemHistoryPoint(date: Date(timeIntervalSince1970: 1_798_502_400), value: 150)
        ]))
        XCTAssertEqual(try JSONDecoder().decode(KuberaItemHistory.self, from: JSONEncoder().encode(history)), history)
    }

    func testAssetDecodesQuantityAndRate() throws {
        let json = """
        [
          { "id": "stock", "value": { "amount": 300, "currency": "USD" }, "quantity": 3, "rate": { "price": 100, "currency": "USD" } },
          { "id": "cash", "value": { "amount": 100, "currency": "USD" }, "quantity": "100" }
        ]
        """.data(using: .utf8)!

        let assets = try JSONDecoder().decode([KuberaAsset].self, from: json)
        let roundTripped = try JSONDecoder().decode([KuberaAsset].self, from: JSONEncoder().encode(assets))

        XCTAssertEqual(assets.map(\.quantity), [3, 100])
        XCTAssertEqual(assets.map { $0.rate != nil }, [true, false])
        XCTAssertEqual(roundTripped, assets)
    }

    // A CAD portfolio holding a US stock and US cash. Kubera reports both histories in CAD; the cash gives the day's USD rate.
    private var sectionHistoryDay: Date { Date(timeIntervalSince1970: 1_798_416_000) }

    private func sectionHistoryFixture() -> (assets: [KuberaAsset], histories: [String: KuberaItemHistory]) {
        let day = sectionHistoryDay
        func point(daysAgo: Double, _ value: Double, quantity: Double? = nil) -> KuberaItemHistoryPoint {
            KuberaItemHistoryPoint(date: day.addingTimeInterval(-daysAgo * 86_400), value: value, quantity: quantity)
        }
        let assets = [
            KuberaAsset(id: "stock", name: "Stock", value: MoneyValue(amount: 300, currency: "USD"), sectionName: "Brokerage", quantity: 3, rate: KuberaAssetRate(currency: "USD")),
            KuberaAsset(id: "cash", name: "Cash", value: MoneyValue(amount: 100, currency: "USD"), sectionName: "Brokerage", quantity: 100),
            KuberaAsset(id: "home", name: "Home", value: MoneyValue(amount: 500, currency: "CAD"), sectionName: "Property", quantity: 1_000)
        ]
        let histories = [
            // Rates: 1.25 thirty days back, 1.4 the day before, 1.5 on the day.
            "stock": KuberaItemHistory(currency: "CAD", points: [point(daysAgo: 30, 250, quantity: 2), point(daysAgo: 1, 392, quantity: 3), point(daysAgo: 0, 450, quantity: 3)]),
            "cash": KuberaItemHistory(currency: "CAD", points: [point(daysAgo: 30, 125, quantity: 100), point(daysAgo: 1, 140, quantity: 100), point(daysAgo: 0, 150, quantity: 100)]),
            "home": KuberaItemHistory(currency: "CAD", points: [point(daysAgo: 30, 480, quantity: 960), point(daysAgo: 0, 500, quantity: 1_000)])
        ]
        return (assets, histories)
    }

    func testSectionHistoryConvertsForeignAssetsAtEachDaysRate() throws {
        let (assets, histories) = sectionHistoryFixture()
        let day = sectionHistoryDay
        let brokerage = assets.filter { $0.sectionName == "Brokerage" }

        let history = try XCTUnwrap(KuberaSectionHistory(assets: brokerage, allAssets: assets, histories: histories, portfolioCurrency: "CAD"))

        XCTAssertEqual(history.days, [day.addingTimeInterval(-30 * 86_400), day.addingTimeInterval(-86_400), day])
        XCTAssertEqual(try XCTUnwrap(history.value(of: "stock", on: day.addingTimeInterval(-30 * 86_400))), 200, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(history.value(of: "stock", on: day.addingTimeInterval(-86_400))), 280, accuracy: 0.0001)
        XCTAssertEqual(history.total(on: day.addingTimeInterval(-86_400)), 380, accuracy: 0.0001)
        XCTAssertEqual(history.total(on: day), 400, accuracy: 0.0001)
        XCTAssertEqual(history.day(onOrBefore: day.addingTimeInterval(-2 * 86_400), toleranceDays: 2), nil)
        XCTAssertEqual(history.day(onOrBefore: day.addingTimeInterval(-28 * 86_400), toleranceDays: 7), day.addingTimeInterval(-30 * 86_400))
    }

    func testSectionHistoryKeepsPortfolioCurrencyAssetsAsReported() throws {
        let (assets, histories) = sectionHistoryFixture()
        let day = sectionHistoryDay
        let property = assets.filter { $0.sectionName == "Property" }

        let history = try XCTUnwrap(KuberaSectionHistory(assets: property, allAssets: assets, histories: histories, portfolioCurrency: "CAD"))

        // No point the day before, so the value carries from the latest earlier one.
        XCTAssertEqual(history.value(of: "home", on: day.addingTimeInterval(-86_400)), 480)
        XCTAssertNil(history.value(of: "home", on: day.addingTimeInterval(-31 * 86_400)))
        XCTAssertEqual(history.total(on: day.addingTimeInterval(-31 * 86_400)), 0)
    }

    func testSectionHistoryIsUnavailableWithoutEveryPieceItNeeds() {
        let (assets, histories) = sectionHistoryFixture()
        let brokerage = assets.filter { $0.sectionName == "Brokerage" }
        var withoutStock = histories
        withoutStock["stock"] = nil
        // Without the cash position nothing in the portfolio gives a USD rate.
        let stockOnly = assets.filter { $0.id != "cash" }

        XCTAssertNil(KuberaSectionHistory(assets: brokerage, allAssets: assets, histories: withoutStock, portfolioCurrency: "CAD"))
        XCTAssertNil(KuberaSectionHistory(assets: stockOnly.filter { $0.id == "stock" }, allAssets: stockOnly, histories: histories, portfolioCurrency: "CAD"))
        XCTAssertNil(KuberaSectionHistory(assets: [], allAssets: assets, histories: histories, portfolioCurrency: "CAD"))
    }

    func testSectionHistoryAcceptsAnEmptyForeignPositionWithoutAReference() throws {
        let (assets, histories) = sectionHistoryFixture()
        let day = sectionHistoryDay
        let euro = KuberaAsset(id: "euro", name: "Euro cash", value: MoneyValue(amount: 0, currency: "EUR"), sectionName: "Property", quantity: 0)
        var withEuro = histories
        withEuro["euro"] = KuberaItemHistory(currency: "CAD", points: [KuberaItemHistoryPoint(date: day, value: 0, quantity: 0)])
        let property = assets.filter { $0.sectionName == "Property" } + [euro]

        let history = try XCTUnwrap(KuberaSectionHistory(assets: property, allAssets: assets + [euro], histories: withEuro, portfolioCurrency: "CAD"))

        XCTAssertEqual(history.total(on: day), 500)
    }

    func testSectionHistoryDropsDaysWithoutAnExchangeRate() throws {
        var (assets, histories) = sectionHistoryFixture()
        let day = sectionHistoryDay
        histories["cash"]?.points.removeAll { $0.date == day.addingTimeInterval(-86_400) }
        let stock = assets.filter { $0.id == "stock" }
        assets.removeAll { $0.id == "home" }

        let history = try XCTUnwrap(KuberaSectionHistory(assets: stock, allAssets: assets, histories: histories, portfolioCurrency: "CAD"))

        XCTAssertEqual(history.days, [day.addingTimeInterval(-30 * 86_400), day])
    }

    func testExchangeRateReferenceIsTheLargestHoldingWhoseQuantityIsItsAmount() {
        let assets = [
            KuberaAsset(id: "stock", name: "Stock", value: MoneyValue(amount: 900, currency: "USD"), quantity: 900, rate: KuberaAssetRate(currency: "USD")),
            KuberaAsset(id: "half", name: "Half owned", value: MoneyValue(amount: 800, currency: "USD"), quantity: 1_600),
            KuberaAsset(id: "small", name: "Small cash", value: MoneyValue(amount: 10, currency: "usd"), quantity: 10),
            KuberaAsset(id: "large", name: "Large cash", value: MoneyValue(amount: 70, currency: "USD"), quantity: 70),
            KuberaAsset(id: "euro", name: "Euro cash", value: MoneyValue(amount: 500, currency: "EUR"), quantity: 500),
            KuberaAsset(id: "empty", name: "Empty", value: MoneyValue(amount: 0, currency: "GBP"), quantity: 0)
        ]

        XCTAssertEqual(KuberaSectionHistory.exchangeRateReference(for: "USD", in: assets)?.id, "large")
        XCTAssertNil(KuberaSectionHistory.exchangeRateReference(for: "GBP", in: assets))
    }

    func testDashboardTakesSectionBaselinesFromItemHistories() async throws {
        let today = KuberaPortfolioHistory.day(containing: Date())
        var (assets, histories) = sectionHistoryFixture()
        // Move the fixture's days so its last one is today.
        let shift = today.timeIntervalSince(sectionHistoryDay)
        histories = histories.mapValues { history in
            KuberaItemHistory(currency: history.currency, points: history.points.map {
                KuberaItemHistoryPoint(date: $0.date.addingTimeInterval(shift), value: $0.value, quantity: $0.quantity)
            })
        }
        assets.removeAll { $0.id == "home" }
        let portfolio = KuberaPortfolio(id: "portfolio", name: "Main", ticker: "CAD", netWorth: 600, assetTotal: 600, debtTotal: 0, assets: assets)

        let dashboard = try await dashboard(fromCached: portfolio, itemHistories: histories, sectionName: "Brokerage")
        let section = dashboard.tableSection
        let stock = try XCTUnwrap(section.rows.first { $0.id == "stock" })

        XCTAssertEqual(section.totalCurrencyCode, "USD")
        XCTAssertEqual(try XCTUnwrap(section.dayChange).amount, 20, accuracy: 0.0001)
        XCTAssertEqual(section.dayChange?.baselineDate, today.addingTimeInterval(-86_400))
        XCTAssertEqual(try XCTUnwrap(section.monthChange).amount, 100, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(stock.dayChange).amount, 20, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(stock.monthChange).amount, 100, accuracy: 0.0001)
        XCTAssertEqual(section.trend.count, 3)
        XCTAssertEqual(section.trend[0].value, 300, accuracy: 0.0001)
        XCTAssertEqual(section.trend[1].value, 380, accuracy: 0.0001)
        XCTAssertEqual(section.trend[2].value, 400, accuracy: 0.0001)
    }

    func testDashboardCalculatesAllTimeChanges() async throws {
        let portfolio = KuberaPortfolio(
            id: "portfolio",
            name: "Main",
            ticker: "USD",
            netWorth: 1_500,
            assetTotal: 1_500,
            debtTotal: 0,
            assets: [
                KuberaAsset(id: "fund", name: "Fund", value: MoneyValue(amount: 900, currency: "USD"), cost: MoneyValue(amount: 600, currency: "USD"), sectionName: "Brokerage"),
                KuberaAsset(id: "stock", name: "Stock", value: MoneyValue(amount: 300, currency: "USD"), cost: MoneyValue(amount: 400, currency: "usd"), sectionName: "Brokerage"),
                KuberaAsset(id: "cash", name: "Cash", value: MoneyValue(amount: 300, currency: "USD"), sectionName: "Brokerage")
            ],
            chart: KuberaPortfolioChart(granularity: "Monthly", points: [
                KuberaChartPoint(date: Date(timeIntervalSince1970: 1_780_000_000), value: 1_400),
                KuberaChartPoint(date: Date(timeIntervalSince1970: 1_767_225_600), value: 1_000)
            ])
        )

        let dashboard = try await dashboard(fromCached: portfolio, sectionName: "Brokerage")

        XCTAssertEqual(dashboard.allTimeNetWorthChange?.amount, 500)
        XCTAssertEqual(dashboard.allTimeNetWorthChange?.percent, 0.5)
        XCTAssertEqual(dashboard.allTimeNetWorthChange?.baselineDate, Date(timeIntervalSince1970: 1_767_225_600))
        // Cash has no cost basis, so it is left out of both sides: (900 + 300) - (600 + 400).
        XCTAssertEqual(dashboard.tableSection.allTimeChange?.amount, 200)
        XCTAssertEqual(dashboard.tableSection.allTimeChange?.percent, 0.2)
    }

    func testDashboardOmitsAllTimeChangesWithoutUsableBaselines() async throws {
        let portfolio = KuberaPortfolio(
            id: "portfolio",
            name: "Main",
            ticker: "CAD",
            netWorth: 1_500,
            assetTotal: 1_500,
            debtTotal: 0,
            assets: [
                KuberaAsset(id: "fund", name: "Fund", value: MoneyValue(amount: 900, currency: "USD"), cost: MoneyValue(amount: 600, currency: "USD"), sectionName: "Brokerage"),
                KuberaAsset(id: "stock", name: "Stock", value: MoneyValue(amount: 300, currency: "USD"), cost: MoneyValue(amount: 400, currency: "CAD"), sectionName: "Brokerage"),
                KuberaAsset(id: "cash", name: "Cash", value: MoneyValue(amount: 300, currency: "CAD"), sectionName: "Cash")
            ]
        )

        let brokerage = try await dashboard(fromCached: portfolio, sectionName: "Brokerage")
        let cash = try await dashboard(fromCached: portfolio, sectionName: "Cash")

        XCTAssertNil(brokerage.allTimeNetWorthChange)
        XCTAssertNil(brokerage.tableSection.allTimeChange)
        XCTAssertNil(cash.tableSection.allTimeChange)
    }

    /// Passing `itemHistories` asks for section history; they must cover every asset the section needs, or the service would go to the network.
    private func dashboard(
        fromCached portfolio: KuberaPortfolio,
        history: KuberaPortfolioHistory? = nil,
        itemHistories: [String: KuberaItemHistory]? = nil,
        sectionName: String,
        savedAt: Date = Date()
    ) async throws -> KuberaDashboard {
        struct CachedPortfolio: Codable {
            var savedAt: Date
            var portfolio: KuberaPortfolio
            var history: KuberaPortfolioHistory?
        }
        struct CachedItemHistories: Codable {
            struct Entry: Codable {
                var fetchedAt: Date
                var history: KuberaItemHistory
            }

            var entries: [String: Entry]
        }

        let suiteName = "KuberaDashboardAllTimeTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set(try JSONEncoder().encode(CachedPortfolio(savedAt: savedAt, portfolio: portfolio, history: history)), forKey: "KuberaPortfolioCache")
        if let itemHistories {
            let entries = itemHistories.mapValues { CachedItemHistories.Entry(fetchedAt: savedAt, history: $0) }
            defaults.set(try JSONEncoder().encode(CachedItemHistories(entries: entries)), forKey: "KuberaItemHistoryCache")
        }

        return try await KuberaPortfolioService(
            credentials: KuberaCredentials(apiKey: "key", secret: "secret"),
            defaults: defaults
        ).dashboard(sectionName: sectionName, includeSectionHistory: itemHistories != nil)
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
