---
name: software-factory
description: "Orchestrate autonomous AI software factory cycles for RealizeAlpha: specification, parallel or staged Maker-Verifier-Critic loops, self-healing quality gates, and documentation reconciliation."
---

# Autonomous Software Factory

Orchestrate end-to-end or multi-item autonomous software factory cycles across
the RealizeAlpha codebase. In autonomous mode, the software factory operates as a
closed loop that pauses at every feature PR for human review and merge:
**Ideate & Discover $\to$ Triage & Partition $\to$ Maker Implementation $\to$
Self-Healing Quality Gate $\to$ Adversarial Critic $\to$ Docs & Roadmap Reconciliation $\to$ Pull Request Lifecycle**,
resuming only after a human merges the PR. The merge is the sole human approval
gate; the next autonomous invocation verifies that pending PRs are merged.

## Arguments

Optional parameters passed as text or key-value pairs:
- `mode`: `autonomous` (default) or `interactive`
  - In `autonomous` mode, high-confidence ideation items are discovered when needed, scored against the Factory Readiness Rubric, and implemented through Maker-Verifier-Critic loops; verified changes are committed to a feature branch and submitted as pull requests. The run pauses after PR creation. A human reviews and merges the PR; that merge is the sole approval gate. On the next autonomous invocation, the runner verifies pending PRs (`MERGED` fast-forwards `main`, `OPEN` pauses, `CLOSED` unmerged is recorded as a human rejection so runs never deadlock). Issues remain open until merge; use a closing keyword in the PR body.
  - In `interactive` mode, run **inline in the main chat conversation** (not via `run_workflow`, which cannot prompt mid-script), pausing for explicit user checkpoints after Ideation, Triage/Spec, Maker + Tests, Critic, and Docs/PR preparation. Commits, branch pushes, PR creation, and issue closures are held unless explicitly requested. The standalone CLI uses stub agents and does not provide an approval UI.
- `runner`: `"auto"` (default), `"inline"`, or `"workflow"`.
  - **`inline` (required for scheduled `/automation` runs):** Runs Stages 1–6 directly in the agent conversation using standard tools (`read_file`, `edit_file`, `write_file`, `run_command`) and `invoke_subagent` (for isolated Maker / Adversarial Critic review), **without calling `run_workflow`**. Keeps the same autonomous PR-gated lifecycle (pending PR check via `gh pr view`, self-healing quality gate, 8-field Critic audit, Stage 5 visual docs gate, `ROADMAP.md` reconciliation, branch/PR creation with `Closes #<num>`).
  - **`workflow`:** Runs `factory_workflow.py` via `run_workflow` (for parallel `max_parallel > 1` or multi-iteration `max_iterations > 1` runs where unsandboxed script execution is interactively approved).
  - **`auto` (default):** Uses `inline` when `max_iterations=1` and `max_parallel=1` (and as a fallback if `run_workflow` is denied or unavailable); uses `workflow` only for multi-iteration or parallel runs when approved.
- `stages`: `full`, `ideate`, `implement-batch`, or `single`. `single` limits triage to one task; `implement-batch` uses `max_parallel`. The pipeline defaults to `full`.
- `max_parallel`: `1..4` concurrent worker items (default: `1`); values outside that range are rejected.
  - **Disjoint Ownership Partitioning Rule**: The coordinator validates the task count and target-file overlap before execution. Parallel workers execute in `workspace="share"` on dedicated local branches (`feature/issue-<num>-<slug>`). Shared repository files (`ROADMAP.md`, `CHANGELOG.md`, `PRODUCT.md`) are reconciled once by the coordinator.
