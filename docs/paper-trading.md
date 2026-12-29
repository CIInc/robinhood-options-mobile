# Paper Trading

## Overview

Paper Trading is a fully featured simulation environment that allows you to practice trading strategies, test the platform's features, and validate automated agents without risking real capital. The system is built on a robust `PaperService` architecture that ensures simulated orders and portfolios behave realistically.

## Getting Started

Your paper trading account is initialized with a simulated equity of **$100,000**.
*   **Guest Mode:** Unauthenticated users can explore paper trading immediately from the welcome screen without signing up. Simulated balances, open positions, and orders are persisted locally on the device.
*   **Account Migration:** When a guest user registers or logs in with Google, Apple, Phone, or Email, their simulated portfolio is automatically transferred to their permanent authenticated account via the `migrateGuestPaperAccount` Cloud Function. If the registered account already has an active paper portfolio, an interactive conflict resolution dialog lets them choose whether to keep their signed-in portfolio or replace it with their guest portfolio (merging trade and equity history in both cases).
*   **Reset:** You can reset your paper account at any time from **Profile → Brokerage Accounts → Paper Trading → Reset**. The confirmation dialog warns how many open positions and working orders will be cleared, leaves live accounts untouched, and lets you choose a starting capital amount (with `$25k`, `$50k`, `$100k`, and `$250k` presets, or any positive custom amount up to `$100,000,000`). Resetting clears open positions (stocks, options, futures), pending orders, fill history, and equity history.
*   **Switching:** Toggle between "Live" and "Paper" modes using the switch in the main navigation drawer or Agentic Trading settings.

### Resetting Your Paper Account

| Confirmation Dialog (Default) | Preset Selected (`$50k`) |
| --- | --- |
| ![Reset paper account confirmation dialog with default starting capital and open-position warning](images/paper-account-reset/02_reset_dialog_default.png) | ![Reset paper account confirmation dialog with the $50k preset selected](images/paper-account-reset/03_reset_dialog_preset.png) |

## Dashboard Features

The Paper Trading Dashboard offers a comprehensive view of your simulated portfolio:

### 1. Portfolio Overview
*   **Total Equity:** Real-time value of cash + positions.
*   **Intraday Chart (`1H` / `1D`):** Reconstructs an intraday curve from your current stock holdings' 5-minute bars (holding options, futures, and any unavailable symbol steady at current value and aligning the final point with live equity). Multi-day views use daily equity snapshots stored in Firestore (authenticated) or locally on-device (guest mode).
*   **P&L:** Total Profit/Loss since inception (or last reset).
*   **Day P&L:** Daily change in value.
*   **Buying Power:** Differentiates between paper and real account buying power during order placement.

![Paper trading intraday 1D portfolio chart](images/paper-trading/intraday_1d_portfolio_chart.png)

### 2. AI-Powered Analysis
Tap the **Analytics (Magic Wand/Chart)** icon to trigger an AI analysis of your paper portfolio.
*   **Generative Insights:** The AI acts as a portfolio manager, reviewing your current holdings, cash levels, and performance using the `GenerativeService`.
*   **Portfolio Analysis:** It provides qualitative feedback on diversification, risk exposure, and suggestions for improvement based on simulated data.

### 3. Asset Allocation
Visual charts display your capital distribution:
*   **Interactive Charts:** Explore your distribution via the `community_charts_flutter` package.
*   **Stocks vs. Options vs. Cash:** See exactly how leveraged you are.
*   **Sector Breakdown:** Understand your industry exposure with updated asset color mapping.

### 4. Active Positions
Manage your simulated trades directly from the list:
*   **Quotes:** Real-time (or delayed, depending on plan) price updates.
*   **Closing:** Swipe or tap to close positions at current market prices.

## Technical Architecture

See the full [Paper Trading Architecture & Technical Design](paper-trading-architecture.md) for component diagrams, data model, and execution flows. In brief:

- **PaperTradingStore:** The single execution engine — owns cash, positions, and history; applies slippage/commission; persists to Firestore.
- **PaperService:** `IBrokerageService` adapter for paper accounts — serves reads (quotes, positions, charts) and delegates all order placement to the engine.
- **Testing:** Extensively tested using `fake_cloud_firestore` to ensure data integrity and realistic state mutations.
- **Model Integration:** Shares the same underlying models as live trading for a seamless transition between modes.

## Integration with Agentic Trading

The Agentic Trading system fully supports Paper Trading.
*   **Testing Strategies:** You can run automated agents in Paper Mode to verify their performance in current market conditions.
*   **Performance Tracking:** Paper trades are tracked separately in the **Agentic Trading Performance** widget (use the filter to toggle between Live and Paper history).
*   **Notifications:** Push notifications for automated trades explicitly indicate "[PAPER]" to differentiate from live execution.
