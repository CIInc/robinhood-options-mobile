# Multi-Leg Options Expiration "Pin Cliff" & Weekend Assignment Margin Simulator

**Feature Status:** Implemented (`v0.69.0`, [Issue #364](https://github.com/CIInc/robinhood-options-mobile/issues/364))

## Overview

Defined-risk multi-leg option spreads (verticals, iron condors, butterflies, calendars) within `<= 3 DTE` face discontinuous Friday 4:00 PM ET pin-cliff risk: if the underlying settles between the short and long strikes, the short leg assigns into unhedged weekend share or cash obligations while the long protective wing expires worthless.

## Key Capabilities

1. **Pin-Cliff Zone Detection (`PinCliffSimulatorService`):**
   - Scans multi-leg `OptionAggregatePosition`s (`legs.length >= 2`, `0 <= DTE <= 3`) to pair each short leg with its protective long wing (`[Short Strike, Long Strike]`).
   - Computes distance-to-pin (`%` and ATR multiples) and handles multi-zone strategies such as Iron Condors.
2. **Weekend Assignment & Reg-T Margin Projection:**
   - Projects Monday-open unhedged share obligations (`contracts * 100`), notional value, Reg-T maintenance margin (`25%` long / `30%` short), margin jump above defined spread max loss, and buying-power deficit.
3. **Interactive Playbook Simulator (`OptionDefensePlaybookWidget`):**
   - Provides a Friday 4:00 PM spot settlement slider across `[sliderMinSpot, sliderMaxSpot]`, `AccountStore.showBalances` masking, consolidated `Semantics` labels, `320px`-safe layouts, and 1-tap `Close Spread` / `Roll Spread` routing (disabled with an explanatory `SnackBar` in aggregate multi-account view).
4. **Action Center Alerts (`PortfolioAlertService`):**
   - `evaluateMultiLegPinCliffAlert` surfaces prioritized Pin-Cliff alerts in the Action Center with `showBalances` masking.
5. **Portfolio-Wide `<= 3 DTE` Pin-Cliff Scanner (`OptionPositionsWidget`):**
   - Surfaces a prioritized `Pin-Cliff Radar` banner above the option ledger showing spreads within `<= 3 DTE`, `[Short Strike, Long Strike]` zone, and projected Reg-T margin jump.
6. **Interactive Expiration vs. T+0 Payoff Diagram (`SpreadPayoffChartWidget`, [Issue #376](https://github.com/CIInc/robinhood-options-mobile/issues/376)):**
   - Plots strike-aligned expiration P&L with green/red profit-loss fills, dashed T+0 / T+Mid Black-Scholes theta-decay curves (`Now | T+Nd | Exp` toggle reusing `DeltaNeutralService.calculateBlackScholesGreeks`), shaded `[Short Strike, Long Strike]` pin-cliff danger zones, breakeven diamonds, and drag/tap crosshair inspection.
   - Embedded inside both `MultiLegSpreadBuilderSheet` (Order Summary card) and `OptionDefensePlaybookWidget` (`_buildPinCliffSimulatorCard`, memoized outside the slider rebuild path and synced with the simulated spot marker).
   - Respects reactive `AccountStore.showBalances` masking (`••••` across canvas callouts, scrub header, and consolidated `Semantics`) and renders without overflow down to `320px` viewports.

## Visual Walkthrough

![Pin-Cliff Radar Banner](images/pin-cliff-simulator/pin-cliff-banner.png)

*Portfolio-wide `Pin-Cliff Radar` banner in `OptionPositionsWidget` highlighting the `<= 3 DTE` `SPY [$595–$590]` vertical spread and projected `+$28,750` Reg-T margin jump.*

![Pin-Cliff Payoff Chart](images/pin-cliff-simulator/pin-cliff-payoff-chart.png)

*Interactive `SpreadPayoffChartWidget` inside `OptionDefensePlaybookWidget` (`SPY` short `$595/$590` put vertical, `1 DTE`) displaying expiration P&L (`+$290` / `-$710`), dashed `T+0 (1d)` Black-Scholes curve, shaded `[Short Strike, Long Strike]` pin-cliff zone, `BE $593.55` breakeven marker, and simulated spot crosshair synced with the slider.*
