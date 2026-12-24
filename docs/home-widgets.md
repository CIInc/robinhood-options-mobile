# Home Screen Widgets

iOS Home Screen widgets providing quick access to portfolio data, watchlists, and trade signals.

## Overview

Home Screen Widgets allow users to view key financial information directly from their iOS Home Screen without opening the app. Widgets update in real-time and support deep linking to relevant app sections.

## Widget Types

### Portfolio Widget
Displays current portfolio value, daily P&L, and top holdings.

**Features:**
- Total portfolio value
- Day's gain/loss with percentage
- Top 3 holdings with current prices
- Tap to open portfolio overview

### Watchlist Widget
Shows selected watchlist symbols with current prices and changes.

**Features:**
- Up to 5 symbols from selected watchlist
- Real-time price updates
- Percentage and dollar changes
- Color-coded for gains/losses
- Tap symbol to view details

### Trade Signals Widget
Displays recent trade signals from the agentic trading system.

**Features:**
- Latest BUY/SELL signals
- Signal confidence scores
- Symbol and current price
- Tap to view signal details

## Data Synchronization

Data synchronization between the main application and iOS widget extension is managed by the **HomeWidgetService**.

### Update Triggers
- **Manual Refreshes:** Tapping the refresh icon in the app.
- **Provider Updates:** Automatic triggers from `PortfolioStore` and `TradeSignalsProvider` on data changes.
- **Group Watchlists:** `ListsWidget` and `GroupWatchlistDetailWidget` manage selective data passing for curated lists.

## Technical Implementation

### iOS Integration
- Uses iOS 14+ WidgetKit framework
- **App Groups:** Shared container (entitlements) enables low-latency data exchange.
- **Deep Link Navigation:** `NavigationStatefulWidget` handles incoming deep links from widget taps.

### Data Synchronization
- Widgets update when app is opened or data changes
- Portfolio and watchlist data synced via `HomeWidgetService`
- Trade signals updated from Firestore snapshots

### Deep Linking
- Widgets support deep links to specific app sections
- URL schemes: `realizealpha://portfolio`, `realizealpha://watchlist/{id}`, `realizealpha://signals`

### Permissions
- Requires App Groups entitlement in iOS
- Added to `ios/Runner/Runner.entitlements`

## Data Privacy
- All widget data is stored locally on device
- No sensitive information (API keys, credentials, account numbers) shared with widgets
- Widgets only display aggregated portfolio values and public market data
- **Global Balance Masking (`#365`):** `HomeWidgetService` enforces `AccountStore.showBalances` across both `toggleShowBalances()` and `loadSelectedAccountNumber()`. When masked, `scrubPortfolioBalances()` overwrites `portfolio_equity` and `portfolio_change` with `0.0` (avoiding the iOS `home_widget` `NSNull()` `CFPreferences` `SIGABRT` crash), sets `portfolio_balances_hidden: true`, `portfolio_display_mode: 'percent_only'`, and `$••••••` placeholders while preserving `portfolio_change_percent`. `ios/PortfolioWidget/PortfolioWidget.swift` renders `$••••••` with VoiceOver labels and colors trends by `changePercent`.
- **Market-Hours & Stale Data Awareness (`#576`):** `HomeWidgetService.computeMarketStatus()` classifies US Eastern Time session status (`OPEN`, `PRE_MKT`, `AFTER_HRS`, `CLOSED`, accounting for DST, weekends, and major fixed-date US holidays) and persists `market_status`, `market_status_label`, and `portfolio_last_updated_ms`. `PortfolioWidget.swift` renders a color-coded status pill (`Open`, `Pre-mkt`, `After-hrs`, `Closed`) and a relative `Updated ...` label outside regular market hours.
- **Lock Screen Accessory Widgets (`#576`):** `PortfolioWidget` supports `.accessoryCircular`, `.accessoryRectangular`, and `.accessoryInline` families on iOS 16+ with VoiceOver labels and full `balancesHidden` / `percent_only` privacy masking.
- **Interactive `AppIntents` & Per-Widget Configuration (`#577`):** `ios/PortfolioWidget/PortfolioWidgetIntents.swift` defines iOS 17+ `ToggleBalanceMaskIntent` (wired directly to the eye icon in `PortfolioWidget`), `SnoozeTrailingStopIntent`, `CycleWatchlistSymbolIntent`, and `PortfolioWidgetConfigurationIntent` (`privacyMode`, `accountScope`, optional `watchlistId`). Zero credentials or account numbers are stored in intent parameters or App Group defaults. `HomeWidgetService` provides `syncWidgetConfiguration()`, `readTrailingStopSnoozeUntil()`, and `clearTrailingStopSnooze()`.

