# Futures Positions

RealizeAlpha now enriches futures positions with contract & product metadata, real-time quotes, and settlement prices, exposing Open P&L, Day P&L, Realized P&L, and margin requirement calculations per contract.

## Overview
Futures data is aggregated client-side from brokerage APIs, then augmented with metadata (contract + product), live quotes, and previous close prices before being displayed. The implementation provides transparent Open P&L, Day P&L, Realized P&L, and margin requirement estimates. Contract roll logic remains planned.

## Data Sources
- **Aggregated Positions:** Base quantity and average trade price.
- **Contract Metadata (arsenal):** Root symbol, expiration, currency, multiplier.
- **Product Metadata (arsenal):** Product-level details (e.g., category/class if available).
- **Quotes (marketdata futures):** Last trade price (used for Open P&L and Day P&L).
- **Closes (marketdata futures):** Previous close price (used for Day P&L calculation).

## Enrichment Fields (per position)
| Field | Description |
|-------|-------------|
| `symbol` | Full futures symbol (e.g., ESZ25). |
| `rootSymbol` | Root (e.g., ES). |
| `expiration` | Contract expiration date. |
| `currency` | Pricing currency. |
| `multiplier` | Contract price multiplier (e.g., 50 for ES). |
| `avgTradePrice` | Average execution price of current open position. |
| `lastTradePrice` | Latest trade price from quote feed. |
| `previousClosePrice` | Previous close (settlement) price from closes endpoint. |
| `quantity` | Number of contracts held (signed). |
| `startOfDayPnl` | P&L since the start of the trading day. |
| `realizedPnl` | Realized P&L for the day. |
| `openPnlCalc` | Computed Open P&L value (see formula). |
| `dayPnlCalc` | Computed Day P&L value (see formula). |
| `notionalValue` | Computed Notional Value (Last Price * |Quantity| * Multiplier). |
| `marginRequirement` | Estimated margin requirement for the position when supplied by the brokerage data. |

## P&L Formulas

### Open P&L
The Open P&L is derived directly from the last trade price vs the average trade price, scaled by contract quantity and multiplier.

$Open\ P\&L = (Last\ Price - Avg\ Price) \times Quantity \times Multiplier$

Example:
```
AvgTradePrice = 4520.00
LastTradePrice = 4527.25
Quantity = 3
Multiplier = 50
OpenPnlCalc = (4527.25 - 4520.00) * 3 * 50 = 1087.50
```

### Day P&L
The Day P&L compares the last trade price against the previous close price, scaled by contract quantity and multiplier.

$Day\ P\&L = (Last\ Price - Previous\ Close\ Price) \times Quantity \times Multiplier$

Example:
```
PreviousClosePrice = 4518.50
LastTradePrice = 4527.25
Quantity = 3
Multiplier = 50
DayPnlCalc = (4527.25 - 4518.50) * 3 * 50 = 1312.50
```

### Realized P&L
Realized P&L is calculated based on closed positions during the current session, factoring in execution prices and quantities.

### Risk Metrics
Basic risk metrics are provided to monitor exposure.

**Margin Requirement**

Margin requirements are displayed when the brokerage supplies the data needed for the position. Treat the value as an estimate of capital required for the position; broker-specific maintenance rules, intraday rules, and portfolio offsets may change the final requirement.

**Notional Value**
Represents the total value of the assets controlled by the futures position.

$Notional\ Value = Last\ Price \times |Quantity| \times Multiplier$

Example:
```
LastTradePrice = 4527.25
Quantity = -3 (Short)
Multiplier = 50
NotionalValue = 4527.25 * 3 * 50 = 679,087.50
```

### Notional Risk Distribution
An interactive **Notional Risk** donut card (aligned with `AllocationWidget`) visualizes concentration across futures products using a theme-aware 5-color `ColorScheme` palette (toned down in dark mode), inline cleaned symbol labels (`/` and `:exchange` stripped, `arcWidth: 44`, `labelPosition: auto`), a centered `Total`/selected summary readout (`FittedBox` scaled with `Tooltip` and `'tap to reset'`), and a horizontal row of interactive color-coded legend chips (`symbol + percent%`).

