---
name: bug-finder
description: "Autonomously explore the running Flutter simulator in Demo Mode to discover real end-to-end bugs (crashes, overflows, broken flows, data issues, visual defects), fix them with regression tests, and open PRs with before/after screenshots."
---

# Bug Finder (Simulator E2E Explorer & Auto-Fix)

Use the running Flutter simulator/device via `flutter_dart-mcp-server` (`dtd`,
`flutter_driver_command`, `get_runtime_errors`, `hot_reload`, and
`xcrun simctl io <udid> screenshot`) to perform real end-to-end exploratory
testing of RealizeAlpha, automatically discover new or regressed bugs, fix the
highest-severity reproducible issue(s), and open pull requests with **Before /
After** screenshot evidence.

---

## Arguments

Optional parameters passed as text or key-value pairs:
- `mode`: `autonomous` (default) or `interactive`
  - In `autonomous` mode, opens a GitHub bug issue (if none matches), commits the minimal fix on `fix/bug-finder-<slug>`, pushes, creates a PR with `Closes #<num>` and embedded before/after screenshots, and pauses for human merge review.
  - In `interactive` mode, reports discovered bugs first, confirms which bug(s) to fix, and holds git commit/push/PR until requested.
- `max_fixes`: Maximum bugs fixed per run (default: `1`, cap: `3`) to stay token-budget conscious.
- `budget_profile`: `eco` (default), `balanced`, or `max` — follows the same vendor-neutral tiering and hygiene rules as `software-factory`.
- `focus`: Optional flow or area to prioritize (e.g., `"options"`, `"portfolio"`, `"action center"`, `"search"`, `"signals"`, `"dark mode"`).
- `recheck_closed`: `false` (default) or `true` — when `true`, includes flows tied to recently closed bug issues to catch regressions.
- `dry_run`: `false` (default) or `true` — crawls and logs discovered bugs with screenshots without modifying code, opening issues, or creating PRs.

---

## Safety & Privacy Gate (Non-Negotiable)

1. **Demo Mode Only (`BrokerageSource.demo`):** Switch to **Demo Account** before crawling, capturing screenshots, or reproducing flows. Never place live brokerage orders, never interact with real-account execution tickets, and never commit/attach screenshots containing personal account numbers, real balances, emails, or personal avatars.
2. **Never Mask Bugs with Silent Swallows:** Fix root causes (null guards with clear fallback UX, layout `Wrap`/`Expanded`, missing Demo fixtures, wrong state wiring). Never suppress exceptions with empty `catch (_) {}`.
3. **Zero Plaintext Credentials & Invariant Compliance:** Every fix must obey the 7 core safety invariants in `AGENTS.md` (especially `SecureTokenStorage`, `FeatureAccessService`, `AccountStore.showBalances` masking, `RiskCircuitBreakerService`, and `320px` responsive layouts).
4. **Budget Hygiene:** Read narrowly (`rg -n`, line ranges), run deterministic checks (`dart format`, `dart analyze <touched files>`, narrow `flutter test <impacted>.dart`) before Critic audit, and prefer `hot_reload` over full rebuilds.

---

## 6-Stage End-to-End Loop

