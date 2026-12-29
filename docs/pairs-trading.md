# Cointegrated Sector Pairs & Market-Neutral Statistical Arbitrage Engine

The **Cointegrated Sector Pairs & Statistical Arbitrage (StatArb)** engine adds deterministic, market-neutral pair evaluation, normalized spread Z-score signals, borrow/margin pre-flight guards, and atomic dual-leg execution rollback across both Cloud Functions v2 and on-device Flutter.

**Tracking issue:** [#342](https://github.com/CIInc/robinhood-options-mobile/issues/342)

---

## Key Capabilities

1. **Engle-Granger Two-Step Cointegration & ADF Stationarity Engine**
   - Cloud Functions: `computePairsCointegration` & `analyzePairsCointegration` callable (`functions/src/alpha-factor-discovery.ts`, exported in `functions/src/index.ts`).
   - On-Device Flutter: `PairsTradingService.computeCointegration` (`lib/services/pairs_trading_service.dart`).
   - Runs in **$O(1)$ auxiliary space** for all OLS regression, spread moment, and Augmented Dickey-Fuller ($\Delta S_t = c + \gamma S_{t-1} + \varepsilon_t$) passes over the trailing window (default: `60` daily bars).
   - Evaluates MacKinnon Engle-Granger critical values (`-3.90` for $p \le 0.01$, `-3.34` for $p \le 0.05$, `-3.04` for $p \le 0.10$), Pearson correlation, OLS hedge ratio ($\beta$), and AR(1) mean-reversion half-life.

2. **Normalized Spread Z-Score Signals**
   - `LONG SPREAD` ($Z \le -2.0\sigma$): Long Asset A / Short Asset B.
   - `SHORT SPREAD` ($Z \ge +2.0\sigma$): Short Asset A / Long Asset B.
   - `UNWIND` ($|Z| \le 0.25\sigma$): Mean reversion reached; close both legs.
   - `STOP-LOSS` ($|Z| \ge 3.5\sigma$): Divergence stop triggered; abort/close both legs.
   - `NEUTRAL`: Spread inside the awaiting zone.

3. **Borrow, Margin & Legging-Risk Safeguards**
   - `PairsTradingService.validatePairsEntry` enforces cointegration ($p \le 0.05$), active entry signal ($\pm 2.0\sigma$), slippage ceiling (`<= 1.0%`), enabled margin account, short borrow availability, and borrow APR fee limit (`<= 10.0%` APR).
   - **Paper Mode Isolation:** When `paperTradingMode` is `true`, live margin/borrow blocks are bypassed and flagged as simulated while cointegration and slippage checks remain active.
   - **Atomic Dual-Leg Rollback:** `AgenticTradingProvider.evaluateAndExecutePairsEntry` invokes `rollbackLegA` immediately if Leg B returns empty or throws, preventing unhedged directional exposure.

4. **Interactive Dashboard & App-Wide Integrations (`PairsCointegrationMonitorWidget`)**
   - **Auto-Trading Settings:** Embedded in `AgenticTradingSettingsWidget` (Quant Pro **Backtesting** section). (Removed from `BacktestingWidget → Run` in favor of the dedicated **Search → Pairs Screener** page.)
   - **Portfolio & Risk Section (`RiskSectionPage`):** Holding-aware monitor using `PairsTradingService.prioritizeForHoldings` so pairs matching owned tickers appear first.
   - **Stock Detail Page (`InstrumentWidget`):** Compact **`Peer Spread · <pairId>`** card right below *Gamma Exposure* (when a matching pair exists) routing to `PairsScreenerPage(initialSymbol: ...)`.
   - **Search & Discovery (`SearchWidget` + `PairsScreenerPage`):** Dedicated **`Pairs Screener`** tile below *Carry Trade Optimizer*.
   - **Action Center Alerts (`PortfolioAlertService`):** `evaluatePairsDislocationAlerts` surfaces `±2.0σ` entry and `±3.5σ` stop-loss alerts prioritized by held symbols.
   - **Rolling StatArb Backtest (`PairsTradingService.runPairsBacktest`):** Inline **`Backtest`** toggle computing return %, win rate, trade count, max drawdown %, and annualized Sharpe ratio net of borrow fee APR and slippage.
   - **Stage Pair Ticket & Smart Order Routing (`SmartOrderRouterService.recommendShortLegBroker`):** 1-tap **`Stage Pair`** bottom sheet displaying Leg A / Leg B β-ratio sizing, short borrow fee APR, lowest-cost short-leg venue recommendation, fail-closed `AccountStore.showBalances` masking (`$••••/leg`), and pre-flight guard enforcement (disables staging when not cointegrated).
   - **Sector Pair Discovery Scanner (`discoverCointegratedPairs`):** Authenticated Cloud Function (`functions/src/alpha-factor-discovery.ts`, `invoker: "public"`, `512MiB` memory) scanning 8 liquid sector pairs in rate-limited chunks and ranking cointegrated candidates by strongest ADF $t$-stat (`rankDiscoveredPairs`).
   - **Custom Pair Watchlist Persistence (`loadCustomPairs` / `saveCustomPairs`):** Saves custom pairs added via `+ Custom` in `SharedPreferences` across sessions.
   - **Beta-Drift & Hedge-Ratio Rebalance Alerts (`evaluateBetaDrift` / `evaluatePairsBetaDriftAlert`):** Detects rolling β drift $\ge 15\%$ relative to entry β, surfaces an inline `β Drift Alert` banner with Leg B share resize guidance, and emits Action Center warnings.
   - **UI Hardening:** Persistent `onTapUp` bar inspection (tap same bar again to clear), neutral `Ratio:` sizing text on `STOP-LOSS`/`UNWIND`/`NEUTRAL` signals, stable `showCheckmark: false` chip rows, deterministic OU/AR(1) Demo sparklines, consolidated `Semantics`, and `320px`-safe layouts.

---

## Visual Preview

![Cointegrated Pairs Monitor — Demo Mode with Rolling Backtest](images/pairs-trading/pairs-monitor.png)

*Interactive `PairsCointegrationMonitorWidget` rendered in Demo Mode inside **Backtesting**, showing the OU/AR(1) Z-score spread sparkline with ±2.0σ entry and ±3.5σ stop bands, inline rolling 60d StatArb backtest summary, **`Stage Pair`** button, and pre-flight guard status.*

![Stage Dual-Leg Pair Sheet — Demo Mode](images/pairs-trading/pairs-stage-sheet.png)

*`Stage Dual-Leg Pair` preview sheet showing β-ratio Leg A / Leg B sizing, estimated short borrow APR, and guard enforcement disabling `Stage Paper` when the pair is not statistically cointegrated (`ADF p > 0.05`).*

![Pairs Screener Page — Demo Mode](images/pairs-trading/pairs-screener.png)

*Dedicated `PairsScreenerPage` launched from the **Search** tab (`Pairs Screener` tile) or Stock Detail (`Peer Spread` card), automatically prioritizing pairs matching the user's holdings.*

---

## Verification

- **Cloud Functions Jest:** `npm test -- tests/pairs-cointegration.test.ts` (6/6 passed)
- **Cloud Functions Lint & Build:** `npm run lint` (0 errors), `npm run build` (`tsc` clean)
- **Flutter Unit & Widget Tests:** `flutter test test/pairs_trading_test.dart` (20/20 passed), `flutter test test/smart_order_router_test.dart` (8/8 passed)
