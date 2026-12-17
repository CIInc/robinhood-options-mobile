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

- **UI Surface (`SmartMoneyDivergenceHeatmapWidget`):** Renders a 2x2 quadrant summary grid, quadrant filter chips (`All`, `Accumulation`, `Distribution`, `Crowded Long`, `Crowded Short`), symbol divergence cards with dual institutional/retail flow bars, `T+0`/`T+2`/`T+30`/`T+45` provenance chips, and a tap-to-inspect signal breakdown modal sheet. Embedded in both [`WhaleWatchDashboardWidget`](../src/robinhood_options_mobile/lib/widgets/whale_watch_dashboard_widget.dart) and [`MacroAssessmentDashboardWidget`](../src/robinhood_options_mobile/lib/widgets/macro_assessment_dashboard_widget.dart).
- **Factor Alignment (`FactorAlignmentService`):** `FactorAlignmentInput` accepts an optional `SmartMoneyConvergenceResult? smartMoneyConvergence` to blend institutional/retail convergence into the Flow & GEX pillar.
- **Portfolio Alerts (`PortfolioAlertService`):** `buildAlerts` accepts optional `List<SmartMoneyConvergenceResult>? smartMoneyDivergences` and emits `PortfolioAlertTarget.insights` alerts (`smart-money-exit-*` and `smart-money-accum-*`) for held positions experiencing high-convergence institutional divergence.

## Verification

Unit and widget tests in [`test/smart_money_convergence_test.dart`](../src/robinhood_options_mobile/test/smart_money_convergence_test.dart) verify:
- Multi-signal convergence scoring when `>= 2` datasets align within 30 days.
- Non-convergence (`0`) when only 1 institutional dataset is present.
- `FactorAlignmentService` and `PortfolioAlertService` integration.
- `SmartMoneyDivergenceHeatmapWidget` rendering, quadrant filtering, provenance badges, modal sheet inspection, and `320px` narrow-viewport overflow safety.
