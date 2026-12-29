# Kubera Widgets

Native macOS WidgetKit widgets for a Kubera portfolio.

## Widgets

- Net Worth: Yahoo-style small/medium card with total net worth, local day/month deltas when available, an all-time change, API-backed CAGR fallback rows, and a sparkline.
- Investable: small widget using Kubera's `investable` portfolio total.
- Assets: small widget with total assets.
- Changes: small widget with one-day and one-month net worth movement.
- Summary: medium widget with net worth, investable, assets, and recent changes.
- Asset Section: configurable small/medium card or large table showing a Kubera section with values and changes.

Net worth day and month changes use Kubera's own net worth series (`/portfolio/{id}/history`), fetched alongside the portfolio: the day change is measured from the previous day's close and the month change from the close 30 days back. Asset Section widgets do the same per asset with `/item/{id}/history`, one request per asset in the section on each refresh. Kubera reports that series in the portfolio currency, so for an asset held in another currency each day's value is converted back at that day's rate, which is read from a cash-like holding in the same currency (one whose quantity is its amount). When an asset's history cannot be loaded, or a foreign currency has no such holding, the section falls back to local widget snapshots and can show a pending baseline until the widget has enough local history. The Net Worth card falls back to local snapshots, then to Kubera API `cagr` values, when the history series is not available.

The all-time row does not depend on local history. On the Net Worth card it is the change since the portfolio start date, read from the `portfolioChart` series in the portfolio response, with the all-time CAGR as a fallback. On the Asset Section card it is the gain over cost basis for the assets that have one. That row is left out when no asset in the section has a cost, or when Kubera reports a cost in a different currency than the asset's value, because the API has no exchange rate to convert it.

## Setup

1. Open `KuberaWidgets.xcodeproj` in Xcode, select the `KuberaWidgets` scheme, set a signing team if needed, and run the app.

2. In the Kubera Widgets helper app, enter:

   - Kubera API key
   - Kubera API secret
   - Optional portfolio ID
   - Cache duration, which defaults to 12 hours

3. Click `Save Settings`, then `Check Connection`.

4. Add widgets from macOS Notification Center or Desktop widget editing.

Asset Section widgets are configured per widget. Right-click the widget, choose `Edit Widget`, then pick a Kubera section from the `Section` dropdown. If no section is selected, the table widget uses the largest Kubera section by value.

## Secret Handling

Secrets are not embedded in `Info.plist`, the Xcode project, or committed config files. Users enter their own Kubera credentials at runtime in the helper app.

For local `Sign to Run Locally` builds, the app saves settings to Keychain when possible and mirrors them to a shared preferences suite so the widget extension can read them without paid-team entitlements. For a signed distribution build, enable a shared Keychain access group for the app and widget extension and set `KUBERA_KEYCHAIN_ACCESS_GROUP` in both target plists to that group.

## Notes

- The host app has buttons to check the Kubera connection and request a widget timeline reload.
- The helper app and widget extension share the same local cache. The default cache duration is 12 hours to avoid hitting Kubera rate limits.
- The API client uses Kubera Data API v3 HMAC signing with `x-api-token`, `x-timestamp`, and `x-signature`.

## Local Verification

```bash
swiftc -target arm64-apple-macosx14.0 -typecheck Sources/KuberaCore/*.swift
swiftc -target arm64-apple-macosx14.0 -typecheck Sources/KuberaCore/*.swift KuberaApp/*.swift
swiftc -target arm64-apple-macosx14.0 -typecheck Sources/KuberaCore/*.swift KuberaWidgetExtension/*.swift
plutil -lint KuberaApp/Info.plist KuberaWidgetExtension/Info.plist
xcodebuild -project KuberaWidgets.xcodeproj -scheme KuberaWidgets -configuration Debug -destination 'platform=macOS' build
```

An actual WidgetKit build requires full Xcode. Apple Command Line Tools alone cannot run `xcodebuild` for this project.
