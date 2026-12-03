# RealizeAlpha

## Use Cases
- A better options UI view for Robinhood users.
- Ability to make better trades.
- **[Price Targets](price-targets.md):** AI-driven price target recommendations with confidence scoring and rationale.
- **[AI Devil's Advocate & Trade Thesis Stress Tester](devils-advocate.md):** Automated adversarial critique generating objective Bear vs. Bull counter-arguments, skew traps, and event hazards before entering trades.
- **[Unified AI Conviction & Factor Alignment](unified-ai-conviction.md):** Synthesizes multi-factor quantitative models, options flow dynamics, and adversarial stress tests into a single institutional-grade conviction score (0-100).
- **[Real-Time Stream Throttling & Battery Conservation](streaming-performance-and-battery.md):** High-frequency market data throttling (250ms leading/trailing), lifecycle pause/resume, and viewport-bounded stream subscriptions.
- **[AI Trade Post-Mortem & Behavioral Journal Auto-Tagger](trade-post-mortem.md):** Automated diagnostic review upon position exit analyzing cognitive biases, execution flaws, and psychological antidotes with 1-tap emotion journal tagging.
- Enhanced portfolio management with advanced analytics.
- Simplified trading for beginners with guided workflows.
- Centralized view for stocks, options, and crypto assets.
- Integration with brokerage accounts for real-time data.
- AI-driven insights and recommendations.
  - Note: AI portfolio prompts now include per-account cash and a total cash summary when available.
- Historical data analysis for informed decision-making.
- Cross-platform access for iOS and Android users.
- Community-driven features for shared insights and discussions.
  - **[Social Discussion & Comment Threads](social-discussion-threads.md):** Granular discussions on shared trade ideas and public portfolios with author-pinned comments, community sentiment polling, comment upvoting, and moderation reporting.
- Enhanced security and privacy for user data.
  - **[Secure OAuth Token Storage](secure-token-storage.md):** Encrypted credential storage leveraging platform Keychain (iOS/macOS) and Android Keystore with automatic legacy migration.
  - **Balance Visibility Toggle:** Global privacy mask for sensitive P&L and equity data, including portfolio-chart axes, annotations, tooltips, and summary values.
- **Watchlist Management:** Comprehensive tools to create, edit, and manage custom watchlists with real-time data tracking.
- **Synchronized Position Scroll:** Synchronized multi-column scrolling across position detail rows for equities, options, forex, and futures positions.
- Advanced charting tools for technical analysis.
- **Generative Actions:** AI-driven actions and insights directly within the UI for enhanced decision making.
- **Agentic Reasoning Mode:** Deep multi-step analysis workflow with institutional-grade GEX orchestration for signal generation.
- **[Instrument Charting](index.md#instrument-charting):** Advanced charting capabilities on instrument details pages, including benchmark comparisons with configurable date ranges and **interactive technical overlays** (SMA, EMA, VWAP, Bollinger Bands).
- **[Instrument Notes](instrument-notes.md):** Private, persistent trading journal per instrument with **Markdown support** and **AI-Assisted Drafting**.
- Multi-indicator correlated trade signals (19 technical indicators: Price Movement, RSI with divergence, Market Direction, Volume, MACD, Bollinger Bands, Stochastic, ATR, OBV, VWAP, ADX, Williams %R, Ichimoku Cloud, CCI, Parabolic SAR, ROC, Chaikin Money Flow, Fibonacci Retracements, Pivot Points) with confidence-scored pattern detection (Classic & Candlestick), weighted signal strength visualization, and sparkline previews.
- Integration with social media for sentiment analysis.
- Futures position monitoring with enriched contract/product metadata, real-time Open P&L calculation, and **lazy bounded scrolling optimization** (`SliverMainAxisGroup`).
- **[Futures Order Entry](futures.md#futures-order-entry):** Full modal order sheet supporting Market and Limit orders, live quotes with estimated notional calculations, and two-step confirmation review.
- **Futures Auto-Trading:** Automated futures strategy execution with settings, performance tracking, activity logs, and emergency stop controls.
- **[Custom Indicators](agentic-trading.md#custom-indicators):** Create and integrate personalized technical indicators into the trading system.
- **[Trading Strategies](agentic-trading.md#trading-strategy-management):** Switch between pre-defined trading styles (e.g., Momentum, Mean Reversion) instantly.
- **[Position Sizing Modes & Simulator](agentic-trading.md#trade-sizing-modes-and-limits):** Advanced per-order sizing (Fixed Shares, Target Dollar Allocation, Dynamic ATR Risk) and cumulative position limit modes (Max Shares vs. Max Portfolio Concentration %) with an interactive on-device Position Sizing Simulator sandbox.
- **[Advanced Exit Strategies](agentic-trading.md#advanced-exit-strategies):** Implement Partial, Time-Based, and Market Close exits for precise trade management.
- **[Correlation Analysis](correlation-analysis.md):** Portfolio diversification analysis with correlation matrix heatmap.
- **[Stock Universe](agentic-trading.md#stock-universe--seeding):** Monitoring of S&P 500 and popular high-volume stocks with automated database seeding.
- **[Event Study Analyzer](event-study.md):** Compare asset, benchmark, and abnormal returns around dated events with rolling volatility, beta, and correlation.
- **[Alpha Factor Discovery](alpha-factor-discovery.md):** Research engine to discovering predictive alpha factors by analyzing correlation with future returns.
- **[ML Optimization](agentic-trading.md#ml-optimization):** Benefit from Machine Learning enhanced signal accuracy.
- **[Copy Trading Dashboard](copy-trading.md#2-copy-trading-dashboard):** Centralized hub for managing copy trading activities and history.
- **[Approval Workflow](copy-trading.md#3-approval-workflow):** Review and approve auto-generated copy trade requests.
- **[Inverse Copying & Exit Strategies](copy-trading.md):** Contrarian copy mode and automated risk management (TP/SL) for copied trades.
- **[Option Chain Screener](option-strategy-builder.md#option-chain-screener):** Advanced filtering (Greeks, IV) and AI-powered contract recommendations.
- **[Strategy Builder](option-strategy-builder.md#multi-leg-strategy-builder):** Construct complex multi-leg options strategies (Spreads, Straddles) with visual analysis.
- **[Multi-Leg Order Entry Templates & Spread Builder](multi-leg-spread-builder.md):** 1-tap pre-configured structural order pads for Vertical Spreads, Straddles, Strangles, Iron Condors, and Calendar Spreads with real-time net debit/credit and risk/reward analytics.
- **[Options Strategy Roll Assistant](options-strategy-roll-assistant.md):** 1-tap rolling wizard for covered calls, cash-secured puts, and spreads with real-time net credit/debit, breakeven updates, Greeks shift comparison, and multi-leg order execution.
- **[Multi-Leg Options Defense & Roll Playbook](options-defense-and-roll-playbook.md):** Automated threat detection engine and tactical advisory playbook for tested options positions, short legs, and credit spreads with 1-tap transfer to the Roll Assistant.
- **[Landscape Charting & Multi-Column Matrix View](landscape-chart-matrix.md):** Full-width widescreen charting mode with collapsible multi-leg order entry for tablet and mobile devices.
- **[iOS Live Activities & Dynamic Island Widget](ios-live-activities-and-dynamic-island.md):** Real-time lock screen widget for active option positions, mark price updates, P&L status, and intraday 0DTE trailing stops during market hours.
- **[Offline Mode & Resilient Caching](offline-mode-and-resilient-caching.md):** Persistent local cache for portfolio holdings, accounts, watchlists, quotes, and AI trade signals with reactive sync lifecycle and contextual status banners.
- **[Feature Access & Beta Labs Gating Architecture](feature-access-and-beta-gating.md):** Remote Config kill switches, explicit per-user grants, public rollouts, admin-only access, and synchronized Beta Labs opt-ins with safety disclaimers for high-risk trading features.
- **[Beta-Weighted Portfolio Greeks Engine](beta-weighted-portfolio-greeks.md):** Portfolio-wide beta-weighting ($\Delta_{\beta-SPY}$, $\Delta_{\beta-QQQ}$, $\Delta_{\beta-DIA}$, $\Delta_{\beta-IWM}$) and aggregate Gamma, Vega, and Theta across stocks, options, crypto, futures, and forex to quantify true dollar market risk.
- **[Advanced Order Types](advanced-order-types.md):** Execute Trailing Stop, Stop-Limit, and Time-in-Force (GTC, IOC, etc.) orders for better risk management.
- **[Trade Signal Notifications](trade-signal-notifications.md):** Configurable push notifications for trade signals with filtering by type, symbol, and confidence. **New:** Rich notifications with charts and actionable data.
- **[Crypto Trading](crypto-trading.md):** Dedicated interface for trading cryptocurrencies with advanced order management, modernized technical analysis card and bottom sheet modal, candlestick charts, preset tools, and adaptive volume handling.
- **[Forex Trading](forex-trading.md):** Comprehensive currency pairs trading (EUR/USD, USD/JPY, GBP/USD, etc.) with standardized lot sizing (Micro, Mini, Standard), Stop orders, live pip calculation, and Paper/Demo trading support.
- **[Carry Trade Optimizer](carry-trade-optimizer.md):** Interest rate differential matrix, Central Bank policy rate monitor (10 central banks), Carry-to-Risk ratio scoring, unwind risk analysis, and automated basket optimizer.
- **[Home Widgets](home-widgets.md):** iOS Home Screen widgets for portfolio, watchlists, and trade signals.
- **[Custom Alerts](custom-alerts.md):** Configurable price and event-based alerts for instruments and portfolio events.
- **[Order Templates](order-templates.md):** Save and reuse order configurations for faster execution.
- **[Multi-Account Aggregation](index.md#multi-account-aggregation):** Support for viewing aggregated positions across multiple brokerage accounts with navigation controls.
- **[Model Context Protocol (MCP) Integration](mcp-integration.md):** Secure on-device sandbox client executing localized tools for portfolio inspection, real-time balances, advanced trading strategy executions, and trace views.
- **[Mobile CI/CD](mobile-ci-setup.md):** Standardized build and deployment workflows for iOS and Android.
- **[Autonomous AI Software Factory](software-factory.md):** Closed-loop Maker–Verifier–Critic architecture, multi-item parallel workflows (`run_workflow`), automated self-healing quality gates, and Dual-Mode git/issue lifecycle tooling.
- **[TestFlight Deployment](TESTFLIGHT_DEPLOYMENT.md):** App Store Connect setup and validated iOS deployment workflow.
- **[Testing Standards](testing-standards.md):** Required UI, state, data-integrity, and regression testing patterns.
- **[Pattern Day Trader (PDT) Protection & Counter](pdt-protection.md):** Real-time rolling 5-business-day counter for equities and options, visual meters, FINRA Rule 4210 $25,000 equity tracking, and automated Action Center risk alerts.
- **[Unified Risk & Margin Health and Collateral Tracking](margin-health-and-collateral.md):** Real-time margin maintenance buffer tracking, true segregated buying powers (equities, options, crypto), collateral holds breakdown, and Action Center deficit warnings.
- **[Margin Calls & Financing Costs](margin-calls-and-financing.md):** Real-time margin call deficit demands and resolution tracking (`/margin/calls/`) with monthly margin interest debit history and borrowing APR transparency (`/cash_journal/margin_interest_charges/`).
- **[Instrument-Specific Buying Power & Trade Warnings](instrument-buying-power-and-warnings.md):** Real-time buying power per instrument (`/accounts/{account}/instrument_buying_power/{id}/`) with margin requirement tags (50% Marginable, 100% Cash Required), short-selling limits, and high-volatility/regulatory trade warnings (`/instruments/{id}/v2/warnings/`).
- **[Options Collateral & Tier Upgrades](options-collateral-and-tier-upgrades.md):** Chain-level cash and equity collateral breakdown (`/options/chains/{id}/collateral/`) and upgrade eligibility (`/options/should_show_options_upgrade_on_sdp/`) with interactive metrics and Level 3 upgrade application.
- **[Combo Orders (Stock + Option Packages)](combo-orders.md):** Atomic execution, monitoring, and history for multi-leg stock and option packages (Covered Calls, Collars, Married Puts, Straddles) via `/combo/orders/`.
- **[Instrument Previous Positions & Cost Basis Lookback](instrument-cost-basis-lookback.md):** Reconstructed historical trading cycles (round trips) via FIFO tax lot matching from filled orders, with win rates, hold durations, average buy/sell prices, and realized P&L.
- **[Stock Lending Program (SLIP) & Cash Sweeps APY Monitor](stock-lending-and-cash-sweeps.md):** Track loaned securities, earned yield payments, 102% cash collateral backing, and agreement eligibility (`/accounts/stock_loan_payments/`, `/slip/eligibility/`) alongside FDIC high-yield cash sweeps APY rate monitoring (`/accounts/sweeps/interest/`).
- **[Banking, ACH Transfers & Linked Accounts](banking-and-transfers.md):** Monitor bank deposits, withdrawals, clearing status timelines, and linked bank accounts (`/ach/transfers/`, `/ach/relationships/`).
- **[Tax Documents, Account Statements & ADR Fees](tax-documents-and-statements.md):** Download Form 1099 tax documents, monthly account statements, trade confirmations, and track ADR pass-through fees and foreign tax withholding (`/documents/`, `/corp_actions/adr_fees/`, `/tax_info/`).
- **[Corporate Action Splits & Cash-in-Lieu Tracking](corporate-actions-and-stock-splits.md):** Comprehensive tracking of stock splits, reverse splits, adjusted cost basis, and fractional share cash-in-lieu payments with tax reporting transparency (`/corp_actions/v2/split_payments/`).
- **[Robinhood Curated Screener Presets and Legend Service Support](screener-presets-and-legend-layouts.md):** Server-side screener presets (`/screeners/presets/`, `/screeners`) and retained desktop Robinhood Legend workspace service support (`/hippo/bw/layouts`); Legend UI is deferred.
- **[Multi-Account, Retirement & Connected Agents](multi-account-and-retirement.md):** Support for Traditional/Roth IRAs (`ira_traditional`, `ira_roth`), annual IRS contribution limits and Robinhood Gold match calculations (`/retirement/history/`), spending accounts (`/rhy/accounts/`), connected external OAuth agents (`/oauth2/list_external_tokens/`), and Midlands Notification Center (`/midlands/notifications/stack/`, `/inbox/threads/`).

- **[Short Float & Live Borrow Availability](short-interest.md):** Real-time short interest (`pc_freefloat`, days to cover, shares short), borrow availability, borrow fee rates, and short squeeze risk modeling.
- **[Retail Order Flow & Robinhood Sentiment](retail-order-flow.md):** First-party Robinhood customer order flow dynamics, net buy/sell ratios, volume trends, and historical daily sentiment tracking.
- **[Institutional & Hedge Fund Tracking](hedge-fund-tracking.md):** Real-time hedge fund sentiment, quarterly manager holdings, and transaction history directly from Robinhood marketdata endpoints.
- **Robinhood Market Intelligence:** The instrument view combines [short float and borrow availability](short-interest.md), [retail order flow](retail-order-flow.md), [insider activity](insider-activity.md), [institutional ownership](hedge-fund-tracking.md), [SEC EDGAR disclosures](sec-edgar-integration.md), and [Congress & Political Trading Tracker](congress-trading-tracker.md) as separate research cards so each signal retains its source and context.
- **[Congress & Political Trading Tracker](congress-trading-tracker.md):** Real-time monitoring and smart alerts for congressional STOCK Act filings, filing lag metrics, and portfolio overlap matching across stocks and options.
- **[RiskGuard](risk-guard.md):** Advanced risk validation for manual and automated trading, including **3-Way Trade Sizing** (`fixedShares`, `targetDollar`, `dynamicRisk`), binary single-stock concentration ceilings (`maxShares` vs `maxPercent`), total capital budget caps, and an interactive **Position Sizing Simulator** with pre-flight pass/fail validation.
- **[Autonomous Account Risk Circuit Breakers & Tilt Guardrails](risk-circuit-breakers.md):** User-configurable automated account protection against emotional and revenge trading with daily loss limits, portfolio drawdown tracking, margin buffer cushion, and mandatory cooling-off order lockouts.
- **[Autonomous Agentic Risk Copilot](agentic-risk-copilot.md):** Continuous background and portfolio monitoring service evaluating overnight gap risk, earnings hazard warnings for open positions, and suggested delta hedges.
- **[Schwab Integration](schwab-integration.md):** Schwab account linking, portfolio and order history, single-leg and multi-leg option order placement, and **Real-Time WebSocket Streamer (`wss://streamer-api.schwab.com/ws`)** for sub-second Level 1 equity/option quotes, Greeks, order/account activity notifications, live chart streaming, and futures/forex feeds.
- **[Fidelity Integration](fidelity-integration.md):** Manual import of positions and history via CSV files.
- **[Options Flow Analysis](options-flow-analysis.md):** Real-time monitoring of institutional option orders with 30+ smart flags, alerts, a notifications feed, and structured definition, detection-reason, and recommendation guidance.
- **[Gamma Exposure (GEX) Analysis Pro](gamma-exposure-analysis.md):** Real-time monitoring of portfolio and symbol-level GEX, Call/Put Walls, Gamma Flip and transition levels, dealer-regime breadth and concentration, interactive strike scrubbing, Spot-Shift sensitivity, and an on-device Black-Scholes fallback engine.
- **[Market Data Providers Research](market-data-providers-research.md):** Comparative analysis of equities, options, and futures data vendors.
- **[Options/Futures API Endpoints](options-futures-api-endpoints.md):** Survey of broker and market data APIs for derivatives coverage.
- **[Databento vs. Twelve Data](databento-vs-twelve-data-analysis.md):** Vendor comparison on latency, coverage, and pricing.
- **[Twelve Data Migration](twelve-data-migration.md):** Migration plan and phased rollout strategy for market data ingestion.
- **[Risk Heatmap](risk-heatmap.md):** Interactive treemap visualization of portfolio exposure and performance with sector/symbol grouping and smart "Others" aggregation.
- **[Portfolio Analytics](portfolio-analytics.md):** Professional-grade dashboard with Sharpe, Sortino, Alpha, Beta, rolling volatility, rolling beta, rolling correlation, and other advanced risk/return metrics compared against major benchmarks (SPY, QQQ, DIA, IWM, and **Custom Tickers**). **New:** Custom Benchmark comparison in performance charts, **Portfolio Stress Testing**, **Aggregate Option Greeks**, and **Tail Risk & Liquidity Scoring**.
- **[Portfolio Return Attribution](return-attribution.md):** On-device Brinson-Fachler sector return decomposition and estimated option Greek and paid-income attribution, with privacy-aware display and CSV export.
- **[Portfolio Redesign](portfolio-redesign.md):** Progressive-disclosure information architecture for the Portfolio tab — an Overview answering "what happened / what should I do", an Action Center alert feed, and six drill-down sections.
- **[Trade Signals Widget](agentic-trading.md#trade-signals-widget):** Dedicated home screen widget for viewing and filtering real-time trade signals. **New:** News sentiment multipliers dynamically adjust signal confidence scores.
- **[News Intelligence](sentiment-analysis.md):** Sentiment analysis, breaking news summarization, catalyst extraction, and **Event Impact Prediction** for upcoming catalysts.
- **[Tax Optimization & Loss Harvesting](tax-loss-harvesting.md):** Intelligent tax optimization suite featuring:
  - **Automated Tax Loss Harvesting:** Identify and realize capital losses to offset gains with seasonality awareness and correlated replacement suggestions.
  - **[Rolling 30-Day Wash Sale Window Tracker](tax-loss-harvesting.md#6-wash-sale-rule-warning--tracker):** Real-time monitoring across closed loss positions to alert users before triggering disallowed tax loss penalties.
  - **[Capital Gains & Holding Period Breakdown](capital-gains-breakdown.md):** Short-term vs. long-term holding period tracking, countdown timers toward long-term tax qualification, and tax liability projections.
  - **[Specific Tax Lot Matching (HIFO/LIFO)](tax-lot-matching.md):** Select specific tax lots or tax-minimization sorting rules (FIFO, LIFO, HIFO, Low Cost, Tax Minimizer) at order entry.
  - **[IRS Form 8949 & Schedule D Reconciliation](form-8949-export.md):** Complete capital gains reconciliation with wash sale disallowance codes (`W`) and RFC 4180 CSV export for tax filing.
- **[Group Watchlists](group-watchlists.md):** Collaborative instrument lists for Investor Groups.
- **[Group Performance Analytics](portfolio-analytics.md):** Leaderboards and aggregated performance metrics for investor groups.
- **[Investor Groups 2.0 & Collaborative Analytics](investor-groups-2.md):** Real-time group activity feed with member filtering and trade inspection, live group chat and messaging, shared analysis boards with automated risk/reward calculations and comments, and audited verified track records for group leaders.
- **[ESG Scoring](esg-scoring.md):** Comprehensive Environmental, Social, and Governance scoring for individual instruments and portfolio-wide weighted averages to align investments with values.
- **[AI Trading Coach](ai-trading-coach.md):** Behavioral analysis tool that assigns a **Trader Archetype** and **Discipline Score** based on execution history. Features **Coaching Personas** (Drill Sergeant, Zen Master), **Sub-score breakdowns** (Risk, Consistency), and an **Accountability Loop** with tracked challenges.
- **[Sentiment Analysis](sentiment-analysis.md):** Retained for a future Alpha Feed focused on news, social, and community signals; its aggregate market card is currently hidden to avoid conflicting with Macro Assessment.
- **[Whale Watch](whale-watch.md):** Track insider transactions and institutional ownership with snapshot-based accumulation ranking and explicit holdings fallback labels.
- **[Insider Activity](insider-activity.md):** Track officer and director trading behavior with detailed Buy/Sell transaction analysis.
- **[Institutional Ownership](institutional-ownership.md):** Monitor top institutional holders, position changes, and smart money flow sentiment.
- **[SEC EDGAR Disclosures](sec-edgar-integration.md):** Review 13F institutional holdings, Form 4 insider buying clusters, 8-K material events, and portfolio overlap context.
- **[Paper Trading](paper-trading.md):** Comprehensive simulation environment. **New:** AI Portfolio Analysis and interactive Allocation Charts. See also the [Architecture & Technical Design](paper-trading-architecture.md).
- **[Macro Assessment](macro-assessment.md):** The single aggregate market-state view, combining sentiment, volatility, breadth, yields, trend, and cross-asset indicators into a consistent Risk On/Off score and detailed dashboard.
- **[Deep Linking & Referrals](deep-linking.md):** Seamless navigation into the app from external links with a built-in referral tracking system for user growth.
## Investment Profile Feature

This feature adds investment profile configuration to user settings, allowing users to specify their investment goals, time horizon, risk tolerance, and portfolio value. These preferences are then integrated into AI Portfolio Recommendations to provide personalized financial advice.

### Model changes
- Added optional fields on the `User` model: `investmentGoals`, `timeHorizon`, `riskTolerance`, `totalPortfolioValue`.

### AI integration
- `GenerativeService.portfolioPrompt()` now accepts a `user` parameter and includes an "Investment Profile" section when available.
- The prompt also includes per-account cash (`portfolioCash`) and an aggregated total cash across accounts when `user.accounts` is present.

### UI
- `Investment Profile Settings` widget accessible directly inside the AI Market Copilot context settings sheet for configuring goals, time horizon, risk tolerance, and portfolio value.

### Developer notes
- The AI generation pipelines accept an optional `user` parameter and pass it through to `generateContent()`.
- When `user` is not provided, behavior is backward compatible.

## Trade Signals Feature

The Trade Signals feature provides AI-powered automatic trading capabilities using agentic trading with multi-indicator correlation and risk assessment.

### Key Components
- **Multi-Indicator Correlation:** Analyzes 19 technical indicators (Price Movement, RSI, Market Direction, Volume, MACD, Bollinger Bands, Stochastic, ATR, OBV, VWAP, ADX, Williams %R, Ichimoku Cloud, CCI, Parabolic SAR, ROC, Chaikin Money Flow, Fibonacci Retracements, Pivot Points) to generate high-confidence trade signals
- **Signal Strength Visualization:** Weighted signal strength scores (0-100) with filtering by minimum strength threshold
- **Sparkline Previews:** Mini trend lines on signal cards for quick pattern context
- **Indicator Documentation Widget:** In-app technical reference for all 19 indicators with detailed explanations of signals, configuration, and technical details
- **Intraday Trading:** Support for multiple time intervals (15-minute, hourly, daily) for different trading strategies
- **Real-Time Updates:** Firestore snapshot listeners provide automatic signal refresh without manual polling
- **Market Hours Intelligence:** Automatically shows intraday signals during market hours and daily signals after hours
  - DST-aware market status detection
  - Intelligent default interval selection based on trading hours
  - Automatic switching between signal types
- **Market Status Indicators:** Visual feedback showing current market state
  - Market status chip in Search widget filter area
  - Market status banner in Instrument widget above interval selector
  - Color-coded states: Green (Market Open), Blue (After Hours)
  - Real-time updates for market open/close transitions
- **Agentic Trading:** Automated agents (Alpha Agent, Risk Guard) monitor markets and execute trades
- **Risk Assessment:** Comprehensive risk analysis before trade execution with portfolio-aware decision making
- **Signal Display:** Trade signals appear prominently in Search and Instrument widgets with interval labels, dates, and confidence scores
- **Server-Side Filtering:** Efficient signal filtering by type (BUY/SELL/HOLD), date range, symbols, and interval with Firestore queries
  - Increased daily signal query limit to 500 to handle mixed interval data
  - "All" filter now correctly includes HOLD signals
- **State Synchronization:** Real-time updates across Instrument View and Search View when signals are regenerated
- **Manual Execution:** Ad-hoc cron endpoint for manual signal generation via callable/HTTP function

### Signal Filtering & Search
- **Filter UI:** FilterChips in Search tab for quick filtering by signal type (All/BUY/SELL/HOLD)
- **Color-Coded Filters:** Green (BUY), red (SELL), grey (HOLD) for visual clarity
- **Server-Side Queries:** Optimized Firestore queries with indexed fields reduce network payload
- **Performance:** Default limit of 50 signals with configurable parameters
- **Manual Refresh:** Refresh button to reload signals with current filters
- **Empty States:** Clear messages when no signals match selected filters

### Configuration
- Users can enable/disable agentic trading in settings
- Configurable watchlist for symbols to monitor
- Risk parameters and portfolio integration
- Trade signal history and results tracking
- Optional filtering parameters: signal type, date range, symbols, limit
- **Automated Trading:** Full auto-trade capabilities with risk controls (see [Agentic Trading](agentic-trading.md))
  - Daily trade limits and cooldown periods
  - Emergency stop functionality
  - Position size and portfolio concentration limits
  - Real-time status monitoring and trade history

## Backtesting Feature

The Backtesting feature allows users to validate trading strategies on historical data using the same multi-indicator system as live trading.

### Key Capabilities
- **Historical Simulation:** Test strategies against past market data to gauge potential performance.
- **Strategy Configuration:** Configure all 15 technical indicators, risk parameters (TP/SL), and capital allocation.
- **Comprehensive Metrics:** Analyze results with Sharpe ratio, max drawdown, profit factor, and win rates.
- **Visual Analysis:** View trade-by-trade breakdowns and interactive equity curves.
- **Template Management:** Save and load successful strategy configurations.
- **Export & Share:** Export results for further analysis or sharing.

For more details, see the [Backtesting Documentation](backtesting.md).

### Technical Details
- Firestore integration for signal storage: `agentic_trading/signals_{SYMBOL}`
- Firebase Functions for scheduled agent execution
- Provider pattern (AgenticTradingProvider) for state management
- Real-time signal updates and notifications
- Composite Firestore indexes for optimized queries
- State synchronization between single signal and signal list

For detailed technical documentation:
- [Multi-Indicator Trading System](multi-indicator-trading.md) - Signal generation and analysis
- [Agentic Trading](agentic-trading.md) - Autonomous trade execution and risk management
- [Backtesting](backtesting.md) - Test strategies on historical data

## Backtesting Interface

The Backtesting Interface enables users to test trading strategies on historical data using the same multi-indicator system as live trading. This feature allows strategy validation, parameter optimization, and performance analysis before committing capital.

### Key Features
- **Historical Data Access:** Fetch OHLCV data for any symbol with multiple intervals (daily, hourly, 15-min)
- **Strategy Builder:** Configure all 9 technical indicators with the same parameters as live trading
- **Performance Metrics:** Comprehensive analysis including Sharpe ratio, max drawdown, win rate, profit factor
- **Visual Results:** Trade-by-trade breakdown with entry/exit reasons and equity curves
- **Template System:** Save and reuse backtest configurations
- **Export Reports:** Save results as JSON for external analysis
- **Result Comparison:** Compare multiple backtests side-by-side

### Architecture
- **Frontend:** Flutter UI with 3-tab interface (Run, History, Templates)
- **Backend:** Firebase Functions for backtest execution using existing market data infrastructure
- **Storage:** Firestore for backtest history and templates (last 50 runs per user)
- **Integration:** Uses exact same `evaluateAllIndicators()` logic as live trading for consistency

### Usage Flow
1. Navigate to User Settings → Backtesting
2. Configure symbol, date range, interval, and capital
3. Enable desired indicators and set risk parameters (TP/SL/trailing stop)
4. Run backtest to simulate historical trades
5. Review results with key metrics and trade details
6. Save configuration as template for future use
7. Compare multiple backtests to optimize strategy

For complete documentation, see [Backtesting](backtesting.md).

## Copy Trading Feature

The Copy Trading feature enables collaborative trading by allowing users to copy trades from other members of their investor groups.

### Key Features
- **Copy Trade Dashboard:** Centralized view for managing copy trade history and requests.
- **Approval Workflow:** Review and approve/reject copy trade requests before execution.
- **Manual & Auto Execution:** Choose between manual confirmation or automated workflows.
- **Settings & Limits:** Configure quantity limits, amount caps, and specific target users.
- **Audit Trail:** Comprehensive history of all copied trades for transparency.

For complete documentation, see [Copy Trading](copy-trading.md).

## Futures Positions Feature

The Futures Positions feature enriches raw futures holdings with contract & product metadata (root symbol, expiration, currency, multiplier) and real-time last trade prices to compute transparent Open P&L per contract.

### Key Components
- **Metadata Enrichment:** Contract and product details fetched before quote integration.
- **Live Quotes:** Last trade price used for immediate Open P&L visibility.
- **Open P&L Calculation:** `(lastTradePrice - avgTradePrice) * quantity * multiplier` per position.
- **UI Display:** Color-coded Open P&L and concise contract summary in the positions widget.
- **Service-Oriented:** Logic contained in service layer; no secrets moved client-side.

### Limitations (Initial Version)
- No margin requirement or leverage analytics.
- No contract roll alerts or calendar spread tracking.
- No Greeks or term structure metrics.

### Roadmap
- Margin & risk metrics (SPAN-style), realized/day P&L, roll detection, Greeks & volatility surfaces, contract seasonality analytics, VAR integration.

See [Futures Positions](futures.md) for full details.

## Futures Auto-Trading Feature

Futures Auto-Trading extends the agentic system to futures contracts with configurable strategies, performance tracking, and safety controls.

### Key Components
- **FuturesAutoTradingProvider:** Manages configuration, auto-trade cadence, countdown timers, and activity logs.
- **FuturesTradingSettingsWidget:** Full configuration UI with dirty-state tracking, quick saves, and emergency stop toggles.
- **FuturesTradingPerformanceWidget:** Dedicated performance dashboard for futures trades, P&L, and win rate.
- **Home Cards:** Agentic and Futures Auto-Trading cards surface daily trades, total P&L, and active symbols.
- **Backend Pipeline:** `agentic-futures-trading.ts` + cron tasks to generate and execute futures signals.

## [Model Context Protocol (MCP) & AI Assistant Chat](mcp-integration.md)

The conversational AI coaching assistant has been upgraded with Model Context Protocol (MCP) support and automated proposal parsing for direct, secure mobile brokerage integration. Read more about the technical capabilities in [MCP Integration](mcp-integration.md).

### Key Capabilities
- **Local MCP Client:** Implemented a secure, high-performance local MCP Dart client utilizing `package:mcp_dart` in [generative_service.dart](../src/robinhood_options_mobile/lib/services/generative_service.dart). Gemini can dynamically discover, inspect, and execute real-time brokerage actions (details, accounts, positions, watchlists) as native tools.
- **Secure OAuth Authentication Webview:** An in-app, secure OAuth2 login overlay in [mcp_oauth_webview.dart](../src/robinhood_options_mobile/lib/widgets/mcp_oauth_webview.dart) targeting the agent trading scopes directly.
- **Interactive Tool Execution Visualcards:** Displays real-time API call traces (`ToolExecutionCard`) on the screen in [chat_widget.dart](../src/robinhood_options_mobile/lib/widgets/chat_widget.dart). Users can expand execution logs, pretty-print JSON arguments/responses, and control data pagination/truncation.
- **Chat Trade Proposal Overlays:** Intercepts structured text payloads (`[TRADE_PROPOSAL]`) and renders beautifully designed Native Order checkout cards (`AgenticTradeCard`). Review margin, compute estimated cost, and execute orders natively straight from a chat block.
- **Switchable Multi-Account Syncing:** Dynamically routes AI assistant inquiries and actions to the selected active portfolio configured under User Settings via [account_store.dart](../src/robinhood_options_mobile/lib/model/account_store.dart).

## Investor Groups Feature

The Investor Groups feature enables collaborative portfolio sharing and community building among investors.

### Key Components
- **Group Creation:** Create public or private investor groups with customizable settings
- **Member Management:** Join, leave, and manage group memberships with comprehensive invitation system
  - Send invitations to users by searching for them in real-time
  - Accept or decline invitations from dedicated "Invitations" tab
  - Cancel pending invitations before they're accepted
  - View all pending invitations in one place
- **Admin Controls:** Group creators and admins can manage members with full control
  - Promote members to admin role
  - Demote admins back to regular members
  - Remove members from groups
  - Send and manage invitations
  - Edit group details and settings
- **Portfolio Sharing:** View portfolios shared within your groups
- **Private Group Portfolio Viewing:** Tap any member in a private group to view their shared portfolio including stocks, ETFs, and options orders
- **Discovery:** Browse and join public groups or search for specific communities

### User Interface
- **InvestorGroupsWidget:** Main interface with "My Groups", "Invitations", and "Discover" tabs
  - **My Groups:** View all groups you're a member of
  - **Invitations:** Dedicated tab showing all pending invitations with accept/decline actions
  - **Discover:** Browse public groups and join new communities
- **Group Details:** View member lists with avatars, group information, and tappable members for portfolio viewing (private groups only)
- **Portfolio Navigation:** Seamless navigation from member list to SharedPortfolioWidget showing real-time orders and transactions
- **Member Management:** Comprehensive 3-tab admin interface
  - **Members Tab:** View all members, promote/demote admins, remove members
  - **Pending Tab:** View and cancel pending invitations
  - **Invite Tab:** Search users in real-time and send invitations
- **Creation Form:** Simple form with name, description, and privacy toggle

### Technical Implementation
- **InvestorGroup Model:** Full serialization support with member/admin/invitation tracking
  - `id`, `name`, `description`, `isPrivate` fields
  - `members`, `admins`, `pendingInvitations` arrays
  - `createdBy`, `createdAt`, `updatedAt` timestamps
- **Firestore Integration:** 15+ service methods for comprehensive functionality
  - CRUD: `createInvestorGroup`, `getInvestorGroup`, `updateInvestorGroup`, `deleteInvestorGroup`
  - Membership: `joinInvestorGroup`, `leaveInvestorGroup`, `addGroupAdmin`, `removeGroupAdmin`
  - Invitations: `inviteUserToGroup`, `acceptGroupInvitation`, `declineGroupInvitation`, `getUserPendingInvitations`
  - Discovery: `getUserInvestorGroups`, `getPublicInvestorGroups`, `searchInvestorGroups`
  - Management: `removeMemberFromGroup`
- **Security Rules:** Firestore rules enforce proper access control
  - Read access for public groups or members/invitees of private groups
  - Create access for authenticated users
  - Update access for creators, admins, or users accepting invitations
  - Delete access for creators only
- **State Management:** InvestorGroupStore ChangeNotifier integrated with Provider pattern

### Integration Points
- **Shared Portfolios:** New "Groups" tab shows portfolios from members in your groups
- **Direct Portfolio Access:** Tap member in private group detail view to navigate to SharedPortfolioWidget
- **Navigation:** Access via drawer menu under "Investor Groups"
- **Real-Time Updates:** StreamBuilder for Firestore user documents ensures live portfolio data

### Security
- Private groups visible only to members and invitees
- Public groups discoverable by all users
- Only group creator and admins can edit/delete groups
- Only group creator and admins can send invitations
- Member operations properly authenticated
- Invitation access controlled via Firestore security rules

For implementation details, see:
- `lib/model/investor_group.dart` - Data model with member/admin/invitation tracking
- `lib/model/investor_group_store.dart` - State management
- `lib/services/firestore_service.dart` - Backend operations (15+ methods)
- `lib/widgets/investor_groups_widget.dart` - Main UI with 3-tab layout
- `lib/widgets/investor_group_detail_widget.dart` - Group details with member list and portfolio navigation
- `lib/widgets/investor_group_create_widget.dart` - Group creation form
- `lib/widgets/investor_group_manage_members_widget.dart` - Admin member management interface with 3 tabs
- `lib/widgets/shared_portfolio_widget.dart` - Portfolio display widget
- `firebase/firestore.rules` - Security rules
- `test/investor_group_model_test.dart` - Unit tests (230+ lines)

## Requirements

### Tabs

- Portfolio tab
  - Portfolio section
    - [x] Portfolio historical chart with filters  
      _Visualize portfolio value over time with customizable date ranges and chart types (line, candlestick, etc.)._
    - [x] Portfolio summary breakdown view  
      _See allocation by asset class, sector, or custom tags._
  - Options section
    - [x] Options summary with bar chart  
      _Quickly assess open options positions by type, expiry, or strategy._
    - [x] Options list with filters and grouping  
      _Filter by expiry, strike, underlying, or strategy (e.g., spreads, covered calls)._
    - [x] Option detail view with market data (see Option view)  
      _Access Greeks, IV, open interest, and historical performance._
  - Stocks section
    - [x] Stock summary with bar chart  
      _Visualize holdings by ticker, sector, or performance._
    - [x] Stock list with filters  
      _Filter by gainers, losers, sector, or watchlist._
    - [x] Stock detail view with market data (see Stock view)  
      _Access fundamentals, news, analyst ratings, and earnings._
  - Crypto section
    - [x] Crypto holdings  
      _Track balances and performance for supported cryptocurrencies._
    - [x] Crypto detail view with market data (see Crypto view)  
      _View price charts, news, and on-chain analytics._
    - [ ] Crypto sentiment analysis  
      _Gauge market sentiment from social media and news sources._

- Transactions tab
  - [x] Position order list  
    _Review all past and open orders for stocks, options, and crypto._
  - [x] Option order list  
    _Track option-specific orders and their outcomes._
    - [x] Integrated option event list  
      _See assignment, exercise, and expiration events._
  - [x] Balances and order counts  
    _Monitor cash, margin, and buying power._
  - [x] Share orders  
    _Track fractional and whole share purchases and sales._
  - [ ] Transaction analytics  
    _Break down profits, losses, and fees by trade type or asset._

- Search tab
  - [x] Search companies by name or symbol  
    _Find stocks, options, or crypto quickly._
  - [x] Trade Signals  
    _View AI-generated trade signals with multi-indicator correlation and confidence scores._
    - [x] Signal cards with BUY/SELL/HOLD recommendations
    - [x] Risk Guard integration for trade validation
    - [x] Prominent date and reason display
    - [x] Color-coded borders and badges
    - [x] Server-side filtering by signal type, date range, and symbols
    - [x] Filter UI with color-coded chips (All/BUY/SELL/HOLD)
    - [x] Real-time synchronization between Instrument and Search views
  - [x] S&P movers, losers, and gainers  
    _See daily market leaders and laggards._
  - [x] Top 100 stocks  
    _Browse the most popular or highest-volume stocks._
  - [x] Stock Screener  
    _Filter stocks by sector, market cap, P/E ratio, dividend yield, price, and volume._
    - [x] Quick presets (High Dividend, Growth, Value, Large Cap)
    - [x] Yahoo Finance screener integration
    - [x] Sortable results
  - [ ] Undervalued/Overvalued (Fair value evaluation)  
    _Identify potential bargains or overpriced assets using valuation models._

- Lists tab
  - [x] View your lists and its stocks  
    _Organize watchlists and custom groups._
    - [ ] List sort order maintenance  
      _Drag and drop to reorder lists._
    - [ ] List item sort order maintenance  
      _Reorder items within a list._
  - [x] View RobinHood lists  
    _Access default lists like "Top Movers" or "Most Popular."_
  - [ ] Create new list  
    _Add custom watchlists for tracking ideas._
  - [ ] Edit list  
    _Rename, reorder, or delete lists._
  - [ ] Add symbol to list  
    _Quickly add stocks, options, or crypto to any list._
  - [ ] Collaborative lists  
    _Share and manage lists with friends or the community._

### Views

- Stock view
  - [x] Instrument (Stock) view  
    _Comprehensive overview of a stock, including price, news, and performance._
    - [x] AI-generated trend analysis  
      _Get insights on price trends and patterns._
    - [ ] AI-generated price target  
      _Get a recommended price target based on AI analysis._
    - [ ] AI-generated news sentiment analysis
      _Analyze news sentiment and its potential impact on stock price._
    - [x] Position detail with orders  
      _See all trades and open positions for a stock._
    - [x] Options list with orders  
      _View all options trades related to the stock._
    - [x] Fundamentals view  
      _Access key financial metrics and ratios._
    - [x] Historical chart with filters  
      _Analyze price trends over different periods._
    - [x] Related lists view  
      _See which lists the stock appears in._
    - [x] News view  
      _Stay updated with the latest headlines._
    - [x] Ratings view  
      _See analyst recommendations and target prices._
    - [x] Earnings view  
      _Review past and upcoming earnings reports._
    - [x] Similar view  
      _Discover similar stocks based on sector or performance._
    - [ ] Splits & Corporate Actions view  
      _Track splits, dividends, and other events._
    - [ ] Insider trading activity view  
      _Monitor insider buys and sells._
  - [x] Option chain view  
    _Browse available options contracts and strategies._
    - [x] Show current price list divider with scroll-to function  
      _Quickly jump to at-the-money options._

- Option view
  - [x] Option greeks view  
    _Analyze delta, gamma, theta, vega, and rho._
    - [x] AI-generate contract selection  
      _Get recommendations on which options to trade._
    - [ ] Risk analysis with charts  
      _Visualize risk/reward and breakeven points._
    - [ ] Probability of profit (POP) calculator  
      _Estimate the likelihood of a profitable outcome._

- Crypto view
  - [x] Crypto historical chart with filters  
    _Analyze price trends and volatility._
  - [ ] Crypto staking rewards tracker  
    _Track earned rewards from staking._
  - [ ] Crypto wallet integration  
    _Connect external wallets for a unified view._

- Trading view
  - [ ] Place stock order  
    _Buy or sell stocks directly from the app._
  - [x] Place option order  
    _Trade single-leg and multi-leg options._
    - [ ] buy-to-close, sell-to-open, limit, time-in-force  
      _Support advanced order types._
    - [ ] Multi-leg strategies  
      _Trade spreads, straddles, and more._
      - [ ] Call/Put debit/credit spreads
      - [ ] Synthetic long/short
      - [ ] Calendar/diagonal spreads
    - [ ] Price spread selector (bid/ask analysis for low-volume options)  
      _Find optimal entry/exit points._
  - [ ] Place crypto order  
    _Trade supported cryptocurrencies._
  - [ ] Cancel pending order  
    _Easily cancel open orders._
  - [ ] Replace order  
    _Modify existing orders without canceling._
  - [ ] Trade simulator (practice trading with virtual money)  
    _Test strategies risk-free._

- Account view
  - [ ] Manage multiple accounts on the trading platform  
    _Switch between accounts without logging out._
  - [ ] Account performance analytics (e.g., CAGR, Sharpe ratio)  
    _Track long-term performance and risk-adjusted returns._

### Future Feature Suggestions

- **Social Integration**
  - [x] Investor Groups for collaborative portfolio sharing
    - Create public or private investor groups
    - Join and leave groups with member management
    - View shared portfolios within groups
    - Group admin controls
  - [ ] Reddit integration for trending tickers and sharing results.
  - [ ] Twitter sentiment tracking and sharing.
  - [ ] Community-driven trade ideas and discussions.

- **Machine Learning & Analytics**
  - [ ] AI-powered price target and trade recommendations.
  - [ ] Portfolio optimization using machine learning.
  - [ ] Sentiment analysis for news and social media.
  - [ ] Risk exposure and sector allocation heatmaps.

- **Notifications & Alerts**
  - [x] Custom price alerts for stocks, options, and crypto.
  - [x] Earnings and dividend Action Center alerts.
  - [x] News alerts for portfolio holdings.

- **Mobile & Usability Enhancements**
  - [x] Offline mode for portfolio, watchlists, quotes, and AI trade signals with resilient caching and auto-sync.
  - [x] iOS Live Activities & Dynamic Island Widget for real-time options tracking and 0DTE trailing stops.
  - [x] Landscape Charting & Multi-Column Matrix View for full-screen technical analysis and multi-leg order execution.
  - [x] Push notifications for trade execution and alerts.
  - [x] Home screen widgets for quick updates.

- **Collaboration & Sharing**
  - [x] Investor Groups with portfolio sharing
  - [ ] Shared watchlists with friends.
  - [ ] Group discussions for specific assets.
  - [ ] Public leaderboards for portfolio performance.

---

- [App Launcher Icon](https://icon.kitchen/i/H4sIAAAAAAAAAz2PQQvCMAyF%2F8vzuoswQXrdH%2FCwm4h0a9oVu2V0rSJj%2F910ipfk8RLyvax46pBpgVphdHy0A40EZXVYqIJ1TfCzjqmMF5IGQ1bnkFDB9zyJkSJNxk%2FunmdsFTrXvme5gJ4DR1nrXLMrhUNdn7W14qVCMVAp5p1y0aacKJTEM9TxVCF6NwiwyI5T4vGrA9ndFZT9o34hxRvZ5FDeuUJPJrI3JSkvUl%2FU4bZ9AAfiKa7xAAAA)

## Testing

- Run unit tests for the app:

```bash
cd src/robinhood_options_mobile
flutter test
```

- Run a single test file (example):

```bash
flutter test test/user_model_test.dart
```

## Developer Reference

- Key files:
  - `lib/main.dart` - App entrypoint and provider wiring
  - `lib/model/user.dart` - User model and investment profile fields
  - `lib/services/generative_service.dart` - AI prompt generation and `portfolioPrompt()`
  - `lib/widgets/investment_profile_settings_widget.dart` - Investment profile UI
  - `functions/` - Server-side Firebase Functions and helpers

## Infrastructure & CI/CD

- **[Secure OAuth Token Storage](secure-token-storage.md):** Broker and MCP OAuth credentials use platform secure storage, with legacy migration, cloud-document redaction, and explicit sign-out/unlink/disconnect cleanup.
- **[Mobile CI/CD Setup](mobile-ci-setup.md):** Guide for configuring GitHub Actions secrets for iOS and Android builds.

## Future Enhancements

This project is actively evolving. For a comprehensive roadmap of planned features and enhancements, see [ROADMAP.md](../ROADMAP.md).


## Support

- For issues related to investment profile behavior or AI prompts:
  1. Check `lib/services/generative_service.dart` for prompt construction
  2. Review unit tests under `test/`
  3. Use Firebase emulator for local testing of functions
  4. Contact the development team with reproducible steps and sample user data