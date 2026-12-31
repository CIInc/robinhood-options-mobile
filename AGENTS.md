# AGENTS.md — RealizeAlpha Coding Agent Guide

This file provides essential architectural context, safety invariants, and workflow rules for AI coding agents working in the **RealizeAlpha** (`robinhood-options-mobile`) repository.

For detailed file-by-file references, also consult [`.github/copilot-instructions.md`](.github/copilot-instructions.md), [`PRODUCT.md`](PRODUCT.md), and [`ROADMAP.md`](ROADMAP.md).

---

## 1. Repository Layout

- **`src/robinhood_options_mobile/`** — Flutter mobile & multi-platform application (Dart).
  - `lib/main.dart` — App entrypoint, Firebase initialization, `MultiProvider` wiring, `RemoteConfigService`, and `NavigationStatefulWidget`.
  - `lib/model/` — `ChangeNotifier` state stores (`PortfolioStore`, `OptionPositionStore`, `InstrumentPositionStore`, `FuturesPositionStore`, `ForexHoldingStore`, `AccountStore`, `BrokerageUserStore`, `AgenticTradingProvider`, `FuturesAutoTradingProvider`, `PortfolioAnalyticsController`, `InvestorGroupStore`, `PaperTradingStore`) and data models.
  - `lib/services/` — Brokerage implementations (`RobinhoodService`, `SchwabService`, `SchwabStreamerService`, `PaperService`, `DemoService`, `FidelityService`) behind `IBrokerageService`, plus domain engines (`TaxOptimizationService`, `RiskCircuitBreakerService`, `RiskCopilotService`, `CopyTradeRiskGuardianService`, `FeatureAccessService`, `SecureTokenStorage`, `GenerativeService`).
  - `lib/widgets/` — Screens, slivers, charts, order entry sheets, and progressive portfolio sections (`lib/widgets/portfolio/`).
  - `test/` — Unit and widget tests (`flutter_test`, `fake_cloud_firestore`, `mockito`).
- **`src/robinhood_options_mobile/functions/`** — Firebase Cloud Functions v2 backend (TypeScript, Node.js).
  - `src/` — Agentic trading crons, 19-indicator technical evaluation (`technical-indicators.ts`), backtesting (`backtesting.ts`), GEX calculation (`gamma-exposure.ts`), options flow (`options-flow.ts`), SEC EDGAR (`sec-edgar.ts`), Congress trading (`congress-trading.ts`), copy trading (`copy-trading.ts`), Gemini AI callables (`gemini.ts`), and macro assessment (`macro-agent.ts`).
  - `tests/` — Jest backend unit tests.
- **`src/robinhood_options_mobile/firebase/`** — Firestore security rules (`firestore.rules`), composite indexes (`firestore.indexes.json`), and admin scripts.
- **`docs/`** — Feature documentation, architecture guides, and market data research.

---

## 2. Core Safety, Privacy & Trading Invariants

1. **Zero Plaintext Credentials (`SecureTokenStorage`)**
   - Brokerage OAuth tokens and local MCP credentials must be stored exclusively via `SecureTokenStorage` (`lib/services/secure_token_storage.dart`) backed by `flutter_secure_storage` (iOS/macOS Keychain, Android Keystore).
   - On iOS, brokerage credentials use Keychain `first_unlock` accessibility for background reads after the first unlock following reboot; MCP tokens retain the generic `unlocked` default.
   - Never write plaintext OAuth tokens, refresh tokens, or API keys to `SharedPreferences`, Firestore documents, or source code. Backend secrets belong in Google Cloud Secret Manager (`firebase functions:secrets:set`).

2. **Feature Access Precedence (`FeatureAccessService`)**
   - Capability resolution follows a strict 4-tier hierarchy (`lib/services/feature_access_service.dart`):
     1. Remote Config `disabled` kill switch denies all users (including admins).
     2. Explicit per-user `User.featureFlags` overrides.
     3. `adminOnly` stage requires admin role **plus** explicit opt-in; `public` defaults on unless opted out; `beta` requires self-serve Beta Labs opt-in (`BetaLabsWidget`).
   - Keep local preferences, the in-memory `User` model, and Firestore synchronized when toggling beta flags.

