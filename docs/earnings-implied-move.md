# Earnings Implied Move vs. Historical Realized Move Analyzer

RealizeAlpha evaluates upcoming earnings event volatility by comparing the options market's **ATM straddle implied move** against **empirical 1-day post-earnings stock moves** correlated from historical daily price bars—without synthetic or fabricated historical data.

---

## Core Architecture

- **Analyzer Service:** [`EarningsMoveAnalyzer`](../src/robinhood_options_mobile/lib/services/earnings_move_analyzer.dart) (also exposed through [`EarningsIvCrushService`](../src/robinhood_options_mobile/lib/services/earnings_iv_crush_service.dart) for existing Risk Copilot and Action Center alert consumers).
- **Models:** [`EarningsMoveAnalysis` / `EarningsIvCrushAnalysis`, `EarningsIvCrushSummary`, `EarningsQuarterRecord`, `StraddlePricingEstimate`](../src/robinhood_options_mobile/lib/model/earnings_iv_crush_model.dart).
- **UI Components:**
  - [`EarningsImpliedMoveCard`](../src/robinhood_options_mobile/lib/widgets/earnings_implied_move_card.dart) — Compact summary card rendered inline in [`InstrumentOptionChainWidget`](../src/robinhood_options_mobile/lib/widgets/option_chain_widget.dart) and [`InstrumentWidget`](../src/robinhood_options_mobile/lib/widgets/instrument_widget.dart) (`Overview` and `Signals`) when earnings are within **30 days**.
  - [`EarningsIvCrushWidget`](../src/robinhood_options_mobile/lib/widgets/earnings_iv_crush_widget.dart) — Full interactive dashboard with quarter-by-quarter comparison bars, table view, and straddle EV breakdown.

![Earnings Implied Move Card](images/earnings-implied-move/earnings-implied-move-card.png)
![Earnings IV Crush Dashboard](images/earnings-implied-move/earnings-iv-crush-dashboard.png)

---

## Methodology

### 1. Implied Move (`0.84 × ATM Straddle`)
- Extracts the nearest-expiration ATM Call and Put quotes (`adjusted_mark_price`, `mark_price`, or `(bid + ask) / 2`) from live `OptionInstrument` chains (or option chain JSON payloads).
- Falls back to a Brenner-Subrahmanyam IV estimate only when live option chain quotes are unavailable (flagged via `StraddlePricingEstimate.isEstimatedFromIv`).
- Computes:
  - `impliedMoveDollars = 0.84 × straddleCost`
  - `impliedMovePct = (impliedMoveDollars / spotPrice) × 100`
  - `expectedRange = [spotPrice - impliedMoveDollars, spotPrice + impliedMoveDollars]`

### 2. Realized Move Bar Correlation (BMO vs. AMC)
- Fetches up to 5 years of daily OHLCV bars via `IBrokerageService.getInstrumentHistoricals(..., chartDateSpanFilter: ChartDateSpan.year_5, chartInterval: 'day')`, falling back to `YahooService.getHistoricals(symbol, '5y', '1d')`.
- Matches up to 12 historical earnings announcement dates to trading bars using report timing:
  - **Before Market Open (`am` / `bmo`):** Compares prior trading day close ($T_{-1}$) to report-day close ($T_0$) and reaction-day open-to-close.
  - **After Market Close (`pm` / `amc`, or unspecified):** Compares report-day close ($T_0$) to next trading day close ($T_{+1}$) and reaction-day open-to-close.
- **No Fabricated Data:** Quarters without matched daily bars or historical IV records are never synthesized; missing historical IV crush is surfaced explicitly as `N/A`.

### 3. Privacy, Accessibility & Compliance
- Respects `AccountStore.showBalances` (`hideDollarValues` masks dollar straddle costs, expected ranges, and EV payouts).
- Consolidates card metrics into a screen-reader `Semantics` label and wraps metric pills cleanly down to `320px` viewports.
- Displays a clear analytical disclaimer stating that past realized moves do not guarantee future results.

---

## Testing

- [`test/earnings_move_analyzer_test.dart`](../src/robinhood_options_mobile/test/earnings_move_analyzer_test.dart) — `0.84×` ATM straddle math, BMO/AMC bar correlation, and zero-fabrication guarantees.
- [`test/earnings_implied_move_card_test.dart`](../src/robinhood_options_mobile/test/earnings_implied_move_card_test.dart) — 30-day visibility window, balance masking, `320px` responsive layout, and disclaimer rendering.
- [`test/earnings_iv_crush_test.dart`](../src/robinhood_options_mobile/test/earnings_iv_crush_test.dart) and [`test/earnings_iv_crush_widget_test.dart`](../src/robinhood_options_mobile/test/earnings_iv_crush_widget_test.dart).
- [`test/earnings_blackout_test.dart`](../src/robinhood_options_mobile/test/earnings_blackout_test.dart) & [`functions/tests/earnings_blackout.test.ts`](../src/robinhood_options_mobile/functions/tests/earnings_blackout.test.ts) — Blackout window gating, fail-closed missing dates, and Pre-Earnings IV Expansion Harvester entry/exit checks.

---

## Earnings Blackout Gate & Pre-Earnings IV Expansion Harvester (#340)

- **Earnings Blackout Gate (`EarningsBlackoutService` & `AgenticTradingProvider`):** Pauses automated BUY entries for symbols with upcoming earnings inside `AgenticTradingConfig.earningsBlackoutDays` (default `3` days; configurable `1d`, `3d`, `5d`, `7d` in `AgenticTradingSettingsWidget`), rejecting with `Earnings announcement in N days` and surfacing an **Earnings Blackout Active** badge (`EarningsBlackoutBadge`) with next earnings date and session (`Before Open` / `After Close`) across `AutomatedTradingApprovalsWidget`, `AutomatedTradeProposalDetailWidget`, and `TradeSignalsWidget`.
- **Backend Pre-Trade & Harvester Parity:** `functions/src/agentic-trading.ts` (`evaluateEarningsBlackout` in `performTradeProposal`) and `functions/src/options-flow.ts` (`evaluatePreEarningsIvHarvester` + authenticated `scanPreEarningsIvHarvester` callable) mirror the blackout check and opt-in 10–14d entry / 24h pre-report exit harvester rules.

![Earnings Blackout Settings](images/agentic-trading/earnings-blackout-settings.png)