- `max_iterations`: Maximum continuous loop iterations in autonomous mode (default: `3` in `autonomous`, `1` in `interactive`).
- `failure_limit`: Number of consecutive failed iterations before the Repetitive Failure Circuit Breaker trips and halts the loop (default: `2`).
- `focus`: Optional product or architectural area (e.g., `"agentic trading"`, `"portfolio greeks"`, `"v0.62.x"`).
- `auto_ideate`: `"when_empty"` (default), `true`, or `false`. `"when_empty"` skips upfront ideation when `ROADMAP.md` already has actionable items and runs Ideation automatically only when Triage finds 0 actionable tasks matching `focus` (or when `stages="ideate"`).
- `model_tiering`: `"auto"` (default) or `"inherit"`. `"auto"` routes roles using `budget_profile`; `"inherit"` forces every role onto the active session model.
- `budget_profile`: `"eco"` (default), `"balanced"`, or `"max"` (vendor-neutral presets for rolling weekly/session credit or quota budgets).
  - **`eco` (default):** Routes `Ideation`, `Triage`, `Reconciler`, and `Lifecycle` to `"flash"`, reserving `"inherit"` strictly for `Maker` and `Critic`. Defaults `max_iterations` to `1` per run so weekly credits/quotas stretch across more PRs.
  - **`balanced`:** Routes `Triage`, `Reconciler`, and `Lifecycle` to `"flash"`, keeping `Ideation`, `Maker`, and `Critic` on `"inherit"`. Defaults `max_iterations` to `3` in `autonomous` mode.
  - **`max`:** Keeps all roles on `"inherit"` (highest token/credit burn).
- `weekly_run_limit`: Optional rolling 7-day cap on non-dry-run factory executions (`0` = unlimited, default). When `.agents/.factory_metrics.json` reaches the limit, `factory_pipeline.py` exits cleanly with **zero agent calls** to protect remaining weekly budget/credits.
  - **Example (slash command):** `/software-factory mode="autonomous" budget_profile="eco" weekly_run_limit=5 max_iterations=1`
  - **Example (CLI):** `./scripts/factory.sh run "options" 1 --budget-profile=eco --weekly-run-limit=5`
  - **Check 7-day usage:** `./scripts/factory.sh metrics`
  - **Persistent local config:** Set defaults once in gitignored `.agents/.factory_config.json` (or `FACTORY_*` env vars); precedence is `explicit args > FACTORY_* env vars > .agents/.factory_config.json > built-in defaults`.
  - **Adaptive safeguards:** Supports `weekly_weight_limit` (weighted `estimated_cost_units`), complexity-based `task_size` auto-tiering (`small` `Maker` tasks → `flash` in `eco`), automatic downshift to `eco` (`max_iterations=1`) at `>= 60%` of cap, zero-call pause at `100%`, and a 3-line pre-flight budget estimate.
- `dry_run`: `true` or `false` (default: `false`). Simulates a cycle without writing files, run state, metrics, issues, or commits. Under `run_workflow` the dry-run logs candidate tasks, target files, companion tests, and applicable invariants; standalone CLI runs use stub agents and cannot implement work.
- `resume`: `true` or `false`. In `autonomous` mode, unfinished healthy run state (`0 < iteration < max_iterations` and circuit breaker clear) resumes by default (`--fresh` / `--no-resume` starts clean); `interactive` defaults to starting fresh (`--resume` opts in).
- `release_cadence`: `milestone` (default), `batch_size`, or `manual`. Release preparation is a separate `software-release` invocation after feature work is merged. Once verified, it publishes a release PR without a separate pre-publication approval; a human must merge it. The factory runner does not create or merge release PRs.
- `release_threshold`: Release-planning input (default: `2`); it does not automatically start release preparation in the factory runner.

---

## Token Budget & AI Vendor Tiering Options

The factory defaults to `budget_profile="eco"` to preserve rolling weekly/session quotas across AI vendors without weakening safety invariants:

| AI Vendor / Plan Style | Low-Cost Tier (`Ideation`, `Triage`, `Reconciler`, `Lifecycle`) | High-Reasoning Tier (`Maker`, `Critic`) | Recommended Profile & Guard |
|---|---|---|---|
| **Google AI / Gemini** | Fast tier (`flash` / `flash-lite`) | Pro / active session model (`inherit`) | `budget_profile="eco"` + `weekly_run_limit=5` (for weekly credit plans) |
| **Anthropic / Claude** | Haiku / fast tier (host-mapped from `flash`) | Sonnet / Opus (`inherit`) | `budget_profile="eco"` + `max_iterations=1` (for rolling window limits) |
| **OpenAI / Codex** | Mini / fast tier (host-mapped from `flash`) | Reasoning / flagship (`inherit`) | `budget_profile="balanced"` or `"eco"` + `weekly_run_limit` (for capped weekly/credit tiers) |
| **Local / Unlimited / BYOK** | Active model (`inherit`) | Active model (`inherit`) | `budget_profile="max"` or `model_tiering="inherit"` |

### Token & Credit Hygiene Rules
1. **Default to `budget_profile="eco"`**: Run one high-signal PR per invocation (`max_iterations=1`, `max_parallel=1`), keep low-risk orchestration (`Ideation`, `Triage`, `Reconciler`, `Lifecycle`) on `"flash"`, and reserve `"inherit"` for `Maker` and `Critic`.
2. **Gate Autonomous Batches**: Set `weekly_run_limit` (for example `weekly_run_limit=5`) and preview scope with `dry_run=true` before running unattended cycles. Check rolling 7-day usage via `python3 .github/skills/software-factory/scripts/factory_pipeline.py --metrics`.
3. **Read Narrowly**: Use `rg -n` and targeted line-range reads (`StartLine`/`EndLine`) instead of loading multi-thousand-line files (e.g., `instrument_widget.dart`, `demo_service.dart`, `robinhood_service.dart`) in full.
4. **Deterministic Gate First**: Always pass `dart format`, `dart analyze <touched files>`, and narrow `flutter test test/<impacted>.dart` locally **before** invoking the Adversarial Critic subagent so credits are never spent auditing broken code.
5. **Tight Subagent Scopes**: Pass only the changed file paths/hunks and applicable invariants to the Critic—never ask a subagent to re-scan the whole repository.
6. **Reuse Running Runtimes**: Prefer `hot_reload` on the already-booted simulator over full rebuilds, and switch to Demo Mode once per session for screenshots.
7. **Stop on Repeat Loops**: Keep remediation to 1 focused pass (and never retry external blockers or missing approvals).

---

## Architecture: Staged Maker–Verifier–Critic Loop

Every implementation task is intended to move through this 5-stage process:

```
[Stage 1: Spec & Invariants] -> [Stage 2: Maker (Code + Tests)] -> [Stage 3: Self-Healing Gate]
                                                                          |
                                                                Pass / Fix (<=3)
                                                                          v
[Stage 5: Visual Docs & Screenshots] -> [Stage 6: Reconciler & Git] <- [Stage 4: Adversarial Critic]
```

### Stage 1: Spec, Triage & Invariant Extraction
- Pre-flight UI runtime check: `factory_pipeline.py` probes `flutter devices --machine` before Triage. When no simulator, emulator, or desktop runtime is attached, Triage steers to non-UI tasks (without marking UI issues `blocked`).
- Parse `ROADMAP.md` and open GitHub issues (`gh issue list --state open --limit 1000 --json number,title,body,labels,milestone,updatedAt`).
- Identify unchecked actionable tasks (`- [ ]`). Filter out speculative work and
  any GitHub issue labeled `blocked`; leave blocked issues open for human
  resolution and skip them until the blocker is cleared and the label removed.
- Extract concrete acceptance criteria, files to touch, and the applicable **RealizeAlpha Safety Invariants** from `AGENTS.md`. Route `firestore.rules` tasks to `firestore-rules-author` and UI accessibility checks to `flutter_a11y_agent`.

### Stage 2: Maker Implementation
- Implement the minimal, complete change satisfying the criteria.
- Adhere strictly to the project layout:
  - Mobile app: `src/robinhood_options_mobile/lib/`
  - Cloud Functions: `src/robinhood_options_mobile/functions/src/`
  - Firestore rules: `src/robinhood_options_mobile/firebase/firestore.rules`