## UI Integration
- **Futures Positions Page (`FuturesPositionsPageWidget`):**
  - `SliverAppBar` with `MoreMenuBottomSheet` (`showFuturesSettings: true` → **Position Details** toggle controlling per-row metric badges), Demo-mode avatar guard, pull-to-refresh (`getFuturesQuote` updating local positions and tracked Live Activities), empty state (`showEmptyState: true`), and `DisclaimerWidget` footer.
- **Summary Header & List (`FuturesPositionsWidget`):**
  - Displays aggregated Day P&L, Open P&L, Realized P&L, Notional, and Margin Requirement with `AccountStore.showBalances` masking applied across headers, summary badges, bar chart labels/axis, donut center/labels, and position rows.
  - Sorts position cards by the active chart measure and sort direction.
  - Displays a live `Icons.sensors` badge (via `ValueListenableBuilder` on `LiveActivityService.instance.activeSessionsNotifier`) when a contract has an active Live Activity.
  - Long-press action sheet on each position row offering **Trade Futures** (respecting Aggregate View disablement) and **Live Activity & Dynamic Island**.
  - Bounded lazy scrolling via `SliverMainAxisGroup` and `SliverList.builder` to optimize scroll performance on long positions lists.
- **Futures Detail View (`FutureInstrumentWidget`):**
  - Aligned with `OptionInstrumentWidget` using `AssetDetailSliverAppBar`, `CollapsedAssetHeader`, `LONG`/`SHORT` and `0DTE`/`DTE` badges, hero `AnimatedPriceText` + `PriceChangeIndicator`, directional green/red `TimeSeriesChart` with `1D`–`1Y` timeframe selector (`ChartDateSpan`), styled rounded cards for **Position**, **Risk Metrics**, and **Contract Details**, `AccountStore.showBalances` masking, **Live Activity** button (`Icons.sensors`), optional 15-second live quote polling when `brokerageUser.refreshEnabled` is `true` (automatically updating tracked Live Activities), `Trade Futures` button, and `DisclaimerWidget` footer.

## Live Activities & Dynamic Island
- Futures positions support iOS ActivityKit Live Activities and Dynamic Island tracking via `LiveActivitySessionKind.futuresPosition`, `OptionLiveActivitySession.fromFuturesPosition`, `LiveActivityService.startFuturesPositionActivity` / `updateFuturesPositionActivity`, and `FuturesLiveActivitySheet`.
- **Monitor-Only Default:** Trailing stop loss configuration is optional and defaults to **`Off`** (`0.0%`) for both futures and option Live Activities. Users can monitor live price and P&L without stop alerts or opt into preset trailing stop percentages (`2%`–`20%` for futures, `5%`–`25%` for options).
- **Short Position Parity:** Preserves signed market value and P&L for short futures and trails stops above the intraday trough price.
- **Native Lock Screen / Dynamic Island:** `PortfolioWidgetLiveActivity.swift` renders a `FUTURES` badge and strategy label (`FUTURES LONG` / `FUTURES SHORT`), and displays a clean `"No stop loss"` status bar when `trailingStopPercent <= 0`. (Requires a native iOS rebuild for widget extension changes.)

## SPAN Margin Health, Liquidation Distance, VaR/CVaR & Seasonality

`FuturesMarginRiskService` (`lib/services/futures_margin_risk_service.dart`) and `FuturesMarginRiskCard` (`lib/widgets/futures_margin_risk_card.dart`) extend futures risk analytics completely on-device:

- **SPAN-Style Margin & Health Classification:** Estimates initial and maintenance margin using CME/ICE scan-range approximations (or broker-supplied `marginRequirement`), flags `Healthy` / `Caution` (`>= 65%`) / `Margin Call Risk` (`>= 85%` or maintenance breach), and feeds **Action Center** alerts via `PortfolioAlertService`.
- **Effective Notional Leverage:** Computes `totalNotional / availableEquity` with safe zero/non-finite guards.
- **Per-Contract Estimated Liquidation Price:** Computes `markPrice - liqPoints` (long) or `markPrice + liqPoints` (short), clamped `>= 0`.
- **1-Day 95% Parametric VaR & Expected Shortfall (CVaR):** Uses a conservative undiversified sum derived from CME root scan-range `3σ` shock approximations (`1.64485σ` VaR, `2.06271σ` CVaR).
- **Seasonal Volatility & Session Tendencies:** `FuturesMarginRiskService.buildSeasonalityProfile(rootSymbol, month)` provides deterministic monthly bias (`Bullish` / `Neutral` / `Bearish`), volatility tier (`Normal` / `Elevated`), and active session labels across equity index, energy, metals, and crypto futures.
- **Privacy & Accessibility:** Masks all dollar readouts (`Initial`, `Maint.`, `Excess Liq.`, `95% VaR`, `95% CVaR`, `Est. Liq.`) under `AccountStore.showBalances`, consolidates spoken screen-reader context via `Semantics`, and renders `320px`-safe `Wrap` rows.

