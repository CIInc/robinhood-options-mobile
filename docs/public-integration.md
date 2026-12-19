# Public.com Brokerage Integration

RealizeAlpha integrates the **Public.com Trading API** (`https://api.public.com`) through [`PublicService`](../src/robinhood_options_mobile/lib/services/public_service.dart) (`BrokerageSource.public`), enabling multi-asset portfolio tracking, market data, options trading, crypto, and preflight `RiskGuard` validation.

---

## Authentication & Credential Storage

- **Personal Developer Secret Key (Active UI Flow):** Users generate a Secret Key in Public.com (`Settings → Security → API`) and paste it into [`LoginWidget`](../src/robinhood_options_mobile/lib/widgets/login_widget.dart). `PublicService.loginWithSecretKey` exchanges it via `POST /userapiauthservice/personal/access-tokens` for a short-lived JWT and silently refreshes it before expiry.
- **Partner OAuth2 (PKCE `S256`):** `PublicService.loginWithPartnerOAuth` is wired to Public.com's OAuth2 endpoints (`/userapiauthservice/oauth2/authorize` and `/token` with scopes `openid offline_access trading.read trading.write marketdata`), pending a registered Partner OAuth `client_id` or Client ID Metadata Document URL.
- **Zero Plaintext Storage:** All Public.com secrets, JWTs, and refresh tokens are stored exclusively via [`SecureTokenStorage`](../src/robinhood_options_mobile/lib/services/secure_token_storage.dart) (iOS/macOS Keychain `AfterFirstUnlock` / Android Keystore) and stripped from Firestore `BrokerageUser` payloads.

![Public.com Brokerage Login](images/public-integration/public-login.png)

---

## Capabilities & Data Source Mapping

| Capability | Public.com Native API / Source | Notes |
|---|---|---|
| **Accounts & Portfolio** | `GET /userapigateway/trading/account`, `/portfolio/v2` | Syncs cash, buying power, equities, options, and crypto positions. |
| **Real-Time Quotes** | `POST /userapigateway/marketdata/{accountId}/quotes` | Supports `EQUITY`, `OPTION`, `CRYPTO`, and `INDEX` (`SPX`). |
| **Historical Bars** | `GET /userapigateway/historicdata/{type}/{symbol}/{period}` | Used for `EQUITY`, `OPTION`, and `CRYPTO` charts (`YahooService` fallback for equities/crypto). |
| **Dividends & Interest** | `GET /userapigateway/trading/{accountId}/history` | Filters `DIVIDEND` and `INTEREST` ledger transactions for `HistoryWidget`. |
| **Options & Greeks** | `/option-expirations`, `/option-chain`, `/option-greeks` | Supports single-leg, 2–6 leg spreads, `SPX` index options, `getOptionInstrumentByIds`, `refreshOptionMarketData`, and `getStrategyOptionChain` (`SINGLE`, `VERTICAL`, `STRADDLE`) returning `SchwabStrategyChain`. |
| **Order Execution, Preview & Replace** | `preflight/single-leg`, `preflight/multi-leg`, `POST .../order`, `PUT .../orders/{orderId}` | Enforces `RiskCircuitBreakerService` lockouts and `PublicPreflightResult` buying-power/fee checks before submission or replacement; supports `previewSingleLegOptionsOrder`, `previewMultiLegOptionsOrder`, `replaceEquityOrder`, `replaceOptionOrder`, `placeBracketOrder`, and `placeOcoOrder`. |
| **Auto-Trading & Pinning** | `AgenticTradingProvider` (`BrokerageSource.public`) | Supported as both a `PaperQuoteSource.public` feed and a `liveAccountPin` destination. |
| **Market Discovery & Fundamentals** | `YahooService` | Movers (`getMovers`, `getTopMovers`, `getListMostPopular`), fundamentals, and search. |
| **Watchlists** | Cloud Firestore (`users/{uid}/public_watchlists`) | Public.com does not expose a watchlists API; custom watchlists are persisted in Firestore. |

---

## Testing

- Unit tests: [`test/public_service_test.dart`](../src/robinhood_options_mobile/test/public_service_test.dart), [`test/public_options_parity_test.dart`](../src/robinhood_options_mobile/test/public_options_parity_test.dart), and [`test/bracket_and_account_pin_test.dart`](../src/robinhood_options_mobile/test/bracket_and_account_pin_test.dart).
- Login carousel test: [`test/login_widget_carousel_test.dart`](../src/robinhood_options_mobile/test/login_widget_carousel_test.dart).
