---
name: bug-finder
description: "Autonomously explore the running Flutter simulator in Demo Mode to discover real end-to-end bugs (crashes, overflows, broken flows, data issues, visual defects), fix them with regression tests, and prepare PRs with highlighted before/after screenshots."
---

# Bug Finder (Simulator E2E Explorer & Auto-Fix)

Use the running Flutter simulator/device via `flutter_dart-mcp-server` (`dtd`,
`flutter_driver_command`, `get_runtime_errors`, `hot_reload`, and
`xcrun simctl io <udid> screenshot`) to perform real end-to-end exploratory
testing of RealizeAlpha, automatically discover new or regressed bugs, fix the
highest-severity reproducible issue(s), and prepare pull requests with
**highlighted Before / After** screenshot evidence.

---

## Arguments

Optional parameters passed as text or key-value pairs:
- `mode`: `interactive` (default) or `autonomous`
  - In `interactive` mode, discovers bugs, applies and verifies the top fix(es) locally, and asks for user confirmation before committing, pushing, opening issues, or creating PRs.
  - In `autonomous` mode, completes the lifecycle end-to-end **only** when `auto_pr=true` is set (or no standing user rule forbids autonomous commits).
- `auto_pr`: `false` (default) or `true` — when `false`, always stop after local verification + annotated screenshots and ask before `git commit`, `git push`, `gh issue create`, or `gh pr create`.
- `account`: `demo` (default), `paper`, `both` (demo + paper), `live_readonly`, or `all` — specifies which account(s) to test (`BrokerageSource.demo`, `BrokerageSource.paper`, and/or read-only live brokerage accounts). Live accounts are **strictly read-only** (no orders, no auto-trading toggles, no destructive actions).
- `min_fixes`: Minimum number of verified bugs to fix/submit before stopping (default: **`0`** — best-effort; must satisfy `0 <= min_fixes <= max_fixes`). While `fixes_submitted < min_fixes`, continue crawling uncovered flows and pulling eligible open `bug-finder:backlog` issues instead of stopping early after 1 fix (overrides `budget_profile=eco`'s preference for stopping at 1 PR). Never invent speculative or fake bugs to hit a quota: if both the crawl and eligible backlog are exhausted, stop cleanly and report why fewer than `min_fixes` were fixed.
- `max_fixes`: Maximum top-ranked bugs to fix/submit per run (convention: **`1`** — highest priority only; configurable up to cap **`10`**) to stay token-budget conscious and keep PRs small and reviewable.
- `pr_strategy`: `batched` (default — groups verified fixes from the run into 1 PR and updates `coverage.md` in the same PR) or `per_bug` (1 focused PR per fix for clean review and revert; skip `coverage.md` inside concurrent `per_bug` PRs).
- `submit_issues`: `top` (default convention — files GitHub bug issue(s) for the selected top `max_fixes` bug(s) only), `all`, or `false` (always gated by `auto_pr=false` unless approved).
- `budget_profile`: `eco` (default), `balanced`, or `max` — follows the same vendor-neutral tiering and hygiene rules as `software-factory`.
- `focus`: Optional flow or area to prioritize (e.g., `"options"`, `"portfolio"`, `"action center"`, `"search"`, `"signals"`, `"investors"`, `"history"`, `"dark mode"`, `"automated trading"`).
- `spec`: Optional doc path(s) (e.g., `docs/agentic-trading.md`, `docs/advanced-order-types.md`) to build a doc-driven test charter from. When omitted, maps `focus` (or the least-recently-tested doc under `docs/`) automatically.
- `depth`: `visual` (default — screen/layout sweep plus at least 1 sub-route drill-in from `coverage.md`), `workflow` (doc-driven functional, adversarial & persistence testing in Demo/Paper, including `hot_restart` round-trip checks), or `full` (combines `visual` + `workflow` + `theme=both` + `viewport=compact`).
- `theme`: `current` (default), `light`, `dark`, or `both` — when `both`, re-checks key screens in light and dark mode to catch contrast defects.
- `viewport`: `device` (default) or `compact` — when `compact`, also verifies narrow (`320px`) layout safety via widget tests or constraint checks.
- `recheck_closed`: `false` (default) or `true` — when `true`, includes flows tied to recently closed bug issues to catch regressions.
- `dry_run`: `false` (default) or `true` — crawls and logs discovered bugs with screenshots without modifying code, opening issues, or creating PRs.

---

## Safety & Privacy Gate (Non-Negotiable)

1. **Safe Account Modes (`demo`, `paper`, or strictly read-only `live_readonly`):** Verify the active account via `widget_inspector(get_widget_tree)` text (checking for `Demo • 5DM12345`, `PAPER` / `Paper Trading`, or confirming `account=live_readonly` / `all` was explicitly requested) **before capturing any screenshot**.
   - **Live Account Read-Only Rules (Non-Negotiable):** When testing a live brokerage account (`live_readonly` or `all`), **NEVER** place, modify, cancel, roll, or close any order; **NEVER** enable or toggle live auto-trading, futures auto-trading, copy trading, or any feature that could trigger a trade; and **NEVER** perform any destructive action (deleting alerts/watchlists/groups, resetting settings, clearing caches/data, unlinking accounts, or signing out).
   - **Privacy & PII Gate:** Never commit, push, or attach screenshots containing personal account numbers, real balances, emails, or personal avatars. Keep raw live-account screenshots strictly in scratch for private inspection (delete immediately after review) and use Demo/Paper or fully redacted crops for PR evidence. Note: when signed in, **Paper Trading may still display your real photo avatar in the header** — verify and discard/mask before committing any Paper screenshot.
   - In Paper mode, keep all orders simulated and do not mutate real linked accounts.
2. **Never Mask Bugs with Silent Swallows:** Fix root causes (null guards with clear fallback UX, layout `Wrap`/`Expanded`/`FittedBox`, missing Demo fixtures, wrong state wiring). Never suppress exceptions with empty `catch (_) {}`.
3. **Zero Plaintext Credentials & Invariant Compliance:** Every fix must obey the 7 core safety invariants in `AGENTS.md` (especially `SecureTokenStorage`, `FeatureAccessService`, `AccountStore.showBalances` masking, `RiskCircuitBreakerService`, and `320px` responsive layouts).
4. **Budget Hygiene:** Read narrowly (`rg -n`, line ranges), run deterministic checks (`dart format`, `dart analyze <touched files>`, narrow `flutter test <impacted>.dart`) before Critic audit, and prefer `hot_reload` over full rebuilds.
5. **User Commit Gate:** Always respect standing user rules against unapproved commits/pushes. When `auto_pr=false` (default), never run `git commit`, `git push`, `gh issue create`, or `gh pr create` without explicit user approval.

---

## 6-Stage End-to-End Loop

```text
[1. Connect & Demo Mode] -> [2. Exploratory Crawl] -> [3. Triage & Dedupe]
                                                              |
[6. Audit & PR Gate]     <- [5. Live Verify & Diff] <- [4. Before Shot & Fix]
```

### Stage 1: Pre-Flight & Runtime Connect
1. Check for an already-booted simulator or attached device:
   - `xcrun simctl list devices booted`
   - `flutter devices --machine`
   - If **no** simulator/device is running (or no debug/driver app is connected to DTD), boot an available iOS Simulator and launch your own build:
     - Find an available iPhone simulator via `xcrun simctl list devices available`.
     - Boot it with `xcrun simctl boot <udid>` (and `open -a Simulator` if desired).
     - Launch RealizeAlpha in debug mode with DTD enabled from `src/robinhood_options_mobile` (e.g., `flutter run -d <udid> --debug` or the project's driver entrypoint if present) and wait for it to register with DTD before continuing.
     - Only exit cleanly if no iOS Simulator runtime is installed or the build/launch fails (log the exact error and do **not** mark issues `blocked`).
2. Connect via `flutter_dart-mcp-server`:
   - `dtd(command: "listDtdUris")` → `dtd(command: "connect", uri: ...)` → `dtd(command: "listConnectedApps")`
   - Call `flutter_driver_command(command: "set_frame_sync", enabled: "false")` so continuous home-screen animations do not stall driver commands.
   - Call `get_runtime_errors(clearRuntimeErrors: true)` to establish a clean baseline.
3. **Verify Active Account before any screenshot:** Use `widget_inspector(command: "get_widget_tree", summaryOnly: true)` and inspect text previews for `Demo • 5DM12345` or `Paper Trading` / `PAPER` (never print live account balances). Only proceed on a live account when `account=live_readonly` or `account=all` was explicitly requested; otherwise switch to `Demo Account` or `Paper Trading` first.

#### Flutter Driver Navigation Gotchas
- Prefer `finderType: "ByType", type: "BackButton"` over `PageBack` — `PageBack` times out on screens using `SliverAppBar` or custom leading buttons.
- `widget_inspector(get_widget_tree)` returns the base route and may omit pushed modal/overlay routes (e.g., `Defense Playbook`). If navigation state is unclear, call `hot_restart` to return cleanly to the root route (and re-run `set_frame_sync(enabled: "false")`).

### Stage 2: Doc-Driven Test Charter & Exploratory E2E Crawl

#### 2A. Doc-Driven Test Charter & Adversarial Probes (always run when `depth=workflow`, `depth=full`, or `spec` is provided; sample at least 2 probes even in `depth=visual`)
1. **Load matching feature specs narrowly:** Read the relevant `docs/*.md` file(s) matching `spec` or `focus` (e.g., `docs/agentic-trading.md`, `docs/agentic-risk-copilot.md`, `docs/advanced-order-types.md`, `docs/backtesting.md`, `docs/combo-orders.md`, `docs/copy-trading.md`, `docs/custom-alerts.md`, `docs/gamma-exposure-analysis.md`, `docs/feature-access-and-beta-gating.md`), plus the relevant core invariants in `AGENTS.md`.
2. **Write 5–10 testable functional & adversarial assertions** before navigating the simulator — don't stop at happy-path rendering checks. Include at least one probe from each applicable category:
   - **Financial math & data consistency:** Short vs. long P&L sign, `%` return against absolute basis, summary totals vs. underlying rows, and displayed quote vs. indicator/strike ranges.
   - **State, cache & privacy isolation:** Switching accounts (`demo` ↔ `paper`) or symbols clears stale state; cached quotes/positions match the requested symbol; `showBalances=false` masks hero totals, charts, rows, **and** confirmation dialogs/sheets.
   - **Persistence & recovery:** Toggling a safe setting persists across tab switches and `hot_restart` (no stale overwrites); canceling/backing out of a modal leaves state unchanged.
   - **Boundary, invalid input & idempotency:** Test `0`/`1`/negative/empty/invalid form inputs, rapid double-taps on safe non-live actions, and missing/null fixture states (`Approvals History` totals format `$1,000+` with commas, neutral colors at `0`, etc.).
3. **Entry-point reality check:** Never assume a screen is blocked/Pro-gated solely from a banner on another tab (such as the `PREVIEW` banner on `Signals`). Always tap the real entry widget (e.g., `AutoTradeStatusBadgeWidget` for **Automated Trading**) before concluding a screen is unreachable live.
4. **Rotate coverage across runs:** Read [coverage.md](coverage.md) first to reuse known entry points/gotchas and pick the least-recently-tested spec/gap matching `focus` (or the next untested spec when no `focus`/`spec` is given). Update `coverage.md` in the default `pr_strategy=batched` PR so coverage updates are not skipped (when overriding to `pr_strategy=per_bug`, update `coverage.md` once at the end of the session instead of inside concurrent PRs to avoid merge conflicts).

#### 2B. Minimum Crawl Depth (Anti-Early-Exit Gate)
- **Never stop at the first defect found on the 5 top-level bottom tabs** (even under `max_fixes=1` or `budget_profile=eco`).
- Before moving to Stage 3, always:
  1. Drill at least **2 navigation levels deep** into at least **one untested or least-recently-tested area** from `coverage.md` (e.g., list → detail → modal/sheet/form, not just the tab root).
  2. Exercise at least **1 stateful interaction** in Demo/Paper mode (filter/sort/tab toggle, form validation, `showBalances` masking toggle, or `hot_restart` persistence check).
  3. Only then collect, deduplicate, and rank all findings together.

#### 2C. Exploratory E2E Crawl & Stateful Workflow Testing
Systematically navigate core user flows (prioritizing `focus` and the Stage 2A test charter when provided), calling `get_runtime_errors` after every transition and capturing full-screen screenshots with `xcrun simctl io <udid> screenshot <scratch_path>` (inspected via `read_file`):
- **Portfolio Home:** chart, drag-range/`Why it moved?`, balance-mask eye toggle (`••••`), Action Center cards (check number formatting & wrapping), Today's Movers.
- **Options:** Options list & bar chart (check for `$0.00` synthetic values, tick-label overlaps, pluralization), Pin-Cliff Radar banner, tap into position detail (`OptionInstrumentWidget`), expanded/collapsed app bar scale & hierarchy, top action bar legibility, Greeks, Defense Playbook + `SpreadPayoffChartWidget` (`Now | Exp` toggle & slider).
- **Instrument & Trading:** Search → stock detail (`InstrumentWidget`), collapsed `SliverAppBar` transition & tap-to-scroll-to-top, Option Chain, `MultiLegSpreadBuilderSheet` templates & payoff diagram (view only; never submit live orders).
- **History:** Check default filter in Demo Mode (e.g., `Past Positions` `Past Month`), `Stocks`, `Options`, `Combos` tabs.
- **Search:** Verify `Macro Market State` card (truncation, raw enums, loading indicator, guidance text) and search bar flow.
- **Signals:** Check Pro Preview banner copy, card subtitles, duplicate labels, and filter chips.
- **Investors:** Check all 4 top tabs (`Feed`, `Leaderboard`, `Groups` badge, `Traders`) for clipping or overflow.
- **Live Account Read-Only Mode (when `account=live_readonly` or `all`):** Inspect real brokerage screens, balances masking (`••••`), positions, charts, options chains, analytics, History, and read-only detail views. **Do not** submit/modify/cancel/roll/close orders, **do not** enable or toggle auto-trading / copy-trading / any trade-triggering setting, and **do not** perform any destructive action (delete, reset, unlink, sign out). Keep any live screenshots strictly in scratch and delete them after inspection — never commit or attach unredacted live PII to issues or PRs.
- **Paper Trading Mode (when `account=paper` or `both`):** Switch to `Paper Trading` via the account switcher, confirm the `PAPER` badge appears on order tickets and headers, verify simulated equity/option order entry flows (quote source isolation, bypassing live `RiskCircuitBreakerService` lockouts, and atomic fill/history updates), check Paper TP/SL exit context, and confirm Paper fills never touch live accounts.
- **Auto-Trading in Paper Mode (when `account=paper` or `both`, or `focus=auto-trading`):** Never enable live brokerage auto-trading. In Paper mode only, inspect and test:
  - Settings & eligibility alignment (`paperQuoteSource` selection, `AgenticTradingProvider.canScheduleBackgroundAutoTrading`, and config persistence isolation from profile updates).
  - Live-quote BUY guard (`> 3%` deviation or quote-fetch failure blocks execution).
  - Simulated Paper TP/SL exit monitoring (`monitorTakeProfitStopLoss` works with `account == null`, keeping exits simulated).
  - Atomic Paper fills & duplicate-exit guard (`allowShort: false` on automated paper sells; no phantom shorts or mismatched duplicate rows per ticker).
  - Authoritative sizing (`tradeQuantity` respected when `enableDynamicPositionSizing` is `false`; `RiskGuard` limits enforced).
  - Proposal approval/rejection UI and retry behavior (only transient proposal failures retry; unknown outcomes never blindly resubmit).
- **Stateful Workflow & Persistence Checks (when `depth=workflow` or `full`, Demo/Paper only):**
  - **Settings round-trip:** Toggle a safe setting (e.g., `Require Approval`, `Earnings Blackout Gate`, `Quant Pro` ↔ `Simplified`), switch tabs, call `hot_restart`, and verify the setting actually persisted (no stale overwrites or missing listeners).
  - **Interactive entry points & controls:** Open **Automated Trading** via `AutoTradeStatusBadgeWidget`, exercise **Run Pre-Flight Health Check**, **Trading Monitoring** (`All Events` / `Executed` / `Rejected` / `Exits` filters), **Proposal Detail**, **Activity Log**, **Strategy Archetypes** apply/cancel, and **Auto-Trade Performance** (`Stats` / `History` + timeframe chips).
  - **Boundary & formatting states:** Check `0` and `1` counts (singular/plural + neutral color), `$1,000+` comma separators, `showBalances=false` masking on cards **and confirmation dialogs**, empty/error states, and `320px` overflow safety.
- **Visual Defect Checks:** Inspect every screenshot for red `ErrorWidget` screens, yellow/black `RenderFlex` overflow stripes, truncated/clipped/shrunk text, overlapping labels, faint contrast (check both light and dark when `theme=both`), missing/zero Demo data, and broken back navigation.
- **Automated Widget-Tree Lint (optional fast pass):** Run `python3 .github/skills/bug-finder/scripts/lint_widget_tree.py <widget_tree.json>` against saved `widget_inspector(get_widget_tree)` output to flag raw enums (`LONG_CALL`, `RISK_OFF`), pluralization glitches (`1 positions`), missing thousand separators (`$28750`), and repeated adjacent labels before relying on visual inspection alone.

Log each finding with: severity, exact route/flow, reproduction steps, runtime error stack trace (if any), and scratch screenshot path.

### Stage 3: Collect, Deduplicate, Rank & Select Top Bug(s)
1. **Collect all findings** from the Stage 2 crawl, `get_runtime_errors`, and `lint_widget_tree.py` into a single candidate list (including relevant open `bug-finder:backlog` GitHub issues).
2. **Deduplicate & conflict-check** against open GitHub issues **and open PR file lists** so we never duplicate an issue or collide with concurrent PRs:
   ```bash
   gh issue list --state open --limit 30
   gh issue list --state open --label bug-finder:backlog --limit 30
   gh pr list --state open --json number,title,files
   ```
   Skip any **new** finding that matches an open issue (already tracked) or whose target file(s) are already being edited in an open PR. Keep open `bug-finder:backlog` issues available as fallback candidates (unless their target files collide with an open PR).
3. **Rank every candidate by priority** using severity first, then user visibility and blast radius (when two findings share the same priority band, prefer root-cause **functional, state, financial-math, or safety-invariant** defects over isolated cosmetic polish):
   1. **P1 — Crash / Runtime Exception:** Red `ErrorWidget`, `setState during build`, null-check crash
   2. **P2 — Broken Flow / Logic / Safety Defect:** Dead tap target, broken navigation, order/sheet failure, wrong financial math/sign, stale state overwrite, or balance-masking/gating leak
   3. **P3 — Layout / Readability:** `RenderFlex` overflow, clipped/truncated text, raw enum labels
   4. **P4 — Data / Fixture Defect:** `$0.00` synthetic values, wrong symbol/cached quote fallback, stale Demo dates leaving default filters empty
   5. **P5 — Visual / A11y Polish:** Contrast nudge, missing thousand separators, pluralization, duplicate labels, `Semantics`
4. **Present a ranked Priority Table** before acting (so the user can inspect the full batch at a glance):

   | Rank | Priority | Area / Route | Bug Summary | Evidence | Status |
   | --- | --- | --- | --- | --- | --- |
   | 1 | P1 | … | … | stack trace / screenshot | **Selected** |
   | 2 | P3 | … | … | screenshot / lint output | Deferred |

5. **Select & submit between `min_fixes` and `max_fixes` bug(s) (convention: top 1):**
   - **Default convention:** Fix and submit **only the single #1 highest-priority bug** (`min_fixes=0`, `max_fixes=1`, `submit_issues=top`, `pr_strategy=batched`) per run so PRs stay focused and include the `coverage.md` update automatically. Override with `max_fixes=2..10`, `min_fixes=1..max_fixes`, `pr_strategy=per_bug`, or `submit_issues=all|false` when desired.
   - **Enforcing `min_fixes`:** When `min_fixes > 0`, do **not** stop after the first fix while `fixes_submitted < min_fixes` (even under `budget_profile=eco`). Continue crawling uncovered screens/tabs and pulling from eligible open `bug-finder:backlog` issues until `fixes_submitted >= min_fixes` or both the crawl and eligible backlog are exhausted. Never invent fake or low-signal cosmetic bugs to hit a quota — if exhausted early, stop cleanly and report the count completed and why.
   - **Conflict-free deferred tracking:** Track deferred lower-priority items as GitHub issues labeled `bug-finder:backlog` (when approved or `auto_pr=true`) so they stay searchable and never conflict across concurrent PRs.
   - **Backlog fallback when no new bugs are found:** If the Stage 2 crawl finds **no new bugs** (or fewer than `max_fixes`), fill the remaining slots (required up to `min_fixes`, best-effort up to `max_fixes`) from the highest-priority open `bug-finder:backlog` issues (skipping any that collide with open PRs). Re-verify each selected backlog issue on the running simulator before editing: if it no longer reproduces, comment with verification evidence and close it as already fixed instead of opening an empty PR; otherwise proceed through Stages 4–6 as normal with `Closes #<num>`.
   - If `dry_run=true`: stop after printing the ranked table (and if `submit_issues=top` or `all` is approved, file GitHub bug issues using `--body-file` without editing code).
   - If `auto_pr=false` (default): ask for confirmation before filing GitHub issue(s), committing, pushing, or opening PR(s).
   - If `auto_pr=true`: proceed end-to-end for the top `max_fixes` bug(s), following `pr_strategy`.

### Stage 4: Capture "Before" Evidence & Apply Minimal Fix
1. Keep the raw clean **Demo Mode** screenshot in scratch as `before_raw.png` (verify zero PII before saving!).
2. Locate the exact offending file/line via stack trace or `rg -n` (do not read giant files in full).
3. **Sweep for sibling occurrences across the codebase:** Before editing, run a targeted `rg -n` search for the same buggy pattern, widget, helper, or fixture across `src/robinhood_options_mobile/lib/` and `test/`.
   - Resolve **all** non-conflicting occurrences in the same PR (keep the change minimal and cohesive — avoid unrelated refactors).
   - If a sibling file is already being modified by an open PR, leave it out of the current PR to avoid merge conflicts and note it in a `bug-finder:backlog` issue (or PR note) to follow up after merge.
4. Create a fresh branch `fix/bug-finder-<bug-slug>` from `origin/main` (avoid working directly on `main` or another PR's branch).
5. Apply the smallest root-cause fix across all selected occurrences while preserving existing architecture and safety invariants.
6. **Audit & update impacted existing tests, plus add regression coverage:** Before running tests, search `src/robinhood_options_mobile/test/` (and `functions/tests/` when touching Cloud Functions) with `rg -n` for every modified widget/class name, file path, old copy/label/enum/formatting string, `Key`, or icon/type changed by the fix (for example, `'5 share(s)'` → `'5 shares'`, `'+$0.00'` → `'$0.00'`, `'approval(s)'` → `'approval'`/`'approvals'`, changed `SegmentedButton` → `ChoiceChip`, or changed icon types). Update any existing test assertions invalidated by the intentional fix in the **same PR**, and add or update focused regression unit/widget test(s) when the bug has testable logic or layout behavior (include `320px` pump coverage when `viewport=compact`). Never delete or weaken unrelated assertions just to make a test pass.

### Stage 5: Live Verification, Highlighted "After" Evidence & Quality Gate
1. Run `hot_reload` (or `hot_restart` for startup/fixture changes) on the connected simulator.
2. Re-walk the **exact same reproduction flow**:
   - Confirm `get_runtime_errors` reports **zero** new errors.
   - Capture the raw fixed screenshot in scratch as `after_raw.png`.
   - **Highlight the changed region on both screenshots** using the bundled macOS Swift annotator (zero external Python/ImageMagick dependencies):
     ```bash
     /usr/bin/swift -module-cache-path /tmp/swift-module-cache \
       .github/skills/bug-finder/scripts/annotate_screenshot.swift \
       --input <scratch>/before_raw.png \
       --output <scratch>/<bug-slug>/before.png \
       --rect <x1,y1,x2,y2> \
       --color red \
       --label "BEFORE: <short defect description>"

     /usr/bin/swift -module-cache-path /tmp/swift-module-cache \
       .github/skills/bug-finder/scripts/annotate_screenshot.swift \
       --input <scratch>/after_raw.png \
       --output <scratch>/<bug-slug>/after.png \
       --rect <x1,y1,x2,y2> \
       --color green \
       --label "AFTER: <short fix description>"

     # Optional combined side-by-side comparison (add --crop x1,y1,x2,y2 to zoom into tiny UI fixes):
     /usr/bin/swift -module-cache-path /tmp/swift-module-cache \
       .github/skills/bug-finder/scripts/annotate_screenshot.swift \
       --side-by-side \
       --before <scratch>/<bug-slug>/before.png \
       --after <scratch>/<bug-slug>/after.png \
       --output <scratch>/<bug-slug>/comparison.png
     ```
     Verify both annotated images side by side via `read_file` to ensure the callout never obscures changed text/pixels.
     **Do NOT commit screenshots to `main` or feature branches.** Upload them to the dedicated `bug-finder-assets` orphan branch in Stage 6 (using a temporary `git worktree`):
     ```bash
     git fetch origin bug-finder-assets
     git worktree add <scratch>/assets-wt origin/bug-finder-assets
     mkdir -p <scratch>/assets-wt/<bug-slug>
     cp <scratch>/<bug-slug>/*.png <scratch>/assets-wt/<bug-slug>/
     git -C <scratch>/assets-wt checkout -B bug-finder-assets origin/bug-finder-assets
     git -C <scratch>/assets-wt add <bug-slug>/
     git -C <scratch>/assets-wt commit -m "chore(assets): add <bug-slug> screenshots"
     git -C <scratch>/assets-wt push origin bug-finder-assets
     git worktree remove <scratch>/assets-wt
     ```
   - **Mandatory for all UI-relevant changes (no exceptions):** Every PR that changes user-visible UI, copy, color, spacing, layout, or widget rendering **must** include annotated Before / After screenshots — even when the bug was discovered via static code audit (`rg -n`) or lives on a Pro-gated screen not reachable in the active simulator session. When a screen cannot be opened live on the simulator, render the exact before/after widget states with a temporary Flutter widget-screenshot test (`RepaintBoundary.toImage` + a real system font via `FontLoader`, deleted before commit), and note in the PR body that it was rendered via widget harness.
   - For **non-visual / runtime-only bugs** (where pixels are identical), include the before/after `get_runtime_errors` output in the PR body and explicitly label the screenshots as visually unchanged (do not present identical images as if they showed a visual diff).
3. **Run deterministic host checks & all impacted existing tests (mandatory before PR):**
   - Resolve the full set of impacted test files by searching `test/` for references to every modified file/class/symbol and old UI string/icon/key (`rg -l "<WidgetOrClass>|<old copy>" src/robinhood_options_mobile/test/`).
   - Run all matching test files alongside any new regression test(s):
     ```bash
     cd src/robinhood_options_mobile && dart format --output=none --set-exit-if-changed <changed files>
     cd src/robinhood_options_mobile && dart analyze <changed files>
     cd src/robinhood_options_mobile && flutter test test/<regression_and_all_impacted_existing_tests>.dart
     ```
   - *(Note: When working in an isolated `git worktree` without `package_config.json`, run `dart format`/`dart analyze`/`flutter test` only where packages resolve, or explicitly flag in the PR that host tests still need to pass in CI before merge — never run `dart format` in a worktree lacking `package_config.json`, which can reformat unrelated lines.)*
   - *(If an existing test fails because it asserted the old buggy text, sign, color, icon, widget type, or layout, update that test to assert the fixed behavior and re-run. Allow up to 1 bounded remediation pass if any check fails; otherwise revert cleanly and report.)*

### Stage 6: Adversarial Critic, Conflict-Free Docs & PR Gate
1. Run a **diff-only** check against applicable `AGENTS.md` invariants (zero plaintext credentials, balance masking, `320px` responsiveness, `Semantics`, zero analyzer errors).
2. **Do not edit `CHANGELOG.md` in `bug-finder` PRs.** Concurrent bug-finder PRs routinely conflict on `## [Unreleased]`; rely on conventional PR titles (`fix(<area>): <summary>`) so the release planner aggregates entries cleanly on merge.
3. **Always write GitHub issue/PR Markdown bodies to a scratch file and pass `--body-file`** (never inline backticks inside double-quoted `zsh` strings, which trigger command substitution).
4. **Commit & PR Lifecycle:**
   - When `auto_pr=false` (default) or a user rule forbids autonomous commits: stop here, present the root cause, changed files, check results, annotated screenshots, and deferred findings, and ask for confirmation before running `gh issue create`, `git commit`, `git push`, or `gh pr create`.
   - When `auto_pr=true` and `mode=autonomous` (with no standing user rule against it):
     - Open a GitHub bug issue (labeled `bug`) if none matches, using `--body-file`.
     - Commit on `fix/bug-finder-<bug-slug>` (`fix(<area>): <summary> (#<num>)`) and push.
     - Open a PR via `gh pr create --body-file ...` containing:
       - Root cause & fix summary
       - Reproduction steps & test output
       - **Highlighted side-by-side Before / After screenshots (required gate for any UI-relevant change)** (`https://github.com/<owner>/<repo>/blob/bug-finder-assets/<bug-slug>/before.png?raw=true` and `after.png?raw=true`) with a short caption naming exactly what changed (do not open a UI-affecting PR without them; use a temporary widget-screenshot harness if the screen is Pro-gated or unreachable live, or before/after `get_runtime_errors` output for strictly non-visual fixes)
       - `Closes #<num>`
     - Post a verification comment on the issue with the PR link and pause for human review and merge.

---

## Running on a Schedule (Automation)

To run `bug-finder` periodically while staying budget-conscious, create an Antigravity scheduled automation (via `/automation`) with:
- **Recommended schedule:** Nightly or 2–3×/week off-peak (e.g., `0 3 * * 1,3,5` — Mon/Wed/Fri at 3:00 AM local time).
- **Recommended prompt (deeper coverage):**
  ```text
  /bug-finder mode=autonomous auto_pr=true depth=workflow account=both max_fixes=1 budget_profile=eco
  ```
  *(Use `depth=full theme=both viewport=compact` for broader sweeps, or add `min_fixes=3 max_fixes=3` to require multiple fixes per run.)*
- **Prerequisites:** Keep an iOS Simulator runtime available (a booted simulator with RealizeAlpha running in debug/driver mode is preferred for faster runs). If no simulator or connected app is running when the schedule fires, the skill will boot an available iOS Simulator and start its own debug build.
- **Human gate:** Never auto-merge bug-finder PRs; review the highlighted before/after screenshots and merge manually.
