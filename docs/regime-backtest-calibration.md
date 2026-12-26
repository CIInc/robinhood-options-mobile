# Regime Gate Backtest Calibration

RealizeAlpha allows traders to verify how enabling **GEX Gamma Flip**, **Smart Money Accumulation**, and **Earnings Blackout** entry gates would have altered historical win rate, profit factor, Sharpe ratio, and max drawdown before enabling them in Auto-Trading (`#377`).

## Backend Implementation (`functions/src/backtesting.ts`)

- **`evaluateRegimeEntryGates(...)`** evaluates all enabled BUY-entry gates in **$O(1)$ auxiliary space** and $O(1)$ amortized time using scalar state and a monotonic earnings timestamp cursor (`nextEarningsIdx`):
  - **GEX Gamma Flip (`enableGexGammaFlipGate`):** Skips BUY entries when the current macro volatility regime is `BEAR_HIGH_VOL` (negative-gamma high-vol proxy).
  - **Smart Money Accumulation (`enableSmartMoneyGate`):** Skips BUY entries when `chaikinMoneyFlow` or `obv` signals `SELL`.
  - **Earnings Blackout (`enableEarningsBlackoutGate`):** Skips BUY entries within `[earningsTs - preDays, earningsTs + 1d]` (clamped `earningsBlackoutDays` in `[1, 10]`, default `3`).
- **Delta Attribution (`RegimeGateCalibration`):** When at least one gate is enabled, `runBacktestSimulation` executes an ungated baseline pass (`skipBaselineComparison: true`) and returns skipped counts per gate alongside `winRateDelta` (percentage points), `profitFactorDelta`, `sharpeDelta`, and `maxDrawdownDeltaPercent`. When all gates are disabled, zero extra pass runs.

## Flutter UI & Models

- **`TradeStrategyConfig`** (`lib/model/trade_strategy_config.dart`): Optional backwards-compatible booleans (`enableGexGammaFlipGate`, `enableSmartMoneyGate`, `enableEarningsBlackoutGate`, defaulting to `false`).
- **`RegimeGateCalibration`** (`lib/model/backtesting_models.dart`): JSON-serializable delta attribution model attached to `BacktestResult`.
- **`RegimeGateTogglesSection` & `RegimeGateCalibrationCard`** (`lib/widgets/shared/regime_gate_calibration_card.dart`): Compact `320px`-safe switches in `BacktestRunTab` and a consolidated `Semantics` delta card in `BacktestResultPage` (highlighting lower max drawdown as positive).
- **Demo Mode (`BacktestingProvider.createMockBacktestResult`):** Synthesizes representative delta metrics when any gate toggle is enabled offline or in Demo Mode.

### Demo Mode Screenshot

![Regime Gate Calibration toggles enabled in Backtesting](images/regime-backtest-calibration/backtest-toggles.png)

## Testing

- **Backend Jest:** `functions/tests/backtesting-regime.test.ts` (**12/12 passed**)
- **Flutter Unit & Widget:** `test/regime_gate_calibration_test.dart` & `test/backtest_regime_attribution_test.dart` (**11/11 passed**)
