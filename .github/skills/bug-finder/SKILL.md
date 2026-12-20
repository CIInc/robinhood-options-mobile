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
- `max_fixes`: Maximum bugs fixed per run (default: `1`, cap: `3`) to stay token-budget conscious.
- `budget_profile`: `eco` (default), `balanced`, or `max` — follows the same vendor-neutral tiering and hygiene rules as `software-factory`.
- `focus`: Optional flow or area to prioritize (e.g., `"options"`, `"portfolio"`, `"action center"`, `"search"`, `"signals"`, `"investors"`, `"history"`, `"dark mode"`).
- `theme`: `current` (default), `light`, `dark`, or `both` — when `both`, re-checks key screens in light and dark mode to catch contrast defects.
- `viewport`: `device` (default) or `compact` — when `compact`, also verifies narrow (`320px`) layout safety via widget tests or constraint checks.
- `recheck_closed`: `false` (default) or `true` — when `true`, includes flows tied to recently closed bug issues to catch regressions.
- `dry_run`: `false` (default) or `true` — crawls and logs discovered bugs with screenshots without modifying code, opening issues, or creating PRs.

---

## Safety & Privacy Gate (Non-Negotiable)

1. **Demo Mode Only (`BrokerageSource.demo`):** Verify the active account via `widget_inspector(get_widget_tree)` text (checking for `Demo • 5DM12345` or absence of live brokerage account numbers) **before capturing any screenshot**. If a live account is active, switch to `Demo Account` first. Never place live brokerage orders, never interact with real-account execution tickets, and never commit/attach screenshots containing personal account numbers, real balances, emails, or personal avatars.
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
   - If **no** simulator/device is running, exit cleanly (do **not** mark issues `blocked`, do **not** burn credits) and log `"No booted simulator/device available for bug-finder."`
2. Connect via `flutter_dart-mcp-server`:
   - `dtd(command: "listDtdUris")` → `dtd(command: "connect", uri: ...)` → `dtd(command: "listConnectedApps")`
   - Call `flutter_driver_command(command: "set_frame_sync", enabled: "false")` so continuous home-screen animations do not stall driver commands.
   - Call `get_runtime_errors(clearRuntimeErrors: true)` to establish a clean baseline.
3. **Verify Demo Mode before any screenshot:** Use `widget_inspector(command: "get_widget_tree", summaryOnly: true)` and inspect text previews for `Demo • 5DM12345` (never print live account balances). If a live account is active, tap the account switcher and select `Demo Account` first.

#### Flutter Driver Navigation Gotchas
- Prefer `finderType: "ByType", type: "BackButton"` over `PageBack` — `PageBack` times out on screens using `SliverAppBar` or custom leading buttons.
- `widget_inspector(get_widget_tree)` returns the base route and may omit pushed modal/overlay routes (e.g., `Defense Playbook`). If navigation state is unclear, call `hot_restart` to return cleanly to the root route (and re-run `set_frame_sync(enabled: "false")`).

### Stage 2: Exploratory E2E Crawl & Bug Discovery
Systematically navigate core user flows (prioritizing `focus` when provided), calling `get_runtime_errors` after every transition and capturing full-screen screenshots with `xcrun simctl io <udid> screenshot <scratch_path>` (inspected via `read_file`):
- **Portfolio Home:** chart, drag-range/`Why it moved?`, balance-mask eye toggle (`••••`), Action Center cards (check number formatting & wrapping), Today's Movers.
- **Options:** Options list & bar chart (check for `$0.00` synthetic values, tick-label overlaps, pluralization), Pin-Cliff Radar banner, tap into position detail (`OptionInstrumentWidget`), expanded/collapsed app bar scale & hierarchy, top action bar legibility, Greeks, Defense Playbook + `SpreadPayoffChartWidget` (`Now | Exp` toggle & slider).
- **Instrument & Trading:** Search → stock detail (`InstrumentWidget`), collapsed `SliverAppBar` transition & tap-to-scroll-to-top, Option Chain, `MultiLegSpreadBuilderSheet` templates & payoff diagram (view only; never submit live orders).
- **History:** Check default filter in Demo Mode (e.g., `Past Positions` `Past Month`), `Stocks`, `Options`, `Combos` tabs.
- **Search:** Verify `Macro Market State` card (truncation, raw enums, loading indicator, guidance text) and search bar flow.
- **Signals:** Check Pro Preview banner copy, card subtitles, duplicate labels, and filter chips.
- **Investors:** Check all 4 top tabs (`Feed`, `Leaderboard`, `Groups` badge, `Traders`) for clipping or overflow.
- **Profile / Settings:** Confirm zero personal PII in Demo Mode.
- **Visual Defect Checks:** Inspect every screenshot for red `ErrorWidget` screens, yellow/black `RenderFlex` overflow stripes, truncated/clipped/shrunk text, overlapping labels, faint contrast (check both light and dark when `theme=both`), missing/zero Demo data, and broken back navigation.
- **Automated Widget-Tree Lint (optional fast pass):** Run `python3 .github/skills/bug-finder/scripts/lint_widget_tree.py <widget_tree.json>` against saved `widget_inspector(get_widget_tree)` output to flag raw enums (`LONG_CALL`, `RISK_OFF`), pluralization glitches (`1 positions`), missing thousand separators (`$28750`), and repeated adjacent labels before relying on visual inspection alone.

