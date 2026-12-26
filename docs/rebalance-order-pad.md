# Multi-Account Batch Rebalancing Order Pad

The **Multi-Account Batch Rebalancing Order Pad** converts target weight deltas into a validated, dry-run list of staged Buy/Sell limit orders inside **Portfolio Rebalance** (`RebalancingWidget` → **Stage Orders**).

## Key Capabilities

- **On-device deterministic planner** (`RebalanceOrderPlannerService`):
  - **Sell-first sequencing** to raise cash before funding Buy instructions.
  - **Cash reserve buffer** (`cashReservePercent`, default `5%`) and **estimated fee deduction** guaranteed so staged Buys never violate the cash reserve.
  - **Minimum trade & share filters** (`minTradeDollars`, default `$25`; `minShares`, default `1`) with explicit skip reasons.
  - **On-device HIFO tax-lot selection:** Sorts taxable Sell lots by highest cost basis first (`HIFO (N lots)`) without uploading multi-broker tax lots to shared Firestore collections.
  - **Unique order IDs:** Disambiguates duplicate `(accountId, symbol)` rows safely.
- **Interactive dry-run execution sheet** (`RebalanceExecutionSheet`):
  - Per-order **include/exclude checkboxes** updating the confirmation CTA count live (`Review & Execute N Orders`).
  - Inline constraint chips for **Min trade ($)** and **Cash reserve (%)**.
  - **Safety gates:** Never submits orders without explicit user confirmation; blocks execution in aggregate view (`disableNavigation: true`), when unauthenticated, or during `RiskCircuitBreakerService` lockouts; masks account numbers to last 4 digits (`••••1234`).
  - **Safe sequential executor (`executeSequential`):** Staggers broker submissions by `350ms` and immediately aborts remaining orders on the first rejection or exception.
- **Privacy & Accessibility**:
  - Fail-closed `AccountStore.showBalances` masking (`$••••` for all notional values and limit prices).
  - Accessible light/dark contrast and `Wrap`-based row titles safe down to `320px` viewports.

## Screenshots (Demo Mode)

### Rebalance Screen (Capital View)
![Rebalance screen showing stacked Asset Class/Sector and Capital/Risk MCR controls](images/rebalance-order-pad/rebalance-screen-dark.png)

*Stacked full-width segmented controls and shortened `Rebalance` AppBar title with the `Stage Orders` action button.*

### Risk MCR View (Portfolio Risk Profile)
![Risk MCR view showing Portfolio Risk Profile with zero overflow](images/rebalance-order-pad/risk-mcr-dark.png)

*Responsive `Wrap` header with accessible dark-mode `Concentrated Risk` badge and untruncated `Volatility`, `Risk HHI`, and `Top Driver` metrics.*

### Rebalancing Recommendations
![Rebalancing Recommendations with full-width tax-hint callouts](images/rebalance-order-pad/recommendations-dark.png)

*Full-width tax-aware hint banners below each recommendation row with bright dark-mode green/red contrast.*

## Implementation & Tests

- Service: `src/robinhood_options_mobile/lib/services/rebalance_order_planner_service.dart`
- Sheet: `src/robinhood_options_mobile/lib/widgets/portfolio/rebalance_execution_sheet.dart`
- Entry point: `src/robinhood_options_mobile/lib/widgets/rebalancing_widget.dart` (`Stage Orders` AppBar action)
- Tests: `src/robinhood_options_mobile/test/rebalance_order_planner_test.dart`