3. **Auto-Trade & Order Execution Safeguards**
   - **Live-Quote BUY Guard:** `AgenticTradingProvider` validates stored signal prices against a fresh live quote before executing automatic or approved BUYs. Price deviations $> 3\%$ or quote-fetch failures block execution.
   - **Paper Quote Source Isolation:** Automatic `AgenticTradingConfig.paperQuoteSource` prefers the active Robinhood/Schwab account, then falls back to the first linked supported account; optional fixed sources pin quotes when multiple feeds are linked. Paper fills remain simulated, while Live orders use the active account. Keep settings and startup background eligibility aligned through `AgenticTradingProvider.canScheduleBackgroundAutoTrading`.
   - **Paper TP/SL Exit Isolation:** In Paper mode, `account` is intentionally `null`; `AgenticTradingProvider.monitorTakeProfitStopLoss` must require the Paper ledger and quote-source context without requiring a Live account. Live exits still require the selected account, and Paper exits must remain simulated.
   - **Paper Stock Position Identity & Atomic Commits:** Client and server Paper fills match positions by normalized ticker across instrument URLs. If legacy records contain multiple rows for one ticker, reject orders rather than mutate an arbitrary row; reconcile only from the Paper fill history. Commit `paper_account/main` and new `paper_orders` entries atomically (`WriteBatch` in `_save()`, `runTransaction` with `_mutationQueue` serialization in `executeStockOrder()`), and pass `allowShort: false` from automated paper stock sells in `AgenticTradingProvider` so concurrent or stale exits cannot duplicate fills or open phantom shorts.
   - **Proposal Retry vs. Order Retry:** Retry only transient Cloud Function proposal failures; permanent errors are marked rejected. Do not blindly retry broker submissions with unknown outcomes; reconcile them through execution claims first.
   - **Authoritative Trade Sizing:** In Reasoning mode, when `enableDynamicPositionSizing` is `false`, the user's configured `tradeQuantity` is authoritative; AI-suggested sizing is used only when dynamic sizing is enabled, and `RiskGuard` limits always apply.
   - **Config Persistence Isolation:** `FirestoreService.updateUser` intentionally omits `agenticTradingConfig` and `futuresTradingConfig` so profile updates never overwrite trading settings with stale in-memory objects. Save trading configs only through their respective providers.
   - **Aggregate View Trading Block:** When viewing aggregated multi-account positions (`disableNavigation: true`), order placement and roll actions must remain disabled with a clear explanatory `SnackBar`.
   - **Risk Circuit Breakers:** Manual and semi-automated order tickets (`TradeInstrumentWidget`, `TradeOptionWidget`, `PositionOrderWidget`) must respect `RiskCircuitBreakerService` lockouts (daily max loss, drawdown limit, consecutive losses, and behavioral tilt cooling-off periods), while simulated paper trades bypass live account lockouts.

4. **Balance Visibility & Social Privacy**
   - Respect `AccountStore` balance masking across all portfolio hero numbers, position rows, and chart components (`portfolio_chart_widget.dart` axes, range annotations, tooltips, and summary metrics).
   - Preserve signed market value and dollar P&L for short stock positions; calculate return percentages against absolute position basis and gross aggregate basis so short losses cannot flip positive.
   - Cross-account tax and wash-sale correlation must run on-device over hydrated stores without leaking private multi-broker tax lots to shared Firestore collections.

5. **Backend Security & Algorithmic Efficiency**
   - Every callable Cloud Function (`onCall`) and HTTP cron endpoint in `functions/src/` must verify `request.auth` (and `request.auth.token.role === 'admin'` for admin/diagnostic endpoints) and validate all client inputs (identifiers, symbols, positive finite numbers, date strings) before reading or writing Firestore.
   - New 2nd Gen `onCall` functions intended for authenticated mobile/web clients should explicitly set `invoker: "public"` in `onCall({ invoker: "public" }, ...)` so Cloud Run does not block requests with `401` before reaching the handler's `if (!request.auth)` check (for existing functions, grant `allUsers` `roles/run.invoker` on the backing Cloud Run service).
   - Technical indicator evaluations in `functions/src/technical-indicators.ts` and backtest loops in `functions/src/backtesting.ts` must preserve $O(1)$ auxiliary space using index-bounded loops (`endIndex`) and scalar state rather than allocating intermediate `.slice()` arrays or transient `Date` objects per bar.

