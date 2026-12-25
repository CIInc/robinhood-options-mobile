# Unified Catalyst Calendar

Chronological on-device multi-asset catalyst calendar combining upcoming ex-dividend and dividend payable dates, earnings blackouts, multi-leg expiration pin-cliff risks, `<= 3 DTE` short-option assignment expirations, optional all-expiration option tracking, futures expirations / First Notice Dates, and Tier-1 US macro catalysts (CPI, PCE, FOMC, NFP, Triple Witching OPEX) ([#381](https://github.com/CIInc/robinhood-options-mobile/issues/381)).

## Overview

Previously, dividend dates, earnings blackout windows, `<= 3 DTE` short-option expirations, futures expirations, and macro catalysts were evaluated in separate services. The Unified Catalyst Calendar consolidates already hydrated on-device data into a single interactive month calendar grid and sortable, filterable timeline without sending private holdings to external services.

## Architecture

- **Service (`lib/services/catalyst_calendar_service.dart`):**
  - `CatalystCalendarEvent` includes optional `optionPosition`, `futuresPosition`, `pinCliffResult`, `exDividendDate`, and `upcomingDividendAmount` payloads so rows can navigate directly to their underlying detail screen.
  - `CatalystCalendarService.buildTimeline(...)` aggregates:
    1. **Ex-Dividend Dates** (`DividendPaymentEvent.exDividendDate` from `DividendStore`) within the horizon (default `30` days), elevating severity and attaching **`Roll Ahead of Ex-Div`** when a short call exists on the same underlying.
    2. **Dividend Payable Dates** (`DividendPaymentEvent.payableDate` from `DividendStore`) showing scheduled cash or DRIP payouts (masked when `showBalances == false`).
    3. **Earnings Blackouts** (`EarningsBlackoutService.extractNextEarnings` from `InstrumentPositionStore` + `OptionPositionStore`), flagging active blackout windows (`<= 5` days by default) and attaching **`Defense Playbook`** when options exposure exists on the symbol.
    4. **Multi-Leg Pin-Cliff Risks** (`PinCliffSimulatorService.analyzePosition` within `<= 3 DTE`), attaching **`Defense Playbook`** and estimated Monday-open margin jump.
    5. **Option Expirations** — `<= 3 DTE` single-leg short options by default (`Assignment` badge), plus optional `includeLongOptions: true` (`All Expirations` toggle up to 365 days, `Expiration` badge with human-formatted strategy names such as `Long Call`).
    6. **Futures Expirations & First Notice Dates** (`FuturesPositionStore`) showing contract `firstNoticeDate` and `expiration`/`lastTradeDate` with masked `Notional`.
    7. **Tier-1 US Macro Catalysts** (`MacroEventBlackoutService.generateUpcomingCatalysts`) plotting CPI, PCE, FOMC, NFP, and Triple Witching OPEX with Eastern Time timestamps.
  - Sorted chronologically by `date` asc, then `severity` desc, then `symbol` asc.
  - `CatalystCalendarService.filterByKind(...)` powers horizontal filter chips (`All`, `Ex-Div` including payable dates, `Earnings`, `Assignment` including pin cliffs and futures expirations, `Macro`).
- **Widget (`lib/widgets/catalyst_calendar_widget.dart`):**
  - Wired into the **Action Center** footer row (`ActionCenterWidget` / `HomePage._openCatalystCalendar`, `ValueKey('catalyst_calendar_button')`) with live `DividendStore`, `FuturesPositionStore`, `filteredStocks`, and `filteredOptions`.
  - **Interactive Month Calendar Grid:** Default view with `‹ Month Year ›` navigation, color-coded event-type dots (deduplicated up to 3 distinct kinds per day), tap-to-filter day selection (`Show all dates` reset), and an AppBar **Calendar / List view** toggle.
  - **Month-Scoped Calendar View:** Calendar View always reads the full timeline (`allExpirationEvents ?? events`), hides the `All Expirations` chip, scopes the list below to the visible month (or tapped day), and displays a **`Next position event: <date> →`** jump link when a month has no position-specific catalysts. List View retains the `All Expirations` chip and full chronological timeline.
  - **Color-Coded Event Kinds (`_catalystKindColor`):** Consistent dark/light-aware colors across filter chip label dots (`7×7`), calendar day dots, card icons/badges, and the macro detail sheet (`Ex-Div` green, `Dividend Payable` teal, `Earnings` amber, `Assignment / Expiration` red, `Pin Cliff` deep orange, `Futures` purple, `Macro` light blue).
  - **Row-Level Sub-Routes (`onEventTap`):** Tapping any row navigates cleanly — `macroCatalyst` opens an in-widget detail bottom sheet, `futuresExpiration` opens `FutureInstrumentWidget` (blocked with a `SnackBar` in aggregate mode), option events open `InstrumentWidget`, and `Ex-Div` / `Dividend Payable` / `Earnings` route via `PortfolioNavigator.openSymbol`. Trailing chevrons (`Icons.chevron_right`) signal tappability.
  - **Privacy & Masking:** Respects `AccountStore.showBalances`, displaying `$••••••` on dollar impacts and `"amount hidden"` in spoken `Semantics` labels when masked.
  - **Accessibility:** Wraps only non-interactive header + badge content in `Semantics(excludeSemantics: true)` so the **`Roll Ahead of Ex-Div`** / **`Defense Playbook`** button remains independently focusable by VoiceOver/TalkBack.
  - **Aggregate View Safeguard:** Blocks action and futures routing when `disableNavigation: true` or `BrokerageUserStore.aggregateAllAccounts == true`, displaying an explanatory `SnackBar`.
  - **Responsive Layout:** Horizontal filter scroll with compact dot-in-label chips, `Expanded` text with ellipsis, and `Wrap` badge rows avoid `RenderFlex` overflows down to `320px`.
- **Account URL Matching Fix (`lib/widgets/home_widget.dart`):**
  - Updated `_matchesAccount()` to compare normalized trailing account-number segments so Robinhood internal shard-router `/accounts/` URLs match `/positions/` and `/options/aggregate_positions/` public URLs; updated `didUpdateWidget()` to compare `service.runtimeType`.

## Screenshots

Captured on **iPhone 18 Pro** (iOS 27.2) with zero PII:

| Month Calendar Grid | All Catalysts | Assignment Filter | Masked Balances (`$••••••`) | Empty State (Live App) |
| :---: | :---: | :---: | :---: | :---: |
| ![Interactive Month Calendar grid showing severity dots and Macro/Futures/Dividend events](images/catalyst-calendar/month-calendar.png) | ![All Catalysts timeline showing Ex-Div, Pin Cliff, Assignment, and Earnings cards](images/catalyst-calendar/all-catalysts.png) | ![Assignment filter showing SPY Pin-Cliff and QQQ Short Option Expiring](images/catalyst-calendar/assignment-filter.png) | ![Masked Balances state hiding Est. Dividend, Est. Margin Jump, and Collateral](images/catalyst-calendar/masked-balances.png) | ![Empty State navigated live from Options > Calendar](images/catalyst-calendar/empty-state.png) |

- **Entry Point:** Tap the **`Catalyst Calendar`** footer row (`ValueKey('catalyst_calendar_button')`) at the bottom of the **Action Center** card on the Portfolio screen (`ActionCenterWidget`).
- **Month Calendar Grid:** Shows the current month with deduplicated color-coded event-type dots, tap-to-filter day selection, `Next position event: <date> →` jump link for macro-only months, and Calendar/List toggle.
- **Row Sub-Routes & CTAs:** Tap any row for its detail route/bottom sheet (chevron affordance), or tap **`Roll Ahead of Ex-Div`** / **`Defense Playbook`** directly on actionable cards.
- **Assignment Filter:** Isolates multi-leg pin-cliff simulations (`SPY`), `<= 3 DTE` short-option expirations (`QQQ`), and futures expirations.
- **Masked Balances:** Strictly honors `AccountStore.showBalances == false`, replacing dollar impacts with `$••••••` and speaking `"amount hidden"` in `Semantics` labels.
- **Empty State:** Shown when no catalysts exist for the active account.

## Verification

- Unit & widget tests: `src/robinhood_options_mobile/test/catalyst_calendar_test.dart` (5/5 passing)
