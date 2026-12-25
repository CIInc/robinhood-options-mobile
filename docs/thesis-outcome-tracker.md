# Investor Groups 2.0 — Verifiable `%`-Only Thesis Outcome Tracker

Privacy-safe, on-device thesis outcome tracking and 1-tap `Test in Backtest` replay for `InvestorGroupAnalysisBoardWidget` ([#366](https://github.com/CIInc/robinhood-options-mobile/issues/366)).

## Overview

Members sharing trade theses in Investor Groups previously posted static text without automated outcome tracking or strategy replayability. This feature adds optional structured thesis metadata (`entryReferencePrice`, `entryTimestamp`, `spyEntryPrice`, `targetPercent`, `invalidationPercent`, and `strategyTemplateJson`), evaluates directional `%` return and benchmark-relative `%` alpha vs. `SPY` on-device without disclosing dollar balances, and lets members replay attached strategy templates in `BacktestingWidget` without mutating live `AgenticTradingConfig`.

## Architecture

- **Model (`src/robinhood_options_mobile/lib/model/group_analysis.dart`):**
  - Extended `GroupAnalysisPost` with optional backward-compatible fields: `entryReferencePrice`, `entryTimestamp`, `spyEntryPrice`, `targetPercent`, `invalidationPercent`, and `strategyTemplateJson`.
  - Safe `strategyTemplate` getter catches malformed JSON and returns `null`; `fromJson` normalizes map keys with `key.toString()`.
  - No `firestore.rules` changes required (existing author create/update rules on `/investor_groups/{groupId}/analyses/{analysisId}` cover optional fields).
- **Service (`src/robinhood_options_mobile/lib/services/thesis_outcome_tracker_service.dart`):**
  - `ThesisOutcomeStatus`: `active`, `targetReached`, `invalidated`, `expired`.
  - `ThesisOutcomeTrackerService.evaluate(...)` computes directional `%` return (inverting raw return for `bearish` theses), `SPY`-relative `%` alpha, horizon expiry (`shortTerm` = 30d, `mediumTerm` = 180d, `longTerm` = 365d), and stale-quote detection (`> 24h` or missing timestamp).
  - Strictly `%`-only output in both display strings and consolidated `semanticsLabel` (zero dollar amounts, share counts, or tax-lot exposure; neutral `0.0%` for flat returns; `.isFinite` guards on numeric inputs).
- **Widgets (`src/robinhood_options_mobile/lib/widgets/thesis_outcome_tracker_card.dart` & `investor_group_analysis_board_widget.dart`):**
  - Compact `320px`-safe `ThesisOutcomeTrackerCard` displaying status badge, `%` return, `%` alpha vs. `SPY`, target/stop `%` chips, quote provenance chip, non-advisory disclaimer, and an independently focusable **`Test in Backtest`** CTA (kept outside `Semantics(excludeSemantics: true)`).
  - Default `onTestInBacktest` pushes `BacktestingWidget(brokerageUser:, prefilledSymbol:, prefilledStrategyConfig:)` read-only without mutating live `AgenticTradingConfig`.

## Screenshots

Captured on **iPhone 18 Pro** (iOS 27.2) in Dark Mode with zero PII:

| Compact Feed Cards | Detail Sheet + `Test in Backtest` | Invalidated & Expired | Empty State |
| :---: | :---: | :---: | :---: |
| ![Compact Active and Target Reached thesis outcome cards](images/thesis-outcome-tracker/all-outcomes.png) | ![Detail sheet showing outcome card and Test in Backtest button](images/thesis-outcome-tracker/detail-sheet.png) | ![Invalidated bearish thesis and Expired thesis cards](images/thesis-outcome-tracker/invalidated-and-expired.png) | ![Analysis Board empty state](images/thesis-outcome-tracker/empty-state.png) |

- **Compact Feed Cards:** Keep feed rows concise with `%` outcome chips (`Active`, `+12.5%`, `+9.5% vs SPY`, `Target +15.0%`, `Stop -5.0%`), quote provenance (`Quote 45m ago`), and the non-advisory `%`-only disclaimer.
- **Detail Sheet + `Test in Backtest`:** Full `ThesisOutcomeTrackerCard` with the independently focusable **`Test in Backtest`** CTA sits inside `_showAnalysisDetailSheet`, opening `BacktestingWidget` prefilled with the thesis ticker (fixing `symbolFilter` empty-list overwrite in `backtesting_widget.dart`).
- **Invalidated & Expired:** `TSLA` bearish thesis (`Invalidated`, `-6.0%`, `-9.0% vs SPY`) and `MSFT` past its 30-day window (`Expired`, `+3.5%`, `+0.5% vs SPY`).
- **Empty State:** Live `Analysis Board` screen when no theses have been shared yet.

## Verification

- `dart format` & `dart analyze`: **No issues found**
- `flutter test test/thesis_outcome_tracker_test.dart`: **7/7 passed** (unit + `320px` widget test)
- Impacted existing suites (`investor_group_analysis_board_test.dart`, `social_discussion_threads_test.dart`, `social_trade_ideas_service_test.dart`, `following_activity_feed_widget_test.dart`): **41/41 total passed**
- Adversarial Critic: **`approved: true`** (all 7 `AGENTS.md` invariants verified; 0 blocking issues)
