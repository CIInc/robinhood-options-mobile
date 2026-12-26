# Macro Assessment

## Overview

The Macro Assessment engine provides a real-time, quantitative evaluation of the overall market environment. It analyzes 19 institutional-grade macroeconomic indicators to determine the current risk regime: **RISK_ON**, **RISK_OFF**, or **NEUTRAL**. This assessment is used to inform trading decisions, adjust risk parameters, and provide context for automated strategies.

## Core Components

The assessment algorithm aggregates data from 19 indicators across four primary pillars:

### 1. Volatility (VIX & MOVE)
*   **VIX (Equities):** We analyze the CBOE Volatility Index to gauge market fear. Low VIX (< 20) is constructive, while spikes above 30 indicate high stress.
*   **MOVE (Bonds):** The Treasury Volatility Index measures stability in the bond market. Elevated MOVE readings often precede equity de-risking.

### 2. Credit & Liquidity
*   **Yield Curve (10Y-3M):** Monitors growth expectations. Inversions (negative values) are primary recession warnings.
*   **Credit Health (HYG):** Tracks high-yield corporate bonds. Weakness often precedes broad equity sell-offs.
*   **Credit Spreads (LQD):** Comparing investment-grade bonds against Treasuries reveals corporate borrowing stress.
*   **Banking Health (KRE):** Regional banks act as the primary transmission mechanism for domestic liquidity.

### 3. Market Internals & Breadth
*   **Market Trend (SPY):** Analyzes the S&P 500 against its 200-day moving average to define the primary trend.
*   **Advance/Decline (NYA):** Measures the net number of stocks rising versus falling to confirm trend quality.
*   **Breadth Quality (RSP/SPY):** Compares equal-weight vs. cap-weight performance to detect high-concentration fragility.
*   **Small Caps (IWM):** Outperformance in small caps is a key sign of "risk-on" rotation.
*   **Technology Leadership (QQQ):** Tracks Nasdaq-100 leadership as an additional growth and technology risk-appetite signal.

### 4. Global Context & Sentiment
*   **Put/Call Ratio (PCCR):** Extremes act as powerful contrarian signals for market reversals.
*   **Global Risk (EEM):** Monitors stress in emerging markets and global liquidity.
*   **Global Leadership (FXI):** China's credit cycle often leads global risk sentiment.
*   **Commodities (Copper, Gold, Oil):** Dr. Copper tracks industrial demand, while Gold serves as a safe haven and inflation hedge.
*   **Risk Appetite (BTC):** Bitcoin acts as a leading indicator for global speculative liquidity.

## Scoring & Weighting System

The engine computes a **Weighted Macro Score (0-100)** using specific importance factors for each indicator:

| Indicator | Weight | Pillar |
| :--- | :--- | :--- |
| **VIX** | 15% | Volatility |
| **Market Trend (SPY)** | 15% | Trend |
| **TNX / Yield Curve** | 20% | Rates |
| **Credit (HYG/LQD)** | 13% | Credit |
| **Breadth (NYA/RSP)** | 7% | Internals |
| **Others (BTC, Commodities, DXY)** | 30% | Macro Context |

### Status Thresholds
*   **65-100 (`RISK_ON`):** Constructive environment. Standard or aggressive sizing favored.
*   **36-64 (`NEUTRAL`):** Mixed signals. Caution and selective rotation advised.
*   **0-35 (`RISK_OFF`):** Defensive posture. Focus on capital preservation and hedging.

The regime is derived from the same rounded weighted score returned to the app. The score, regime label, allocation guidance, and gauge color therefore always use these inclusive boundaries.

## Integration

### Macro Widget
The **Macro Market State** card provides an at-a-glance view of the current status, score, trend icons, and additional indicators (Put/Call, A/D, Risk Appetite).

### Macro Assessment Dashboard
A dedicated dashboard view (`MacroAssessmentDashboardWidget`) expands the assessment into detailed panels:
- **Indicators Pulse:** A 19-pillar heatmap providing a real-time snapshot of every indicator's signal and trend.
- **Detailed Indicator Sheets:** Tap any pillar to see its current value, momentum tracking, weighted impact, and descriptive analysis.
- **Regime Transition Matrices:** Visualization of "Signal Breadth" to see if the majority of indicators confirm the current status.
- **Dynamic Charting:** Regime-colored score gauge with markers at the 35/65 boundaries, plus score history and regime-transition inspection.

## Automated Trading Integration

*   **Adaptive Position Sizing:** In `RISK_OFF` regimes, automated agents are programmed to automatically reduce position sizes (e.g., 50% reduction).
*   **Regime-Aware Strategy Selection:**
    *   **Risk-On:** Priority on Bull Call Spreads, Long Calls, and Cash Secured Puts.
    *   **Risk-Off:** Priority on Bear Put Spreads, Long Puts, and Covered Calls.
    *   **Neutral:** Priority on Iron Condors, Calendar Spreads, and Butterfly Spreads.
*   **RiskGuard Enforcement:** Advanced risk controls use macro status as a multiplier for sector limits and drawdown protection.

## Historical Tracking

The **AgenticTradingProvider** now maintains a history of previous macro assessments. This enables:
*   **Trend Visualization:** Displaying whether the market regime is improving or deteriorating.
*   **Signal Correlation:** Analyzing how indicator changes correspond to past performance.

## Official Government Inflation Ingestion (FRED)

