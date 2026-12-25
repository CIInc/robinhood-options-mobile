# Unified Catalyst Calendar

Chronological on-device catalyst timeline combining upcoming ex-dividend dates, earnings blackouts, multi-leg expiration pin-cliff risks, and `<= 3 DTE` short-option assignment expirations ([#381](https://github.com/CIInc/robinhood-options-mobile/issues/381)).

## Overview

Previously, dividend ex-dates, earnings blackout windows, and `<= 3 DTE` short-option expirations were evaluated in separate services. The Unified Catalyst Calendar consolidates already hydrated on-device data into a single sortable, filterable timeline without sending private holdings to external services.

## Architecture

- **Service (`lib/services/catalyst_calendar_service.dart`):**
  - `CatalystCalendarService.buildTimeline(...)` aggregates:
    1. **Ex-Dividend Dates** (`DividendPaymentEvent`) within the horizon (default `30` days), elevating severity and attaching **`Roll Ahead of Ex-Div`** when a short call exists on the same underlying.
    2. **Earnings Blackouts** (`EarningsBlackoutService.extractNextEarnings`), flagging active blackout windows (`<= 5` days by default) and attaching **`Defense Playbook`** when options exposure exists on the symbol.
    3. **Multi-Leg Pin-Cliff Risks** (`PinCliffSimulatorService.analyzePosition` within `<= 3 DTE`), attaching **`Defense Playbook`** and estimated Monday-open margin jump.
    4. **Single-Leg Short-Option Expirations** (`<= 3 DTE`), attaching **`Defense Playbook`** and collateral/market value impact.
  - Sorted chronologically by `date` asc, then `severity` desc, then `symbol` asc.
  - `CatalystCalendarService.filterByKind(...)` powers horizontal filter chips (`All`, `Ex-Div`, `Earnings`, `Assignment` including pin cliffs).
- **Widget (`lib/widgets/catalyst_calendar_widget.dart`):**
  - Standalone `CatalystCalendarWidget` with date-grouped timeline cards, horizontal filter chips, and graceful empty state.
  - **Privacy & Masking:** Respects `AccountStore.showBalances`, displaying `$••••••` on dollar impacts and `"amount hidden"` in spoken `Semantics` labels when masked.
  - **Accessibility:** Wraps only non-interactive header + badge content in `Semantics(excludeSemantics: true)` so the **`Roll Ahead of Ex-Div`** / **`Defense Playbook`** button remains independently focusable by VoiceOver/TalkBack.
  - **Aggregate View Safeguard:** Blocks action routing when `disableNavigation: true` or `BrokerageUserStore.aggregateAllAccounts == true`, displaying an explanatory `SnackBar`.
  - **Responsive Layout:** Horizontal filter scroll, `Expanded` text with ellipsis, and `Wrap` badge rows avoid `RenderFlex` overflows down to `320px`.

## Verification

- Unit & widget tests: `src/robinhood_options_mobile/test/catalyst_calendar_test.dart`
