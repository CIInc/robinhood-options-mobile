# Bug Finder Coverage Ledger

Compact index of validated specs, workflows, modes, entry points, and remaining gaps so future `/bug-finder` runs rotate cleanly without guessing or re-testing the same flows.

## Safety & Navigation Gotchas
- **Automated Trading entry point:** Tap `AutoTradeStatusBadgeWidget` (top-right countdown/avatar pill) to open **Automated Trading** in Paper mode — do **not** assume it is gated from the `PREVIEW` banner on `Signals`.
- **PII warning:** **Admin → Users** (`user_widget.dart` → `UsersWidget(isAdminView: true)`) displays live Firestore user emails/phone numbers for admins. Never upload or attach screenshots from **Admin → Users**. (`Investors → Traders` was fixed in PR `#488` to show only public profiles, and mock profiles in Demo Mode.)
- **Driver navigation:** Use `finderType: "ByType", type: "BackButton"` instead of `PageBack`, and call `set_frame_sync(enabled: "false")` before tapping/scrolling animated screens.
- **Asset hosting:** Push annotated screenshots to orphan branch `origin/bug-finder-assets` (never `main` or feature branches).

## Coverage Table

| Spec / Area | Last Tested | Mode | Flows Verified | PRs | Untested / Next Gaps |
| --- | --- | --- | --- | --- | --- |
| `docs/agentic-trading.md` | 2027-01-02 | `paper` | Full-depth sweep + `AutomatedTradeProposalDetailWidget` & `PositionSizingSimulatorWidget` currency commas + provider/service `(s)` pluralization cleanup | `#466`–`#493`, `#601`, `#705`, `#706`, *(this PR)* | `Pending` approvals with active proposals (approve/reject), live backtest execution results view |
| `docs/insider-activity.md` (Whale Watch) | 2026-12-20 | `demo` | Smart Money Divergence scatter plot labels, neutral `0.00` bar color/sign | `#457`, `#464` | Top Institutional Holdings 13F fixture (`currently unavailable` in Demo), `My Holdings` filter, `Sort: Conv/Div` |
| `docs/gamma-exposure-analysis.md` | 2026-12-27 | `demo` | GEX Leaders loaded rows & `C/P` ratio truncation, `_formatGEX` reuse to avoid `$-500000` / missing commas | `#462`, `#702` | `0DTE GEX & Pin`, `0DTE Squeeze` tabs, symbol search & Demo vs live spot mismatch |
| `docs/carry-trade-optimizer.md` | 2026-12-20 | `demo` | `Macro Climate` banner formatting, pair metric spacing | `#460` | `Basket Builder` & `Unwind Risk` tabs, `Trade` action |
| `docs/congress-trading-tracker.md` | 2026-12-20 | `demo` | 2×2 KPI summary grid | `#455` | Filters, detail drill-in |
| `docs/options-flow.md` | 2026-12-27 | `demo` | AppBar title truncation, `FlowTypeLabel` formatting (`DARK POOL` instead of `DARKPOOL`) | `#453`, `#603` | Flow item drill-in, filters |
| `docs/agentic-risk-copilot.md` | 2026-12-26 | `paper` | Live Risk Copilot screen & `AgenticRiskCopilotCard`: hero KPI labels (`Overnight Gap`, `Earnings`, `Net Delta` with `FittedBox`), `Net Delta` comma formatting, duplicate `Recommended:` prefix fix, left-aligned action link | `#662`, `#663`, `#664`, `#665` | Risk vs Portfolio Health score discrepancy copy (`100/100` vs `0/100`), drill-in tabs |
| `docs/backtesting.md` | 2026-12-30 | `paper` | `Start` / `Final` capital comma formatting, `BacktestResultPage` share/export & fee/slippage currency formatting | `#666`, *(this PR)* | Live backtest execution results view, optimization tab |
| `docs/copy-trading.md` | 2026-12-28 | `paper` | `maxAllocationPerTrade` currency commas, order quantity singular/plural (`Contract`/`Share`), `CopyTradeButtonWidget` currency commas & `share`/`contract` pluralization | `#667`, *(this PR)* | Full live copy-trade execution flow |
| `docs/combo-orders.md` | 2026-12-31 | `paper` | History `Combos` tab empty state, `MultiLegMatrixOrderEntryWidget` `Contract`/`Contracts` pluralization, `SchwabStrategyChainWidget` currency commas | `#607`, *(this PR)* | Populated combo order fill & roll workflows |
| `docs/custom-alerts.md` | 2026-12-28 | `paper` | Audited `CustomAlertsWidget` and `TradeSignalNotificationsPage` currency formatting (`notification.price` commas) | *(this PR)* | Full live custom alert creation/trigger sweep |
| `docs/event-study.md` | 2026-12-20 | `demo` | Initial form screen visual check | — | Run study results view, duplicate calendar icon polish |
| `docs/alpha-factor-discovery.md` | 2026-12-20 | `demo` | Initial workbench screen visual check | — | Run analysis results view |
| Portfolio Home / Charts / Investors | 2027-01-01 | `paper` / `demo` | Dark-mode `SeriesLegend` contrast (`AccessibleLegendEntryLayout`), light-mode hero return pill contrast, `Today's Movers` negative-zero fix, `CorrelationMatrixWidget` dark-mode contrast, `Investors` FAB bottom clearance, `DeltaNeutralBuilderWidget` currency formatting, `FuturesTradingPerformanceWidget` PnL formatting, `MarginFinancingWidget` / `TwoFactorAuthWidget` / collinearity pluralization, Futures & Look-Through `(s)` pluralization | `#593`, `#595`, `#597`, `#599`, `#605`, `#609`, `#611`, `#701`, `#703`, `#704`, *(this PR)* | Light-mode AI sparkle FAB overlapping floating bottom nav bar |

*(Updated automatically in the default `pr_strategy=batched` PR; when overriding to `pr_strategy=per_bug`, update once at the end of the session instead of inside concurrent PRs.)*