Log each finding with: severity, exact route/flow, reproduction steps, runtime error stack trace (if any), and scratch screenshot path.

### Stage 3: Triage, Deduplicate & Rank
1. Check open GitHub issues **and open PR file lists** to avoid duplicating issues or creating merge conflicts with concurrent PRs:
   ```bash
   gh issue list --state open --limit 30
   gh pr list --state open --json number,title,files
   ```
   Skip any bug whose target file(s) are already being edited in an open PR.
2. Check `.github/skills/bug-finder/deferred.md` so lower-severity polish bugs aren't silently lost or endlessly rediscovered across `eco` runs.
3. Rank reproducible bugs by severity:
   1. Crash / red `ErrorWidget` / runtime exception (`setState during build`, null-check error)
   2. Broken core navigation or dead tap target
   3. `RenderFlex` overflow / clipped or unreadable UI
   4. Missing/wrong Demo data (`$0.00` values, empty states where data should exist)
   5. Visual polish / contrast / balance-masking leak / accessibility (`Semantics`) defect
4. Select the top `max_fixes` bug(s). Record any remaining lower-severity findings in `.github/skills/bug-finder/deferred.md` (and remove entries once fixed). If `dry_run=true`, report the ranked findings and exit without modifying files.

### Stage 4: Capture "Before" Evidence & Apply Minimal Fix
1. Keep the raw clean **Demo Mode** screenshot in scratch as `before_raw.png` (verify zero PII before saving!).
2. Locate the exact offending file/line via stack trace or `rg -n` (do not read giant files in full).
3. Create a fresh branch `fix/bug-finder-<bug-slug>` from `origin/main` (avoid working directly on `main` or another PR's branch).
4. Apply the smallest root-cause fix preserving existing architecture and safety invariants.
5. Add or update a focused regression unit/widget test under `src/robinhood_options_mobile/test/` when the bug has testable logic or layout behavior (include `320px` pump coverage when `viewport=compact`).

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
       --output docs/images/bug-finder/<bug-slug>/before.png \
       --rect <x1,y1,x2,y2> \
       --color red \
       --label "BEFORE: <short defect description>"

     /usr/bin/swift -module-cache-path /tmp/swift-module-cache \
       .github/skills/bug-finder/scripts/annotate_screenshot.swift \
       --input <scratch>/after_raw.png \
       --output docs/images/bug-finder/<bug-slug>/after.png \
       --rect <x1,y1,x2,y2> \
       --color green \
       --label "AFTER: <short fix description>"

     # Optional combined side-by-side comparison (add --crop x1,y1,x2,y2 to zoom into tiny UI fixes):
     /usr/bin/swift -module-cache-path /tmp/swift-module-cache \
       .github/skills/bug-finder/scripts/annotate_screenshot.swift \
       --side-by-side \
       --before docs/images/bug-finder/<bug-slug>/before.png \
       --after docs/images/bug-finder/<bug-slug>/after.png \
       --output docs/images/bug-finder/<bug-slug>/comparison.png
     ```
     Verify both annotated images side by side via `read_file` to ensure the callout never obscures changed text/pixels.
   - For **non-visual / runtime-only bugs** (where pixels are identical), include the before/after `get_runtime_errors` output in the PR body and explicitly label the screenshots as visually unchanged (do not present identical images as if they showed a visual diff).
3. Run deterministic host checks on changed files:
   ```bash
   cd src/robinhood_options_mobile && dart format --output=none --set-exit-if-changed <changed files>
   cd src/robinhood_options_mobile && dart analyze <changed files>
   cd src/robinhood_options_mobile && flutter test test/<regression_and_impacted_tests>.dart
   ```
   *(Allow up to 1 bounded remediation pass if any check fails; otherwise revert cleanly and report.)*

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
       - **Highlighted side-by-side Before / After screenshots** (`https://raw.githubusercontent.com/<owner>/<repo>/<branch>/docs/images/bug-finder/<bug-slug>/before.png` and `after.png`) with a short caption naming exactly what changed (or before/after `get_runtime_errors` output for non-visual fixes)
       - `Closes #<num>`
     - Post a verification comment on the issue with the PR link and pause for human review and merge.

---

## Running on a Schedule (Automation)

To run `bug-finder` periodically while staying budget-conscious, create an Antigravity scheduled automation (via `/automation`) with:
- **Recommended schedule:** Nightly or 2–3×/week off-peak (e.g., `0 3 * * 1,3,5` — Mon/Wed/Fri at 3:00 AM local time).
- **Recommended prompt:**
  ```text
  /bug-finder mode=autonomous auto_pr=true max_fixes=1 budget_profile=eco
  ```
- **Prerequisites:** Keep the iOS Simulator booted with RealizeAlpha running in debug/driver mode (Demo Mode preferred). If no simulator is running when the schedule fires, the skill exits cleanly without spending credits.
- **Human gate:** Never auto-merge bug-finder PRs; review the highlighted before/after screenshots and merge manually.