- Add or update focused unit and widget tests covering positive behavior, edge cases, and regression boundaries.
- For UI or other user-visible changes, **first check for an already-booted/currently running simulator or device** (`xcrun simctl list devices booted` / `flutter devices --machine` and inspect its current screen with `xcrun simctl io <udid> screenshot ...`) before deciding to launch a new `flutter run` build & debug session. Whenever an app is already running in debug/driver mode, connect via `dtd` (`listDtdUris` $\to$ `connect`), `hot_reload` (or `hot_restart` for startup changes) to load your edits, set `set_frame_sync` (`enabled: "false"`) if continuous animations block driver commands, and navigate via `flutter_driver_command` (`tap`, `scroll`) to exercise the changed flow in the actual app; widget tests alone do not count as a running-app check. Use **Demo Mode (`BrokerageSource.demo`)** whenever possible for testing and screenshots (falling back to Paper Mode only when Demo Mode cannot exercise the flow; never place live brokerage orders or expose credentials/PII while testing).
- Capture and surface non-empty **full-screen** screenshots (avoid cropping) for the changed states as untracked run artifacts (do not commit or stage raw scratch screenshots), and **inspect every captured screenshot visually** (`read_file`) for truncation/ellipsis, contrast/legibility, data-unit mismatches, and narrow-viewport polish—fixing any spotted UI issues and refreshing the screenshots before handoff. Record the runtime/device and the evidence locations. For UI tasks, attach/post the screenshots to the linked GitHub issue (`gh issue comment #<num>`) as part of the Definition of Done — **always use Demo Mode (and sign out of personal/admin Firebase accounts if any profile PII still appears) and remove, mask, or blur/redact any remaining sensitive information** (account numbers, real balances, user avatars/emails, admin panels, tokens, or PII) from images before attaching them. UI tasks without a successful app run and screenshot evidence are not approved.
- Review the running experience for practical UX improvements, including accessibility, clear loading/empty/error states, balance masking, and narrow layouts. Make small, directly relevant improvements when warranted; report what was reviewed and when no change was appropriate. Do not expand feature scope just to redesign unrelated screens.
- For backend-only or non-visual tasks, explicitly report visual validation as not applicable and why.
- If an item cannot proceed because it needs human approval, permissions, or an external prerequisite on the issue itself, apply the GitHub `blocked` label to its issue if it is not already present, leave the issue open, and report the blocker for human resolution. Never apply `blocked` merely because a local simulator/device runtime is missing or unbooted. If the label cannot be applied, stop and report that escalation itself is blocked.

### Stage 3: Self-Healing Verification Gate
Execute the narrowest relevant checks with an automated repair loop (up to 3 bounded retries). These retries are only for implementation or verification failures; a human approval, permissions, or external-prerequisite blocker must be labeled and stopped, not retried:
1. **Flutter / Dart Quality Gate:**
   ```bash
   cd src/robinhood_options_mobile && dart format --output=none --set-exit-if-changed lib test
   cd src/robinhood_options_mobile && dart analyze
   cd src/robinhood_options_mobile && flutter test test/<specific_test_file>.dart
   ```
   - **Impacted Existing Tests (Mandatory):** Before passing Stage 3, search `test/` for every modified widget, service, or model **and their transitive widget callers** in `lib/widgets/` (e.g., `rg -l "<ModifiedClass>" lib/widgets test/` and run `test/` files matching any host widget too, such as `StrategyBuilderWidget` when modifying `InstrumentOptionChainWidget`) alongside the newly added tests so regressions in shared widgets and Provider dependencies are caught before commit/CD.
2. **Cloud Functions Backend Gate:**
   ```bash
   cd src/robinhood_options_mobile/functions && npm run lint
   cd src/robinhood_options_mobile/functions && npm run build
   cd src/robinhood_options_mobile/functions && npm test
   ```
   *(Google ESLint `max-len <= 80` is strictly enforced; run `npm run lint -- --fix` to auto-resolve mechanical formatting issues.)*