- **Android Home Screen Widgets Parity (`#578`):** Dedicated `PortfolioWidget.kt` (privacy masking via `portfolio_balances_hidden`, 1-tap `ACTION_TOGGLE_BALANCE_MASK` broadcast toggle, safe `Double`/`Float`/`Long` preference reads, `market_status_label` pill, relative `Updated ...` stale-data text, `contentDescription`, and `realizealpha://portfolio` deep link), `WatchlistWidget.kt` (up to 4 symbols with `%` change, market-status pill, and group watchlist deep links), and `TradeSignalsWidget.kt` (up to 4 `BUY`/`SELL`/`HOLD` signals with strength `%`, market-status pill, and `realizealpha://signals` deep link), registered in `AndroidManifest.xml` with light/dark `widget_background.xml`.
- **Diagnostics & Controls Sheet:** `WidgetsLiveActivitiesSettingsSheet` (`lib/widgets/widgets_live_activities_settings_sheet.dart`) displays current privacy mode, market status, active trailing-stop snooze (`Clear Snooze`), active Live Activity sessions (`End` / `End All`), a `Follow App` / `Always Masked` widget privacy override (`syncWidgetConfiguration`), a `Preview Live Activity` demo trigger, and a `Refresh All Widgets` action.
- **Read-Only Siri / Shortcuts / Spotlight (`RealizeAlphaShortcuts`):** `PortfolioDailyChangeIntent` (respects `portfolio_balances_hidden` masking) and `CheckPendingApprovalsIntent` expose strictly read-only voice & shortcut queries.
- **Automatic Lifecycle Cleanup:** `LiveActivityService.cleanupExpiredActivities()` automatically dismisses expired `pendingApproval` and `zeroDteCountdown` sessions.
- **Pending Approvals Sync & Snooze Action:** `HomeWidgetService.syncPendingApprovalsCount()` keeps `pending_approvals_count` accurate for Siri (`CheckPendingApprovalsIntent`), and `HomeWidgetService.snoozeTrailingStop()` backs interactive snooze actions (clamped 1–120 minutes).
- **Interactive Notification Quick Actions:** `HomeWidgetService.handleNotificationQuickAction()` handles strictly non-executing actions (`snooze_15m`, `mute_today`, `review_proposal` → `realizealpha://approvals`). Order execution remains strictly behind in-app confirmation + `RiskGuard`.
- **App-Resume Wiring & Smart Stack Relevance:** `NavigationStatefulWidget.didChangeAppLifecycleState(AppLifecycleState.resumed)` automatically calls `LiveActivityService.instance.cleanupExpiredActivities()` and `HomeWidgetService.syncPendingApprovalsCount(agenticProvider.pendingApprovalsCount)`. On iOS, `PortfolioWidget` sets `TimelineEntryRelevance` scores (`80` open, `50` pre/after-hours, `15` closed) so Smart Stack surfaces RealizeAlpha during active trading hours.
- **Android Per-Widget Configuration:** `PortfolioWidgetConfigureActivity.kt` (`APPWIDGET_CONFIGURE`) lets users choose `Privacy Mode` (`Follow App` / `Always Masked`) and `Account Scope` (`Active` / `Paper`) when placing `PortfolioWidget`.

![Widgets & Live Activities Settings Sheet](images/widgets-live-activities/settings-sheet.png)

## Future Enhancements
- APNs push-to-update for iOS Live Activities when app is suspended/killed</content>
<parameter name="filePath">/Users/aymericgrassart/Documents/Repos/github.com/CIInc/robinhood-options-mobile/docs/home-widgets.md