```text
[1. Connect & Demo Mode] -> [2. Exploratory Crawl] -> [3. Triage & Dedupe]
                                                              |
[6. Critic, Docs & PR]   <- [5. Live Verify & Gate] <- [4. Before Shot & Fix]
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
3. Verify the active screen is **Demo Mode (`BrokerageSource.demo`)**. If it shows a live brokerage account, switch to `Demo Account` via the account switcher before capturing any evidence.

### Stage 2: Exploratory E2E Crawl & Bug Discovery
Systematically navigate core user flows (prioritizing `focus` when provided), calling `get_runtime_errors` after every transition and capturing full-screen screenshots with `xcrun simctl io <udid> screenshot <scratch_path>` (inspected via `read_file`):
- **Portfolio Home:** chart, drag-range/`Why it moved?`, balance-mask eye toggle (`••••`), Action Center cards, Today's Movers.
- **Options:** Options list & bar chart (check for `$0.00` synthetic values), Pin-Cliff Radar banner, tap into position detail (`OptionInstrumentWidget`), top action bar legibility, Greeks, Defense Playbook + `SpreadPayoffChartWidget` (`Now | Exp` toggle & slider).
- **Instrument & Trading:** Search → stock detail (`InstrumentWidget`), collapsed `SliverAppBar` transition & tap-to-scroll-to-top, Option Chain, `MultiLegSpreadBuilderSheet` templates & payoff diagram (view only; never submit live orders).
- **Navigation Tabs:** History, Signals, Investors, Profile/Settings (confirm zero personal PII in Demo Mode).
- **Visual Defect Checks:** Inspect every screenshot for red `ErrorWidget` screens, yellow/black `RenderFlex` overflow stripes, truncated/shrunk text, overlapping labels, faint contrast on light/dark themes, missing/zero Demo data, and broken back navigation.

Log each finding with: severity, exact route/flow, reproduction steps, runtime error stack trace (if any), and scratch screenshot path.

### Stage 3: Triage, Deduplicate & Rank
1. Check open GitHub issues/PRs (`gh issue list --state open`, `gh pr list --state open`) to skip bugs already being fixed.
2. Rank reproducible bugs by severity:
   1. Crash / red `ErrorWidget` / null-check error
   2. Broken core navigation or dead tap target
   3. `RenderFlex` overflow / clipped or unreadable UI
   4. Missing/wrong Demo data (`$0.00` values, empty states where data should exist)
   5. Visual polish / contrast / balance-masking leak / accessibility (`Semantics`) defect
3. Select the top `max_fixes` bug(s). If `dry_run=true`, report the ranked findings and exit without modifying files.

### Stage 4: Capture "Before" Evidence & Apply Minimal Fix
1. For visual/UI bugs, copy the clean **Demo Mode** screenshot to `docs/images/bug-finder/<bug-slug>/before.png` (verify zero PII before saving!). Keep the raw capture in scratch as `before_raw.png` if you plan to annotate a copy.
2. Locate the exact offending file/line via stack trace or `rg -n` (do not read giant files in full).
3. Apply the smallest root-cause fix preserving existing architecture and safety invariants.
4. Add or update a focused regression unit/widget test under `src/robinhood_options_mobile/test/` covering the bug.

### Stage 5: Live Verification, "After" Evidence & Quality Gate
1. Run `hot_reload` (or `hot_restart` for startup/fixture changes) on the connected simulator.
2. Re-walk the **exact same reproduction flow**:
   - Confirm `get_runtime_errors` reports **zero** new errors.
   - For visual/UI bugs, capture `docs/images/bug-finder/<bug-slug>/after.png` and inspect both `before.png` and `after.png` side by side via `read_file`.
   - **Highlight the changed region on both screenshots** so reviewers can spot the fix immediately (e.g., use Pillow/ImageMagick to draw a crisp red rectangle around the defect in `before.png` and a green rectangle around the fixed area in `after.png`, optionally with a short label or cropped zoom inset — and never obscure the changed text/pixels). Verify the annotated images via `read_file`.
   - For **non-visual / runtime-only bugs** (where pixels are identical), include the before/after `get_runtime_errors` output in the PR body and note explicitly beneath the screenshots that the UI appearance is unchanged (avoid presenting identical images as if they showed a visual diff).
3. Run deterministic host checks on changed files:
   ```bash
   cd src/robinhood_options_mobile && dart format <changed files>
   cd src/robinhood_options_mobile && dart analyze <changed files>
   cd src/robinhood_options_mobile && flutter test test/<regression_and_impacted_tests>.dart
   ```
   *(Allow up to 1 bounded remediation pass if any check fails; otherwise revert cleanly and report.)*

### Stage 6: Adversarial Critic, Docs & PR Lifecycle
1. Run a **diff-only** check against applicable `AGENTS.md` invariants (zero plaintext credentials, balance masking, `320px` responsiveness, `Semantics`, zero analyzer errors).
2. Update `CHANGELOG.md` under `## [Unreleased]` (`### Fixed`).
3. In `autonomous` mode:
   - Open a GitHub bug issue (labeled `bug`) if no matching issue already exists, capturing repro steps + severity.
   - Commit changes on `fix/bug-finder-<bug-slug>` (conventional commit: `fix(<area>): <summary> (#<num>)`).
   - Push the branch and open a PR (`gh pr create`) with:
     - Root cause & fix summary
     - Reproduction steps & test output
     - **Side-by-side Before / After screenshots** using `https://raw.githubusercontent.com/<owner>/<repo>/<branch>/docs/images/bug-finder/<bug-slug>/before.png` and `after.png` (with the changed area highlighted in red/green + a short caption naming exactly what changed; for non-visual runtime fixes, label the UI as unchanged and show the before/after error output)
     - `Closes #<num>`
   - Post a verification comment on the issue with the PR link and screenshots, then pause for human review and merge.

---

## Running on a Schedule (Automation)

To run `bug-finder` periodically while staying budget-conscious, create an Antigravity scheduled automation (via `/automation`) with:
- **Recommended schedule:** Nightly or 2–3×/week off-peak (e.g., `0 3 * * 1,3,5` — Mon/Wed/Fri at 3:00 AM local time).
- **Recommended prompt:**
  ```text
  /bug-finder mode=autonomous max_fixes=1 budget_profile=eco
  ```
- **Prerequisites:** Keep the iOS Simulator booted with RealizeAlpha running in debug/driver mode (Demo Mode preferred). If no simulator is running when the schedule fires, the skill exits cleanly without spending credits.
- **Human gate:** Never auto-merge bug-finder PRs; review the before/after screenshots and merge manually.