3. If analysis or tests fail, diagnose the error output, apply targeted corrections, and re-run. If unresolved after 3 attempts, halt and report the failure.
4. For UI tasks, the running-app check and visual evidence are additional required gates, not replacements for formatting, analysis, or focused tests.

### Stage 4: Independent Adversarial Critic
Before marking any task ready, invoke a dedicated critic subagent or execute an explicit adversarial review against the 7 core safety invariants in `AGENTS.md`, plus the visual-evidence check:
1. **Zero Plaintext Credentials**: OAuth tokens and API secrets stored exclusively via `SecureTokenStorage` (`flutter_secure_storage`). Never in `SharedPreferences` or Firestore.
2. **Feature Access Hierarchy**: Precedence strictly follows Remote Config kill switch $\to$ per-user flags $\to$ `adminOnly` / `beta` / `public`.
3. **Trading Safeguards & Quote Isolation**: Live-quote BUY guard ($>3\%$ deviation block), Paper TP/SL exits isolated through the simulated ledger (`account == null`), and dynamic sizing boundaries respected.
4. **Balance Masking & Privacy**: Masked portfolio values honored across charts and widgets; multi-broker tax lots remain on-device.
5. **Cloud Functions Security & $O(1)$ Space**: All callables authenticated and inputs validated; technical indicator and backtest loops maintain $O(1)$ auxiliary space without slicing per bar.
6. **UI Polish & Accessibility**: Financial rows have natural `Semantics(label: ...)`; layouts do not overflow down to `320px` viewports.
7. **Running-App Visual Evidence**: For UI changes, confirm the Maker launched the app, exercised the changed flow, supplied screenshot evidence, and documented a UX review. For non-UI tasks, verify the not-applicable explanation.
8. **Zero Compile Errors & Strict Types**: Verification with `dart analyze` and `tsc` shows zero errors or type mismatches.

The critic returns a machine-readable `CriticAuditVerdict` JSON payload:
```json
{
  "approved": true,
  "invariants": {
    "zero_plaintext_credentials": true,
    "feature_access_precedence": true,
    "trading_safeguards": true,
    "balance_visibility_privacy": true,
    "backend_security_complexity": true,
    "accessibility_ui_polish": true,
    "visual_validation": true,
    "zero_compile_errors_integrity": true
  },
  "blocking_issues": [],
  "audit_notes": "All checks verified clean."
}
```

The coordinator accepts an item only when the Maker reports success, host-side
deterministic verification passes (`verify_maker_outputs` checks formatting,
analyzer, tests, and non-empty untracked screenshot files on disk), the critic
approves, all eight audit fields are explicitly `true`, and the blocker list is
empty. If host verification or Critic finds fixable issues, the coordinator
gives the Maker **1 bounded remediation turn** and re-audits before rolling back.
In sequential mode (`workspace="inherit"`), failed or rejected tasks roll back
their pre-snapshotted `target_files`, companion test files, and any newly dirtied
unexpected files (never running `git clean -fd` or touching unrelated developer
changes); parallel workers run in `workspace="share"` and discard their temporary
local `feature/...` branch.

