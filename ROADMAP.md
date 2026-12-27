# Roadmap

This document outlines the planned features, enhancements, and delivery milestones for RealizeAlpha.

## Table of Contents

- [Summary](#summary)
- [Release Cadence & Milestone Overview](#release-cadence--milestone-overview)
- [Planned Enhancements 🚀](#planned-enhancements-)
  - [v0.63.0: Production Gate, App Check & Security Hardening (Target: Jan 2027)](#v0630-production-gate-app-check--security-hardening-target-jan-2027)
  - [v0.64.0: Public.com Brokerage API Integration (Target: Feb 2027)](#v0640-publiccom-brokerage-api-integration-target-feb-2027)
  - [v0.65.0: Auto-Trade Capital Protection & Live Account Pinning (Target: Mar 2027)](#v0650-auto-trade-capital-protection--live-account-pinning-target-mar-2027)
  - [v0.66.0: Earnings Risk & Volatility Intelligence (Target: Q2 2027)](#v0660-earnings-risk--volatility-intelligence-target-q2-2027)
  - [v0.67.0: Schwab Parity (Target: Q2 2027)](#v0670-schwab-parity-target-q2-2027)
  - [v0.68.0: Signal Quality & Macro Intelligence (Target: Q2 2027)](#v0680-signal-quality--macro-intelligence-target-q2-2027)
  - [v0.69.0: Options Yield & 0DTE Analytics (Target: Q2 2027)](#v0690-options-yield--0dte-analytics-target-q2-2027)
  - [v0.70.0: Real-Time Streaming, Window Attribution & Public.com Options Parity (Shipped Dec 2026)](#v0700-real-time-streaming-window-attribution--publiccom-options-parity-shipped-dec-2026)
  - [v0.71.0: AI Strategy Copilot, Execution Guards & UX Polish (Target: Q3 2027)](#v0710-ai-strategy-copilot-execution-guards--ux-polish-target-q3-2027)
  - [v0.72.0: Portfolio Hedging & Smart Order Routing (Target: Q3 2027)](#v0720-portfolio-hedging--smart-order-routing-target-q3-2027)
  - [v0.73.0: Futures, Crypto & Forex Expansion (Target: Q3/Q4 2027)](#v0730-futures-crypto--forex-expansion-target-q3q4-2027)
  - [v0.74.0: Options Campaign Ledger, Portfolio X-Ray & Execution Quality (Target: Q1 2027)](#v0740-options-campaign-ledger-portfolio-x-ray--execution-quality-target-q1-2027)
  - [v0.75.0: Multi-Broker Integrations & Real-Time Data (Target: Q4 2027)](#v0750-multi-broker-integrations--real-time-data-target-q4-2027)
  - [v0.76.0: Quant Platform, StatArb & Security Audit (Target: Q4 2027)](#v0760-quant-platform-statarb--security-audit-target-q4-2027)
  - [v0.77.0: Multi-Platform Workspace & Education (Target: Q4 2027)](#v0770-multi-platform-workspace--education-target-q4-2027)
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

**Last reviewed:** December 26, 2026 · **Current app version:** 0.73.6+268

### Quick Stats
- **Completed checklist items:** 124 checked boxes (500+ sub-features)
- **Planned checklist items:** 25 actionable tasks across focused semantic minor releases (`v0.63.0`: 1, `v0.74.0`: 3, `v0.75.0`: 8, `v0.76.0`: 3, `v0.77.0`: 4, `v1.0.0+` Exploratory: 6)
- **GitHub issues:** 26 open (including `#677`–`#680` newly created on December 26, 2026)
- **Planning focus:** Uphold reliability, client-side credential security, and test coverage over speculative breadth; prioritize execution safety, risk circuit breakers, and institutional derivatives analytics.

### Key Highlights
- ✅ **v0.70.0 (PR #386):** **Robinhood Legend DXLink Real-Time Streaming:** `RobinhoodStreamerService` (`Quote`, `Trade`, `Greeks`, `Candle`, 24/7 `:CXBITS` crypto), drift-free REST-anchored `Trade`-only portfolio deltas, live `InstrumentPositionStore`/`OptionPositionStore`/`FuturesPositionStore`/`ForexHoldingStore` card updates, adaptive `60s`/`15s` REST reconciliation gated by **Refresh Market Data**, compact status dot inside `PortfolioChartWidget`, and zero full-page tick rebuilds ([docs](docs/robinhood-streaming.md), [#387](https://github.com/CIInc/robinhood-options-mobile/issues/387), [PR #386](https://github.com/CIInc/robinhood-options-mobile/pull/386)).
- ✅ **v0.70.0 (PR #383):** **Portfolio Chart Drag-Range Selection & Window Attribution ("Why it moved?"):** Zero-latency drag-range selection aligned to `domainAxis` bounds, on-device attribution across Stocks & ETFs (with intra-window/closed order reconstruction), Options (`100x`), Futures (contract multipliers, 24/7 bounds), Crypto (24/7 bounds), Dividends, Interest, `SPY` benchmark comparison, Eastern-to-UTC alignment, per-asset-class Reconciliation, tap-through navigation, and privacy-preserving AI Summary ([docs](docs/portfolio-window-attribution.md), [#384](https://github.com/CIInc/robinhood-options-mobile/issues/384)).
- ✅ **v0.70.0 (PR #385):** **Public.com Options Chain, Multi-Leg Preview & Order-Replace Parity:** `PublicService` `getOptionInstrumentByIds`, `refreshOptionMarketData`, `getStrategyOptionChain` (`SINGLE`, `VERTICAL`, `STRADDLE`), `previewSingleLegOptionsOrder`/`previewMultiLegOptionsOrder`, `replaceEquityOrder`/`replaceOptionOrder`/`replaceOrder` with preflight `RiskGuard` + `RiskCircuitBreakerService` enforcement, and `test/public_options_parity_test.dart` ([docs](docs/public-integration.md), [#378](https://github.com/CIInc/robinhood-options-mobile/issues/378)).
- ✅ **v0.69.0:** **Multi-Leg Options Expiration "Pin Cliff" & Weekend Assignment Margin Simulator:** `PinCliffSimulatorService` (`<= 3 DTE` multi-leg `[Short Strike, Long Strike]` zones, Monday-open unhedged notional & Reg-T margin jump), `PortfolioAlertService.evaluateMultiLegPinCliffAlert`, and interactive `OptionDefensePlaybookWidget` simulator card ([docs](docs/pin-cliff-simulator.md), [#364](https://github.com/CIInc/robinhood-options-mobile/issues/364)).
- ✅ **v0.69.0:** **Intraday 0DTE Volatility, Net Dealer GEX & Pin Magnetism Radar:** `0dte`/`1dte` filtering with 5m intraday cache TTL, `computePinMagnetAndCharm` (`pinMagnetStrike`, 1h/3h Charm decay, MM re-hedge flow) in `functions/src/gamma-exposure.ts`, `ZeroDteGexRadarWidget` with 250ms stream throttling & `GammaExposureDashboardWidget` integration ([docs](docs/zero-dte-gex-radar.md), [#304](https://github.com/CIInc/robinhood-options-mobile/issues/304)).

---

## Release Cadence & Milestone Overview

RealizeAlpha follows semantic versioning with focused minor releases and automated continuous testing. For complete version-by-version release notes and commit history, see [CHANGELOG.md](CHANGELOG.md).

| Version | Status | Primary Focus & Milestones | Reference |
| :--- | :--- | :--- | :--- |
| **v0.58.x** | Shipped ✅ | Feature Access & Beta Labs (4-tier hierarchy), 5-Tier GEX sequential exit stops, live-quote BUY guards, authoritatively configured trade sizing, $O(1)$ scalar technical indicators | [`docs/feature-access-and-beta-gating.md`](docs/feature-access-and-beta-gating.md), [#239](https://github.com/CIInc/robinhood-options-mobile/issues/239) |
| **v0.59.0** | Shipped ✅ | Unified AI Conviction (Gemini 3.1 Flash-Lite), Stream Throttling (250ms), Risk Parity Rebalancing, Cross-Account IRA Wash Sale Guardrails, Options Defense Playbook | [`docs/unified-ai-conviction.md`](docs/unified-ai-conviction.md), [`docs/streaming-performance-and-battery.md`](docs/streaming-performance-and-battery.md), [#272](https://github.com/CIInc/robinhood-options-mobile/issues/272), [#277](https://github.com/CIInc/robinhood-options-mobile/issues/277) |
| **v0.60.0–v0.60.10** | Shipped ✅ | On-device auto-trading, active-brokerage selection recovery and Live-mode switch confirmation, automatic Paper quote source with optional pinning, Paper TP/SL exits through the simulated ledger, signed long/short stock return percentages, ticker-based Paper position matching across instrument URLs, Multi-Asset Brinson & Greek Return Attribution with disaggregated Dividends, Cash Sweeps & SLIP lending yield coverage (`#278`), native iOS `BGTaskScheduler` / Android OEM battery readiness diagnostics & settings deep-linking (`com.realizealpha.background_execution`), Workmanager & market-calendar Schwab/Paper EOD exit acceptance tests (`#282`), and Android disk-cleanup build workflow | [`docs/agentic-trading.md`](docs/agentic-trading.md), [`docs/portfolio-redesign.md`](docs/portfolio-redesign.md), [`docs/paper-trading-architecture.md`](docs/paper-trading-architecture.md), [`docs/return-attribution.md`](docs/return-attribution.md), [#278](https://github.com/CIInc/robinhood-options-mobile/issues/278), [#282](https://github.com/CIInc/robinhood-options-mobile/issues/282) |
| **v0.61.x (v0.61.0–v0.61.8)** | Shipped ✅ | **Quantitative Derivatives & Execution Hardening:** Macro Regime Walk-Forward Backtesting (`#273`), Options Copy Defined-Risk Guardrails (`#279`), Monte Carlo Derivatives Stress Engine (`#303`), Closed-Form Higher-Order Greeks (Vanna, Charm, Vomma) & 2D Spot × IV Cross-Shock Stress Matrix (`#335`), Dedicated Automated Trading Pending Approvals & Batch Review Center (`#282`), Bounded Startup Waits & Fresh Quote Validation, Market Close Cutoff Safeguards, and Paper Market-Close Exit Reconciliation | [#273](https://github.com/CIInc/robinhood-options-mobile/issues/273), [#279](https://github.com/CIInc/robinhood-options-mobile/issues/279), [#282](https://github.com/CIInc/robinhood-options-mobile/issues/282), [PR #314](https://github.com/CIInc/robinhood-options-mobile/pull/314), [#303](https://github.com/CIInc/robinhood-options-mobile/issues/303), [#335](https://github.com/CIInc/robinhood-options-mobile/issues/335) |
| **v0.62.0** | Shipped ✅ | **1-Tap Strategy Archetypes, Strategy Style Controls, Macro Economic Radar & Beta Labs Demos:** 1-Tap Curated Strategy Archetypes with Walk-Forward Performance Badges (`#343`), Strategy Style & Seamless Auto-Trading Controls, Macro Assessment Economic Cycle Radar (Expansion, Late-Cycle, Recession Watch), Inflation YoY & Yield Curve Spreads (`#137`, `#351`), Beta Labs Interactive Demos & Deep Feature Navigation | [`docs/agentic-trading.md`](docs/agentic-trading.md), [#343](https://github.com/CIInc/robinhood-options-mobile/issues/343), [#351](https://github.com/CIInc/robinhood-options-mobile/issues/351) |
| **v0.62.1** | Shipped ✅ | **iOS Background Brokerage OAuth Availability:** Brokerage Keychain credentials use `AfterFirstUnlock` for background access after the first unlock following reboot; MCP retains its default accessibility. Hardware-backed key enforcement (`#88`) completed in `v0.63.0` | [`docs/secure-token-storage.md`](docs/secure-token-storage.md), [#88](https://github.com/CIInc/robinhood-options-mobile/issues/88) |
| **v0.62.2** | Shipped ✅ | **Volatility-Adaptive Dynamic ATR Trailing Stops & Profit Ratchet:** Dynamically calibrates stop-loss and take-profit distances using 14-period ATR (`atrStopMultiplier: 1.5x`, `atrProfitMultiplier: 3.0x`), adaptive volatility ratchet ($1.25\times$ expansion during compression to prevent whipsaws, $0.75\times$ tightening during momentum expansions), proposal diagnostics with live ATR distances and R:R ratios in `AutomatedTradeProposalDetailWidget`, and dedicated UI controls in `ExitStrategiesWidget` and `AgenticTradingSettingsWidget` (`#347`) | [#347](https://github.com/CIInc/robinhood-options-mobile/issues/347) |
| **v0.62.3** | Ready for device testing 🧪 | **Scheduled Signal Reliability & Provider-Safe GEX:** Cache-only GEX for proposal calls, stale exposure rejection in cache-only mode, credential-safe retry logs, and cron starts spaced against nine-minute timeouts | [`docs/agentic-trading.md`](docs/agentic-trading.md) |
| **v0.62.4** | Ready for device testing 🧪 | **Market Data Bar Alignment:** Cached and provider OHLCV bars stay paired with timestamps; incomplete price bars are dropped as a row to prevent shifted dates in technical indicators and Event Study | [`docs/event-study.md`](docs/event-study.md) |
| **v0.62.5** | Shipped ✅ | **Progressive Disclosure Auto-Trading UI, Macro Risk-Off Policy & Market Data Staleness:** Two-tier progressive disclosure model with local persistence (`agentic_trading_ui_mode`), streamlined 4-control Simplified Mode (Master Control/Emergency Stop, Strategy Archetypes with detail dialog, single-row scrollable Capital Budget slider, and 3-state Risk Comfort toggle), full Quant Pro mode with aligned Capital Budget, strict parameter preservation across switches (`#344`), configurable `MacroRiskOffPolicy` (`ignore`, `reduceSize`, `blockEntries`), unified Systematic/Reasoning post-decision sizing reduction (`applyMacroRiskOffSizing`), and Eastern Time session cache staleness verification (`isMarketDataCacheStale`) with post-close 16:00 ET refresh | [`docs/agentic-trading.md`](docs/agentic-trading.md), [#344](https://github.com/CIInc/robinhood-options-mobile/issues/344) |
| **v0.62.6** | Shipped ✅ | **Automated Trading Configuration Handbook & Plain-English Macro Guidance:** Comprehensive 6-chapter configuration handbook (`docs/agentic-trading.md`), interactive strategy style and risk comfort educational dialogs in `SimplifiedTradingControlsWidget`, and plain-English macro status getters (`statusFriendlyTitle`, `statusExplanation`) in `MacroAssessment` | [`docs/agentic-trading.md`](docs/agentic-trading.md), [#344](https://github.com/CIInc/robinhood-options-mobile/issues/344) |
| **v0.62.7** | Shipped ✅ | **Advanced Position Sizing Modes & Pre-Flight Sizing Simulator:** 3-way per-order sizing (`fixedShares`, `targetDollar`, `dynamicRisk`), binary position limits (`maxShares` vs `maxPercent`), global Capital Budget (`totalCapitalBudgetPercent`), interactive pre-flight sizing simulator (`PositionSizingSimulatorWidget`), and non-destructive archetype application | [`docs/agentic-trading.md`](docs/agentic-trading.md), [#345](https://github.com/CIInc/robinhood-options-mobile/issues/345), [#344](https://github.com/CIInc/robinhood-options-mobile/issues/344), [#343](https://github.com/CIInc/robinhood-options-mobile/issues/343) |
| **v0.62.8** | Shipped ✅ | **Reliable Background Cycle Retry on Lease Contention:** Pre-cycle in-process/shared-lease contention returns a retryable task result; cycles that acquire a lease are not replayed | [`docs/agentic-trading.md`](docs/agentic-trading.md) |
| **v0.62.9** | Shipped ✅ | **Pre-Flight "Safe Start" Readiness Wizard & Automated Health Check:** 4-step guided activation flow (`AutoTradingSafeStartWizard`), 5-point live health checks (`AutoTradingReadinessService`) with 1-tap remediation, non-mutating `runDryRunCycle()` simulation, login lifecycle challenge handling, and `automated_buy_trades` Firestore rules | [`docs/agentic-trading.md`](docs/agentic-trading.md), [#345](https://github.com/CIInc/robinhood-options-mobile/issues/345) |
| **v0.62.10** | Shipped ✅ | **5-Stage Trade Lifecycle Timeline, Performance UI Redesign & Macro Overflow Fix:** `TradeLifecycleAudit` & `TradeLifecycleTimelineCard` with signed `bps` fill slippage, `AccountStore.showBalances` masking, actionable `requireApproval` sparkline notifications (`APPROVE_SUBMIT` / `REJECT`), Material 3 `Stats \| History` performance redesign (`TradeExecutionDetailSheet`), and `MacroAssessmentWidget` refresh overflow fix | [`docs/agentic-trading.md`](docs/agentic-trading.md), [#339](https://github.com/CIInc/robinhood-options-mobile/issues/339) |
| **v0.63.0** | In Progress 🚧 (Target: Jan 2027) | **Production Gate, App Check & Security Hardening:** Firebase App Check Production Attestation (`#350` open), Complete Two-Factor Authentication (`#89` ✅), Hardware-Backed Secure Token Storage (`#88` ✅), Code Quality & 0-Warning Gate (`#125` ✅) | [#88](https://github.com/CIInc/robinhood-options-mobile/issues/88), [#89](https://github.com/CIInc/robinhood-options-mobile/issues/89), [#125](https://github.com/CIInc/robinhood-options-mobile/issues/125), [#350](https://github.com/CIInc/robinhood-options-mobile/issues/350) |
| **v0.64.0** | Shipped ✅ (v0.62.13) | **Public.com Brokerage API Integration:** `PublicService` (`IBrokerageService`), Partner OAuth2 PKCE / Secret Key JWT, native `historicdata`, `/history` dividends/interest, crypto, 2–6 leg & `SPX` index options, and preflight buying-power/fee checks feeding `RiskGuard` (`#356`) | [#356](https://github.com/CIInc/robinhood-options-mobile/issues/356) |
| **v0.65.0–v0.66.0** | Shipped ✅ (v0.62.14–v0.62.15) | **Capital Protection & Earnings Intelligence:** Broker-Native Bracket (OTOCO) & OCO Exits & Live Account Pin (`#108`, `#282`), Strategy Drift Monitor & Promotion Gate (`#337`), Automated Earnings Implied vs. Realized Move (`#301`), Earnings Blackout Gate & IV Harvester (`#340`) | [#108](https://github.com/CIInc/robinhood-options-mobile/issues/108), [#282](https://github.com/CIInc/robinhood-options-mobile/issues/282), [#301](https://github.com/CIInc/robinhood-options-mobile/issues/301), [#337](https://github.com/CIInc/robinhood-options-mobile/issues/337), [#340](https://github.com/CIInc/robinhood-options-mobile/issues/340) |
| **v0.67.0–v0.69.0** | Shipped ✅ (v0.68.2–v0.69.0) | **Schwab Parity, Signal Quality & Options Yield:** Schwab Parity (`#138`), Official CPI/PCE via FRED (`#351`), Macro Catalyst Blackout (`#363`), Sector Velocity (`#348`), VIF Heatmap (`#305`), Smart Money vs. Retail (`#336`), Options Yield Harvesting (`#338`), 0DTE GEX & Pin Radar (`#304`), Multi-Leg Expiration Pin Cliff (`#364`) | [#138](https://github.com/CIInc/robinhood-options-mobile/issues/138), [#304](https://github.com/CIInc/robinhood-options-mobile/issues/304), [#305](https://github.com/CIInc/robinhood-options-mobile/issues/305), [#336](https://github.com/CIInc/robinhood-options-mobile/issues/336), [#338](https://github.com/CIInc/robinhood-options-mobile/issues/338), [#348](https://github.com/CIInc/robinhood-options-mobile/issues/348), [#351](https://github.com/CIInc/robinhood-options-mobile/issues/351), [#363](https://github.com/CIInc/robinhood-options-mobile/issues/363), [#364](https://github.com/CIInc/robinhood-options-mobile/issues/364) |
| **v0.70.0** | Shipped ✅ (`v0.70.0+234`, plus post-tag PR #386) | **Real-Time Streaming, Window Attribution & Public.com Options Parity:** Portfolio Chart Drag-Range Selection & Window Attribution (`#384`, PR #383), Public.com Options Chain, Multi-Leg Preview & Order-Replace Parity (`#378`, PR #385), and Robinhood Legend DXLink Real-Time Streamer (`#387`, PR #386 merged post-tag on `main`) | [`docs/robinhood-streaming.md`](docs/robinhood-streaming.md), [`docs/portfolio-window-attribution.md`](docs/portfolio-window-attribution.md), [`docs/public-integration.md`](docs/public-integration.md), [#378](https://github.com/CIInc/robinhood-options-mobile/issues/378), [#384](https://github.com/CIInc/robinhood-options-mobile/issues/384), [#387](https://github.com/CIInc/robinhood-options-mobile/issues/387) |
| **v0.71.0–v0.73.0** | Shipped ✅ (`v0.73.6+268`) | **AI Copilot, Execution Guards, Hedging, Rebalancing, Futures & StatArb:** NL AI Strategy Copilot (`#346`), Notifications (`#354`, `#355`), Live Activities & Widgets (`#365`, `#576`–`#578`), Liquid Glass UI (`#580`), Group Thesis Outcome Tracker (`#366`), Spread Payoff Chart (`#376`), Extended-Hours Spread Guard (`#380`), Catalyst Calendar (`#381`), In-App GitHub Feedback (`#388`), Delta Hedging (`#341`), Gamma Scalping (`#349`), SOR (`#108`), Batch Rebalancing (`#302`), Regime Backtest Calibration (`#377`), Macro Shock Replay (`#379`), Futures Term Structure/Margin (`#67`, `#103`–`#111`), Crypto/Forex Templates (`#116`), Cointegrated Pairs & StatArb (`#342`) | [#67](https://github.com/CIInc/robinhood-options-mobile/issues/67), [#103](https://github.com/CIInc/robinhood-options-mobile/issues/103), [#108](https://github.com/CIInc/robinhood-options-mobile/issues/108), [#116](https://github.com/CIInc/robinhood-options-mobile/issues/116), [#302](https://github.com/CIInc/robinhood-options-mobile/issues/302), [#341](https://github.com/CIInc/robinhood-options-mobile/issues/341), [#342](https://github.com/CIInc/robinhood-options-mobile/issues/342), [#346](https://github.com/CIInc/robinhood-options-mobile/issues/346), [#349](https://github.com/CIInc/robinhood-options-mobile/issues/349), [#354](https://github.com/CIInc/robinhood-options-mobile/issues/354), [#355](https://github.com/CIInc/robinhood-options-mobile/issues/355), [#365](https://github.com/CIInc/robinhood-options-mobile/issues/365), [#366](https://github.com/CIInc/robinhood-options-mobile/issues/366), [#376](https://github.com/CIInc/robinhood-options-mobile/issues/376), [#377](https://github.com/CIInc/robinhood-options-mobile/issues/377), [#379](https://github.com/CIInc/robinhood-options-mobile/issues/379), [#380](https://github.com/CIInc/robinhood-options-mobile/issues/380), [#381](https://github.com/CIInc/robinhood-options-mobile/issues/381), [#388](https://github.com/CIInc/robinhood-options-mobile/issues/388) |
| **v0.74.0** | Planned ⏳ (Target: Q1 2027) | **Options Campaign Ledger, Portfolio X-Ray & Execution Quality:** Wheel & Roll-Campaign Adjusted Cost-Basis Ledger (`#677`), Cross-Account ETF Look-Through & Concentration X-Ray (`#678`), Multi-Broker Execution Quality & Slippage Scorecard (`#680`) | [#677](https://github.com/CIInc/robinhood-options-mobile/issues/677), [#678](https://github.com/CIInc/robinhood-options-mobile/issues/678), [#680](https://github.com/CIInc/robinhood-options-mobile/issues/680) |
| **v0.75.0–v0.77.0** | Planned ⏳ (Target: Q4 2027) | **Multi-Broker Integrations, Quant Security & Platform Expansion:** Alpaca (`#360`, prioritized), Tastytrade, Webull, Tradier, TradeStation, E\*TRADE, Plaid & Market Data (`#15`, `#121`, `#357`–`#362`), E2E Encrypted Notes & Watchlists (`#679`), OpenAPI (`#137`), Security Audit (`#135`), Desktop/Wearables/Education/Docs (`#94`–`#96`, `#119`, `#140`) | [#15](https://github.com/CIInc/robinhood-options-mobile/issues/15), [#94](https://github.com/CIInc/robinhood-options-mobile/issues/94), [#95](https://github.com/CIInc/robinhood-options-mobile/issues/95), [#96](https://github.com/CIInc/robinhood-options-mobile/issues/96), [#119](https://github.com/CIInc/robinhood-options-mobile/issues/119), [#121](https://github.com/CIInc/robinhood-options-mobile/issues/121), [#135](https://github.com/CIInc/robinhood-options-mobile/issues/135), [#137](https://github.com/CIInc/robinhood-options-mobile/issues/137), [#357](https://github.com/CIInc/robinhood-options-mobile/issues/357), [#358](https://github.com/CIInc/robinhood-options-mobile/issues/358), [#359](https://github.com/CIInc/robinhood-options-mobile/issues/359), [#360](https://github.com/CIInc/robinhood-options-mobile/issues/360), [#361](https://github.com/CIInc/robinhood-options-mobile/issues/361), [#362](https://github.com/CIInc/robinhood-options-mobile/issues/362), [#679](https://github.com/CIInc/robinhood-options-mobile/issues/679) |

---

## Planned Enhancements 🚀

RealizeAlpha follows **Semantic Versioning (`MAJOR.MINOR.PATCH`)** for planned work:
- **Patch (`0.MINOR.PATCH`)**: Bug fixes, reliability hardening, UI polish, and security patches.
- **Minor (`0.MINOR.0`)**: Focused, cohesive feature slices (typically 2–6 related items) that can ship independently.
- **Major / Exploratory (`v1.0.0+`)**: Fundamental architecture shifts or regulatory-bound research horizons.

*(All completed `v0.62.x` items—including Strategy Archetypes `#343`, Progressive Disclosure `#344`, Advanced Position Sizing, Dynamic ATR Stops `#347`, Safe Start Wizard `#345`, and Trade Lifecycle Timeline `#339`—are recorded under [Completed Features ✅](#completed-features-).)*

---

### v0.63.0: Production Gate, App Check & Security Hardening (Target: Jan 2027)

- [ ] **Firebase App Check Production Attestation & Enforcement Transition (Target Due Date: January 21, 2027)** ([#350](https://github.com/CIInc/robinhood-options-mobile/issues/350)):
  - Transition Firebase Vertex AI / Agent Platform (`firebase_ai`) from temporary monitoring to full hardware-backed device attestation prior to the January 21, 2027 enforcement deadline.
  - Implement Apple App Attest with DeviceCheck fallback (`AppleAppAttestWithDeviceCheckFallbackProvider()`) for iOS/macOS production builds with registered Apple Developer `.p8` signing keys and Team IDs in Firebase Console.
  - Link Google Cloud Project `realizealpha` to Google Play Integrity API and register release signing SHA-256 certificate fingerprints in Firebase Console.
  - Establish friction-free local developer/simulator workflows using Xcode Scheme launch arguments (`-FIRDebugTestingToken <DEBUG_TOKEN>`) and registered debug tokens.
  - Track verified vs. unverified request ratios in Firebase App Check API metrics until reaching $\ge 99\%$ verified traffic before toggling production enforcement.
- [x] **Complete Two-Factor Authentication** ([#89](https://github.com/CIInc/robinhood-options-mobile/issues/89)): Complete TOTP setup, SMS backup and recovery codes, and trusted-device flows.
- [x] **Hardware-Backed Secure Token Storage** ([#88](https://github.com/CIInc/robinhood-options-mobile/issues/88)): Enforce platform hardware-backed key / Secure Enclave guarantees and verification checks beyond baseline `flutter_secure_storage` Keychain/Keystore storage.
- [x] **Code Quality & Maintenance** ([#125](https://github.com/CIInc/robinhood-options-mobile/issues/125)):
  - Complete Dart 3 migration, resolve remaining deprecated member uses, and enforce zero warnings in static analysis.

---

### v0.64.0: Public.com Brokerage API Integration (Target: Feb 2027)

- [x] **Public.com Brokerage API Integration** ([#356](https://github.com/CIInc/robinhood-options-mobile/issues/356)):
  - Integrate the [Public.com Trading API](https://public.com/api/docs/quickstart) (`PublicService` implementing `IBrokerageService` and `BrokerageSource.public`) using Partner OAuth (with secret-key-to-JWT exchange fallback) stored exclusively in `SecureTokenStorage`.
  - Sync accounts, buying power, multi-asset positions, market data quotes, 2–6 leg & index (`SPX`) option chains/Greeks, and preflight buying-power/fee checks feeding `RiskGuard` before order execution.

---

### v0.65.0: Auto-Trade Capital Protection & Live Account Pinning (Target: Mar 2027)

- [x] **Broker-Native Bracket (OTOCO) & One-Cancels-Other (OCO) Exit Protection Orders & Authoritative Account Pinning** ([#108](https://github.com/CIInc/robinhood-options-mobile/issues/108), [Tracking: #282](https://github.com/CIInc/robinhood-options-mobile/issues/282)):
  - Attach simultaneous Take-Profit Limit and Stop-Loss exit brackets at order entry or pair existing position exits as OCO orders with live Risk:Reward preview and native Schwab conditional order routing.
  - Enforce explicit authoritative live account pinning (`liveAccountPin`) in `AgenticTradingConfig` when multiple brokerages (Robinhood and Schwab) are linked, ensuring orders execute strictly through the user's chosen primary brokerage rather than arbitrary routing.
  - Eliminate vulnerable client-polling TP/SL exits by deploying broker-native stop orders on Robinhood and atomic OTOCO simulated resting orders in the Cloud Functions paper orders engine.
- [x] **Strategy Backtest-to-Paper-to-Live Execution Drift Monitor & Promotion Readiness Gate** ([#337](https://github.com/CIInc/robinhood-options-mobile/issues/337), [Tracking: #282](https://github.com/CIInc/robinhood-options-mobile/issues/282), [#137](https://github.com/CIInc/robinhood-options-mobile/issues/137)):
  - Compare realized Paper and Live auto-trading win rate, profit factor, average fill slippage, and max drawdown in `AgenticTradingPerformanceWidget` against the active strategy template's walk-forward backtest baseline.
  - Enforce a configurable Paper-to-Live Promotion Readiness Gate in `AgenticTradingSettingsWidget` (requiring $\ge 25$ completed simulated trades, Profit Factor $\ge 1.35$, Win Rate $\ge 50\%$, and Max Drawdown $\le 10\%$, with an explicit 2-step user safety override).
  - Require the user to pin an authoritative live account (`liveAccountPin`) when enabling Live auto-trading, preventing accidental cross-broker order dispersion while preserving multi-broker balance awareness.
  - Support an optional `autoDemoteToPaperOnDrift` safeguard in `AgenticTradingProvider` that automatically reverts live execution to simulated Paper mode if realized live drawdown or win-rate degradation breaches $2\sigma$ of walk-forward expectation.

---

### v0.66.0: Earnings Risk & Volatility Intelligence (Target: Q2 2027)

- [x] **Automated Earnings Implied Move vs. Historical Realized Move & Straddle Mispricing Analyzer** ([#301](https://github.com/CIInc/robinhood-options-mobile/issues/301), [Tracking: #118](https://github.com/CIInc/robinhood-options-mobile/issues/118), [#137](https://github.com/CIInc/robinhood-options-mobile/issues/137), [docs](docs/earnings-implied-move.md)):
  - Display ATM straddle implied move ($0.84 \times \text{straddle price}$) and expected price range for equities with earnings dates within 30 days.
  - Correlate historical earnings dates with daily bars over prior 8–12 quarters to compute average actual 1-day move, max move, and volatility crush frequency.
  - Surface an Earnings Implied Move Card in `OptionChainWidget` and stock detail pages with historical IV crush metrics and expected value indicators.
- [x] **Automated Earnings Blackout Gate & Pre-Earnings IV Expansion Harvester** ([#340](https://github.com/CIInc/robinhood-options-mobile/issues/340), [Tracking: #301](https://github.com/CIInc/robinhood-options-mobile/issues/301), [#137](https://github.com/CIInc/robinhood-options-mobile/issues/137), [docs](docs/earnings-implied-move.md)):
  - Automatically pause automated equity entries for symbols with corporate earnings announcements within a configurable pre-earnings window (default: 3–5 days) to eliminate binary gap and IV crush risk.
  - Surface an opt-in Pre-Earnings IV Expansion Harvester strategy entering calendar or straddle positions 10–14 days prior to earnings and closing them 24 hours before the release.

---

### v0.67.0: Schwab Parity (Target: Q2 2027)

- [x] **Schwab Market-Data & Order-Lifecycle Parity** ([#138](https://github.com/CIInc/robinhood-options-mobile/issues/138)): Complete the remaining quote, OHLCV, fundamentals, movers, order-preview, margin-check, and in-flight replacement coverage.

---

### v0.68.0: Signal Quality & Macro Intelligence (Target: Q2 2027)

- [x] **Official Macroeconomic Ingestion: Government CPI & PCE via FRED API / Gemini Macro Callable** ([#351](https://github.com/CIInc/robinhood-options-mobile/issues/351), [Tracking: #137](https://github.com/CIInc/robinhood-options-mobile/issues/137)):
  - Ingest official headline CPI YoY (`CPIAUCSL`), Core CPI YoY (`CPILFESL`), and Core PCE (`PCEPILFE`) directly from St. Louis Fed FRED or a dedicated Gemini Macro Callable.
  - Cache monthly releases in Firestore under `macroAssessment/officialInflation` with 30-day TTL.
  - Surface official government inflation statistics and last-release timestamps alongside market-implied TIPS Breakeven expectations in `MacroAssessmentDashboardWidget` and `MacroAssessmentWidget`.
- [x] **Scheduled Macro Catalyst Blackout & Pre-Event Volatility Guard (FOMC, CPI, PCE, NFP & OPEX)** ([#363](https://github.com/CIInc/robinhood-options-mobile/issues/363), [Tracking: #340](https://github.com/CIInc/robinhood-options-mobile/issues/340), [#351](https://github.com/CIInc/robinhood-options-mobile/issues/351)):
  - Pause new automated BUY entries across a configurable pre/post-event window (default: `-60m` to `+30m`) around scheduled Tier-1 market-wide catalysts (8:30 AM ET CPI/PCE/NFP prints, 2:00 PM ET FOMC decisions & press conferences, and Triple Witching OPEX) to prevent liquidity-vacuum whipsaws.
  - Surface provenance-stamped Eastern Time countdown hazard badges in `PortfolioAlertService` (Action Center), `AutomatedTradingApprovalsWidget`, `MacroAssessmentWidget`, and `MacroAssessmentDashboardWidget`.
- [x] **Cross-Asset Market Breadth & Sector Velocity Pre-Entry Gate** ([#348](https://github.com/CIInc/robinhood-options-mobile/issues/348), [Tracking: #137](https://github.com/CIInc/robinhood-options-mobile/issues/137)):
  - Compute sector ETF relative momentum (5-day and 20-day return vs. SPY) and breadth metrics across the 11 major SPDR sector ETFs.
  - In `agentic-trading.ts` and `AgenticTradingProvider`, evaluate sector momentum before qualifying individual stock proposals, suppressing BUY proposals in decaying sectors and prioritizing leading sectors.
  - Display a Sector Alignment Badge (`Sector Leading 🟢`, `Sector Neutral ⚪`, `Sector Lagging 🔴`) in the Pending Approvals review interface.
- [x] **Multi-Indicator Signal Collinearity & Alpha Redundancy Heatmap** ([#305](https://github.com/CIInc/robinhood-options-mobile/issues/305), [Tracking: #137](https://github.com/CIInc/robinhood-options-mobile/issues/137)):
  - Compute pairwise Pearson correlation matrix and Variance Inflation Factor (VIF) across all 19 technical indicators over historical bars.
  - Group indicators into 5 orthogonal clusters (Trend, Momentum, Volatility, Volume, Structure) and apply VIF weighting in `agentic-trading.ts` so collinear oscillators do not artificially inflate signal confidence.
  - Surface an interactive $19 \times 19$ Factor Collinearity Heatmap in `BacktestingWidget` and `MacroAssessmentDashboardWidget`.
  - Warn when strategy indicators have correlation $> 0.80$ to eliminate redundant oscillator/trend signals and prevent curve-fitting.
- [x] **Institutional "Smart Money" vs. Retail Positioning Divergence Heatmap & Multi-Signal Convergence Scorer** ([#336](https://github.com/CIInc/robinhood-options-mobile/issues/336), [Tracking: #137](https://github.com/CIInc/robinhood-options-mobile/issues/137), [docs](docs/smart-money-divergence.md)):
  - Contrast normalized institutional/insider flow (13F whale accumulation, SEC Form 4 open-market cluster buys, Congressional STOCK Act disclosures, unusual options sweeps) against Retail Net Buy/Sell Order Flow across portfolio and watchlist symbols.
  - Compute a deterministic Multi-Signal Convergence Score when $\ge 2$ independent institutional datasets align within a rolling 30-day window, with explicit filing-lag provenance badges (`T+0` Options Sweep, `T+2` Form 4, `T+30` STOCK Act, `T+45` 13F).
  - Integrate institutional-vs-retail divergence into `FactorAlignmentService` and `PortfolioAlertService`.

---

### v0.69.0: Options Yield & 0DTE Analytics (Target: Q2 2027)

- [x] **Automated Systematic Options Yield Harvesting (Covered Calls & Cash-Secured Puts)** ([#338](https://github.com/CIInc/robinhood-options-mobile/issues/338), [Tracking: #109](https://github.com/CIInc/robinhood-options-mobile/issues/109), [#137](https://github.com/CIInc/robinhood-options-mobile/issues/137), [docs](docs/options-yield-harvesting.md)):
  - Scan held equity inventory ($\ge 100$ shares) for technical overbought extremes ($RSI > 70$) to automatically write delta $0.20-0.30$ covered calls ($21-45$ DTE, annualized yield $\ge 12\%$).
  - Systematically evaluate cash-secured put (CSP) writing at key support / Pivot levels on qualified BUY setups when cash balance supports full assignment.
  - Enforce automated defensive roll triggers if short legs are tested, integrating with the Multi-Leg Options Defense Playbook.
- [x] **Intraday 0DTE Volatility, Net Dealer GEX & Pin Magnetism Radar** ([#304](https://github.com/CIInc/robinhood-options-mobile/issues/304), [Tracking: #134](https://github.com/CIInc/robinhood-options-mobile/issues/134), [#137](https://github.com/CIInc/robinhood-options-mobile/issues/137), [docs](docs/zero-dte-gex-radar.md)):
  - Isolate 0DTE/1DTE options contracts to compute real-time strike-by-strike Gamma Exposure (GEX) and intraday Zero Gamma / Gamma Flip levels.
  - Pinpoint the 4:00 PM Pin Magnet Strike (highest gamma concentration and open interest driving market-maker hedging compression).
  - Track intraday Charm decay and expected market-maker re-hedging flows over 1–3 hour windows with 250ms stream throttling.
- [x] **Multi-Leg Options Expiration "Pin Cliff" & Weekend Assignment Margin Simulator** ([#364](https://github.com/CIInc/robinhood-options-mobile/issues/364), [Tracking: #271](https://github.com/CIInc/robinhood-options-mobile/issues/271), [#304](https://github.com/CIInc/robinhood-options-mobile/issues/304), [docs](docs/pin-cliff-simulator.md)):
  - Scan multi-leg spreads (verticals, iron condors, butterflies, calendars) within `<= 3 DTE` for `[Short Strike, Long Strike]` Friday 4:00 PM ET pin-cliff zones where the short leg assigns into unhedged weekend share obligations while the long protective wing expires worthless.
  - Project Monday-open Reg-T margin shock and buying-power deficit in `OptionDefensePlaybookWidget` and `PortfolioAlertService` with 1-tap `Close Spread` / `Roll Spread` defense routing.

---

### v0.70.0: Real-Time Streaming, Window Attribution & Public.com Options Parity (Shipped Dec 2026)

*(Tagged `v0.70.0+234` with PR #383 and PR #385; PR #386 merged immediately post-tag on `main` for inclusion in the next patch release.)*

- [x] **Robinhood Legend DXLink Real-Time WebSocket Streamer** ([#387](https://github.com/CIInc/robinhood-options-mobile/issues/387), [PR #386](https://github.com/CIInc/robinhood-options-mobile/pull/386), [`docs/robinhood-streaming.md`](docs/robinhood-streaming.md)):
  - Foreground DXLink WebSocket streaming (`RobinhoodStreamerService`) for equities, options (`Quote`/`Trade`/`Greeks`), futures (`:EXCHANGE` normalized), 24/7 crypto (`:CXBITS`), and `{=5m}` candles with `const Uuid().v4()` session IDs, OAuth upgrade vs. DXLink `AUTH` token separation, `250ms` per-symbol throttling, bounded reconnect backoff, and `pauseAll`/`resumeAll` lifecycle hooks.
  - Drift-free REST-anchored `Trade`-only portfolio deltas (`1 Hz` coalesced, `5%` outlier guard, `adjustedOpenEquity` synced, spurious `Equity` legend hidden), live updates across all position stores (`InstrumentPositionStore`, `OptionPositionStore`, `FuturesPositionStore`, `ForexHoldingStore`), unified **Refresh Market Data** master switch with adaptive `60s`/`15s` REST reconciliation, shared `activeInstance` on detail screens, `AccountStore.showBalances` masking on the status dot, and local timezone alignment for `1H`/`1D` performance charts.

- [x] **Portfolio Chart Drag-Range Selection & Window Attribution ("Why it moved?")** ([#384](https://github.com/CIInc/robinhood-options-mobile/issues/384), [PR #383](https://github.com/CIInc/robinhood-options-mobile/pull/383), [`docs/portfolio-window-attribution.md`](docs/portfolio-window-attribution.md)):
  - Zero-latency horizontal drag-range selection aligned to `TimeSeriesChart`'s `domainAxis` bounds (`_DomainResolverChartBehavior`), with shaded range highlight band and live header delta.
  - On-device attribution across Stocks & ETFs (intra-window/closed order reconstruction), Options (`100x`), Futures (contract multipliers, 24/7), Crypto (24/7), Dividends, Interest, `SPY` benchmark comparison, Eastern-to-UTC conversion, previous-close anchoring, per-asset-class Reconciliation subtotals, `AccountStore.showBalances` masking, tap-through navigation, and privacy-preserving AI Summary.

- [x] **Public.com Options Chain, Multi-Leg Preview & Order-Replace Parity** ([#378](https://github.com/CIInc/robinhood-options-mobile/issues/378), [PR #385](https://github.com/CIInc/robinhood-options-mobile/pull/385), [Tracking: #138](https://github.com/CIInc/robinhood-options-mobile/issues/138), [docs](docs/public-integration.md)):
  - Extend `PublicService` behind `IBrokerageService` with options chain/Greeks retrieval (`getOptionInstrumentByIds`, `refreshOptionMarketData`, `getStrategyOptionChain`), pre-submit single/multi-leg order preview (`previewSingleLegOptionsOrder`, `previewMultiLegOptionsOrder`), and typed order-replace parity (`replaceEquityOrder`, `replaceOptionOrder`, `replaceOrder` with preflight `RiskGuard` + `RiskCircuitBreakerService` enforcement).

---

### v0.71.0: AI Strategy Copilot, Execution Guards & UX Polish (Target: Q3 2027)

- [x] **Natural Language AI Strategy Copilot & Instant Mini-Backtest Tuning** ([#346](https://github.com/CIInc/robinhood-options-mobile/issues/346), [Tracking: #84](https://github.com/CIInc/robinhood-options-mobile/issues/84), [#109](https://github.com/CIInc/robinhood-options-mobile/issues/109)):
  - Conversational Gemini-powered strategy designer translating plain-English trader requests into strictly validated `TradeStrategyConfig` schemas with parameter diff cards.
  - Run instant on-device 60-day mini-backtests over cached S&P 500 bars to provide immediate win rate, profit factor, and drawdown feedback before applying.
- [x] **Trade Notification Context & Quick Controls** ([#355](https://github.com/CIInc/robinhood-options-mobile/issues/355), [docs](docs/trade-signal-notifications.md)): Add fast access to notification preferences and privacy-safe, selected-account exposure context in the in-app notification experience; keep sensitive holdings and balances out of lock-screen payloads.
- [x] **Notification Delivery Observability & Content Experiments** ([#354](https://github.com/CIInc/robinhood-options-mobile/issues/354), [docs](docs/trade-signal-notifications.md)): Add bounded aggregate delivery outcomes (`notification_delivery_metrics`, 30-day rolling TTL + daily pruning) distinguishing provider acceptance/queue writes from device display, admin diagnostic callable `getNotificationDeliveryHealth` + non-UI Dart model/service, strict server-write-only Firestore rules, and deterministic copy-only content experiments with opt-out and global kill switch.
- [x] **Mobile UX & Platform-Specific Improvements** ([#117](https://github.com/CIInc/robinhood-options-mobile/issues/117), [docs](docs/mobile-ux.md)): Added `AdaptiveNavigationShell` / `AdaptiveLayoutPolicy` (`<720px` floating Liquid Glass `NavigationBar`, `720–1023px` compact `NavigationRail`, `>=1024px` extended `NavigationRail` with `GlobalKey` state preservation across rotations), centralized `AppHaptics` helper wired to tab/rail switches and FAB taps, iOS Home Screen Quick Actions (`UIApplicationShortcutItems` + `AppDelegate.performActionFor`) routing `realizealpha://search` and `realizealpha://approvals`, documented existing Siri `AppShortcutsProvider` (`PortfolioWidgetIntents.swift`), and added `test/mobile_ux_adaptive_test.dart`.
- [x] **iOS 26 Liquid Glass Interface Updates (App Icon, Navigation, Tab Bars & Translucent Surfaces)** ([#580](https://github.com/CIInc/robinhood-options-mobile/issues/580), [Tracking: #117](https://github.com/CIInc/robinhood-options-mobile/issues/117), [docs](docs/liquid-glass-ui.md)):
  - Added adaptive `LiquidGlassPolicy` and `LiquidGlassSurface` (iOS/macOS `BackdropFilter` blur + specular hairline rim, automatic opaque Material 3 fallback on Android and `MediaQuery.highContrast`), `extendBody: true` floating `62px` concentric glass capsule bottom `NavigationBar`, glass **`Ask Market Assistant`** FAB, `LiquidGlassSurface.floatingNavBarClearance` bottom scroll clearance in `home_widget.dart`, concentric Light/Dark `bottomSheetTheme` (`28px`) / `dialogTheme` (`24px`) / `appBarTheme` in `main.dart`, iOS Dark & Tinted `1024×1024` app icon variants in `AppIcon.appiconset`, and unit/widget tests (`test/liquid_glass_surface_test.dart`).
- [x] **Comprehensive Widget Test Coverage** ([#90](https://github.com/CIInc/robinhood-options-mobile/issues/90), [docs](docs/widget-testing.md)): 290+ automated test files integrated with CI (`software-factory-verify.yml` and 2-shard `cd.yml`), expanded with `test/accessibility_guidelines_test.dart` (`meetsGuideline` tap-target, label, and contrast checks plus `WelcomeWidget` narrow-viewport overflow fixes) and `test/golden_liquid_glass_test.dart` (macOS golden baselines for `LiquidGlassSurface`).
- [x] **Privacy-Safe Lock-Screen, Dynamic Island & Home Widget Suite (Balance Masking + Auto-Trade Live Activities)** ([#365](https://github.com/CIInc/robinhood-options-mobile/issues/365), [Tracking: #117](https://github.com/CIInc/robinhood-options-mobile/issues/117), [#355](https://github.com/CIInc/robinhood-options-mobile/issues/355), [docs](docs/home-widgets.md), [docs](docs/ios-live-activities-and-dynamic-island.md)):
  - Enforce `AccountStore.showBalances` masking (`%`-only mode and instant App Group dollar scrubbing) across `HomeWidgetService` and `LiveActivityService` (plus `PortfolioWidget.swift`, `LiveActivityManager.swift`, and `PortfolioWidgetLiveActivity.swift`), and add `autoTradeAtrStop` / `zeroDteCountdown` Live Activity session foundations.
- [x] **iOS Widgets & Live Activities Phase A: Market-Hours Badge, Lock-Screen Accessories & Extra Sessions** ([#576](https://github.com/CIInc/robinhood-options-mobile/issues/576), [Tracking: #117](https://github.com/CIInc/robinhood-options-mobile/issues/117), [Depends on: #365](https://github.com/CIInc/robinhood-options-mobile/issues/365), [docs](docs/home-widgets.md), [docs](docs/ios-live-activities-and-dynamic-island.md)):
  - Added `market_status` / `last_updated` stale-data pills (`computeMarketStatus()` + `syncMarketStatus()`), `.accessoryCircular` / `.accessoryRectangular` / `.accessoryInline` Lock Screen widgets in `PortfolioWidget.swift`, and `pendingApproval` / `comboSpread` Live Activity session kinds.
- [x] **iOS Widgets Phase B: Interactive `AppIntents` & Per-Widget Configuration** ([#577](https://github.com/CIInc/robinhood-options-mobile/issues/577), [Tracking: #117](https://github.com/CIInc/robinhood-options-mobile/issues/117), [Depends on: #365](https://github.com/CIInc/robinhood-options-mobile/issues/365), [docs](docs/home-widgets.md)):
  - Added iOS 17+ `PortfolioWidgetIntents.swift` (`ToggleBalanceMaskIntent`, `SnoozeTrailingStopIntent`, `CycleWatchlistSymbolIntent`, `PortfolioWidgetConfigurationIntent`), wired the 1-tap eye toggle into `PortfolioWidget`, and added `HomeWidgetService.syncWidgetConfiguration()` / snooze helpers.
- [x] **Android Home Screen Widgets Parity (Portfolio, Watchlist, Trade Signals)** ([#578](https://github.com/CIInc/robinhood-options-mobile/issues/578), [Tracking: #117](https://github.com/CIInc/robinhood-options-mobile/issues/117), [Depends on: #365](https://github.com/CIInc/robinhood-options-mobile/issues/365), [docs](docs/home-widgets.md)):
  - Upgraded `PortfolioWidget.kt` (balance masking, market-hours pill, stale timestamp, `realizealpha://portfolio`), added dedicated `WatchlistWidget.kt` and `TradeSignalsWidget.kt` with `widget_list.xml` and dark-mode `widget_background.xml`, registered all 3 receivers in `AndroidManifest.xml`, and routed `HomeWidgetService.updateTradeSignals` to `TradeSignalsWidget`.
- [x] **Investor Groups 2.0 Verifiable `%`-Only Thesis Outcome Tracker & 1-Tap Paper/Backtest Replay** ([#366](https://github.com/CIInc/robinhood-options-mobile/issues/366), [Tracking: #31](https://github.com/CIInc/robinhood-options-mobile/issues/31), [#76](https://github.com/CIInc/robinhood-options-mobile/issues/76), [docs](docs/thesis-outcome-tracker.md)):
  - Added optional structured thesis fields (`entryReferencePrice`, `entryTimestamp`, `spyEntryPrice`, `targetPercent`, `invalidationPercent`, `strategyTemplateJson`) on `GroupAnalysisPost`, pure `%`-only `ThesisOutcomeTrackerService` (*Active*, *Target Reached*, *Invalidated*, *Expired*, directional bearish math, `SPY`-relative `%` alpha, stale-quote provenance), `320px`-safe `ThesisOutcomeTrackerCard`, and read-only 1-tap `Test in Backtest` replay (`BacktestingWidget`) in `InvestorGroupAnalysisBoardWidget` without mutating `AgenticTradingConfig` (`test/thesis_outcome_tracker_test.dart`).
- [x] **Interactive Multi-Leg Payoff, Theta Curve & Pin-Cliff Visual Chart** ([#376](https://github.com/CIInc/robinhood-options-mobile/issues/376), [docs](docs/pin-cliff-simulator.md)):
  - Build `SpreadPayoffChartWidget` plotting expiration vs. $T+0$ Black-Scholes payoff curves across strikes with shaded `[Short Strike, Long Strike]` pin-cliff zones inside `MultiLegSpreadBuilderSheet` and `OptionDefensePlaybookWidget`.
- [x] **Extended-Hours Bid-Ask Spread & Overnight Gap-Risk Execution Guard** ([#380](https://github.com/CIInc/robinhood-options-mobile/issues/380), [PR #389](https://github.com/CIInc/robinhood-options-mobile/pull/389), [docs](docs/risk-circuit-breakers.md)):
  - Add reusable spread-width `%` warning badges and configurable max-spread guardrails in `TradeInstrumentWidget` and `OptionChainWidget` alongside `RiskCircuitBreakerService`.
- [x] **Unified Ex-Dividend, Earnings Blackout & Short-Option Assignment Calendar** ([#381](https://github.com/CIInc/robinhood-options-mobile/issues/381), [PR #589](https://github.com/CIInc/robinhood-options-mobile/pull/589), [docs](docs/catalyst-calendar.md)):
  - Month-scoped interactive Month Calendar grid & chronological on-device catalyst timeline (`CatalystCalendarService`, `CatalystCalendarWidget`, wired into the **Action Center** footer row) combining ex-dividend & payable dates (`DividendStore`), earnings blackouts, `<= 3 DTE` short-option/pin-cliff expirations, List View `All Expirations` toggle, futures expirations / First Notice Dates (`FuturesPositionStore`), and Tier-1 US macro catalysts (`MacroEventBlackoutService`), with color-coded event kinds (`_catalystKindColor`), `Next position event` jump link, row-level sub-routes & macro detail sheet, and 1-tap `Roll Ahead of Ex-Div` / `Defense Playbook` routing (aggregate-mode blocked, `AccountStore.showBalances` masked, `320px`-safe).
- [x] **Submit Issue / Request Feature — GitHub Integration** ([#388](https://github.com/CIInc/robinhood-options-mobile/issues/388), [docs](docs/github-feedback.md)):
  - Added an in-app **Support & Feedback** card in `UserWidget` launching `GithubFeedbackWidget` (`GitHubFeedbackService`) with Bug Report / Feature Request selection, explicit opt-in sanitized app/device metadata with inline privacy preview (zero credentials, emails, or account/balance data), `submitGitHubIssue` Cloud Function (`functions/src/github-feedback.ts`) using `GITHUB_TOKEN` from Secret Manager with auth/input validation and per-user Firestore rate limiting (`feedback_rate_limits` / `feedback_submissions` server-write-only rules), and graceful `url_launcher` fallback to pre-filled GitHub issue URLs.

---

### v0.72.0: Portfolio Hedging & Smart Order Routing (Target: Q3 2027)

- [x] **Autonomous Portfolio Delta-Neutral Hedging & Tail-Risk Armor** ([#341](https://github.com/CIInc/robinhood-options-mobile/issues/341), [Tracking: #303](https://github.com/CIInc/robinhood-options-mobile/issues/303), [#335](https://github.com/CIInc/robinhood-options-mobile/issues/335), [#158](https://github.com/CIInc/robinhood-options-mobile/issues/158), [docs](docs/tail-risk-armor.md)): Added deterministic $O(1)$ on-device `PortfolioTailRiskHedgerService` (`TailRiskArmorConfig`, `SPY` put debit spread / `SH` inverse ETF fallback, `maxHedgingBudgetPercent` cap, regime-driven unwind, hysteresis cooldown, `validateHedgeOrder` blocking naked short options) and `TailRiskArmorStatusCard` inside `RiskSectionPage` with fail-closed `AccountStore.showBalances` masking, `320px`-safe layout, and unit/widget tests (`test/portfolio_tail_risk_hedger_test.dart`).
- [x] **Automated Options Gamma Scalping & Dynamic Delta Rebalancing** ([#349](https://github.com/CIInc/robinhood-options-mobile/issues/349), [Tracking: #335](https://github.com/CIInc/robinhood-options-mobile/issues/335), [#341](https://github.com/CIInc/robinhood-options-mobile/issues/341), [docs](docs/gamma-scalping.md)): Added deterministic on-device `GammaScalpingService` (`GammaScalpConfig`, `GammaScalpLedgerEntry`, `±25 Δ` rebalance threshold → `±5 Δ` neutral band, max-round-trips & PDT guards, live circuit-breaker block vs. paper bypass, `.isFinite` guards) and `GammaScalpLedgerCard` inside `RiskSectionPage` with fail-closed `AccountStore.showBalances` masking, `320px`-safe `Wrap` layout, Demo Mode screenshot, and unit/widget tests (`test/gamma_scalping_service_test.dart`).
- [x] **Smart Order Routing (SOR) & Cross-Broker Margin & Borrow Optimizer** ([#108](https://github.com/CIInc/robinhood-options-mobile/issues/108), [docs](docs/smart-order-routing.md)): Added deterministic on-device `SmartOrderRouterService` (margin APR, short borrow fee, sweep cash yield, buying-power & auth disqualification, authoritative `liveAccountPin` override, `.isFinite` guards) and `SmartOrderRouterCard` with fail-closed `AccountStore.showBalances` masking, flush-right `info_outline` button, `320px`-safe layout, and unit/widget tests (`test/smart_order_router_test.dart`).
- [x] **Multi-Account Batch Rebalancing Order Pad & Cross-Broker Allocation Executor** ([#302](https://github.com/CIInc/robinhood-options-mobile/issues/302), [Tracking: #108](https://github.com/CIInc/robinhood-options-mobile/issues/108), [#277](https://github.com/CIInc/robinhood-options-mobile/issues/277), [docs](docs/rebalance-order-pad.md)): Added deterministic on-device `RebalanceOrderPlannerService` (sell-first sequencing, cash reserve + fee deduction, min-trade/min-share filters, on-device HIFO tax-lot selection, unique IDs, staggered sequential execution with immediate abort on rejection) and `RebalanceExecutionSheet` wired into `RebalancingWidget` (**Stage Orders**), with masked account labels, aggregate/auth/circuit-breaker blocks, fail-closed `AccountStore.showBalances` masking, `320px`-safe `Wrap` rows, and unit/widget tests (`test/rebalance_order_planner_test.dart`).
- [x] **GEX, Smart-Money & Earnings-Blackout Regime Backtest Calibration** ([#377](https://github.com/CIInc/robinhood-options-mobile/issues/377), [Tracking: #137](https://github.com/CIInc/robinhood-options-mobile/issues/137), [docs](docs/regime-backtest-calibration.md)): Added optional `enableGexGammaFlipGate`, `enableSmartMoneyGate`, and `enableEarningsBlackoutGate` toggles across `functions/src/backtesting.ts` (`evaluateRegimeEntryGates` in $O(1)$ space with monotonic earnings cursor & baseline delta attribution), `TradeStrategyConfig`, `RegimeGateCalibration`, `BacktestingProvider`, and `BacktestingWidget` (`RegimeGateTogglesSection` + `RegimeGateCalibrationCard`), with Jest (`12/12`) and Flutter (`11/11`) tests.
- [x] **Portfolio-Wide Historical Macro Shock Replay (Equity + Options + Futures)** ([#379](https://github.com/CIInc/robinhood-options-mobile/issues/379), [Tracking: #303](https://github.com/CIInc/robinhood-options-mobile/issues/303), [docs](docs/macro-shock-replay.md)): Deterministic on-device stress replay engine (`MacroShockReplayService`) and `MacroShockReplayCard` inside `RiskSectionPage` (`FeatureBundle.advancedResearch`) aggregating equity, option (bounded Greek Taylor & spread-width clamping, `0.0` long-option margin), and futures (CME root normalization, stress margin multipliers) P&L across 5 historical macro regimes, with fail-closed `AccountStore.showBalances` masking, consolidated `Semantics`, `320px`-safe layout, and unit/widget tests (`test/macro_shock_replay_test.dart`).

---

### v0.73.0: Futures, Crypto & Forex Expansion (Target: Q3/Q4 2027)

- [x] **Futures Contract Roll Assistant, Term Structure & Contango/Backwardation Analyzer** ([#103](https://github.com/CIInc/robinhood-options-mobile/issues/103), [#104](https://github.com/CIInc/robinhood-options-mobile/issues/104), [#105](https://github.com/CIInc/robinhood-options-mobile/issues/105), [docs](docs/futures-term-structure.md)): Added deterministic on-device `FuturesTermStructureService` (contango/backwardation/flat detection, annualized roll yield, First Notice & expiration urgency thresholds, guided calendar roll actions, non-finite guards) and `FuturesTermStructureCard` with term-structure bar strip, flush-right `info_outline` button, fail-closed `AccountStore.showBalances` masking, `320px`-safe layout, and unit/widget tests (`test/futures_term_structure_test.dart`).
- [x] **Futures SPAN Margin Health, Liquidation Distance & Intraday Seasonality Analytics** ([#67](https://github.com/CIInc/robinhood-options-mobile/issues/67), [#106](https://github.com/CIInc/robinhood-options-mobile/issues/106), [#111](https://github.com/CIInc/robinhood-options-mobile/issues/111), [docs](docs/futures.md)):
  - Enhanced `FuturesMarginRiskService` and `FuturesMarginRiskCard` with effective notional leverage, per-contract estimated liquidation price (long/short), conservative 1-day 95% parametric VaR & Expected Shortfall (CVaR), deterministic monthly seasonality/volatility/session profiles, fail-closed `AccountStore.showBalances` masking across all dollar fields, enriched `Semantics`, `320px`-safe `Wrap` layout, and unit/widget tests (`test/futures_margin_risk_test.dart`).
- [x] **Reusable Crypto & Forex Order Templates** ([#116](https://github.com/CIInc/robinhood-options-mobile/issues/116)): Hardened `TradeForexWidget` template sheet & application with current-symbol prioritization and `Current` badge, `TIF` subtitle display, empty state, strict `orderType`/`timeInForce` validation, cross-symbol & Market stale-price reset to live quotes, `AccountStore.showBalances` masking on Buying Power, and widget tests (`test/trade_forex_templates_test.dart`).

---

### v0.74.0: Options Campaign Ledger, Portfolio X-Ray & Execution Quality (Target: Q1 2027)

- [ ] **Options Wheel & Roll-Campaign Adjusted Cost-Basis Ledger** ([#677](https://github.com/CIInc/robinhood-options-mobile/issues/677)):
  - Add pure Dart `OptionCampaignLedgerService` chaining linked stock lots, CSPs, covered calls, rolled option orders, and dividend credits by underlying ticker into open/closed campaigns, displaying Net Premium Collected, Effective Adjusted Breakeven, Annualized Campaign Yield, and Open Cycle Risk.
  - Clearly distinguish analytical adjusted breakeven from IRS Form 8949 tax cost basis; run strictly on-device with `AccountStore.showBalances` masking and `320px`-safe UI.
- [ ] **Cross-Account ETF Look-Through & Underlying Concentration X-Ray** ([#678](https://github.com/CIInc/robinhood-options-mobile/issues/678)):
  - Compute on-device look-through exposure across all linked accounts (direct equity + cached top-ETF constituent weights + delta-adjusted option exposure) to surface effective `%` single-name/sector weight and hidden overlap alerts with explicit constituent-data freshness badges.
- [ ] **Multi-Broker Execution Quality & Slippage Scorecard** ([#680](https://github.com/CIInc/robinhood-options-mobile/issues/680)):
  - Aggregate realized fill quality on-device across Robinhood, Schwab, Public.com, and Paper by broker, asset class, order type, and trading session (`30D`/`90D`/`1Y`), surfacing median/p90 `bps` slippage, partial-fill rates, and sample-size (`n`) provenance badges linked from `SmartOrderRouterCard`.

---

### v0.75.0: Multi-Broker Integrations & Real-Time Data (Target: Q4 2027)

- [ ] **Tastytrade Brokerage API Integration** ([#357](https://github.com/CIInc/robinhood-options-mobile/issues/357)):
  - Integrate Tastytrade Open API (`TastytradeService`, `BrokerageSource.tastytrade`) with OAuth 2.0, DXLink WebSocket streaming, multi-leg & index options, futures, and dry-run margin validation.
- [ ] **Webull OpenAPI / Connect Integration** ([#358](https://github.com/CIInc/robinhood-options-mobile/issues/358)):
  - Integrate Webull Connect API (`WebullService`, `BrokerageSource.webull`) with OAuth, MQTT/gRPC streaming, and single/multi-leg options execution.
- [ ] **Tradier Brokerage API Integration** ([#359](https://github.com/CIInc/robinhood-options-mobile/issues/359)):
  - Integrate Tradier API (`TradierService`, `BrokerageSource.tradier`) with OAuth, WebSocket streaming, and equity/multi-leg options execution.
- [ ] **Alpaca Trading API Integration *(Prioritized First Among Brokers)*** ([#360](https://github.com/CIInc/robinhood-options-mobile/issues/360)):
  - Integrate Alpaca Trading API (`AlpacaService`, `BrokerageSource.alpaca`) supporting Live & Paper accounts, equities, crypto, and multi-leg options.
- [ ] **TradeStation Web API Integration** ([#361](https://github.com/CIInc/robinhood-options-mobile/issues/361)):
  - Integrate TradeStation Web API (`TradeStationService`, `BrokerageSource.tradestation`) with OAuth 2.0, HTTP streaming, and equities/options/futures routing.
- [ ] **E\*TRADE Developer API Integration** ([#362](https://github.com/CIInc/robinhood-options-mobile/issues/362)):
  - Integrate E\*TRADE REST API (`EtradeService`, `BrokerageSource.etrade`) with OAuth 1.0a, order preview, and equity/options execution.
- [ ] **Plaid Account Linking & Unified Transaction Sync** ([#15](https://github.com/CIInc/robinhood-options-mobile/issues/15), [#121](https://github.com/CIInc/robinhood-options-mobile/issues/121), [#123](https://github.com/CIInc/robinhood-options-mobile/issues/123)):
  - Secure institutional account linking via Plaid Link for read-only aggregation across external banks, brokerages, and retirement plans.
- [ ] **Real-Time Market-Data Subscription Expansion** ([#121](https://github.com/CIInc/robinhood-options-mobile/issues/121)): Extend current Yahoo preset and basic-data support with reliable real-time market-data subscriptions.

---

### v0.76.0: Quant Platform, StatArb & Security Audit (Target: Q4 2027)

- [x] **Cointegrated Sector Pairs & Market-Neutral Statistical Arbitrage Engine** ([#342](https://github.com/CIInc/robinhood-options-mobile/issues/342), [Tracking: #305](https://github.com/CIInc/robinhood-options-mobile/issues/305), [#137](https://github.com/CIInc/robinhood-options-mobile/issues/137), [docs](docs/pairs-trading.md)):
  - Added $O(1)$ auxiliary-space Engle-Granger two-step cointegration, OLS hedge ratio, Augmented Dickey-Fuller (ADF) stationarity test, AR(1) mean-reversion half-life, and Z-score signal engine in both Cloud Functions (`functions/src/alpha-factor-discovery.ts` `analyzePairsCointegration`) and on-device Dart (`lib/services/pairs_trading_service.dart`).
  - Added `validatePairsEntry` (margin, borrow availability, APR fee cap, slippage guard, Paper mode isolation), atomic dual-leg rollback (`AgenticTradingProvider.evaluateAndExecutePairsEntry`), and responsive `320px`-safe `PairsCointegrationMonitorWidget` wired into `BacktestingWidget` and `AgenticTradingSettingsWidget` with `AccountStore.showBalances` masking (`test/pairs_trading_test.dart`, `functions/tests/pairs-cointegration.test.ts`).
- [ ] **Developer API & Local OpenAPI Webhook Gateway** ([#137](https://github.com/CIInc/robinhood-options-mobile/issues/137)):
  - Embedded local WebSocket and REST API server in the Flutter client allowing quantitative users to stream live quotes, Greeks, and signals to external Python/Node.js scripts without cloud relay.
- [ ] **End-to-End Encryption for Sensitive Metadata** ([#679](https://github.com/CIInc/robinhood-options-mobile/issues/679)):
  - Encrypt custom user trade notes (`InstrumentNote`) and private watchlists on-device (AES-GCM) with keys stored exclusively in `SecureTokenStorage` before writing to Firestore.
- [ ] **Security Audit & Infrastructure Roadmap** ([#135](https://github.com/CIInc/robinhood-options-mobile/issues/135)):
  - Third-party security assessment, enterprise MCP server hardening, and zero-knowledge portfolio verification badges.
- [ ] **Portfolio-Scoped Morning & Weekly Intelligence Brief** ([#686](https://github.com/CIInc/robinhood-options-mobile/issues/686)):
  - On-device `PortfolioBriefService` aggregating overnight movers, upcoming 7-day catalysts (earnings/ex-div/OPEX/macro), recent Form 4/8-K/Congress filings, and active Action Center alerts scoped strictly to held and watched tickers, with optional anonymized Gemini narrative summaries, provenance timestamps, and `AccountStore.showBalances` masking.
- [ ] **Multi-Strategy Backtest Portfolio Combiner & Correlation Blender** ([#687](https://github.com/CIInc/robinhood-options-mobile/issues/687)):
  - On-device `StrategyPortfolioBlenderService` combining 2+ saved backtest equity curves with custom weights to compute blended return, volatility, max drawdown, Sharpe/Sortino, and pairwise correlation matrix inside `BacktestingWidget`.
- [ ] **1-Tap Multi-Condition Alert Preset Templates** ([#688](https://github.com/CIInc/robinhood-options-mobile/issues/688)):
  - Curated `AlertTemplate` library (*Oversold Support Bounce*, *Pre-Earnings IV Surge*, *Short-Option Tested / Pin Proximity*, *Ex-Dividend Assignment Check*, *Unusual Put/Call Skew*) pre-populating `CustomAlertService` forms in 1 tap with plain-English trigger explanations.

---

### v0.77.0: Multi-Platform Workspace & Education (Target: Q4 2027)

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
