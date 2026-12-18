# Smart Money vs. Retail Positioning Divergence Heatmap

The **Smart Money Divergence** feature (**Issue #336**) cross-references institutional positioning datasets against retail flow to surface high-conviction divergences and multi-signal convergences across equities.

![Smart Money Divergence Heatmap](images/smart-money-divergence/smart-money-divergence-heatmap.png)

## Architecture & Signal Normalization

[`SmartMoneyConvergenceService`](../src/robinhood_options_mobile/lib/services/smart_money_convergence_service.dart) normalizes four institutional datasets alongside retail net flow onto a `[-1.0, +1.0]` directional scale within a rolling 30-day window:

| Source | Typical Reporting Lag | Provenance Badge |
| :--- | :--- | :--- |
| Options Sweep / Unusual Flow | Real-time / Same-day | `T+0` |
| SEC Form 4 Insider Filings | 2 business days | `T+2` |
| STOCK Act Congress Trades | Up to 30–45 days | `T+30` |
| SEC 13F Institutional Holdings | Quarterly (45-day lag) | `T+45` |

### Multi-Signal Convergence & Quadrants

- **Convergence Gate:** A deterministic `0–100` convergence score is triggered only when **at least 2 independent institutional datasets** align directionally within the 30-day lookback window (single-source signals score `0` convergence).
- **Positioning Quadrants (`PositioningQuadrant`):**
  - **Accumulation Divergence:** Institutional Net `> 0`, Retail Net `< 0` (smart money accumulating while retail sells).
  - **Crowded Long:** Both Institutional and Retail Net `> 0`.
  - **Distribution Divergence:** Institutional Net `< 0`, Retail Net `> 0` (smart money distributing into retail buying).
  - **Crowded Short:** Both Institutional and Retail Net `< 0`.

## App & Engine Integration

- **UI Surface (`SmartMoneyDivergenceHeatmapWidget`):**
  - **2D Quadrant Scatter Plot:** Interactive plot mapping Retail Flow ($x$) vs. Smart Money ($y$) with convergence-scaled dots and tap-to-inspect hit-testing.
  - **Summary Grid, Filters & Cards:** 2×2 quadrant summary grid, `My Holdings` filter (tracking both stock & option positions), `Sort: Conv` / `Sort: Div` toggle, quadrant filter chips, dual institutional/retail flow bars, `T+0`/`T+2`/`T+30`/`T+45` provenance chips, `HELD` badge, `Show all` collapse toggle for large feeds, and a tap-to-inspect signal breakdown modal sheet with `View <SYMBOL>` navigation.
  - **Live Dashboards:** Embedded in both [`WhaleWatchDashboardWidget`](../src/robinhood_options_mobile/lib/widgets/whale_watch_dashboard_widget.dart) and [`MacroAssessmentDashboardWidget`](../src/robinhood_options_mobile/lib/widgets/macro_assessment_dashboard_widget.dart), aggregating live `WhaleWatchAggregate` (`T+2` Form 4 & `T+45` 13F), `OptionsFlowStore` (`T+0` sweeps), and `CongressTradingService` (`T+30` STOCK Act) feeds via `SmartMoneyConvergenceService.fromWhaleWatchAggregate`.
- **Factor Alignment (`FactorAlignmentService`):** `FactorAlignmentInput` accepts an optional `SmartMoneyConvergenceResult? smartMoneyConvergence` (wired via [`UnifiedConvictionWidget`](../src/robinhood_options_mobile/lib/widgets/unified_conviction_widget.dart)) to blend institutional/retail convergence into the Flow & GEX pillar.
- **Portfolio Alerts (`PortfolioAlertService`):** `buildAlerts` accepts optional `List<SmartMoneyConvergenceResult>? smartMoneyDivergences` (wired via [`HomeWidget`](../src/robinhood_options_mobile/lib/widgets/home_widget.dart)) and emits `PortfolioAlertTarget.insights` alerts (`smart-money-exit-*` and `smart-money-accum-*`) for held positions experiencing high-convergence institutional divergence.

## Verification

Unit and widget tests in [`test/smart_money_convergence_test.dart`](../src/robinhood_options_mobile/test/smart_money_convergence_test.dart) verify:
- Multi-signal convergence scoring when `>= 2` datasets align within 30 days.
- Non-convergence (`0`) when only 1 institutional dataset is present.
- `FactorAlignmentService` and `PortfolioAlertService` integration.
- `SmartMoneyDivergenceHeatmapWidget` rendering, quadrant filtering, provenance badges, modal sheet inspection, and `320px` narrow-viewport overflow safety.