### Stage 5: Visual Docs & Screenshot Evidence (Hard Gate for UI Tasks)
This is a **mandatory standalone stage** before documentation reconciliation, commit, push, or PR creation. **Do not skip it or defer it as "standalone widget / pending."**
1. **Determine applicability:** Any task creating or modifying UI code (`lib/widgets/`, screen layouts, charts, sheets, or native widget views under `ios/PortfolioWidget/` / `android/`) **requires** this stage. Only purely backend/service/logic tasks with zero visual surface are exempt (state the exact non-visual justification explicitly).
2. **Mount if standalone:** If a new widget is standalone and not yet reachable in the running app, wire it into its live route/entry point (preferred) or temporarily render it inside the app in **Demo Mode (`BrokerageSource.demo`)** so real screenshots can be captured from the booted simulator/device.
3. **Capture multi-state sanitized screenshots:** Save full-screen, PII-free screenshots under `docs/images/<feature-slug>/` covering key user states (primary view, interactive filters/sheets/modals, and masked/empty/error states). Keep raw temporary scratch captures untracked.
4. **Visually inspect every image:** Open every captured PNG with `read_file` to verify zero truncation/ellipsis, strong contrast/legibility, correct units/masking, and clean `320px` narrow-viewport fit. Fix any UI defects and re-capture before advancing.
5. **Privacy & PII Gate:** Always use Demo Mode or mask/redact account numbers, real balances, avatars, emails, tokens, and PII before committing images to `docs/images/` or posting them to GitHub. If the booted simulator is signed into a live brokerage session, switch it to the **Demo Account** (or **Paper Trading** if Demo cannot exercise the flow) via the account switcher instead of deferring screenshot capture.
6. **Embed in docs:** Reference every committed screenshot in `docs/<feature>.md` with descriptive captions and UI callouts, and include their `raw.githubusercontent.com` URLs in both the PR description (`gh pr create`) and the linked GitHub issue comment (`gh issue comment #<num>`).

### Stage 6: Reconciler, Documentation & Git Lifecycle
- **Pre-Commit Documentation Gate (Mandatory in `interactive` and `autonomous` modes):** Before committing, pushing, or opening a PR, verify that Stage 5 is complete (screenshots committed under `docs/images/<feature-slug>/` and embedded in `docs/<feature>.md`, or explicit non-visual exemption recorded), and that all relevant feature guides in `docs/` (creating a new `docs/<feature>.md` guide when a major integration or capability is added), `PRODUCT.md`, `README.md`, `.github/copilot-instructions.md`, `ROADMAP.md`, and `CHANGELOG.md` are updated and reconciled. Never commit feature code with only `ROADMAP.md`/`CHANGELOG.md` updated while leaving `docs/` or `PRODUCT.md` stale.
- Update dedicated feature documentation in `docs/` and `PRODUCT.md` for new architectural capabilities or services.
- For single-item / single-PR runs, record completed features (`[x]`) in `ROADMAP.md` with issue links (adding a concise `- [x]` entry under the active milestone if not yet listed, keeping `## Completed Features ✅` bounded to recent minor releases, `### Key Highlights` capped at 3–5 items, and `Quick Stats` reconciled) and add `CHANGELOG.md` entries **inside the feature PR** so `main` stays unchecked while open and updates atomically on merge. For multi-branch parallel runs, bundle approved branches into one integration PR and update `ROADMAP.md` inside it so every merged PR keeps the roadmap current.
- **Host-Side Roadmap Reconciliation Gate:** `factory_pipeline.py` deterministically runs `verify_roadmap_reconciliation` after Phase 4 to confirm `reconciled: true`, a non-empty `ROADMAP.md` diff, and checked `- [x]` entries (with no remaining unchecked `- [ ]` entries) for every completed issue. If the check fails, the Reconciler gets 1 bounded remediation turn; if it still fails, the pipeline halts before opening a PR. The Lifecycle agent also confirms `ROADMAP.md` appears in `git diff --name-only <base>...HEAD` before creating the PR.
- In `autonomous` mode:
  - Commit the verified changes on a dedicated feature branch using the repository's conventional commit style and issue reference.
  - Push that branch and create a pull request against the repository's default base branch. Include a summary, acceptance criteria, verification evidence (and visual evidence for UI work), and `Closes #<issue-num>` in the PR body when linked to an issue.
  - Run `git push`, `gh pr create`, `gh pr view`, and `gh issue comment` as **separate, prefix-matchable commands** (never chained with `&&`), and write multiline markdown bodies containing backticks to a scratch file passed via `--body-file <path>` rather than inline `--body "..."` so host allow-list rules match reliably.
  - Add a verification note and PR link to the issue, but do not close it or merge the PR. GitHub closes the issue when the PR with its closing keyword is merged.
  - Save the PR numbers and linked issue IDs as pending run state, report the PR URLs, and stop the loop. If branch publication or PR creation is blocked, apply the `blocked` label and leave the issue open.
  - After a human merges all pending PRs, the next autonomous invocation resumes by default, verifies `mergedAt` via `gh pr view`, fast-forwards the local base branch (`main`), and continues. If a PR was closed without merging, it is recorded as a human rejection in `rejected_prs` / `failed_tasks`, clearing the queue without deadlocking. No separate post-merge approval flag is required.

