# PRODUCT.md — RealizeAlpha Product Overview & Principles

**RealizeAlpha** (`robinhood-options-mobile`) is a multi-account mobile investing, options analytics, and agentic trading platform built with Flutter and Firebase. It connects self-directed investors and quantitative traders with institutional-grade portfolio analytics, derivatives risk modeling, multi-indicator trade signals, and safety-first automation across Robinhood, Charles Schwab, Public.com, Fidelity (CSV), and Paper Trading accounts.

---

## 1. Product Purpose & Vision

Retail and semi-professional traders often manage fragmented accounts (taxable brokerage, Traditional/Roth IRAs, futures, crypto/forex) without unified risk visibility, tax-lot coordination, or disciplined execution guardrails. RealizeAlpha bridges that gap by combining:

1. **Unified Multi-Account Portfolio Intelligence:** Real-time aggregation, progressive disclosure, benchmark-relative performance attribution, and cross-account tax optimization.
2. **Institutional Derivatives & Quantitative Research:** On-device and cloud-backed Gamma Exposure (GEX), intraday `0DTE`/`1DTE` GEX & Pin Magnetism Radar (4:00 PM Pin Magnet, Zero Gamma Flip, 1h/3h Charm Decay), 3D Implied Volatility surfaces, 0DTE squeeze radar, options flow smart flags, event studies, and multi-regime strategy backtesting.
3. **Disciplined, Human-Centered Automation & AI Coaching:** A 19-indicator signal correlation engine, autonomous/semi-autonomous agentic trading with 5-tier GEX sequential exits, adversarial thesis stress-testing (AI Devil's Advocate), post-trade behavioral diagnostics, and hard account risk circuit breakers.

---

## 2. Core Product Principles

1. **Progressive Disclosure & Actionable Clarity**
   - Answer *"What happened?"* and *"What needs my attention?"* first. The Portfolio tab leads with hero metrics, a prioritized **Action Center** (`PortfolioAlertService`), and top movers, while deep analytical tools live in six dedicated drill-down sections (`Performance`, `Positions`, `Risk`, `Insights`, `Taxes`, `Strategies`) backed by a single shared `PortfolioAnalyticsController`.
   - Automated Trading embraces **Progressive Disclosure** via a streamlined 4-control Simplified Mode default (`SimplifiedTradingControlsWidget`) with interactive educational dialogs for strategy styles and risk comfort presets, backed by an authoritative 6-chapter configuration handbook (`docs/agentic-trading.md`), plain-English macro regime guidance (`MacroAssessment.statusFriendlyTitle`, `statusExplanation`), advanced 3-way Trade Sizing (`fixedShares`, `targetDollar`, `dynamicRisk`), binary Position Sizing ceilings (`maxShares`, `maxPercent`), and an interactive Pre-Flight Position Sizing Simulator (`PositionSizingSimulatorWidget`).

2. **Safety, Explicit Consent & Capital Protection First**
   - Automation never bypasses risk controls. Auto-trading enforces live-quote price validation ($\le 3\%$ deviation), explicit fixed vs. dynamic position sizing, `RiskGuard` portfolio concentration checks, and a 5-tier sequential stop queue. Paper take-profit/stop-loss exits operate only on the simulated ledger and do not require a selected Live account. Paper terminal outcomes are deduplicated by pending-order ID across client and server evaluation, while notification delivery is bounded and FCM device tokens are deduplicated so one exit cannot generate duplicate pushes.
   - Manual and copied trades are protected by `RiskCircuitBreakerService` (daily loss limits, drawdown locks, behavioral tilt cooling-off periods), `CopyTradeRiskGuardianService` (allocation clamping, slippage aborts, leader drawdown auto-disconnect), and pre-trade pin/assignment/wash-sale warnings.
   - High-risk or experimental capabilities are partitioned behind a 4-tier **Feature Access & Beta Labs** gate (`FeatureAccessService`) with remote kill switches and explicit safety disclaimers.

3. **Provenance, Freshness & Descriptive Non-Advisory Behavior**
   - Every quantitative metric, trade signal, AI critique, and regulatory disclosure (SEC EDGAR 13F/Form 4/8-K/10-K, Congressional STOCK Act filings, Whale Watch institutional snapshots) must surface its **data source, calculation timestamp, staleness/cache status, and approximation assumptions**.
   - Model outputs and AI insights are descriptive analytical tools and adversarial critiques—never unverified promises of return or personalized fiduciary/tax/legal advice.

4. **Privacy-First Multi-Account & Social Architecture**
   - Brokerage and MCP OAuth tokens are encrypted in platform secure storage (`SecureTokenStorage`). On iOS, brokerage credentials use Keychain `AfterFirstUnlock` accessibility for background tasks after the first unlock following reboot; MCP tokens retain the generic `WhenUnlocked` default.
   - Sensitive dollar balances, P&L, and chart axes/tooltips can be masked globally with 1 tap (`AccountStore` balance visibility toggle) and in public social profiles (`$***`).
   - Cross-account tax and wash-sale detection executes locally in Dart over hydrated account stores without exposing raw multi-broker tax lots to shared cloud collections.

5. **Mobile Performance & Battery Discipline**
   - Complex quantitative workloads (19-indicator evaluations, Black-Scholes GEX fallbacks, Dupire local volatility surfaces, multi-symbol backtests) must run within strict CPU, memory ($O(1)$ scalar indicator passes), and battery budgets using lazy sliver rendering and viewport-aware WebSocket streaming.

---

## 3. Target Personas

- **The Options Strategist:** Trades covered calls, cash-secured puts, vertical spreads, iron condors, and 0DTE contracts; relies on the Options Strategy Roll Assistant, Multi-Leg Defense Playbook, Multi-Leg Pin-Cliff & Weekend Assignment Margin Simulator, Pin/Assignment Guard, GEX levels, and IV cones/surfaces.
- **The Multi-Account Portfolio Manager:** Holds taxable and IRA accounts across Robinhood, Schwab, Public.com (`PublicService`), and Fidelity; relies on Multi-Account Aggregation, Cross-Account Wash Sale & Tax-Loss Harvesting guardrails, Retirement Match Maximizer, Rebalancing, Authoritative Live Account Pinning (`liveAccountPin`), OTOCO/OCO Bracket Exit Protection, and Backtest-to-Live Execution Drift Monitoring (`StrategyDriftMonitorService`, Paper-to-Live Promotion Readiness Gate, and `autoDemoteToPaperOnDrift`).
- **The Systematic / Quant Trader:** Builds and validates multi-indicator templates in the Backtesting Engine and Alpha Factor Discovery before deploying them to Paper Trading or live Stocks/Futures Auto-Trading.
- **The Collaborative Group Investor:** Shares trade theses, watchlists, and verified track records in Investor Groups 2.0, or follows top-ranked leaders with Copy-Trading Risk Guardian protections.

---

## 4. Product Pillars & Capability Map

| Pillar | Key Capabilities | Primary Code & Docs |
| :--- | :--- | :--- |
| **Portfolio, Risk & Taxes** | Progressive Portfolio, Action Center, Stress Testing, Tail Risk/VaR, Beta-Weighted Greeks, Rebalancing, Schwab & Public.com Options Chain, Multi-Leg Preview & Order-Replace Parity (`SchwabService`, `PublicService`), Wash Sale & Tax-Loss Harvesting, Form 8949 Export, Retirement & Gold Match | `lib/widgets/portfolio/`, `lib/services/schwab_service.dart`, `lib/services/public_service.dart`, `lib/services/tax_optimization_service.dart`, [`docs/portfolio-redesign.md`](docs/portfolio-redesign.md), [`docs/schwab-integration.md`](docs/schwab-integration.md), [`docs/public-integration.md`](docs/public-integration.md), [`docs/tax-loss-harvesting.md`](docs/tax-loss-harvesting.md) |
| **Options, Futures & Forex** | Option Chain Screener, Multi-Leg Spread Builder, Roll Assistant, Defense Playbook, Pin/Early-Assignment Guard, Automated Systematic Options Yield Harvesting (Covered Calls & CSPs via `OptionsYieldHarvestingService`), GEX Pro, 3D IV Surface, Earnings Implied Move (`0.84×` ATM Straddle) vs. Realized Move Analyzer, Earnings Blackout Gate & Pre-Earnings IV Expansion Harvester, Futures Order Entry & Auto-Trading, Forex & Carry Trade Optimizer | `lib/services/options_yield_harvesting_service.dart`, `lib/services/earnings_move_analyzer.dart`, `lib/services/earnings_blackout_service.dart`, `lib/widgets/earnings_implied_move_card.dart`, `lib/widgets/option_roll_assistant_widget.dart`, `lib/widgets/gamma_exposure_widget.dart`, [`docs/options-yield-harvesting.md`](docs/options-yield-harvesting.md), [`docs/earnings-implied-move.md`](docs/earnings-implied-move.md), [`docs/gamma-exposure-analysis.md`](docs/gamma-exposure-analysis.md), [`docs/futures.md`](docs/futures.md) |
| **Signals, Backtesting & Agentic Trading** | Progressive Disclosure Auto-Trading UI (Simplified vs. Quant Pro Mode), Pre-Flight "Safe Start" Readiness Wizard & Automated Health Check, Interactive 5-Stage Trade Lifecycle Timeline & Execution Auditor (`TradeLifecycleTimelineCard`, `bps` fill slippage, actionable `requireApproval` sparkline notifications), Advanced Position Sizing Modes (`fixedShares`, `targetDollar`, `dynamicRisk`), Cumulative Concentration Limits (`maxShares`, `maxPercent`), Position Sizing Simulator, 19-Indicator Correlation Engine & Collinearity/VIF Heatmap (`indicator-collinearity.ts`, `FactorCollinearityHeatmapWidget`, 5 orthogonal clusters, `> 0.80` redundancy warnings), 15m/1h/1d Signals, Macro Assessment & Economic Radar (21 indicators, Economic Cycle Phases: Expansion/Late-Cycle/Recession Watch, Official Government CPI/Core CPI/Core PCE YoY via FRED API with 30-day Firestore cache in `functions/src/fred-inflation.ts` & `OfficialInflationData`, Yield Curve Spreads, Tier-1 Macro Catalyst Blackout Guard via `MacroEventBlackoutService`, Sector Velocity & Breadth Pre-Entry Gate via `SectorVelocityService`), 5-Tier GEX Exit Queue, Volatility-Adaptive Dynamic ATR Trailing Stops & Profit Ratchet, Paper Trading Simulator, Walk-Forward Backtesting, Curated Strategy Archetypes (Walk-Forward Badges & Detail Dialog), Beta Labs Demos & Deep-Linking | `lib/model/agentic_trading_provider.dart`, `lib/model/trade_lifecycle_event.dart`, `lib/model/strategy_archetype.dart`, `lib/services/auto_trading_readiness_service.dart`, `lib/services/agentic_approval_notification_service.dart`, `lib/widgets/auto_trading_safe_start_wizard.dart`, `lib/widgets/portfolio/trade_lifecycle_timeline_card.dart`, `lib/widgets/simplified_trading_controls_widget.dart`, `lib/widgets/quant_pro_settings_view.dart`, `lib/widgets/position_sizing_simulator_widget.dart`, `lib/widgets/macro_assessment_dashboard_widget.dart`, `functions/src/technical-indicators.ts`, `functions/src/macro-agent.ts`, [`docs/agentic-trading.md`](docs/agentic-trading.md), [`docs/backtesting.md`](docs/backtesting.md) |
| **AI Copilot, Coaching & MCP** | AI Devil's Advocate (Thesis Stress Tester), Unified AI Conviction & Factor Alignment, Autonomous Agentic Risk Copilot, AI Trade Post-Mortem, Trading Psychology & Emotion Journal, Local MCP Client (`package:mcp_dart`) | `lib/widgets/devils_advocate_widget.dart`, `lib/widgets/unified_conviction_widget.dart`, `lib/widgets/risk_copilot_widget.dart`, [`docs/unified-ai-conviction.md`](docs/unified-ai-conviction.md), [`docs/devils-advocate.md`](docs/devils-advocate.md), [`docs/mcp-integration.md`](docs/mcp-integration.md) |
| **Market Intelligence & Filings** | SEC EDGAR (13F, Form 4, 8-K, 10-K/10-Q), Congress Trading Tracker, Whale Watch, Smart Money vs. Retail Divergence Heatmap, Robinhood Short Interest/Borrow, Retail Order Flow, News Intelligence & Event Study Analyzer | `functions/src/sec-edgar.ts`, `functions/src/congress-trading.ts`, `lib/services/smart_money_convergence_service.dart`, `lib/widgets/smart_money_divergence_heatmap_widget.dart`, [`docs/sec-edgar-integration.md`](docs/sec-edgar-integration.md), [`docs/congress-trading-tracker.md`](docs/congress-trading-tracker.md), [`docs/smart-money-divergence.md`](docs/smart-money-divergence.md) |
| **Social & Copy Trading** | Investor Groups 2.0, Group Chat & Watchlists, Shared Analysis Boards, Verified Track Records, Trader Comparison, Copy-Trading Risk Guardian & Slippage Analytics | `lib/model/investor_group_store.dart`, `lib/services/copy_trade_risk_guardian_service.dart`, [`docs/investor-groups-2.md`](docs/investor-groups-2.md), [`docs/copy-trading.md`](docs/copy-trading.md) |
| **Notifications & Alert Context** | Trade Signal Push Notifications, Rich Chart Previews, Inbox Quick Alert Controls (`NotificationQuickControlsSheet`), Privacy-Safe On-Device Exposure Context (`NotificationExposureContext`, `NotificationSignalContextSheet`, balance masking, signed short math), Compact Chips-Only Inbox Rows, Lock-Screen Payload Isolation | `lib/services/notification_exposure_context_service.dart`, `lib/widgets/notification_quick_controls_sheet.dart`, `lib/widgets/trade_signal_notifications_page.dart`, `functions/src/trade-signal-notifications.ts`, [`docs/trade-signal-notifications.md`](docs/trade-signal-notifications.md) |
| **Autonomous AI Software Factory** | Staged Maker-Verifier-Critic State Machine, Self-Healing Verification Gates, Parallel Disjoint Task Partitioning, Invariant Audit, Dual-Mode Git Lifecycle | `.github/skills/software-factory/`, `.github/workflows/software-factory-verify.yml`, [`docs/software-factory.md`](docs/software-factory.md) |

---

## 5. Strategic Scope Boundaries & Non-Goals

When evaluating or proposing new roadmap candidates (see [`ROADMAP.md`](ROADMAP.md)):
- **Prioritize reliability, analytical accuracy, and risk transparency** over speculative breadth.
- **Avoid regulatory or platform anti-patterns:** Features requiring investment-adviser/broker-dealer licensing (e.g., paid strategy marketplace royalties), intrusive OS health permissions with high false-positive rates (e.g., HealthKit heart-rate tilt triggers), or unauthenticated server-side credential pooling are intentionally demoted to exploratory horizons.
- **Require testable, modular deliverables:** Every roadmap candidate should map to clear user value, verifiable data sources, explicit safety/privacy guardrails, and focused unit/widget test coverage.
