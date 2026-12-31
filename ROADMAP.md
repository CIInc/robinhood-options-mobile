# Roadmap

This document outlines the planned features, enhancements, and delivery milestones for RealizeAlpha.

## Table of Contents

- [Summary](#summary)
- [Release Cadence & Milestone Overview](#release-cadence--milestone-overview)
- [Planned Enhancements 🚀](#planned-enhancements-)
  - [v0.76.0: Portfolio Intelligence & Core Trading UX (Target: Q1 2027)](#v0760-portfolio-intelligence--core-trading-ux-target-q1-2027)
  - [v0.77.0: Broker Integrations — Wave 1 (Target: Q2 2027)](#v0770-broker-integrations--wave-1-target-q2-2027)
  - [v0.78.0: Broker Integrations — Wave 2 & Plaid (Target: Q3 2027)](#v0780-broker-integrations--wave-2--plaid-target-q3-2027)
  - [v0.79.0: Security & Quant Developer Platform (Target: Q3/Q4 2027)](#v0790-security--quant-developer-platform-target-q3q4-2027)
  - [v0.80.0: Multi-Platform Workspace, Docs & Education (Target: Q4 2027)](#v0800-multi-platform-workspace-docs--education-target-q4-2027)
  - [v1.0.0+ Exploratory Horizon: Advisory, Deferred Brokerages & Frontier Research](#v100-exploratory-horizon-advisory-deferred-brokerages--frontier-research)
  - [Active Risk Register & Safeguards](#active-risk-register--safeguards)
- [Completed Features ✅](#completed-features-)
  - [Portfolio Intelligence, Greeks & Tax Optimization](#portfolio-intelligence-greeks--tax-optimization)
  - [Trading Execution & Order Routing](#trading-execution--order-routing)
  - [Trade Signals & Agentic Trading](#trade-signals--agentic-trading)
  - [Derivatives, Quantitative Research & Backtesting](#derivatives-quantitative-research--backtesting)
  - [Copy Trading & Risk Guardian](#copy-trading--risk-guardian)
  - [Investor Groups & Social Platform](#investor-groups--social-platform)
  - [Market Intelligence, SEC EDGAR & Filings](#market-intelligence-sec-edgar--filings)
  - [Brokerage & Multi-Account Infrastructure](#brokerage--multi-account-infrastructure)
  - [Notifications & Multi-Channel Alerts](#notifications--multi-channel-alerts)
  - [Cash Management, Banking & Retirement](#cash-management-banking--retirement)
  - [Performance, Battery & Security Architecture](#performance-battery--security-architecture)
- [Feedback & Contribution](#feedback--contribution)

---

## Summary

**RealizeAlpha** is a professional-grade mobile trading and analytics platform designed for multi-account investing, quantitative derivatives risk modeling, and safety-first automated execution. This roadmap outlines current development priorities, upcoming release milestones, and completed platform capabilities.

**Last reviewed:** December 30, 2026 · **Current app version:** 0.76.10+285

### Quick Stats
- **Completed checklist items:** 130+ checked boxes (500+ sub-features)
- **Planned checklist items:** 22 actionable tasks across focused minor releases (`v0.76.0`: 0 remaining, `v0.77.0`: 4, `v0.78.0`: 5, `v0.79.0`: 3, `v0.80.0`: 4, `v1.0.0+` Exploratory: 6)
- **GitHub issues:** 27 open (all unblocked)
- **Planning focus:** Uphold reliability, client-side credential security, and test coverage over speculative breadth; prioritize execution safety, risk circuit breakers, and institutional derivatives analytics.

### Key Highlights
- ✅ **v0.73.x:** **Cointegrated Sector Pairs & Market-Neutral StatArb:** Engle-Granger OLS hedge ratio, ADF stationarity test, AR(1) half-life, dual-leg rollback, and `PairsCointegrationMonitorWidget` ([docs](docs/pairs-trading.md), [#342](https://github.com/CIInc/robinhood-options-mobile/issues/342)).
- ✅ **v0.72.x–v0.73.x:** **Futures Term Structure, Roll Assistant & SPAN Margin/VaR Analytics:** Contango/backwardation roll yield, First Notice countdowns, liquidation price, leverage, 1-day 95% VaR/CVaR, and Home Action Center alerts ([docs](docs/futures.md), [docs](docs/futures-term-structure.md), [#67](https://github.com/CIInc/robinhood-options-mobile/issues/67), [#103](https://github.com/CIInc/robinhood-options-mobile/issues/103)).
- ✅ **v0.72.x:** **Delta Hedging, Gamma Scalping, Macro Shock Replay & Batch Rebalancing:** Tail-Risk Armor (`#341`), Gamma Scalp Ledger (`#349`), 5-regime Macro Shock Replay (`#379`), Smart Order Routing (`#108`), and multi-account sell-first Rebalance Order Pad (`#302`).
- ✅ **v0.71.x:** **iOS 26 Liquid Glass UI, Live Activities & Home Widgets:** Adaptive `NavigationBar`/`NavigationRail`, AppHaptics, iOS Quick Actions (`#117`), privacy-masked widgets & Live Activities (`#365`), and Liquid Glass chrome (`#580`).
- ✅ **v0.70.0:** **Robinhood Legend DXLink Streaming & Window Attribution:** Real-time `Quote`/`Trade`/`Greeks`/`Candle` streaming (`#387`) and interactive drag-range attribution (`#384`, [docs](docs/robinhood-streaming.md)).

---

## Release Cadence & Milestone Overview

RealizeAlpha follows semantic versioning with focused minor releases and automated continuous testing. For complete version-by-version release notes and commit history, see [CHANGELOG.md](CHANGELOG.md).

| Version | Status | Primary Focus & Milestones | Reference |
| :--- | :--- | :--- | :--- |
| **v0.58.x–v0.69.0** | Shipped ✅ | **Archived earlier releases** (Feature Access, AI Conviction, Auto-Trading, Paper Ledger, Return Attribution, Walk-Forward Backtesting, Higher-Order Greeks, Strategy Archetypes, Public.com, Pin Cliff, 0DTE GEX Radar, 2FA, Hardware Secure Storage). | [CHANGELOG.md](CHANGELOG.md) |
| **v0.70.0** | Shipped ✅ (`v0.70.0+234`, plus post-tag PR #386) | **Real-Time Streaming, Window Attribution & Public.com Options Parity:** Portfolio Chart Drag-Range Selection & Window Attribution (`#384`, PR #383), Public.com Options Chain, Multi-Leg Preview & Order-Replace Parity (`#378`, PR #385), and Robinhood Legend DXLink Real-Time Streamer (`#387`, PR #386 merged post-tag on `main`) | [`docs/robinhood-streaming.md`](docs/robinhood-streaming.md), [`docs/portfolio-window-attribution.md`](docs/portfolio-window-attribution.md), [`docs/public-integration.md`](docs/public-integration.md), [#378](https://github.com/CIInc/robinhood-options-mobile/issues/378), [#384](https://github.com/CIInc/robinhood-options-mobile/issues/384), [#387](https://github.com/CIInc/robinhood-options-mobile/issues/387) |
| **v0.71.0–v0.73.0** | Shipped ✅ (`v0.73.6+268`) | **AI Copilot, Execution Guards, Hedging, Rebalancing, Futures & StatArb:** NL AI Strategy Copilot (`#346`), Notifications (`#354`, `#355`), Live Activities & Widgets (`#365`, `#576`–`#578`), Liquid Glass UI (`#580`), Group Thesis Outcome Tracker (`#366`), Spread Payoff Chart (`#376`), Extended-Hours Spread Guard (`#380`), Catalyst Calendar (`#381`), In-App GitHub Feedback (`#388`), Delta Hedging (`#341`), Gamma Scalping (`#349`), SOR (`#108`), Batch Rebalancing (`#302`), Regime Backtest Calibration (`#377`), Macro Shock Replay (`#379`), Futures Term Structure/Margin (`#67`, `#103`–`#111`), Crypto/Forex Templates (`#116`), Cointegrated Pairs & StatArb (`#342`) | [#67](https://github.com/CIInc/robinhood-options-mobile/issues/67), [#103](https://github.com/CIInc/robinhood-options-mobile/issues/103), [#108](https://github.com/CIInc/robinhood-options-mobile/issues/108), [#116](https://github.com/CIInc/robinhood-options-mobile/issues/116), [#302](https://github.com/CIInc/robinhood-options-mobile/issues/302), [#341](https://github.com/CIInc/robinhood-options-mobile/issues/341), [#342](https://github.com/CIInc/robinhood-options-mobile/issues/342), [#346](https://github.com/CIInc/robinhood-options-mobile/issues/346), [#349](https://github.com/CIInc/robinhood-options-mobile/issues/349), [#354](https://github.com/CIInc/robinhood-options-mobile/issues/354), [#355](https://github.com/CIInc/robinhood-options-mobile/issues/355), [#365](https://github.com/CIInc/robinhood-options-mobile/issues/365), [#366](https://github.com/CIInc/robinhood-options-mobile/issues/366), [#376](https://github.com/CIInc/robinhood-options-mobile/issues/376), [#377](https://github.com/CIInc/robinhood-options-mobile/issues/377), [#379](https://github.com/CIInc/robinhood-options-mobile/issues/379), [#380](https://github.com/CIInc/robinhood-options-mobile/issues/380), [#381](https://github.com/CIInc/robinhood-options-mobile/issues/381), [#388](https://github.com/CIInc/robinhood-options-mobile/issues/388) |
| **v0.74.0–v0.75.1** | Shipped ✅ (`v0.75.0` tagged; `v0.75.1+270` cut) | **Stability, Accessibility & UI Polish:** Custom pair dialog disposal fix (`#681`), Investors FAB Liquid Glass clearance (`#684`), Combo Orders balance masking & 320px overflow fix (`#685`), and roadmap/milestone reconciliation (`#689`–`#692`). | [CHANGELOG.md](CHANGELOG.md), [#681](https://github.com/CIInc/robinhood-options-mobile/pull/681), [#684](https://github.com/CIInc/robinhood-options-mobile/pull/684), [#685](https://github.com/CIInc/robinhood-options-mobile/pull/685) |
| **v0.76.0** | Planned ⏳ (Target: Q1 2027) | **Portfolio Intelligence & Core Trading UX:** App Check enforcement (`#350`, completed), Options Campaign Ledger (`#677`), ETF Look-Through X-Ray (`#678`), Morning/Weekly Brief (`#686`), Backtest Blender (`#687`), Alert Preset Templates (`#688`) | [#350](https://github.com/CIInc/robinhood-options-mobile/issues/350), [#677](https://github.com/CIInc/robinhood-options-mobile/issues/677), [#678](https://github.com/CIInc/robinhood-options-mobile/issues/678), [#686](https://github.com/CIInc/robinhood-options-mobile/issues/686), [#687](https://github.com/CIInc/robinhood-options-mobile/issues/687), [#688](https://github.com/CIInc/robinhood-options-mobile/issues/688) |
| **v0.77.0** | Planned ⏳ (Target: Q2 2027) | **Broker Integrations — Wave 1 & Execution Reliability:** Alpaca (`#360`, prioritized), Tradier (`#359`), Tastytrade (`#357`), Real-Time Market Data (`#121`), Futures Paper Ledger (`#740`), Broker Order Reconciliation (`#741`), Single-Leg Options Auto-Execution (`#743`) | [#121](https://github.com/CIInc/robinhood-options-mobile/issues/121), [#357](https://github.com/CIInc/robinhood-options-mobile/issues/357), [#359](https://github.com/CIInc/robinhood-options-mobile/issues/359), [#360](https://github.com/CIInc/robinhood-options-mobile/issues/360), [#740](https://github.com/CIInc/robinhood-options-mobile/issues/740), [#741](https://github.com/CIInc/robinhood-options-mobile/issues/741), [#743](https://github.com/CIInc/robinhood-options-mobile/issues/743) |
| **v0.78.0** | Planned ⏳ (Target: Q3 2027) | **Broker Integrations — Wave 2, Plaid & Multi-Leg Options Auto:** Webull (`#358`), TradeStation (`#361`), E\*TRADE (`#362`), Plaid Linking & Sync (`#15`, `#123`), Expansion Tracking (`#138`), Defined-Risk Multi-Leg Options Auto-Trading (`#742`) | [#15](https://github.com/CIInc/robinhood-options-mobile/issues/15), [#123](https://github.com/CIInc/robinhood-options-mobile/issues/123), [#138](https://github.com/CIInc/robinhood-options-mobile/issues/138), [#358](https://github.com/CIInc/robinhood-options-mobile/issues/358), [#361](https://github.com/CIInc/robinhood-options-mobile/issues/361), [#362](https://github.com/CIInc/robinhood-options-mobile/issues/362), [#742](https://github.com/CIInc/robinhood-options-mobile/issues/742) |
| **v0.79.0** | Planned ⏳ (Target: Q3/Q4 2027) | **Security & Quant Developer Platform:** E2E Encrypted Notes & Watchlists (`#679`), Security Audit (`#135`), Local OpenAPI Webhook Gateway (`#137`) | [#135](https://github.com/CIInc/robinhood-options-mobile/issues/135), [#137](https://github.com/CIInc/robinhood-options-mobile/issues/137), [#679](https://github.com/CIInc/robinhood-options-mobile/issues/679) |
| **v0.80.0** | Planned ⏳ (Target: Q4 2027) | **Multi-Platform Workspace, Docs & Education:** Desktop & iPad Multi-Pane, Smart Watch & Wearables, Education (`#119`), Docs & DX (`#94`–`#96`, `#140`) | [#94](https://github.com/CIInc/robinhood-options-mobile/issues/94), [#95](https://github.com/CIInc/robinhood-options-mobile/issues/95), [#96](https://github.com/CIInc/robinhood-options-mobile/issues/96), [#119](https://github.com/CIInc/robinhood-options-mobile/issues/119), [#140](https://github.com/CIInc/robinhood-options-mobile/issues/140) |

---

## Planned Enhancements 🚀

RealizeAlpha follows **Semantic Versioning (`MAJOR.MINOR.PATCH`)** for planned work:
- **Patch (`0.MINOR.PATCH`)**: Bug fixes, reliability hardening, UI polish, and security patches.
- **Minor (`0.MINOR.0`)**: Focused, cohesive feature slices (typically 2–6 related items) that can ship independently.
- **Major / Exploratory (`v1.0.0+`)**: Fundamental architecture shifts or regulatory-bound research horizons.

*(All completed `v0.62.x` items—including Strategy Archetypes `#343`, Progressive Disclosure `#344`, Advanced Position Sizing, Dynamic ATR Stops `#347`, Safe Start Wizard `#345`, and Trade Lifecycle Timeline `#339`—are recorded under [Completed Features ✅](#completed-features-).)*

---

*(Completed `v0.63.0`–`v0.73.0` milestones are archived in [CHANGELOG.md](CHANGELOG.md) and [Completed Features ✅](#completed-features-).)*

---

### v0.76.0: Portfolio Intelligence & Core Trading UX (Target: Q1 2027)

- [x] **Firebase App Check Production Attestation & Enforcement Transition *(Completed Dec 30, 2026 — ahead of Jan 21, 2027 deadline)*** ([#350](https://github.com/CIInc/robinhood-options-mobile/issues/350)):
  - Code, keys, and physical **iOS** + **Android** verification complete (`AppleAppAttestWithDeviceCheckFallbackProvider`, `AndroidPlayIntegrityProvider`, `useLimitedUseAppCheckTokens: true`). All 4 active APIs enforced in Firebase Console (`/appcheck/products`): **Cloud Firestore** (`93%` verified), **Firebase AI Logic** (`Basic` + `Replay` Enforced), **Authentication (Preview)**, and **Google Identity for iOS** (`1/1` OAuth clients).
- [x] **Options Wheel & Roll-Campaign Adjusted Cost-Basis Ledger** ([#677](https://github.com/CIInc/robinhood-options-mobile/issues/677), [docs](docs/options-campaign-ledger.md)):
  - Added pure Dart on-device `OptionCampaignLedgerService` and models (`option_campaign_ledger_models.dart`) chaining deduplicated filled stock lots, CSPs, covered calls, multi-leg rolls, explicit `OptionEvent` assignments, and paid/reinvested dividends by ticker into open/closed campaigns with Net Premium Collected, Effective Adjusted Breakeven, Annualized Campaign Yield, and Open Cycle Risk.
  - Wired `320px`-safe `OptionCampaignLedgerCard` and filterable `OptionCampaignLedgerSheet` into `OptionPositionsWidget`, plus `OptionCampaignTickerBanner` into `OptionDefensePlaybookWidget`, with fail-closed `AccountStore.showBalances` masking, consolidated `Semantics`, explicit IRS Form 8949 disclaimer, and Demo Mode screenshots (`test/option_campaign_ledger_test.dart`).
- [x] **Cross-Account ETF Look-Through & Underlying Concentration X-Ray** ([#678](https://github.com/CIInc/robinhood-options-mobile/issues/678), [docs](docs/portfolio-look-through-xray.md)):
  - Added pure Dart on-device `PortfolioLookThroughService` and models (`portfolio_look_through_models.dart`) with a bundled snapshot manifest (`Bundled v2026.11`, 19 ETFs incl. `JEPQ`, explicit `asOfDate`, residual `sectorWeights`, and `Fresh`/`Aging`/`Stale` tiers) decomposing direct equity, ETF constituents (with residual bucket and unmapped ETF fallback), and delta-adjusted option exposure (spot backfill + skip reasons) on a short-safe gross basis.
  - Wired `320px`-safe `PortfolioLookThroughCard` and tabbed `PortfolioLookThroughSheet` (*Underlyings*, *Sectors*, *Overlap*) into `RiskSectionPage` Tier 3 with fail-closed `AccountStore.showBalances` masking, consolidated `Semantics`, Demo Mode screenshots, and unit/widget tests (`test/portfolio_look_through_test.dart`).
- [x] **Portfolio-Scoped Morning & Weekly Intelligence Brief** ([#686](https://github.com/CIInc/robinhood-options-mobile/issues/686), [docs](docs/portfolio-intelligence-brief.md)):
  - Added pure Dart on-device `PortfolioBriefService` and models (`portfolio_brief_models.dart`) aggregating movers, upcoming `7D`/`14D` catalysts (via `CatalystCalendarService`), Form 4/8-K/Congress disclosures, and scoped Action Center alerts with per-section provenance timestamps and `Fresh`/`Aging`/`Stale` tiers, plus opt-in anonymized Gemini prompt sanitization (`includeProfile: false, includePortfolio: false`).
  - Wired `320px`-safe `PortfolioBriefCard` and `PortfolioBriefSheet` into `InsightsSectionPage` with synced `Morning`/`Weekly` chips, fail-closed `AccountStore.showBalances` masking, consolidated `Semantics`, Demo Mode screenshots, and unit/widget tests (`test/portfolio_brief_test.dart`).
- [x] **Multi-Strategy Backtest Portfolio Combiner & Correlation Blender** ([#687](https://github.com/CIInc/robinhood-options-mobile/issues/687), [docs](docs/strategy-portfolio-blender.md)):
  - Added pure Dart `StrategyPortfolioBlenderService` (strict UTC date intersection, weight normalization with equal-weight fallback, base-100 daily rebalanced curve, volatility/max DD/Sharpe/Sortino with zero-variance guards, symmetric Pearson correlation matrix, and short-overlap `<30d` / high-correlation `r>=0.75` warnings) and interactive `320px`-safe `StrategyPortfolioBlenderCard` inside `BacktestingWidget` with Demo fallback (`Preview Demo Curves`), semantic slider labels, and unit/widget tests (`test/strategy_portfolio_blender_test.dart`).
  - **PR #718 follow-up:** Added live `Consumer<BacktestingProvider>` saved-runs blending (`History → Blend Runs` chip, empty-run filtering, `Demo ↔ Back to Saved` toggle, inline legend, diversification deltas, Y-axis crosshair, clean short labels), achieved **Auto-Trading ↔ Backtesting parity** (5-Tier Exit Stops, Dynamic ATR Stops & Ratchet, Portfolio Risk Caps, `RegimeGateTogglesSection` inside **Entry Strategies**), consolidated **`Stop 2: Trailing Stop`** to one price-based rule, and curated **33** templates (4 archetypes + 24 Stock/Options + 5 Futures).
- [x] **1-Tap Multi-Condition Alert Preset Templates** ([#688](https://github.com/CIInc/robinhood-options-mobile/issues/688), [docs](docs/alert-templates.md)):
  - Added typed `AlertTemplate` / `AlertTemplateCatalog` library (*Oversold Support Bounce*, *Pre-Earnings IV Surge*, *Short-Option Tested / Pin Proximity*, *Ex-Dividend Assignment Check*, *Unusual Put/Call Skew*), `320px`-safe `AlertTemplatePickerSheet` with category filtering and consolidated `Semantics`, keyed dropdown rebuilds on template swap in `AlertEditorPage`, aligned cooldown defaults, and unit/widget tests (`test/alert_template_test.dart`).
- [x] **Auto-Trade & Futures Audit Log `Skipped` Tab ("Why Didn't It Trade?")** ([#739](https://github.com/CIInc/robinhood-options-mobile/issues/739), [PR #738](https://github.com/CIInc/robinhood-options-mobile/pull/738), [docs](docs/agentic-trading.md), [futures docs](docs/futures.md)):
  - Added shared `AutoTradeGateAuditService` (normalized gate classification, URL/secret redaction, 100-entry bounded `SharedPreferences` storage isolated per Stock/Futures key, legacy `other` auto-reclassification on read, Paper/Live scoping, consecutive duplicate collapse including `marketHours` across ET minute changes) and reusable `AutoTradeGateAuditTab` (`All`/`Symbols`/`Cycle` scope chips, time windows, symbol filter, clear confirmation, `Adjust <Gate>` pinpoint deep-links with highlight flash).
  - Renamed `Trading Approvals` → **`Auto-Trade Audit Log`** and `Futures Approvals` → **`Futures Audit Log`** with **`Pending` | `History` | `Skipped`** tabs, live skipped-count/top-blocker tile subtitles, inline `Quote >3%` / `Stale` `Pending` warnings, cross-tab `View Skipped Cycles` empty-state links, Demo Mode mock isolation (`demoDecisions()` / `futuresDemoDecisions()`), removed duplicate *Latest Cycle Diagnostics* cards from both **Performance → History** tabs, fixed duplicate `TradeExecutionDetailSheet` drag handle, and moved Futures **`Dry-Run Simulation`** into **Run Pre-Flight Health Check**.

---

### v0.77.0: Broker Integrations — Wave 1 (Target: Q2 2027)

- [ ] **Alpaca Trading API Integration *(Prioritized First Among Brokers)*** ([#360](https://github.com/CIInc/robinhood-options-mobile/issues/360)):
  - Integrate Alpaca Trading API (`AlpacaService`, `BrokerageSource.alpaca`) supporting Live & Paper accounts, equities, crypto, and multi-leg options.
- [ ] **Tradier Brokerage API Integration** ([#359](https://github.com/CIInc/robinhood-options-mobile/issues/359)):
  - Integrate Tradier API (`TradierService`, `BrokerageSource.tradier`) with OAuth, WebSocket streaming, and equity/multi-leg options execution.
- [ ] **Tastytrade Brokerage API Integration** ([#357](https://github.com/CIInc/robinhood-options-mobile/issues/357)):
  - Integrate Tastytrade Open API (`TastytradeService`, `BrokerageSource.tastytrade`) with OAuth 2.0, DXLink WebSocket streaming, multi-leg & index options, futures, and dry-run margin validation.
- [ ] **Real-Time Market-Data Subscription Expansion** ([#121](https://github.com/CIInc/robinhood-options-mobile/issues/121)): Extend current Yahoo preset and basic-data support with reliable real-time market-data subscriptions.
- [x] **Futures Paper Trading Execution Ledger & Fill Simulation Parity** ([#740](https://github.com/CIInc/robinhood-options-mobile/issues/740), [docs](docs/futures.md)):
  - Added canonical `FuturesEntryGuard.contractSpec` metadata (multiplier, tick size, initial/maintenance margin), extended `FuturesPaperPosition` with backward-compatible margin/tick fields, and added serialized/atomic `submitFuturesOrder` & `executeFuturesOrder` in `PaperTradingStore` (delegating `applyFuturesTrade`) with tick-size rounding, directional slippage, per-contract commission, initial margin reservation subtracted from `availableBuyingPower`, `reduceOnly` exit isolation on automated risk/session-close exits, realized P&L history logging, and fixed full-snapshot rollback on `batch.commit()` failure (`test/paper_trading_futures_test.dart`).
- [x] **Live Broker Order Reconciliation & Orphaned-Position Recovery** ([#741](https://github.com/CIInc/robinhood-options-mobile/issues/741), [docs](docs/agentic-trading.md)):
  - Added read-only-first `ExecutionReconciliationService` classifying pending/unknown execution claims and completed positions into `matched`, `partialFill`, `externallyClosed`, `rejected`, or `unknown` with `shouldRetryOrder: false` enforced unconditionally, strict Paper/Live isolation, `orderId`-first matching with `attemptedAt`-bounded fallback only when absent, `AutoTradeGateAuditService` redaction/logging, 1-tap Firestore-only `adopt`/`sync`/`dismiss` recovery actions, and unit tests (`test/execution_reconciliation_service_test.dart`).
- [x] **Single-Leg Directional & Yield Options Auto-Execution (Long Calls/Puts + CC/CSP Submit & Exit)** ([#743](https://github.com/CIInc/robinhood-options-mobile/issues/743), [docs](docs/agentic-trading.md)):
  - Added pure Dart `SingleLegOptionsExecutionService` (approval-gated, Paper-first `BUY_TO_OPEN` long calls/puts by delta/DTE/IV-rank/spread and `SELL_TO_OPEN` CC/CSPs with unconditional naked-short blocking via `OptionsYieldHarvestingService.validateYieldOrder`, midpoint collared limits, `maxPremiumRisk` caps, earnings/macro blackout gates, `shouldRetryOrder: false`, and TP/SL/DTE/pin/ex-dividend exits gated on `hasValidQuote`), `AgenticTradingConfig` fields (incl. `stocksAutoTradeEnabled`, `singleLegOptionsAutoEnabled`, `directionalOptionsEnabled`), `AgenticTradingProvider` wiring (`evaluateSingleLegOptionProposals`, `evaluateSingleLegOptionExit`, `submitSingleLegOptionProposal`, `runSingleLegOptionsCycle`, `250ms` `_logNotifyTimer` throttle), `Asset Classes` pill chips & AppBar scroll-to-top in `AgenticTradingSettingsWidget`, dedicated `Options Auto-Trading` section (`QuantProSettingsView`, Groups A–D), option badges/details in Approvals, screenshots, and unit/widget tests (`test/single_leg_options_execution_test.dart`).

---

### v0.78.0: Broker Integrations — Wave 2 & Plaid (Target: Q3 2027)

- [ ] **Webull OpenAPI / Connect Integration** ([#358](https://github.com/CIInc/robinhood-options-mobile/issues/358)):
  - Integrate Webull Connect API (`WebullService`, `BrokerageSource.webull`) with OAuth, MQTT/gRPC streaming, and single/multi-leg options execution.
- [ ] **TradeStation Web API Integration** ([#361](https://github.com/CIInc/robinhood-options-mobile/issues/361)):
  - Integrate TradeStation Web API (`TradeStationService`, `BrokerageSource.tradestation`) with OAuth 2.0, HTTP streaming, and equities/options/futures routing.
- [ ] **E\*TRADE Developer API Integration** ([#362](https://github.com/CIInc/robinhood-options-mobile/issues/362)):
  - Integrate E\*TRADE REST API (`EtradeService`, `BrokerageSource.etrade`) with OAuth 1.0a, order preview, and equity/options execution.
- [ ] **Plaid Account Linking & Unified Transaction Sync** ([#15](https://github.com/CIInc/robinhood-options-mobile/issues/15), [#123](https://github.com/CIInc/robinhood-options-mobile/issues/123), [#138](https://github.com/CIInc/robinhood-options-mobile/issues/138)):
  - Secure institutional account linking via Plaid Link for read-only aggregation across external banks, brokerages, and retirement plans.
- [ ] **Defined-Risk Multi-Leg Options Auto-Trading (Vertical Spreads & Iron Condors)** ([#742](https://github.com/CIInc/robinhood-options-mobile/issues/742)):
  - Approval-gated, Paper-first automation engine for Bull Put, Bear Call, and Iron Condor spreads enforcing max spread width/collateral caps, midpoint collared limits, earnings/macro blackout gates, unconditional blocking of naked short legs, and automated profit-target / stop-loss exits with partial-fill alerts.

---

### v0.79.0: Security & Quant Developer Platform (Target: Q3/Q4 2027)

- [ ] **End-to-End Encryption for Sensitive Metadata** ([#679](https://github.com/CIInc/robinhood-options-mobile/issues/679)):
  - Encrypt custom user trade notes (`InstrumentNote`) and private watchlists on-device (AES-GCM) with keys stored exclusively in `SecureTokenStorage` before writing to Firestore.
- [ ] **Security Audit & Infrastructure Roadmap** ([#135](https://github.com/CIInc/robinhood-options-mobile/issues/135)):
  - Third-party security assessment, enterprise MCP server hardening, and zero-knowledge portfolio verification badges.
- [ ] **Developer API & Local OpenAPI Webhook Gateway** ([#137](https://github.com/CIInc/robinhood-options-mobile/issues/137)):
  - Embedded local WebSocket and REST API server in the Flutter client allowing quantitative users to stream live quotes, Greeks, and signals to external Python/Node.js scripts without cloud relay.

---

### v0.80.0: Multi-Platform Workspace, Docs & Education (Target: Q4 2027)

- [ ] **Desktop & iPad Multi-Pane Floating Workspace**:
  - Native Flutter Desktop (macOS/Windows) and iPad split-view workspace with floating order pads, live depth, and detachable charts.
- [ ] **Smart Watch & Wearables App**:
  - Apple Watch and Wear OS companion apps with glanceable portfolio P&L, price alerts, and watchlists.
- [ ] **Investment Education & Learning Platform** ([#119](https://github.com/CIInc/robinhood-options-mobile/issues/119)): Develop strategy guides, options education, interactive tutorials, video explanations, and a glossary.
- [ ] **Documentation & Developer Experience** ([#94](https://github.com/CIInc/robinhood-options-mobile/issues/94), [#95](https://github.com/CIInc/robinhood-options-mobile/issues/95), [#96](https://github.com/CIInc/robinhood-options-mobile/issues/96), [#140](https://github.com/CIInc/robinhood-options-mobile/issues/140)):
  - Complete API reference, developer onboarding guide, and Architecture Decision Records (ADRs).

---

### v1.0.0+ Exploratory Horizon: Advisory, Deferred Brokerages & Frontier Research

- [ ] **Direct Fidelity Brokerage API Integration** ([#33](https://github.com/CIInc/robinhood-options-mobile/issues/33)): Add API authentication and direct position streaming beyond the existing Fidelity CSV import/export workflow (deferred pending official API access).
- [ ] **Interactive Brokers (IBKR) Integration** ([#30](https://github.com/CIInc/robinhood-options-mobile/issues/30)): Client portal API integration for global multi-currency portfolios and direct routing (deferred).

- [ ] **Server-Side Auto-Execute**: Evaluated only if secure cloud key storage (Cloud KMS) and sub-second broker relay can be achieved without compromising client-side token sovereignty.
- [ ] **Live & Social Sentiment Agent** ([Tracking: #118](https://github.com/CIInc/robinhood-options-mobile/issues/118)): Expand sentiment beyond cached news into low-latency earnings-call transcripts and public Fed speeches with strict confidence bounds and non-advisory advisory guardrails.
- [ ] **External Social & Community Features** ([#113](https://github.com/CIInc/robinhood-options-mobile/issues/113)): Explore Reddit and Twitter sentiment, community trade ideas, and broader portfolio-following tools beyond existing investor groups and discussion threads.
- [ ] **Zero-Knowledge Proofs (ZKP) for Private Social Trading**: Verifiable track record badges (Sharpe, win rate, return %) without revealing account equity or dollar trade amounts.

---

### Active Risk Register & Safeguards

| Risk & Area | Impact & Severity | Mitigation Strategy | Owner |
| :--- | :--- | :--- | :--- |
| **OS Background Execution & EOD Timing** | High 🔴 (Auto-Trading Lifecycle) | Foreground execution is authoritative; OS background checks (`Workmanager` / `BGTaskScheduler`) are best effort with persistent attempted/completed/missed state tracking and opt-in missed-exit push notifications. | Mobile Engineering |
| **Cross-Broker Concurrent Authentication** | High 🔴 (Multi-Broker SOR) | Independent token managers with mutex locks, silent refresh before expiry via `SecureTokenStorage`, isolated session failure recovery, and no plaintext token storage. | Backend + Security |
| **Hardware-Backed Credential Protection** | Low 🟢 (Secure Storage) | `SecureTokenStorage` enforces platform hardware-backed key / Secure Enclave guarantees and verification checks beyond baseline `flutter_secure_storage` Keychain/Keystore storage ([#88](https://github.com/CIInc/robinhood-options-mobile/issues/88) closed). | Security Engineering |
| **Live Quote BUY Guard & Execution Drift** | Medium 🟡 (Order Execution) | Mandatory live-quote price check before executing automatic or queued BUYs; abort execution if price deviates $> 3\%$ or quote retrieval fails. | Quant Trading Team |
| **Follower Capital Risk in Copy Trading** | Medium 🟡 (Social Copy Trading) | Strict follower protective guardrails via `CopyTradeRiskGuardianService`: per-trade allocation caps, max slippage abort, and auto-disconnect on leader drawdown divergence. | Social & Trading Team |
| **Firebase Quotas & Cloud Functions Performance** | Low 🟢 (Cloud Infrastructure) | $O(1)$ auxiliary space in technical indicator and backtest loops, client-side query caching, index-bounded loops, and mandatory authentication on all callable Cloud Functions. | Backend Engineering |

---

## Completed Features ✅

### Portfolio Intelligence, Greeks & Tax Optimization
- [x] **Multi-Asset Brinson Performance & Greek Return Attribution** (v0.60.3, [docs](docs/return-attribution.md), [#278](https://github.com/CIInc/robinhood-options-mobile/issues/278)): On-device Brinson-Fachler sector attribution (allocation, selection, interaction), second-order option Greek Taylor expansion ($\Delta, \Gamma, \Theta, \nu$), disaggregated income & yield attribution (paid dividends, cash sweeps & interest with daily sweep accrual estimates, and SLIP securities lending with daily lending accrual estimates), balance masking, and CSV export.
- [x] **Cross-Account & IRA Wash Sale Guardrails & Asset Location Optimizer** (v0.59.0, [#272](https://github.com/CIInc/robinhood-options-mobile/issues/272)): Detect permanent IRS Revenue Ruling 2008-5 wash-sale disallowances across linked taxable and IRA accounts, surface inline pre-trade warnings in order tickets, and score tax-advantaged asset location.
- [x] **Risk Parity & Inverse-Volatility Portfolio Rebalancing Engine** (v0.59.0, [#277](https://github.com/CIInc/robinhood-options-mobile/issues/277)): Realized asset/sector volatility and covariance clusters on-device, Marginal Contribution to Risk (MCR %) vs. Capital Weight %, and 1-tap Equal Risk Contribution target allocations ([docs](docs/portfolio-rebalancing.md)).
- [x] **Tax Optimization Suite & Wash Sale Detector** (v0.48.0, [Tracking: #114](https://github.com/CIInc/robinhood-options-mobile/issues/114)):
  - [x] Rolling 30-Day Wash Sale Window Tracker across equities and options.
  - [x] Automated Tax Loss Harvesting Opportunity Scanner with correlated replacement recommendations.
  - [x] Short-Term vs. Long-Term Capital Gains Breakdown with holding duration timers and tax liability projections.
  - [x] Specific Tax Lot Matching (HIFO/LIFO Order Entry) at order placement.
  - [x] IRS Form 8949 Reconciliation & Schedule D CSV Export with adjustment code `W`.
- [x] **Beta-Weighted Portfolio Delta & Cross-Asset Greeks Engine** (v0.51.0): Portfolio-wide beta-weighting ($\Delta_{\beta-SPY}$) and aggregate Gamma/Vega across stocks, options, crypto, futures, and forex ([Tracking: #137](https://github.com/CIInc/robinhood-options-mobile/issues/137)).
- [x] **Advanced Portfolio Analytics & Custom Benchmarks**: Sharpe ratio, Sortino, Alpha, Beta, Treynor, Information Ratio, and Custom Benchmark comparison against any ticker (SPY, QQQ, DIA, IWM, BTC, etc.) ([#18](https://github.com/CIInc/robinhood-options-mobile/issues/18)).
- [x] **Portfolio Visualization & Heatmaps**: Interactive allocation pie charts (Asset, Position, Sector, Industry) ([#2](https://github.com/CIInc/robinhood-options-mobile/issues/2)), risk exposure treemaps, and correlation matrices.
- [x] **ESG Scoring**: Portfolio Environmental, Social, and Governance scoring and holdings roll-up.
- [x] **Multi-Account Aggregation**: Unified view combining taxable, retirement, and cash accounts into a single portfolio overview.

### Trading Execution & Order Routing
- [x] **Futures Order Entry** ([#72](https://github.com/CIInc/robinhood-options-mobile/issues/72)): Market/limit entry, live quotes, confirmation, and position tracking.
- [x] **5-Tier GEX Sequential Exit Stop Queue** (v0.58.0): Institutional exit hierarchy prioritizing trailing profit stops, breakeven stops, gamma flip alerts, and emergency circuit breakers.
- [x] **Live-Quote BUY Guard & Trade Sizing Validation** (v0.58.1-v0.58.2): Validation against fresh live quotes ($\le 3\%$ deviation) before executing auto or approved BUYs; authoritative configured sizing when dynamic sizing is off.
- [x] **Options Pin Risk, Ex-Dividend Early Assignment & Expiration Guard** (v0.59.0, [#271](https://github.com/CIInc/robinhood-options-mobile/issues/271)): Detect ITM short call early-assignment risk ahead of ex-dividend dates ($\text{Extrinsic Value} \le 1.25 \times \text{Dividend}$), score 0DTE/1DTE expiration pin risk ($\pm 1.0\%$), and project margin shocks with 1-tap roll/close defense actions ([docs](docs/options-defense-and-roll-playbook.md)).
- [x] **Options Strategy Roll Assistant** (v0.49.0, [#157](https://github.com/CIInc/robinhood-options-mobile/issues/157)): 1-tap rolling wizard for covered calls, cash-secured puts, long options, and vertical spreads with automated net credit/debit calculation and breakeven projections.
- [x] **Multi-Leg Options Defense Playbook & Spread Builder** (v0.50.0, [#158](https://github.com/CIInc/robinhood-options-mobile/issues/158)): Automated defensive action recommendations when short legs are tested; quick-entry templates for vertical spreads, straddles, strangles, iron condors, and calendar spreads.
- [x] **Combo Orders Support**: Atomic equity + option order execution and history.
- [x] **Autonomous Risk Circuit Breakers & Cooling-Off Lock** (v0.48.5, [Tracking: #142](https://github.com/CIInc/robinhood-options-mobile/issues/142)): Hard user-defined limits (daily max loss, drawdown limit, consecutive losses, behavioral tilt cooling-off trading suspension).
- [x] **In-App Behavioral Tilt & Overtrading Safeguards** (v0.55.1, [Tracking: #142](https://github.com/CIInc/robinhood-options-mobile/issues/142)): Software-based tilt detection monitoring rapid cancel/replace loops and revenge trading.

### Trade Signals & Agentic Trading
- [x] **Interactive Trade Lifecycle Timeline & Execution Auditor** (v0.62.0, [docs](docs/agentic-trading.md), [#339](https://github.com/CIInc/robinhood-options-mobile/issues/339)): 5-stage `TradeLifecycleTimelineCard` (Signal Clusters, Macro/GEX, Reasoning/RiskGuard, Live Quote vs. Fill `bps` Slippage, Exit Bracket State) across detail sheets, performance analytics, and proposals, with `AccountStore.showBalances` masking and actionable `requireApproval` sparkline notifications (`APPROVE_SUBMIT` / `REJECT`).
- [x] **Advanced Position Sizing Modes, Cumulative Concentration Limits & Sizing Simulator** (v0.62.7, [docs](docs/agentic-trading.md)): 3-way per-order trade sizing (`PositionSizingMode`: `fixedShares`, `targetDollar`, `dynamicRisk` with `targetDollarAllocation`, `riskPerTrade`, `atrMultiplier`), cumulative position ceiling selector (`PositionLimitMode`: `maxShares` vs. `maxPercent` with `maxPositionSize`, `maxPortfolioConcentration`), global `totalCapitalBudgetPercent`, and interactive on-device `PositionSizingSimulatorWidget` testing live pricing, ATR, dollar allocations, and pre-flight RiskGuard approval.
- [x] **Progressive Disclosure Auto-Trading UI (Simplified Mode vs. Quant Pro Mode)** (v0.62.5, [docs](docs/agentic-trading.md), [#344](https://github.com/CIInc/robinhood-options-mobile/issues/344)): Streamlined `SimplifiedTradingControlsWidget` default (Master Control & Emergency Stop, Strategy Archetypes with detail dialog inspection, Capital Budget slider, 3-state Risk Comfort toggle) and `QuantProSettingsView` toggle with `SharedPreferences` persistence (`agentic_trading_ui_mode`) and strict state preservation across mode switches.
- [x] **Provider-Resilient Scheduled Signal Generation & Secret-Safe Retry Logs** (v0.62.3, [docs](docs/agentic-trading.md)): Enforce cache-only GEX for proposal callables, reject expired exposure in cache-only mode, redact credential-like URL parameters from retry logs, and stagger daily/hourly/15-minute jobs with five-symbol intraday batches.
- [x] **Curated Strategy Archetypes & Walk-Forward Performance Badges** (v0.62.0, [docs](docs/agentic-trading.md), [#343](https://github.com/CIInc/robinhood-options-mobile/issues/343)): 4 professionally curated strategy presets (*Conservative Core*, *Momentum Breakout*, *Options Income Harvester*, *Reasoning AI Agent*) pre-configuring 35 underlying indicators, stops, and risk bounds with empirical 1-year walk-forward backtest win rate, profit factor, max drawdown badges, and 1-tap custom preset cloning.
- [x] **Macro Economic Radar & Economic Cycle Classification** (v0.62.0, [#351](https://github.com/CIInc/robinhood-options-mobile/issues/351), [Tracking: #137](https://github.com/CIInc/robinhood-options-mobile/issues/137)): Classification of macroeconomic cycle phases (*Expansion*, *Late-Cycle*, *Recession Watch*) driven by yield curve inversion spreads (+18 bps, +2 bps, -24 bps), Inflation YoY radar benchmarks (2.4%, 3.1%, 1.8%), TIPS breakeven inflation expectation indicator in `macro-agent.ts`, and interactive phase radar cards in `MacroAssessmentDashboardWidget` and Search.
- [x] **Beta Labs Interactive Demos & Deep Feature Navigation** (v0.62.0): Interactive preview modal sheets across all 12 feature bundles allowing users to explore features, adjust simulation parameters, and test prompts prior to activation with deep navigation routing directly to destination screens.
- [x] **Automated Trading Pending Approvals Dedicated View & Batch Review Center** (v0.61.8, [#282](https://github.com/CIInc/robinhood-options-mobile/issues/282), [Tracking: #137](https://github.com/CIInc/robinhood-options-mobile/issues/137)): Standalone review interface (`AutomatedTradingApprovalsWidget`) with Pending and History tabs, action and qualification filtering, multi-field sorting, and summary metrics with balance masking; deep proposal inspection (`AutomatedTradeProposalDetailWidget`) with AI conviction quotes, institutional GEX levels, macro regime status, RiskGuard compliance, and live chart links; multi-selection batch approval and rejection (`AgenticTradingProvider.batchApproveOrders`, `batchRejectOrders`) with individual live-quote deviation guards and confirmation sheets; rejection audit tracking in Firestore (`auto_trade_history`); and push notification deep linking (`agentic_approval`, `pending_approval`).
- [x] **Reliable Auto-Trading Execution Modes & EOD Exit Acceptance** (v0.60.4, [docs](docs/agentic-trading.md), [#282](https://github.com/CIInc/robinhood-options-mobile/issues/282)): Foreground execution, Paper/Live quote-source isolation, market-calendar & Schwab/Paper EOD exit acceptance tests (`attempted`, `completed`, and `missed` across regular, early-close, and holiday sessions), `AgenticTradingBackgroundService.runOnce` lifecycle harness tests, native `com.realizealpha.background_execution` iOS `BGTaskScheduler` / Android OEM battery readiness checks, and 1-tap Settings deep-linking in `AgenticTradingSettingsWidget`.
- [x] **19-Indicator Technical Correlation Engine**: Multi-indicator analysis combining RSI, MACD, Bollinger Bands, Stochastic, ATR, ADX, CCI, MFI, OBV, VWAP, Ichimoku, Parabolic SAR, Keltner Channels, Williams %R, Donchian, Pivot Points, and SMA/EMA crossovers in $O(1)$ space.
- [x] **Multi-Timeframe Trade Signals**: 15m, 1h, and 1d signal generation with confidence weighting and market trend filtering.
- [x] **Macro Assessment Regime Conditioning**: Global market direction and volatility regime classification conditioning live signal generation.
- [x] **On-Device Agentic Auto-Trading Engine**: Automated and semi-automated trade generation with Paper Trading simulation, emergency stop persistent sync, and fail-closed leasing.
- [x] **Dual Broker Support (Robinhood & Schwab)**: Selected-broker auto-trading routing orders directly through the active brokerage implementation.

### Derivatives, Quantitative Research & Backtesting
- [x] **Higher-Order Portfolio Greeks (Vanna, Charm & Vomma) & 2D Spot $\times$ IV Cross-Shock Stress Matrix** (v0.61.7, [#335](https://github.com/CIInc/robinhood-options-mobile/issues/335), [Tracking: #137](https://github.com/CIInc/robinhood-options-mobile/issues/137)): Closed-form Black-Scholes second-order cross-Greeks (`Vanna` $\partial \Delta / \partial \sigma$, `Charm` $-\partial \Delta / \partial \tau$, and `Vomma` $\partial \mathcal{V} / \partial \sigma$) in `AnalyticsUtils` and `DeltaNeutralService`, interactive 2D Spot $\times$ IV Cross-Shock Stress Matrix ($\Delta S \in [-10\%, +10\%] \times \Delta \text{IV} \in [-20\%, +20\%]$) in `PortfolioGreeksCard` and `DeltaNeutralBuilderWidget` toggling between projected P&L and post-shock Net Delta, and 24h / Weekend Charm Delta-Drift net delta bleed indicator.
- [x] **Monte Carlo Derivatives & Portfolio Stress Engine** (v0.61.6, [#303](https://github.com/CIInc/robinhood-options-mobile/issues/303), [Tracking: #137](https://github.com/CIInc/robinhood-options-mobile/issues/137)): 1,000 to 5,000 synthetic forward paths (30d–365d) via GBM, Student's t, and historical bootstrap, path-dependent 95% and 99% CVaR (Expected Shortfall), maximum drawdown distributions, margin breach / ruin probability, non-linear options Greek Taylor decay along paths, and fan chart percentiles card in Risk section.
- [x] **Macro Regime & GEX-Conditioned Strategy Backtest Attribution (Walk-Forward Validation)** (v0.61.0, [#273](https://github.com/CIInc/robinhood-options-mobile/issues/273), [Tracking: #137](https://github.com/CIInc/robinhood-options-mobile/issues/137)): Tag simulated trades in `backtesting.ts` with market regime (Bull/Bear $\times$ Low/High-Vol) derived from SPY trend and ATR percentiles in $O(1)$ space, per-regime performance metrics, 70/30 in-sample/out-of-sample split detecting curve-fitting, and interactive Regime Attribution card with 1-tap filtering.
- [x] **0DTE Flow & Intraday Gamma Squeeze Radar** (v0.51.0): Real-time monitoring of 0DTE flow velocity, dealer gamma flip thresholds, and gamma squeeze risk alerts.
- [x] **Implied Volatility Surface 3D Visualizer** (v0.51.5): Interactive 3D surface plot across strikes and expiration dates with regularized grid interpolation and Dupire local volatility.
- [x] **Realized vs. Implied Volatility (IV) Cone & Rank/Percentile** (v0.51.4): Multi-timeframe IV percentiles (30d/60d/90d) and volatility skew surfaces.
- [x] **Earnings IV Crush Probability & Straddle Pricing Estimator** (v0.51.3): Implied earnings move vs. actual historical moves over 12 quarters and expected value straddle pricing distributions.
- [x] **Delta-Neutral Strategy Builder** (v0.51.6): Dynamic delta offsets, automated share/option rebalancing suggestions, and spot-shift scenario simulation.
- [x] **Strategy Validator & Historical Backtesting Engine** ([#136](https://github.com/CIInc/robinhood-options-mobile/issues/136)): Cloud Functions v2 backtest runner evaluating multi-indicator templates over historical OHLCV data.
- [x] **Alpha Factor Discovery & Event Study Analyzer**: Dynamic volatility, beta, and correlation tracking around earnings and catalyst windows.

### Copy Trading & Risk Guardian
- [x] **Options Contract Adaptation & Defined-Risk Inverse Guardrails for Copy Trading** (v0.61.6, [#279](https://github.com/CIInc/robinhood-options-mobile/issues/279), [Tracking: #141](https://github.com/CIInc/robinhood-options-mobile/issues/141)): Block naked short option generation in inverse copy mode by mapping short contracts to defined-risk opposite-direction spreads (e.g. short call $\to$ long put or defined bear call spread), and suggest delta/DTE-matched strikes or vertical spreads when single contract exceeds follower capital allocation cap.
- [x] **Copy Trade Request Detail View & Push Deep Linking** (v0.61.4, [docs](docs/copy-trading.md)): Direct notification routing to `CopyTradeRequestDetailWidget`, option leg/stock parameter verification, leader name resolution, and 1-tap Approve/Reject with RiskGuard validation.
- [x] **Trader Comparison & Normalized Analytics** (v0.52.0, [#141](https://github.com/CIInc/robinhood-options-mobile/issues/141)): Side-by-side performance comparison of potential leaders with risk-adjusted metrics.
- [x] **Copy-Trading Slippage & Fill Divergence Analytics** (v0.52.0): Track execution latency (ms), fill price delta vs. leader, and performance drift.
- [x] **Automated Copy-Trading Risk Guardian** (v0.52.0, [#141](https://github.com/CIInc/robinhood-options-mobile/issues/141)): Follower protective guardrails specifying max capital allocation per trade, auto-disconnect on leader drawdown divergence, and max slippage abort.
- [x] **Copy Trade History & Performance Export** (v0.52.0): CSV export and cumulative P&L growth visualization over time.

### Investor Groups & Social Platform
- [x] **Investor Groups 2.0**: Create and manage private/public investor groups with role-based member permissions ([#31](https://github.com/CIInc/robinhood-options-mobile/issues/31)).
- [x] **Real-Time Group Chat & Collaborative Boards**: In-group discussion threads, shared thesis sharing, and target calculations ([#76](https://github.com/CIInc/robinhood-options-mobile/issues/76)).
- [x] **Group Activity Feeds & Shared Watchlists**: Collaborative watchlists and live trade feeds ([#78](https://github.com/CIInc/robinhood-options-mobile/issues/78), [#79](https://github.com/CIInc/robinhood-options-mobile/issues/79)).
- [x] **Verified Track Records & Public Leaderboards**: Cryptographic proof of historical performance and brokerage verification for public profiles ([#26](https://github.com/CIInc/robinhood-options-mobile/issues/26)).
- [x] **Portfolio Following & Discussion Threads** ([#24](https://github.com/CIInc/robinhood-options-mobile/issues/24), [#27](https://github.com/CIInc/robinhood-options-mobile/issues/27)): Follow other users' portfolios, granular discussion threads, author pinned comments, and community sentiment polling.

### Market Intelligence, SEC EDGAR & Filings
- [x] **SEC EDGAR Filing Expansion** ([docs](docs/sec-edgar-integration.md), [#143](https://github.com/CIInc/robinhood-options-mobile/issues/143)): Real-time 13F institutional ownership, Form 4 insider transaction clusters, 8-K material event alerts, and 10-K/10-Q financial statement parsing.
- [x] **Congressional STOCK Act Disclosure Tracker** (v0.53.0, [docs](docs/congress-trading-tracker.md)): Automated monitoring of congressional stock purchases and sales with Action Center alerts.
- [x] **First-Party Institutional, Insider & Retail Flow Tracking**: Direct Robinhood market data integration for hedge fund sentiment, monthly aggregate insider buying, and retail order flow net volume.
- [x] **Short Float & Live Shorting Rates**: Real-time free float short percentage, shares short, borrow inventory levels, and borrow fee rates.
- [x] **News Intelligence & Summarization** (v0.38.0): AI-powered breaking news impact analysis, sentiment scoring, and directional event prediction.

### Brokerage & Multi-Account Infrastructure
- [x] **Charles Schwab Direct API Integration** ([#91](https://github.com/CIInc/robinhood-options-mobile/issues/91), [#93](https://github.com/CIInc/robinhood-options-mobile/issues/93), [#122](https://github.com/CIInc/robinhood-options-mobile/issues/122)): OAuth authentication, multi-account routing, real-time quote/candles retrieval, options chains, and order preview/placement.
- [x] **Robinhood Legend DXLink Real-Time Streamer** ([docs](docs/robinhood-streaming.md), [#387](https://github.com/CIInc/robinhood-options-mobile/issues/387), [PR #386](https://github.com/CIInc/robinhood-options-mobile/pull/386)): Foreground WebSocket streaming for equities, options, futures (`:EXCHANGE` normalized), 24/7 crypto (`:CXBITS`), and candles with `250ms` throttling, drift-free REST-anchored `Trade`-only portfolio deltas, live position-card store updates, adaptive `60s`/`15s` REST reconciliation gated by **Refresh Market Data**, and scoped `ValueNotifier` status badge rebuilds.
- [x] **Schwab Real-Time WebSocket Streamer** ([#145](https://github.com/CIInc/robinhood-options-mobile/issues/145)): Sub-second streaming quotes (`LEVELONE_EQUITIES`), Greeks (`LEVELONE_OPTIONS`), account/order notifications (`ACCT_ACTIVITY`), and futures/forex feeds.
- [x] **Robinhood Native Multi-Account & Retirement**: Traditional & Roth IRAs with annual contribution tracking, Spending accounts, and Robinhood Crypto direct integration ([#65](https://github.com/CIInc/robinhood-options-mobile/issues/65)).
- [x] **Fidelity CSV Portfolio & Tax Lot Import**: On-device import and mapping of Fidelity CSV export files into unified portfolio analytics.
- [x] **Paper Trading Ledger**: Full simulated execution engine decoupling paper trades from live margin and circuit breaker constraints.

### Notifications & Multi-Channel Alerts
- [x] **Trade Signal Push Notification Intent & Cold-Start Deep Linking** (v0.61.4, [docs](docs/trade-signal-notifications.md)): Declared `FLUTTER_NOTIFICATION_CLICK` intent filter in Android manifest, captured local notification launch details from terminated state, resolved fallback demo user for unhydrated stores, and routed to Trade Signals tab with `InstrumentWidget` / `TradeInstrumentWidget` on action.
- [x] **Multi-Channel Alert Routing & Custom Sounds** (v0.59.0, [docs](docs/custom-alerts.md), [#115](https://github.com/CIInc/robinhood-options-mobile/issues/115)): Push and In-App delivery, with optional Email/SMS/Webhook queue routing, critical-only gating, custom sounds, quiet hours, and 5 dedicated Android/APNs priority channels.
- [x] **Action Center Real-Time Alerts** (`PortfolioAlertService`): Actionable alert engine covering options expiration (0DTE/1DTE/2DTE), early assignment, earnings calendar, dividend reminders, unusual volume, and margin health.
- [x] **Multi-Condition Alert Builder** (v0.38.0): Combine price, volume, RSI, and GEX levels into dynamic triggered notifications.
- **Tracked follow-ups:** [Trade notification context & quick controls (#355)](https://github.com/CIInc/robinhood-options-mobile/issues/355) and [delivery observability & content experiments (#354)](https://github.com/CIInc/robinhood-options-mobile/issues/354).

### Cash Management, Banking & Retirement
- [x] **Retirement Planning & Gold Match Maximizer** (v0.56.0, [docs](docs/multi-account-and-retirement.md), [#139](https://github.com/CIInc/robinhood-options-mobile/issues/139)): Interactive compounding projection calculator and Robinhood Gold IRA 3% match tracking.
- [x] **Stock Lending Program (SLIP) Dashboard** (v0.45.0): Track loaned shares, earned yield payments, and agreement eligibility.
- [x] **Cash Sweeps & APY Rate Monitor** (v0.45.0): Track FDIC sweep balances and multi-tier interest rates.
- [x] **Banking, ACH Transfers & Statements** (v0.45.0): Monitor deposits, withdrawals, clearing status, linked bank accounts, and Form 1099 tax documents.

### Performance, Battery & Security Architecture
- [x] **Autonomous AI Software Factory & Continuous Engineering Loops** ([docs](docs/software-factory.md), [PR #353](https://github.com/CIInc/robinhood-options-mobile/pull/353)): Closed-loop Maker–Verifier–Critic architecture, multi-item parallel workflows with run state recovery (`.factory_run_state.json`), repetitive failure circuit breaker, companion test mapping, path-filtered verification gates (`software-factory-verify.yml`), and canonical `software-*` skills.
- [x] **High-Frequency Stream Throttling & Battery Optimization** (v0.59.0, [docs](docs/streaming-performance-and-battery.md), [#124](https://github.com/CIInc/robinhood-options-mobile/issues/124)): 250ms per-symbol update throttling, viewport-bounded streaming subscriptions, memory optimization, and background stream pausing.
- [x] **Zero Plaintext Credentials (`SecureTokenStorage`)**: Brokerage OAuth tokens and MCP credentials stored in platform Keychain/Keystore via `flutter_secure_storage` with hardware-backed key enforcement and verification ([#88](https://github.com/CIInc/robinhood-options-mobile/issues/88)).
- [x] **4-Tier Feature Access & Beta Labs System** (v0.58.0, [docs](docs/feature-access-and-beta-gating.md), [#239](https://github.com/CIInc/robinhood-options-mobile/issues/239)): Dynamic Remote Config kill switches, per-user feature flags, and self-serve Beta Labs opt-in.
- [x] **Cloud Functions v2 Security**: Strict callable authentication (`request.auth`), admin role verification, and client input sanitization on all backend endpoints.
- [x] **Global Balance Masking (`AccountStore`)**: 1-tap masking (`$••••••`) across hero numbers, position rows, tooltips, and chart components.
- [x] **Screen-Reader Accessibility (Semantics)**: Consolidated financial rows, options flow badges, and attribution tables with comprehensive spoken semantics.

---

## Feedback & Contribution

We value community feedback! If you have suggestions for the roadmap or want to contribute:
1. **Open an Issue**: Submit feature requests or bug reports on GitHub ([Issues](https://github.com/CIInc/robinhood-options-mobile/issues)).
2. **Review Guidelines & Product Principles**: Consult [CONTRIBUTING.md](CONTRIBUTING.md), [PRODUCT.md](PRODUCT.md), and [AGENTS.md](AGENTS.md) before proposing significant architectural or algorithmic changes.
3. **Submit a PR**: Follow the workflow in [CONTRIBUTING.md](CONTRIBUTING.md) and submit focused pull requests that include relevant unit and widget tests.
