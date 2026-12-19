# Robinhood Legend DXLink Real-Time Streaming

`RobinhoodStreamerService` (`src/robinhood_options_mobile/lib/services/robinhood_streamer_service.dart`) streams foreground real-time market data over Robinhood's Legend DXLink WebSocket gateway for equities, options, futures, 24/7 crypto, and candles.

> **Important:** WebSocket streaming runs **only while the app is in the foreground**. Background auto-trading continues to use scheduled REST checks (`BGTaskScheduler` / `Workmanager` and Cloud Functions crons).

---

## Protocol & Authentication Handshake

1. **Fetch DXLink session token**
   - `GET https://api.robinhood.com/marketdata/token/v1/?session_id=<uuid>&session_type=blackwidow`
   - Authenticated with the Robinhood OAuth bearer token (stored exclusively in `SecureTokenStorage`).
   - Returns a double-nested payload: `{ status: "SUCCESS", data: { status: "SUCCESS", data: { token, wss_url, expiration, ttl_ms, dxfeed_id } } }`.
2. **Open WebSocket upgrade**
   - Connect to `wss_url` (e.g. `wss://api.robinhood.com/marketdata/streaming/legend/v2/`).
   - Required headers:
     - `Origin: https://robinhood.com`
     - `Authorization: Bearer <robinhood_oauth_access_token>` (passing the DXLink token in the upgrade header returns **HTTP 401**).
3. **DXLink framing**
   - Send `SETUP` (`channel: 0`, `version: "0.1-DXF-JS/0.5.1"`) → receive `SETUP`.
   - Send `AUTH` (`channel: 0`, `token: <dxlink_token>`) → receive `AUTH_STATE: AUTHORIZED`.
   - Send `CHANNEL_REQUEST` (`service: "FEED"`, `channel: 1`) → receive `CHANNEL_OPENED`.
   - Send `FEED_SETUP` (`COMPACT` format) and `FEED_SUBSCRIPTION` (`add`/`remove`).

---

## Supported Asset Classes & Symbol Formats

| Asset Class | DXLink Symbol Format | Notes |
|---|---|---|
| Equities | `AAPL`, `NVDA` | `Quote` and `Trade` events |
| Options | `.AAPL261218C250` | `Quote`, `Trade`, and `Greeks` events |
| Futures | `/MBTZ26` (stream emits `/MBTZ26:XCME`) | `HomeWidget` strips `:EXCHANGE` via `_normalizeFuturesBaseSymbol` to match `FuturesPositionStore` contracts |
| Crypto (24/7) | `BTC/USD:CXBITS`, `ETH/USD:CXBITS` | Robinhood Legend DXLink **requires** the `:CXBITS` namespace suffix; plain `BTC/USD` emits no ticks |
| Candles | `AAPL{=5m}` | `Candle` events |

All public streams provide 250ms per-symbol throttled variants (`throttledEquityQuotes`, `throttledOptionQuotes`, `throttledFuturesQuotes`, `throttledCryptoQuotes`) using `StreamThrottleTransformer`.

---

## Hybrid Accuracy & Home Screen Integration

Robinhood does not expose a public WebSocket/SSE stream for server-computed `portfolios/historicals` or account equity. `HomeWidget` uses a hybrid strategy:

- **REST-anchored baseline (`_rhBaselineEquity`):** Each REST reconciliation poll updates the authoritative total equity (cash, fills, dividends, options marks) and resets per-symbol baselines (`_resetRobinhoodLiveBaseline()`).
- **Drift-free `Trade`-only deltas:** Between REST polls, incoming `Trade` prints compute `baseEquity + sum((latest - base) * qty * multiplier)` for equities, futures, and 24/7 crypto (`5%` outlier guard ignores stale/bad prints; bid/ask `Quote` midpoints are never mixed into portfolio valuation).
- **Immutable chart updates:** `PortfolioHistoricalsStore.setLiveEquityValue(double equity)` emits a new `PortfolioHistoricals` instance and copied bar list so `Selector` in `PortfolioChartWidget` rebuilds immediately, ignoring sub-penny (`< $0.005`) noise.
- **Position store propagation:**
  - Equities update `QuoteStore` and matching `InstrumentPositionStore` items when `lastTradePrice` changes.
  - Futures update `FuturesPositionStore` (`lastTradePrice`, `openPnlCalc`, `notionalValue`, `dayPnlCalc`) only when `lastTradePrice` changes.
  - Crypto updates `ForexHoldingStore` (`ForexQuote`) only when `markPrice` changes by at least `$0.01`.
- **Compact status indicator:** Rendered as an `8px` glowing dot inside the `PortfolioChartWidget` header (`green` = Live, `amber` = Connecting, `grey` = Off/Paused/REST). Tapping or hovering shows tick count, trade count, last tick symbol, and live `Δ ±$X.XX`.

---

## Controls, Adaptive Polling & Performance

- **Master setting (`brokerageUser.refreshEnabled`):** Toggling **Refresh Market Data** (*"Stream live prices & sync balances"*) in `UserWidget` or `MoreMenuWidget` starts or stops both the DXLink WebSocket and the REST reconciliation timer.
- **Adaptive REST interval:**
  - DXLink `connected`: **`60s`** reconciliation (with `0–5s` jitter) — 4× fewer REST requests.
  - Disconnected / reconnecting / error / non-Robinhood brokers: **`15s`** fallback (with `0–15s` jitter).
- **Zero full-page tick rebuilds:** Tick listeners update a scoped `ValueNotifier<int> _rhBadgeRevision` consumed only by `_buildRobinhoodStreamBadge` (`ValueListenableBuilder`), eliminating full `HomePage` `CustomScrollView` rebuilds while scrolling.
- **Lifecycle management:** `NavigationStatefulWidget` calls `RobinhoodStreamerService.pauseAll()` / `resumeAll()` across app background/resume transitions to conserve battery and bandwidth.

---

## Tests

- `src/robinhood_options_mobile/test/robinhood_streamer_service_test.dart`: Covers double-nested token parsing, `SETUP` → `AUTH` → `FEED` handshake token separation, `COMPACT` & `FULL` parsing for equity/option/futures/crypto/candle events, `pauseAll`/`resumeAll`, and `PortfolioHistoricalsStore.setLiveEquityValue` idempotency and immutability.