### Stage 7: Automated TestFlight CD & Human Production Promotion
Release cutting to TestFlight is automated in CD after feature PRs merge:
- **Feature PRs Stay Unversioned**: Feature PRs record notes under `## [Unreleased]` in `CHANGELOG.md` and do not bump `pubspec.yaml`.
- **Automated TestFlight Cohort Cut (`cd.yml` + `release_planner.py`)**: After `main` passes `analyze_and_test`, `cd.yml` evaluates merged PRs since the latest `v*` tag alongside active open PRs. Coupled open sibling PRs hold the cohort (up to 5 merged PRs / 24h) so related work ships together; `hotfix` fast-tracks immediately, non-mobile changes skip binary builds, and queue-drained mobile changes automatically bump `pubspec.yaml`, promote `CHANGELOG.md`, build, upload to **TestFlight** and **Google Play `internal`**, and tag `vX.Y.Z`.
- **Production Promotion (Separate Human Decision)**: Production App Store / Google Play promotion via `.github/workflows/promote.yml` (`environment: production`) is strictly a separate human decision and is never triggered automatically.

---

## Workflow Script Execution (`run_workflow`) vs. Scheduled Automations

> [!IMPORTANT]
> **Scheduled Antigravity `/automation` runs must use `runner="inline"`.**
> `run_workflow` prompts for unsandboxed approval of the entire script source text (`factory_workflow.py`), and `sidecar.json` `agent_permissions.access_grants` has no grant type for `run_workflow` — so unattended automations auto-deny it. Pass `runner="inline"` (or rely on `runner="auto"` with `max_iterations=1 max_parallel=1`) and execute Stages 1–6 directly with standard tools and `invoke_subagent`.

For multi-item parallel execution (`max_parallel > 1`) or multi-iteration interactive sessions where `run_workflow` is explicitly approved, run the async `run_workflow` entrypoint script located at:
```
.github/skills/software-factory/scripts/factory_workflow.py
```
*(Do **not** pass `factory_pipeline.py` directly as `ScriptPath`: `run_workflow` runs inside an active `asyncio` event loop where `asyncio.run()` raises `RuntimeError`. Keep using `factory_pipeline.py` for standalone CLI / CI execution.)*

Pass arguments via `Args`:
```python
# Example run_workflow invocation
call_tool("run_workflow",
  ScriptPath=".github/skills/software-factory/scripts/factory_workflow.py",
  Description="Execute autonomous software factory pipeline for v0.62.x",
  Args={
    "mode": "autonomous",
    "max_parallel": 2,
    "focus": "v0.62.x"
  }
)
```

---

## Completion Report

The software factory completes with a structured summary containing:
- Selected roadmap items and associated GitHub issue links
- Execution mode (`autonomous` vs. `interactive`) and worker topology (sequential or parallel fan-out)
- Files modified and behavior delivered
- Self-healing gate results (Dart format, analyzer, Flutter tests, Cloud Functions lint/build/tests)
- Running-app/device verification, screenshot artifact links (and optional video) for UI changes, plus concise UX review; state not applicable for non-UI work
- Adversarial critic audit report verifying the 7 safety invariants and visual-evidence check
- Documentation and roadmap reconciliation summary (`docs/`, `PRODUCT.md`, `CHANGELOG.md`, `ROADMAP.md`)
- Git commit hashes and GitHub issue status updates
