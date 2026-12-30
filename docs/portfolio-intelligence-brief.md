# Portfolio-Scoped Morning & Weekly Intelligence Brief

**Issue:** [#686](https://github.com/CIInc/robinhood-options-mobile/issues/686)

The **Intelligence Brief** consolidates overnight/weekly movers, upcoming catalysts (`7D` Morning / `14D` Weekly), recent SEC/Congress disclosures (`Form 4`, `8-K`, `Congress`), and scoped Action Center alerts **strictly on-device** for held and watched tickers.

> **Privacy & Disclaimer:** Multi-account context is assembled locally on-device without uploading holdings to shared collections. Optional AI narrative summaries are strictly **opt-in**, pass `includeProfile: false, includePortfolio: false`, and use `PortfolioBriefService.buildAnonymizedPrompt` (no dollar balances, share quantities, account numbers, or brokerage identifiers). Informational only — not investment advice.

## Screenshots (Demo Mode)

| Intelligence Brief Card (`Insights` section) | Full Brief Sheet & Opt-in AI Summary |
| :---: | :---: |
| ![Intelligence Brief card](images/portfolio-intelligence-brief/01-brief-card.png) | ![Morning Intelligence Brief sheet](images/portfolio-intelligence-brief/02-brief-sheet.png) |

## Key Capabilities

1. **Cadence Horizons (`Morning` & `Weekly`)**
   - **Morning:** 24h movers, 7-day catalyst horizon, 2-day filing lookback.
   - **Weekly:** 7-day review, 14-day catalyst horizon, 7-day filing lookback.
   - Switching cadence inside the sheet stays synced back to the card.
2. **Per-Section Provenance & Freshness**
   - Every section displays its data source, local timestamp, and staleness tier (`Fresh` ≤ 24h, `Aging` 25–72h, `Stale` > 72h).
3. **Opt-In Anonymized Gemini Narrative**
   - Never fires automatically. When tapped, sends only ticker symbols, `%` moves, catalyst kinds/countdowns, and filing/alert counts.
4. **Fail-Closed Privacy & Accessibility**
   - `PortfolioBriefCard` and `PortfolioBriefSheet` default `showBalances` to `false` (dollar mover changes hidden when masked).
   - Verified overflow-free at `320px` width with consolidated `Semantics`.

## Architecture & Files

- **Models:** [`lib/model/portfolio_brief_models.dart`](../src/robinhood_options_mobile/lib/model/portfolio_brief_models.dart)
- **Service:** [`lib/services/portfolio_brief_service.dart`](../src/robinhood_options_mobile/lib/services/portfolio_brief_service.dart)
- **UI Card & Sheet:** [`lib/widgets/portfolio/portfolio_brief_card.dart`](../src/robinhood_options_mobile/lib/widgets/portfolio/portfolio_brief_card.dart)
- **Integration:** Top of [`InsightsSectionPage`](../src/robinhood_options_mobile/lib/widgets/portfolio/insights_section_page.dart)
- **Tests:** [`test/portfolio_brief_test.dart`](../src/robinhood_options_mobile/test/portfolio_brief_test.dart)