6. **Accessibility & UI Polish**
   - Consolidate complex financial rows (options flow items, retirement projections, slippage cards, animated prices) into natural spoken screen-reader announcements using `Semantics` and `semanticsLabel`.
   - Maintain responsive layouts down to `320px`–`360px` viewports without `RenderFlex` overflows.

7. **Zero Compile Errors & Strict Model Integrity**
   - Always verify exact data model class names, enum values, and field types (e.g., `GammaExposureData` using `DealerPositioning`, `int signalStrength`, and `int updatedAt` millisecond timestamps).
   - Verify all touched and referencing files with static analysis (`analyze_files` tool or `dart analyze`) to ensure zero compile errors, undefined types, or parameter type mismatches.
   - Cloud Functions must build cleanly with TypeScript `tsc` and conform strictly to Google ESLint rules (`max-len <= 80`).


---

## 3. Build, Test & Verification Commands

- **Run targeted Flutter tests (preferred):**
  ```bash
  cd src/robinhood_options_mobile && flutter test test/<specific_test_file>.dart
  ```
  *(Avoid running the full `flutter test` suite at once, as it is large and slow; run only impacted test files.)*
- **Static analysis & formatting (Flutter/Dart):**
  ```bash
  cd src/robinhood_options_mobile && dart analyze && dart format --output=none --set-exit-if-changed .
  ```
- **Cloud Functions lint, build & test:**
  ```bash
  cd src/robinhood_options_mobile/functions && npm run lint && npm run build && npm test
  ```
  *(Note: `functions/` enforces Google ESLint rules including `max-len <= 80`; use `npm run lint -- --fix` when needed.)*
- **Live simulator inspection & UI verification (`flutter_dart-mcp-server`):**
  - When a Flutter simulator/device is running, connect via `dtd` (`listDtdUris` → `connect`) instead of assuming there is no UI access.
  - Use `hot_restart` / `hot_reload`, `get_runtime_errors`, `widget_inspector` (`get_widget_tree`), and `flutter_driver_command` (`tap`, `scroll`, `get_text`, `screenshot`) to inspect live state and verify fixes directly in the app.
  - If driver `waitFor` / `tap` times out due to continuous home-screen animations, call `flutter_driver_command` with `command: "set_frame_sync", enabled: "false"` first (and restore `enabled: "true"` when finished).
  - **Simulator Navigation Recipes (Flutter Driver):**
    - Prefer `ByType: "BackButton"` or `Descendant(of: ByType "AppBar", matching: ByType "IconButton", firstMatchOnly: "true")` over `PageBack` (which times out on custom/sliver leading buttons).
    - **`AutoTradeStatusBadgeWidget` (top-right pill):** Tapping the widget by type hits the dead-center divider. Use `Descendant` with `firstMatchOnly: "true"`: match `ByType: "Text"` to open **Auto-Trading Settings** (ignores the ticking countdown value) or match `ByType: "Icon"` to open the **Profile / Account** sheet.
    - **Scrolling `CustomScrollView` pages:** `ByType: "CustomScrollView"` is ambiguous (vertical page + horizontal `CarouselView`). Scroll using a visible `ByText` anchor (e.g., `text: "Allocation"` or `text: "App Settings"`, `dy: "-700"`).
    - **Fast path to Futures Auto-Trading & Performance:** Tap the avatar `Icon` inside `AutoTradeStatusBadgeWidget` → scroll down on `ByText: "App Settings"` (`dy: "-700"`) → tap `ByText: "Futures Auto-Trading"` → tap `ByText: "Performance"`.
    - **Note:** `hot_restart` is required (not `hot_reload`) after merging upstream changes or when you need providers to re-fetch fresh Firestore data.
    - **Self-updating rule:** Whenever a simulator navigation slowdown, ambiguous finder, or timeout occurs and is resolved, append a concise 1-line recipe here so future sessions navigate faster.

