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

4. **Interactive Dashboard (`PairsCointegrationMonitorWidget`)**
   - Integrated in `BacktestingWidget` (**Pairs Cointegration & StatArb Monitor**) and `AgenticTradingSettingsWidget` (Quant Pro **Backtesting** section).
   - Displays curated liquid sector pairs (`NVDA/AMD`, `XOM/CVX`, `GOOGL/META`, `SPY/IWM`, `MSFT/AAPL`, `JPM/BAC`), Z-score spread sparkline with `±2.0σ` entry and `±3.5σ` stop bands, hedge ratio, ADF $\tau$-stat, half-life, correlation, borrow fee APR, and pre-flight guard status.
   - Respects `AccountStore.showBalances` masking (`$••••/leg`), provides consolidated `Semantics` announcements, and renders cleanly down to `320px` viewports.

---

## Visual Preview

![Cointegrated Pairs Monitor — Demo Mode (NVDA/AMD LONG SPREAD)](images/pairs-trading/pairs-monitor.png)

*Interactive `PairsCointegrationMonitorWidget` rendered in Demo Mode inside **Backtesting**, showing sector pair selector chips, Z-score spread sparkline with ±2.0σ entry and ±3.5σ stop bands, Engle-Granger / ADF metrics, and pre-flight borrow/margin guard status.*

---

## Verification

- **Cloud Functions Jest:** `npx jest tests/pairs-cointegration.test.ts` (4/4 passed)
- **Cloud Functions Lint & Build:** `npm run lint` (0 errors), `npm run build` (`tsc` clean)
- **Flutter Unit & Widget Tests:** `flutter test test/pairs_trading_test.dart test/agentic_trading_settings_ui_mode_test.dart`