To complement market-implied **10-Year TIPS Breakeven Expectations** (`TIP`), the backend ingests official monthly US inflation releases from the St. Louis Fed **FRED API** (`functions/src/fred-inflation.ts`):
*   **Series Tracked:** Headline CPI YoY & MoM (`CPIAUCSL`), Core CPI YoY & MoM (`CPILFESL`), Core PCE YoY & MoM (`PCEPILFE`), Effective Fed Funds Rate (`FEDFUNDS`), and **10-Year TIPS Breakeven Inflation Rate (`T10YIE`)**, plus derived **YoY Direction** (`Cooling ↓` / `Heating ↑` / `Steady →`), **Real Policy Rate** (`FEDFUNDS - Core PCE YoY`), and **Official CPI vs. 10Y TIPS Breakeven** spread.
*   **Authentication & Fallback:** Uses the `FRED_API_KEY` Cloud Functions secret against the official FRED JSON API (`api.stlouisfed.org/fred/series/observations`), with automatic fallback to FRED CSV or stale cached data if rate limits or network errors occur.
*   **Release-Aware 30-Day Firestore Cache:** Parsed releases and release dates are cached in Firestore at `macroAssessment/officialInflation` with a 30-day TTL (`OFFICIAL_INFLATION_TTL_MS`), automatically invalidating early whenever a scheduled 8:30 AM ET `CPI` or `PCE` release occurs after `fetchedAt` (`hasInflationReleaseSince`).
*   **Callables & UI:** Exposed directly via the authenticated `getOfficialInflation` callable and automatically embedded into `getMacroAssessment` (`MacroAssessment.officialInflation`), surfacing official CPI YoY, Core CPI YoY, Core PCE YoY, and the latest BLS/BEA release date in `MacroAssessmentDashboardWidget` and `MacroAssessmentWidget`.

![Macro Assessment Economic Cycle Radar with Official CPI](images/macro-assessment/economic-cycle-official-cpi.png)

![Official Government Inflation and Policy Rate Card](images/macro-assessment/official-inflation-card.png)

## Multi-Indicator Signal Collinearity & Alpha Redundancy Heatmap

To prevent stacked, collinear indicators (e.g., `RSI`, `Stochastic %K`, `Williams %R`, `CCI`, `ROC`) from inflating strategy confidence, RealizeAlpha groups all 19 technical indicators into 5 orthogonal clusters (**Trend**, **Momentum**, **Volatility**, **Volume**, **Structure**) and computes a $19 \times 19$ pairwise Pearson correlation matrix and Variance Inflation Factor ($\text{VIF}_i = (R^{-1})_{ii}$):
*   **Backend (`functions/src/indicator-collinearity.ts`):** Evaluates historical bars using index-bounded `evaluateAllIndicators(..., endIndex)` passes, detects `|r| > 0.80` redundant pairs, exposes `computeVifWeightedSignalScore`, and serves authenticated `getIndicatorCollinearity` calls.
*   **On-Device & UI (`IndicatorCollinearityService` & `FactorCollinearityHeatmapWidget`):** Provides an interactive $19 \times 19$ heatmap with cluster filters, tap-to-inspect factor diagnostics, **Most Orthogonal Factors** ranking, and live `|r| > 0.80` collinearity warnings in `BacktestingWidget` (removed from `MacroAssessmentDashboardWidget` to keep single-symbol technical diagnostics separate from the macro pillar indicators).

![Multi-Indicator Signal Collinearity and Alpha Redundancy Heatmap](images/macro-assessment/factor-collinearity-heatmap.png)
*   **Regime Transition Alerts:** Notifications when the macro score crosses key thresholds (e.g., crossing from Neutral to Risk Off).

## Dashboard Layout & Visual States

Recent refinements modularize the dashboard under `lib/widgets/macro/` (`MacroScoreTimeline`, `OfficialInflationCard`, `PillarIndicatorsSection`, `ExpandableMarkdownAnalysis`), align Score Trend ranges with Portfolio (`1W · 1M · 3M · YTD · 1Y`), add collapsible signal-filtered pillar groups, fix the `TIP` ETF display unit (`$`), surface a tappable **Official Inflation** jump chip, switch uncached **AI Analysis** generation to on-demand, and add a collapsible markdown preview.

| Hero Summary (`Rising`, `5 Bull · 2 Neut · 13 Bear`) | Indicators Pulse, Inflation Chip & Score Trend |
| :---: | :---: |
| ![Hero Summary](images/macro-assessment/hero-summary-light.png) | ![Indicators Pulse and Official Inflation Chip](images/macro-assessment/indicators-pulse-inflation-chip.png) |

| Collapsible Pillar Groups & Ticker Subtitles | Collapsible AI Analysis Preview |
| :---: | :---: |
| ![Collapsible Pillar Groups](images/macro-assessment/pillar-groups-collapsed.png) | ![Collapsible AI Analysis](images/macro-assessment/ai-analysis-collapsed.png) |

### Indicator Detail Sheet
Tapping any pillar indicator card opens a detailed bottom sheet (`lib/widgets/macro/indicator_detail_extras.dart`) showing:
- **Weight & Signal Context:** Pillar weight badge, current reading, signal, trend, and momentum.
- **3-Zone Threshold Bar (`IndicatorThresholdBar`):** Visual constructive / elevated / stress range bar with live marker for `VIX`, `^MOVE`, `TNX`, `CURV`, and `PCCR`.
- **Recent Trend Sparkline (`IndicatorSparkline`):** Compact 30-point trend line painted directly from cached `macroHistory` with no extra network calls.
- **Quick Chart Jump:** `View <TICKER> Chart` link for tradable ETF proxies (`GOLD`→`GLD`, `OIL`→`USO`, `COP`→`CPER`, `SPY`, `QQQ`, `HYG`, `LQD`, `TIP`, `KRE`, `EEM`, `FXI`, `IWM`, `BTC`).

![Indicator Detail Bottom Sheet with Threshold Bar and 30D Sparkline](images/macro-assessment/indicator-detail-sheet.png)