---

## 4. Planning, Roadmap & Documentation Workflows

- **Software Factory (`.github/skills/software-factory/SKILL.md`):** Autonomous AI software factory orchestrator. Coordinates continuous closed loops chaining Ideation & Rubric Scoring $\to$ Triage & Disjoint Partitioning $\to$ Maker-Verifier-Critic Execution $\to$ Documentation Reconciliation $\to$ Git & Issue Lifecycle across iterations via `run_workflow` (`.github/skills/software-factory/scripts/factory_pipeline.py`) or single-item runs.
- **Bug Finder (`.github/skills/bug-finder/SKILL.md`):** Simulator E2E explorer and auto-fix loop in **Demo Mode** via `flutter_dart-mcp-server` (`dtd`, `flutter_driver_command`, `get_runtime_errors`, `hot_reload`) and `xcrun simctl io screenshot`, with highlighted **Before / After** screenshots via `.github/skills/bug-finder/scripts/annotate_screenshot.swift`. Defaults to `mode=interactive` and `auto_pr=false` (asks before committing/pushing/opening PRs unless `auto_pr=true` is passed). Skips `CHANGELOG.md` edits in bug-finder PRs to prevent merge conflicts.
- **Software Ideation (`.github/skills/software-ideation/SKILL.md`):** Compare `ROADMAP.md`, `PRODUCT.md`, and open/closed GitHub issues (`gh issue list`) to propose evidence-backed roadmap items. In `interactive` mode, record user-selected items in `ROADMAP.md` before creating/linking GitHub issues; in `mode=autonomous`, automatically select and record proposals meeting the software factory readiness rubric. Never implement features during ideation.
- **Software Implementation (`.github/skills/software-implementation/SKILL.md`):** Pick the highest-priority actionable unchecked (`- [ ]`) item from `ROADMAP.md`, inspect linked GitHub issues (`gh issue view <num>`), execute via a staged Maker-Verifier-Critic loop with self-healing quality gates, implement end-to-end with unit/widget tests, audit against the 7 core safety invariants (plus running-app visual validation for UI work), update dedicated documentation in `docs/`, `PRODUCT.md`, and other relevant markdown files, update `ROADMAP.md` (`[x]` with issue links inside the feature branch PR so `main` updates atomically on merge), and handle Dual-Mode (`interactive` vs. `autonomous` PR-gated) lifecycle.
- **Software Release (`.github/skills/software-release/SKILL.md`):** Automated TestFlight & Google Play `internal` CD is driven on `main` by `.github/workflows/cd.yml` and `.github/skills/software-factory/scripts/release_planner.py` (grouping merged PRs, holding for coupled open cohort PRs, bumping `pubspec.yaml`, and promoting `CHANGELOG.md` `[Unreleased]`). Production App Store / Google Play promotion via `.github/workflows/promote.yml` remains strictly a separate human decision and must never be triggered autonomously.
- **Visual Docs & Screenshot Stage (Hard Gate for UI Tasks):** For any task touching `lib/widgets/`, screen layouts, charts, sheets, or native widget views, screenshot capture and embedding is its own **mandatory standalone stage** before docs reconciliation or PR creation. Capture PII-free multi-state screenshots in Demo Mode under `docs/images/<feature-slug>/` (mount standalone widgets into a live route/preview if not yet wired), inspect every PNG visually with `read_file`, embed them in `docs/<feature>.md` with captions, and embed `raw.githubusercontent.com` URLs in both the PR description and the linked GitHub issue (updating the issue description directly and/or adding a comment). Never defer a UI PR with `visual_validation: pending`.
- **Documentation Sync (`.github/skills/update-docs/SKILL.md`):** Reconcile `ROADMAP.md` (keeping Quick Stats accurate, Key Highlights limited to 3–5 recent items, and Completed Features bounded), `CHANGELOG.md`, `README.md`, `PRODUCT.md`, `docs/`, `.github/copilot-instructions.md`, and `pubspec.yaml` with recent commits and GitHub issue states.
