# Options Wheel & Roll-Campaign Adjusted Cost-Basis Ledger

Issue: [#677](https://github.com/CIInc/robinhood-options-mobile/issues/677)

The **Options Campaign Ledger** is a deterministic, on-device analytics engine that chains filled equity lots, cash-secured puts (CSPs), covered calls, multi-leg roll orders, option assignments, and paid/reinvested dividends per underlying ticker into open and closed wheel campaigns.

> **Tax-Basis Disclaimer:** Effective adjusted breakeven is an analytical tracking metric that offsets stock cost basis by cumulative option credits/debits and paid dividends. It is **not** IRS Form 8949 tax cost basis and never modifies brokerage records.

## Architecture

- **Models:** `src/robinhood_options_mobile/lib/model/option_campaign_ledger_models.dart`
  - `OptionCampaignStatus` (`open`, `closed`)
  - `OptionCampaignEventType` (`stockBuy`, `stockSell`, `cspOpen`, `cspClose`, `cspAssignment`, `ccOpen`, `ccClose`, `ccAssignment`, `optionRoll`, `otherOptionCredit`, `otherOptionDebit`, `dividend`)
  - `OptionCampaignEvent`, `OptionCampaign`, and `OptionCampaignSummary`
- **Service:** `src/robinhood_options_mobile/lib/services/option_campaign_ledger_service.dart`
  - Pure Dart `OptionCampaignLedgerService.buildCampaigns(...)` deduplicates orders/events/dividends by ID (or deterministic fallback key), filters out cancelled/rejected/unfilled orders, and chains events chronologically per normalized ticker.
  - Defaults to `wheelOnly: true`, excluding pure buy-and-hold stock lots and standalone directional long options so only CSP, covered call, assignment, and roll campaigns appear.
  - Supports CSP open/close/roll/assignment, covered call open/close/roll/assignment, average-cost stock lots, prorated partial-history sell P&L, and paid/reinvested dividends parsed via `DividendPaymentEvent.fromDividendMap`.
  - Automatically closes a campaign and starts a fresh cycle whenever share count and open short option legs return to zero.
- **UI Components:** `src/robinhood_options_mobile/lib/widgets/option_campaign_ledger_card.dart`
  - `OptionCampaignLedgerCard` — `320px`-safe summary card mounted in `OptionPositionsWidget` below `Pin-Cliff Radar`.
  - `OptionCampaignTickerBanner` — compact per-ticker adjusted-breakeven banner mounted in `OptionDefensePlaybookWidget`.
  - `OptionCampaignLedgerSheet` — modal bottom sheet with `All` / `Open` / `Closed` filter chips and expandable per-campaign event timelines.

## Privacy & Accessibility Safeguards

- Runs strictly on-device over hydrated `InstrumentOrderStore`, `OptionOrderStore`, `OptionEventStore`, and `DividendStore` records with zero Firestore uploads.
- Honors `AccountStore.showBalances` masking across total dollar figures, per-share event labels, and `Semantics` labels (defaulting fail-closed if `AccountStore` is unavailable).
- Consolidates card and banner announcements into single screen-reader `Semantics` labels with `button: true` on interactive summary cards.

## Demo Mode Screenshots

### On-Tap Load Prompt (Before History Is Hydrated)
![Load Wheel & Roll Campaign Ledger prompt in Demo Mode](images/options-campaign-ledger/campaign-ledger-load-prompt.png)

### Portfolio Summary Card (`OptionPositionsWidget`)
![Options Campaign Ledger summary card in Demo Mode](images/options-campaign-ledger/campaign-ledger-card.png)

### Filterable Wheel & Roll Campaign Ledger Sheet (`All` / `Open` / `Closed` / `Wheel Only` + CSV Export)
![Options Campaign Ledger sheet in Demo Mode](images/options-campaign-ledger/campaign-ledger-sheet.png)

### Expanded Wheel Campaign Timeline (`LYFT`)
![Expanded Options Campaign Ledger event timeline in Demo Mode](images/options-campaign-ledger/campaign-ledger-expanded.png)
