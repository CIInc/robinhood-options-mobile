# Options Wheel & Roll-Campaign Adjusted Cost-Basis Ledger

Issue: [#677](https://github.com/CIInc/robinhood-options-mobile/issues/677)

The **Options Campaign Ledger** is a deterministic, on-device analytics engine that chains filled equity lots, cash-secured puts (CSPs), covered calls, multi-leg roll orders, option assignments, and paid/reinvested dividends per underlying ticker into open and closed wheel campaigns.

> **Tax-Basis Disclaimer:** Effective adjusted breakeven is an analytical tracking metric that offsets stock cost basis by cumulative option credits/debits and paid dividends. It is **not** IRS Form 8949 tax cost basis and never modifies brokerage records.

## Architecture

- **Models:** `src/robinhood_options_mobile/lib/model/option_campaign_ledger_models.dart`
  - `OptionCampaignStatus` (`open`, `closed`)
  - `OptionCampaignPhase` (`csp`, `assigned`, `coveredCall`, `rolled`, `closed`, `other`)
  - `OptionCampaignOpeningLot` (optional live-holding cost basis seed for pre-history covered calls)
  - `OptionCampaignEventType` (`stockBuy`, `stockSell`, `cspOpen`, `cspClose`, `cspAssignment`, `ccOpen`, `ccClose`, `ccAssignment`, `optionRoll`, `otherOptionCredit`, `otherOptionDebit`, `dividend`)
  - `OptionCampaignEvent` (`isWheelEvent`, `isOptionEvent`), `OptionCampaign` (`isWheelCampaign`, `isShortDuration`, `cumulativeReturnPct`, `safeAnnualizedYield`, `wheelDurationDays`, `nearestOpenShortLegDte`, `phase`), and `OptionCampaignSummary`
- **Service:** `src/robinhood_options_mobile/lib/services/option_campaign_ledger_service.dart`
  - Pure Dart `OptionCampaignLedgerService.buildCampaigns(...)` deduplicates orders/events/dividends by ID (or deterministic fallback key), filters out cancelled/rejected/unfilled orders, and chains events chronologically per normalized ticker.
  - Defaults to `wheelOnly: true`, excluding pure buy-and-hold stock lots, standalone directional long options, unrelated long options inside active wheel campaigns, and DRIP reinvestments (`InstrumentOrder.isDrip` via `placedAgent` / `dripDividendId` with fractional fallback).
  - Tracks individual `_OpenShortLeg` objects with end-of-day expiration settlement (`expireLegsAsOf`), live-position reconciliation (`openOptionSymbols` / `heldStockSymbols`) for missing `expirationDate` payloads, defense-in-depth `accountNumber` filtering, 2-hour synthetic `BTC + STO` roll pairing, opening-lot seeding for pre-history covered calls, and CSP-strike breakeven precedence when share count is below `100 × openShortPutContracts`.
  - Supports CSP/CC open/close/roll/assignment, average-cost stock lots, prorated partial-history sell P&L, paid/reinvested dividends parsed via `DividendPaymentEvent.fromDividendMap`, and watermarked CSV export (`exportToCsv`).
  - Guards `< 7d` cycles against inflated annualized yields (`safeAnnualizedYield` / cumulative return `% (<7d)`).
- **UI Components:** `src/robinhood_options_mobile/lib/widgets/option_campaign_ledger_card.dart`
  - `OptionCampaignLedgerCard` — `320px`-safe summary card mounted in `OptionPositionsWidget` below `Pin-Cliff Radar`, with an on-tap **"Load Wheel & Roll Campaign Ledger"** prompt when orders haven't been hydrated yet (hydrating `OptionOrderStore`, `InstrumentOrderStore`, `OptionEventStore`, and `DividendStore`) and lightweight snapshot memoization.
  - `OptionCampaignTickerBanner` — compact per-ticker adjusted-breakeven banner mounted in `OptionDefensePlaybookWidget`.
  - `OptionCampaignLedgerSheet` — modal bottom sheet with masked summary strip (`Open Risk`, `Net Premium`, `Closed P&L`), single-row horizontal filter bar (`All` / `Open` / `Closed` / `Wheel Only`), sort menu (`Newest`, `Highest Yield`, `Highest Open Risk`), native CSV share sheet (`share_plus` with clipboard fallback), phase badges, open DTE chips, collapsed fractional-buy date ranges, `vs. BE` cushion pill, `CLOSED` `Stock P&L` / `Realized` breakdown, and 1-tap `Open <SYMBOL>` navigation to `OptionDefensePlaybookWidget`.

## Privacy & Accessibility Safeguards

- Runs strictly on-device over hydrated `InstrumentOrderStore`, `OptionOrderStore`, `OptionEventStore`, and `DividendStore` records with zero Firestore uploads.
- Honors `AccountStore.showBalances` masking across total dollar figures, per-share event labels, summary strips, and `Semantics` labels (defaulting fail-closed if `AccountStore` is unavailable).
- Consolidates card and banner announcements into single screen-reader `Semantics` labels with `button: true` on interactive summary cards.
- Account switches clear `OptionOrderStore`, `InstrumentOrderStore`, `OptionEventStore`, `DividendStore`, and `InterestStore` (PR `#729`), backed by `accountNumber` filtering in `buildCampaigns`.

## Demo Mode Screenshots

### On-Tap Load Prompt (Before History Is Hydrated)
![Load Wheel & Roll Campaign Ledger prompt in Demo Mode](images/options-campaign-ledger/campaign-ledger-load-prompt.png)

### Portfolio Summary Card (`OptionPositionsWidget`)
![Options Campaign Ledger summary card in Demo Mode](images/options-campaign-ledger/campaign-ledger-card.png)

### Filterable Wheel & Roll Campaign Ledger Sheet (Single-Row Filters, Sort & Share Sheet)
![Options Campaign Ledger sheet in Demo Mode](images/options-campaign-ledger/campaign-ledger-sheet.png)

### Expanded Covered Call Timeline (`F` with Collapsed DRIP Date Range)
![Expanded Options Campaign Ledger event timeline in Demo Mode](images/options-campaign-ledger/campaign-ledger-expanded.png)
