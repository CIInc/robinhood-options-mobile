# Automated Systematic Options Yield Harvesting

The **Options Yield Harvesting** engine (**Issue #338**) enables rules-based Covered Call and Cash-Secured Put (CSP) premium harvesting with strict defined-risk inventory guards and automated defensive roll triggers.

![Options Yield Harvesting Status Card](images/options-yield-harvesting/yield-harvesting-performance.png)

## Core Capabilities

- **Systematic Covered Calls (`scanCoveredCallCandidates`):**
  - Evaluates held equity lots with `>= 100` uncovered shares when technical overbought conditions fire (`RSI > 70` or upper Bollinger Band test).
  - Filters out-of-the-money calls matching the configured target delta band (default `Δ 0.20–0.30`), DTE window (`21–45` days), and minimum annualized yield (default `12%`).
- **Systematic Cash-Secured Puts (`scanCashSecuredPutCandidates`):**
  - Evaluates qualified BUY setups at support/pivot levels, filtering OTM puts matching target delta/DTE/yield when `100%` cash collateral is available (`strike × 100 × contracts <= availableCash`).
- **Defined-Risk & Naked Call Prevention (`validateYieldOrder`):**
  - Strictly blocks naked calls by subtracting shares already encumbered by existing short call contracts on the same symbol.
  - Flags pre-dividend early assignment risk when `exDividendDate` falls before expiration and extrinsic value is low (`<= 1.25 × dividend`).
- **Defensive Short-Leg Roll Triggers (`evaluateDefensiveRollTriggers`):**
  - Monitors active short option legs and triggers **Options Defense Playbook** (`OptionDefensePlaybook.analyze`) roll alerts when `|Δ| >= 0.50` or `DTE <= 7`.

## App & Settings Integration

- **Configuration ([`AgenticTradingConfig`](../src/robinhood_options_mobile/lib/model/agentic_trading_config.dart) & [`AgenticTradingSettingsWidget`](../src/robinhood_options_mobile/lib/widgets/agentic_trading_settings_widget.dart)):** Adds `coveredCallHarvestingEnabled`, `cashSecuredPutHarvestingEnabled`, `yieldAutoRollEnabled`, target delta/DTE bounds, and minimum annualized yield selector chips (`8%`, `12%`, `18%`, `24%`).
- **Monitoring ([`AgenticTradingPerformanceWidget`](../src/robinhood_options_mobile/lib/widgets/agentic_trading_performance_widget.dart)):** Surfaces the **Options Yield Harvesting** status card showing active `100+` share lots, short option legs, and roll alerts while honoring `AccountStore.showBalances` masking.
