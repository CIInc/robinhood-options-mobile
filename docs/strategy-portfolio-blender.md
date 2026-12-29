# Multi-Strategy Backtest Portfolio Combiner & Correlation Blender

The **Strategy Portfolio Blender** (`StrategyPortfolioBlenderService` + `StrategyPortfolioBlenderCard`) combines 2 or more saved backtest equity curves strictly over their overlapping UTC date intersection to evaluate blended performance, risk-adjusted ratios, and pairwise return correlations on-device.

**Tracking issue:** [#687](https://github.com/CIInc/robinhood-options-mobile/issues/687)

---

## Key Capabilities

- **Strict UTC Date-Intersection Alignment:** Aligns saved `BacktestResult` equity curves (supporting `DateTime`, Firestore `Timestamp`, Unix seconds/ms, and ISO strings) over their exact common trading-day intersection.
- **Weight Normalization & Daily Rebalancing:** Normalizes non-negative finite weights to sum to `100%` (falling back to equal weights when all raw weights are `<= 0` or non-finite) and builds a base-100 indexed blended equity curve.
- **Risk-Adjusted Metrics & Zero-Variance Safety:** Computes Total Return, Annualized Volatility, Max Drawdown, Sharpe Ratio, and Sortino Ratio (`0%` risk-free rate, annualized `×√252`), guarded against `NaN`/`Infinity` on flat curves.
- **Pairwise Return Correlation Matrix:** Displays a color-coded symmetric Pearson correlation table across daily returns to expose redundant strategies.
- **Explicit Sample-Size & Correlation Caveats:** Warns clearly when overlapping history is under 30 days or when off-diagonal return correlation reaches `r ≥ 0.75`.
- **Interactive Demo Fallback:** Inside **Backtesting → History → Blend Runs**, automatically uses all saved runs from `BacktestingProvider.backtestHistory` when 2+ runs exist (`Saved` badge with `Demo` toggle), or 3 deterministic 90-day curves (`Momentum Breakout`, `Mean Reversion`, `Options Income`) when fewer than 2 saved runs exist (`Demo` badge).

---

## Visual Preview (Demo Mode)

![Strategy Portfolio Blender Card](images/strategy-portfolio-blender/strategy-blender.png)

*Interactive `StrategyPortfolioBlenderCard` rendered in Demo Mode inside **Backtesting → History → Blend Runs**, showing strategy filter chips, `Equal Weight` reset, allocation sliders, inline curve legend, right-edge Y-axis labels, diversification delta badges, and pairwise correlation matrix.*

![Backtesting History Tab with Blend Runs Chip](images/strategy-portfolio-blender/history-blend-runs.png)

*The **`Blend Runs`** action chip placed directly inside **Backtesting → History** alongside status filters.*

![Strategy Portfolio Blender with Saved SPY Runs](images/strategy-portfolio-blender/strategy-blender-saved.png)

*Live Demo Mode capture blending three saved `SPY` runs (`Options Income Harvester`, `Momentum Breakout`, and `SPY · Dec '25–Dec '26`) at 33% equal weight, filtering out empty legacy runs and rendering clean short legend labels (`SPY Dec.`).*

---

## Implementation & Tests

- **Service:** `src/robinhood_options_mobile/lib/services/strategy_portfolio_blender_service.dart`
- **Widget:** `src/robinhood_options_mobile/lib/widgets/shared/strategy_portfolio_blender_card.dart`
- **Integration:** `src/robinhood_options_mobile/lib/widgets/backtesting_widget.dart`
- **Tests:** `src/robinhood_options_mobile/test/strategy_portfolio_blender_test.dart`