## Futures Order Entry

Users can place live futures orders directly from `FutureInstrumentWidget` via the modal `FuturesOrderEntrySheet`.

### Order Sheet Features
- **Order Types:** Supports **Market** and **Limit** orders.
- **Side:** Toggle between **Buy** (Long) and **Sell** (Short).
- **Quantity & Price:** Enter contract quantities and custom limit prices with live tick step increments.
- **Time-in-Force (TIF):** Configurable between `Day` and `Good 'Til Canceled (GTC)`.
- **Live Quote Banner:** Surfaces the real-time mark price, bid/ask prices, spread, and contract multiplier.
- **Notional Calculation:** Dynamically calculates the estimated total notional order value ($P \times Q \times \text{Multiplier}$).
- **Two-Step Order Confirmation:** An explicit modal review dialog confirms contract details, action, order type, price, and total estimated value before routing to the brokerage API.

### Brokerage Integration (`IBrokerageService`)
- Added `placeFuturesOrder` to `IBrokerageService` (`RobinhoodService` implements active order placement calling `/marketdata/futures/orders/`).
- Service implementations in `PaperService`, `DemoService`, `FidelityService`, `PlaidService`, and `SchwabService` provide graceful stub/preview handling.

## Futures Auto-Trading

Futures Auto-Trading adds automated strategy execution on futures contracts with configurable rules, activity logging, and safety controls.

### Key Elements
- **Provider:** `FuturesAutoTradingProvider` manages config, countdown timers, and trade history.
- **Settings UI:** `FuturesTradingSettingsWidget` exposes strategy templates, risk controls, and save state.
- **Performance UI:** `FuturesTradingPerformanceWidget` summarizes P&L, win rate, and recent trades.
- **Home Cards:** Quick visibility into daily trades, total P&L, and active contracts.
- **Backend:** `agentic-futures-trading.ts` and cron jobs generate futures signals and execution flow.

## Technical Implementation
- Service layer method (`streamFuturePositions`) fetches aggregated positions, then sequentially:
  1. Fetches contract & product metadata via `getFuturesContractsByIds` and `getFuturesProductsByIds`.
  2. Fetches quotes for all distinct symbols via quotes endpoint.
  3. Fetches previous close prices via `getFuturesClosesByIds`.
  4. Computes `openPnlCalc` and `dayPnlCalc` per position.
- Enriched positions exposed as a stream for reactive UI updates.
- No secrets: all sensitive logic (if any future brokerage write operations are needed) should move to Firebase Functions.
## Limitations
- Contract roll detection and calendar spread awareness are not yet available.
- No contract roll detection or calendar spread awareness.
- No Greeks or implied volatility surface metrics.
- Assumes multiplier is available and non-null; positions without multiplier may show `openPnlCalc = null` and `dayPnlCalc = null`.
- Day P&L calculation depends on availability of previous close price; if unavailable, `dayPnlCalc` will be null.

## Planned Enhancements
- Expanded margin metrics and a SPAN-style portfolio risk layer.
- Realized P&L tracking using trade history.
- Contract roll assistant (alerts near expiration, auto-suggest roll strikes/months).
- Greeks and term structure analytics for rate-sensitive products.
- Volatility overlays and seasonal tendencies.
- Aggregated portfolio risk (VaR / expected shortfall) including futures.

## Developer Notes
- Keep enrichment client-side unless broker rate limits require caching; move heavy logic to `functions/` if needed.
- Avoid persisting enriched documents until a server reconciliation workflow is defined.
- Extend tests when adding calculation complexity (e.g., margin formulas).

