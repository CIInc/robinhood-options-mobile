# Portfolio Chart Drag-Range Selection & Window Attribution

Select any time window directly on the portfolio performance chart with a **horizontal drag gesture** and open **Why it moved?** to inspect an on-device attribution breakdown across every hydrated asset class, benchmark comparison (`SPY`), and reconciliation notes.

---

## Screenshots

> Captured on iOS Simulator with `AccountStore.showBalances` masking enabled and cropped to remove app-bar account chrome.

### Top Movers, Benchmark & AI Summary
![Why it moved sheet showing SPY benchmark comparison, AI Summary card, and ranked top gainers with masked balances](images/portfolio-window-attribution/01-why-it-moved-sheet.png)

### Reconciliation & Methodology
![Reconciliation card showing Stocks & ETFs, Options, Futures, Crypto, Dividends Received, Orders in Window, Unexplained / Residual, and Methodology & Provenance](images/portfolio-window-attribution/02-reconciliation.png)

---

## Architecture & Data Flow

```mermaid
flowchart LR
    A["PortfolioChartWidget\n(Listener + domainAxis resolver)"] --> B["PortfolioHistoricalsSelectionStore\n(rangeStart / rangeEnd)"]
    A --> C["PortfolioWindowAttributionSheet\n(Why it moved?)"]
    C --> D["PortfolioWindowAttributionService\n(on-device pure calculation)"]
    D --> E["Stocks & ETFs (Bounds.trading / prev close)"]
    D --> F["Options (100x contract multiplier)"]
    D --> G["Futures (contract multiplier, 24/7)"]
    D --> H["Crypto (24/7 bounds)"]
    D --> I["Dividends, Interest & Filled Orders"]
    D --> J["SPY Benchmark & Excess Return"]
```

### Key Files
| Component | Path |
|---|---|
| Attribution models | `src/robinhood_options_mobile/lib/model/portfolio_window_attribution.dart` |
| Pure attribution engine & fetcher | `src/robinhood_options_mobile/lib/services/portfolio_window_attribution_service.dart` |
| Range selection state store | `src/robinhood_options_mobile/lib/model/portfolio_historicals_selection_store.dart` |
| Chart domain resolver & highlight band | `src/robinhood_options_mobile/lib/widgets/chart_time_series_widget.dart` |
| Drag-range selector & chart controls | `src/robinhood_options_mobile/lib/widgets/home/portfolio_chart_widget.dart` |
| Full-screen chart passthrough | `src/robinhood_options_mobile/lib/widgets/home/full_screen_portfolio_chart_widget.dart` |
| Attribution bottom sheet UI | `src/robinhood_options_mobile/lib/widgets/portfolio/analytics/portfolio_window_attribution_sheet.dart` |
| Unit & widget tests | `src/robinhood_options_mobile/test/portfolio_window_attribution_test.dart` |

---

## How It Works

### 1. Zero-Latency Drag-Range Selection
- Toggle **Select range** beneath the chart (inline or full-screen).
- Drag horizontally anywhere on the chart. A `Listener` (`onPointerDown` / `onPointerMove` / `onPointerUp`) starts selection immediately with zero touch-slop delay, while an inner empty horizontal drag recognizer claims the gesture arena so parent scroll views do not hijack the drag.
- `_DomainResolverChartBehavior` exposes `TimeSeriesChart`'s actual `domainAxis.getDomain(...)` clamped to `drawAreaBounds`, ensuring the selection band aligns exactly under the touch point instead of being offset by the Y-axis gutter.
- Chart animations are disabled during range mode so the shaded band and header delta update smoothly.

### 2. Multi-Asset On-Device Attribution
Everything runs on-device over hydrated stores without leaking multi-broker positions to shared Firestore:
- **Stocks & ETFs:** Reconstructs starting share counts from filled `InstrumentOrderStore` orders inside `[start, end]` (`startQty = currentQty - netSignedOrderQty`) and computes `startQty * (endPrice - startPrice) + sum(signedQ * (endPrice - fillPrice) - fees)` — handling both mid-window trades and positions closed completely during the window.
- **Options:** Uses `tradeValueMultiplier ?? 100.0` and signed direction (`credit` = short, `debit` = long).
- **Futures:** Fetches 24/7 bars via `getFuturesHistoricals` (with fallback to active chart bounds) and applies each contract's `multiplier` and signed `quantity`.
- **Crypto / Forex:** Fetches 24/7 bars via `getForexHistoricals` (`Bounds.t24_7`) and computes `(endPrice - startPrice) * quantity`.
- **Cash Flows:** Reconciles non-voided dividends (`DividendStore`) and interest payments (`InterestStore`) falling inside `[start, end]`.
- **Timezone & Previous-Close Alignment:** Converts naive Eastern wall-clock timestamps from `useNewHp` performance charts into true UTC via `PortfolioWindowAttributionService.easternWallClockToUtc(...)` (DST-aware for EST/EDT) and anchors `previousClosePrice` at `previousCloseTime` so `1D` windows starting before market open capture the overnight gap.

### 3. Privacy, Accessibility & Residual Provenance
- **Balance Masking:** Respects `AccountStore.showBalances` across chart values, header delta, contributor rows, and reconciliation rows (`••••••` when masked).
- **AI Summary:** Optional on-demand explanation via `GenerativeService.generateContentFromServer` with `appendPortfolioToPrompt: false` — sends percentage moves and benchmark context only, never raw dollar balances or account numbers.
- **Tap-Through Navigation:** Tapping equity or option rows opens `InstrumentWidget` or `OptionInstrumentWidget` using the passed `IBrokerageService` and navigation dependencies.
- **Methodology & Provenance:** Explains why `Unexplained / Residual` may remain non-zero (5-minute historical bar closes lagging live mark/midpoint snapshots, balances inside the broker performance chart outside hydrated stores such as event contracts or futures cash/margin balances, closed intra-window positions, bid/ask spreads, fees, and margin/borrow interest).
- **Responsive & Accessible:** Consolidated `Semantics` labels and `320px`–`360px` overflow-safe layouts.

---

## Testing
```bash
cd src/robinhood_options_mobile
flutter test test/portfolio_chart_privacy_test.dart test/chart_date_span_display_test.dart test/portfolio_window_attribution_test.dart
```
