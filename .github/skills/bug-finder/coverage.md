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
| `docs/agentic-trading.md` | 2026-12-20 | `paper` | Trading Approvals (`History` → read-only `Proposal Detail` with real fill & lifecycle audit), currency commas, `Simplified` ↔ `Quant Pro` toggle, Strategy Archetypes (`h=209`, full regime chip), Capital Budget preset wrap, Risk Comfort pill wrap, Auto-Trade Performance (`Stats`) | `#466`, `#468`, `#470`, `#472`, `#474`, `#476`, `#479`, `#481`, `#483`, `#486` | `Run Pre-Flight Health Check`, `Activity Log` expand, settings `hot_restart` persistence, `Auto-Trade Performance → History` tab, `Quant Pro` sliders/controls live walk, `Pending` approvals approve/reject flow |
| `docs/insider-activity.md` (Whale Watch) | 2026-12-20 | `demo` | Smart Money Divergence scatter plot labels, neutral `0.00` bar color/sign | `#457`, `#464` | Top Institutional Holdings 13F fixture (`currently unavailable` in Demo), `My Holdings` filter, `Sort: Conv/Div` |
| `docs/gamma-exposure-analysis.md` | 2026-12-20 | `demo` | GEX Leaders loaded rows & `C/P` ratio truncation | `#462` | `0DTE GEX & Pin`, `0DTE Squeeze` tabs, symbol search & Demo vs live spot mismatch (`$584.57` vs `$683.17`) |
| `docs/carry-trade-optimizer.md` | 2026-12-20 | `demo` | `Macro Climate` banner formatting, pair metric spacing | `#460` | `Basket Builder` & `Unwind Risk` tabs, `Trade` action |
| `docs/congress-trading-tracker.md` | 2026-12-20 | `demo` | 2×2 KPI summary grid | `#455` | Filters, detail drill-in |
| `docs/options-flow.md` | 2026-12-20 | `demo` | AppBar title truncation | `#453` | Flow item drill-in, filters |
| `docs/agentic-risk-copilot.md` | — | — | Not yet tested live | — | Full workflow sweep |
| `docs/backtesting.md` | — | — | Not yet tested live | — | Full workflow sweep |
| `docs/combo-orders.md` | — | — | Not yet tested live | — | Full workflow sweep |
| `docs/copy-trading.md` | — | — | Not yet tested live | — | Full workflow sweep |
| `docs/custom-alerts.md` | — | — | Not yet tested live | — | Full workflow sweep |
| `docs/event-study.md` | 2026-12-20 | `demo` | Initial form screen visual check | — | Run study results view, duplicate calendar icon polish |
| `docs/alpha-factor-discovery.md` | 2026-12-20 | `demo` | Initial workbench screen visual check | — | Run analysis results view |

*(To avoid merge conflicts across concurrent `per_bug` PRs, update this file only in batched PRs or once per session.)*