## Safety Checklist
Before extending futures logic:
1. No API keys or secrets in Dart; use Firebase Functions for secure calls.
2. Add unit tests for new calculations (especially margin, realized P&L).
3. Maintain consistent naming (snake_case files, UpperCamelCase classes).
## Futures Auto-Trading Approvals, Details & Performance Parity

Futures Auto-Trading now matches Stocks Auto-Trading across proposal review, execution diagnostics, performance analytics, and pre-entry risk controls:

- **Dedicated Audit Log Sub-View (`FuturesApprovalsWidget` — *Futures Audit Log*):** Accessible from **Trading Monitoring** (**`Futures Audit Log`** showing live active-mode skipped count and top blocker) and the Home card (`FuturesAutoTradingCardWidget`). Provides **`Pending (N)`**, **`History`**, and **`Skipped (N)`** tabs with a **`PAPER`/`LIVE`** badge, **`ALL` / `BUY` / `SELL`** filter chips, **`Reject All` / `Approve All`** batch actions, emergency-stop lockouts, and muted **`REJECTED`** pills on declined proposals.
- **Reused Gate Audit Inspector (`Skipped` tab):** Reuses `AutoTradeGateAuditService` (isolated under `futuresStorageKey`) and `AutoTradeGateAuditTab` with `futuresDemoDecisions()` (`/NQH27`, `/ESH27`, `/GCH27`, `/CLH27`, `/MES`, `/MNQH27`, `CYCLE`), contract search hint, `All` / `Symbols` / `Cycle` scope chips, duplicate collapse (`N×` + span), redaction, and clear-history confirmation. Records `emergencyStop`, `marketHours`, `cooldown`, and lease-held cycle skips from `FuturesAutoTradingProvider.runAutoTradeCycle(...)`.
- **Pre-Flight Health Check & Dry-Run Simulation:** The standalone **`Dry-Run Simulation`** button was removed from **Trading Monitoring** and placed directly inside the **Run Pre-Flight Health Check** sheet beneath `FuturesSafeStartCard` (matching Stocks' layout).
- **Proposal Detail View (`FuturesProposalDetailWidget`):** Tap any card (preview, Pending, or History) to inspect the full italicized signal rationale, contract label, signal proxy (`yahooSymbol` when different), interval, multiplier, estimated notional, execution mode, selectable monospace Contract ID, RiskGuard assessment, and sticky **`Reject` / `Approve`** actions for pending items.
- **Performance View (`FuturesTradingPerformanceWidget`):** 2-tab **`Stats` | `History`** layout (the redundant *Latest Cycle Diagnostics* expansion card was removed in favor of **Futures Audit Log → Skipped**), **`All Time` / `Today` / `7D` / `30D`** timeframe chips, **`Performance Summary`** hero card, **`Cumulative P&L Trend`** line & **`Win / Loss Distribution`** donut charts (`community_charts_flutter`), **`Trade Breakdown`**, **`Best & Worst Trades`**, and `AccountStore.showBalances` masking.
- **Safety & Signal Hardening:**
  - `FuturesEntryGuard` (`lib/services/futures_entry_guard.dart`) blocks entries within 5 days of CME/COMEX/NYMEX month-code or explicit expiry when `allowContractRollover` is `false`, and blocks live entries when margin utilization hits `>= 75%`.
  - `resolveFuturesConsensusSignal` in `functions/src/agentic-futures-trading.ts` honors configured `minSignalStrength` below the default `70/30` consensus band while keeping exact `50/50` ties as `HOLD`.
  - Persists trailing-stop `_highWaterMarks` in `SharedPreferences`, uses `totalValue`-first equity math in `riskBreaker.evaluateRisk`, resolves `quoteService` via `AgenticTradingBrokerageServiceFactory.forSource`, and falls back to configured `contractIds` when a brokerage returns no futures metadata.
  - Records rejected proposals to `futures_auto_trade_history` and stores `contractLabel` as the primary order `symbol` (retaining `yahooSymbol` as metadata).

| Futures Trading Monitoring | Pre-Flight Health Check | Futures Audit Log (`Skipped`) |
| :---: | :---: | :---: |
| ![Futures Auto-Trading tile showing live skipped count and top blocker](images/auto-trade-audit-log/futures-settings-tile.png) | ![Pre-Flight Health Check sheet with Safe Start Readiness and relocated Dry-Run Simulation](images/auto-trade-audit-log/futures-preflight-sheet.png) | ![Futures Audit Log Skipped tab showing synthetic Futures contract gate decisions](images/auto-trade-audit-log/futures-audit-skipped.png) |

![Futures Auto-Trading Trading Monitoring](images/auto-trading-backtesting/futures-monitoring.png)
*Trading Monitoring showing resolved `Quotes: Robinhood`, active contract roots strip (`5 active: MNQH27, MESH27, 1...`), single-line `Last Trade`, `Recent Approvals & History`, and `Activity Log`.*

![Futures Approvals Sub-View](images/auto-trading-backtesting/futures-approvals.png)
*Dedicated `Futures Approvals` sub-view with `Pending` / `History` tabs, action filter chips, batch `Reject All` / `Approve All` actions, and styled proposal cards.*

![Futures Proposal Detail View](images/auto-trading-backtesting/futures-proposal-detail.png)
*`FuturesProposalDetailWidget` showing signal rationale, contract details, multiplier, estimated notional, mode, and selectable Contract ID.*

## Monitored Contracts (Simplified View Guide)

Futures Auto-Trading requires at least one contract in `contractIds`. If the list is empty, auto-trading cycles and background scheduling remain paused (there is no implicit fallback list). In **Simplified** mode, the **Monitored Contracts** card lets users tap popular chips to add/remove contracts with immediate persistence, and its **Info (`i`)** button summarizes contract sizing and symbol naming.

### Micro vs. Standard Reference

Micro contracts (usually prefixed with `M`) are typically **1/10th the size** of their Standard counterpart and require significantly less margin:

| Micro | Full Name | Standard | Full Name |
| :--- | :--- | :--- | :--- |
| `MES` | Micro E-mini S&P 500 | `ES` | E-mini S&P 500 |
| `MNQ` | Micro E-mini Nasdaq-100 | `NQ` | E-mini Nasdaq-100 |
| `MYM` | Micro E-mini Dow Jones | `YM` | E-mini Dow Jones |
| `M2K` | Micro E-mini Russell 2000 | `RTY` | E-mini Russell 2000 |
| `MCL` | Micro WTI Crude Oil | `CL` | WTI Crude Oil |
| `MNG` | Micro Henry Hub Natural Gas | `NG` | Henry Hub Natural Gas |
| `MGC` | Micro Gold (`1OZ`: 1-Ounce Gold) | `GC` | Gold |
| `SIL` | Micro Silver (`SIC`: 100-Ounce Silver) | `SI` | Silver |
| `MHG` | Micro Copper | `HG` | Copper |
| `M6E` / `M6B` | Micro Euro / GBP FX | `6E` / `6B` | Euro / British Pound FX |
| `M6A` / `M6J` | Micro AUD / JPY FX | `6A` / `6J` | Australian Dollar / Yen FX |
| `MBT` | Micro Bitcoin | `BTC` | Bitcoin |
| `MET` | Micro Ether | `ETH` | Ether |

### Reading Dated Contract Symbols

Brokerage contracts include a **delivery month code** and **2-digit year** after the root symbol (for example, `MESH27` = `MES` Micro S&P 500 + `H` March + `27` 2027):

- `F` Jan · `G` Feb · `H` Mar · `J` Apr · `K` May · `M` Jun
- `N` Jul · `Q` Aug · `U` Sep · `V` Oct · `X` Nov · `Z` Dec

Long-pressing any contract chip in Simplified mode reveals its plain-English description via tooltip. Selecting a **Strategy Template** pre-fills its suggested contracts automatically; use **Quant Pro** mode to type custom or specific dated contract symbols.

### Key Enhancements & Visual Walkthrough

- **Simplified & Quant Pro Parity:** `1. Strategy Selection` → **`2. Monitored Contracts`** → **`3. Margin Budget`** → **`4. Risk Comfort Level`** in Simplified mode, sharing grouped asset-class chips, `Micros | Standards | All` filter, zero-jargon labels, multi-month root counts (`1OZ · Gold 1oz (2)`), active-chip tray (`Clear`), roll-window amber chips with **1-tap Roll** (`MBTF27 → MBTG27`), distinct-root overlap banners, and non-blocking margin warnings with **Quant Pro**.
- **Front-Month Resolution & Synced 38-Root Table:** `FuturesEntryGuard.resolveActiveContractSymbol` automatically maps bare roots (`MES` → `MESH27`, skipping contracts inside the 5-day roll buffer), and `matchesRoot` prevents prefix collisions (`ES` vs `MES`/`ETH`). Synced `1OZ`, `SIL`, `SIC`, `NG`, `MNG`, `6B`, `6A`, and `6J` across UI, guard, and Yahoo proxy maps (`6F` → `6B`).
- **Dynamic Margin Budget Evaluation:** `FuturesMarginBudgetCard` evaluates selected contracts against `maxNotional` and available buying power (showing `Est. Margin (1× each)`, `Largest Notional`, and Micro suggestions, respecting `AccountStore.showBalances` masking).
- **Atomic Paper Futures Execution & Fill Simulation Parity ([#740](https://github.com/CIInc/robinhood-options-mobile/issues/740)):** `PaperTradingStore.submitFuturesOrder` and `executeFuturesOrder` (with backward-compatible `applyFuturesTrade` delegation) run serialized via `_mutationQueue`, resolve canonical contract specs via `FuturesEntryGuard.contractSpec` (multiplier, tick size, initial/maintenance margin), apply directional slippage snapped via `ExtendedHoursLiquidityGuard.snapToTick`, enforce initial margin reservation against `availableBuyingPower` (with `futuresInitialMarginReserved`, `futuresMaintenanceMarginReserved`, and `futuresAvailableMargin` getters), isolate `reduceOnly: true` automated risk/session-close exits from margin rejections, record realized P&L in history, commit atomically via `WriteBatch`, and snapshot-restore `_cashBalance`, `_futuresPositions`, `_history`, and `_pendingHistoryWrites` on failure (`test/paper_trading_futures_test.dart`). All 5 exit paths (`TP/SL`, `Dynamic ATR`, `Partial`, `Trailing Stop`, `5-Tier`) persist `entryPrice`, `pnl`, and `reduceOnly: true`; `FuturesTradingPerformanceWidget` reads persisted `pnl` directly and computes `Avg P&L` over closed trades with P&L.
- **Audit Log `Skipped` Parity & Auto-Expand Deep-Links:** `FuturesAutoTradingProvider` now logs per-contract skips (`duplicatePosition`, `consensus`, `riskGuard`, `quoteDeviation`, `macroRiskOff`, and server-classified reasons) to **Futures Audit Log → Skipped**. Tapping **`Adjust <Gate>`** pops back, switches to **Quant Pro**, auto-expands the target section, and scrolls directly to the exact control (`Min Signal Strength`, `Cooldown (m)`, `Macro & Event Protection`, `Macro Event Blackout`, `Session Rules`, or `Risk Management`).

![Simplified Monitored Contracts](images/futures-monitored-contracts/simplified-contracts-grouped.png)
*`1. Strategy Selection` (pill clipping fixed) and `2. Monitored Contracts` with `Micros | Standards | All` filter, short plain-English labels, and multi-month root count (`1OZ · Gold 1oz (2)`).*

![Monitored Contracts Help Dialog](images/futures-monitored-contracts/monitored-contracts-help-dialog.png)
*Scrollable **Monitored Contracts** guide explaining Micro vs. Standard sizing, all 38 supported roots, and dated delivery-month codes.*

![Futures Performance P&L](images/futures-monitored-contracts/futures-performance-pnl.png)
*Updated **Futures Performance** screen showing persisted realized P&L (`-$98.00`), win rate (`60.0%`), `3 / 2` wins/losses, Cumulative P&L Trend, and Win / Loss Distribution.*

![Adjust Strength Deep-Link](images/futures-monitored-contracts/adjust-strength-deep-link.png)
*Tapping **`Adjust Strength`** in **Futures Audit Log → Skipped** pops back, switches to **Quant Pro**, auto-expands **Entry Strategies**, and scrolls directly to **`Min Signal Strength` (`60%`)**.*

## Summary
Futures support now delivers enriched contract context with transparent Open P&L and Day P&L calculations, and futures auto-trading extends the platform with configurable automated execution.
