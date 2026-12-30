# Autonomous AI Software Factory Architecture, Patterns & Tooling

RealizeAlpha incorporates an **Autonomous AI Software Factory** architecture designed to automate, streamline, and safely scale software engineering, verification, release management, and documentation synchronization across the Flutter, Firebase, and Cloud Functions codebases.

---

## 1. Architectural Overview & Closed-Loop Pattern

The RealizeAlpha Software Factory transitions engineering workflows from manual, single-prompt instructions into a continuous, self-driving **Autonomous Loop** that chains feature discovery, specification, implementation, adversarial verification, and documentation reconciliation:

```mermaid
flowchart TD
    subgraph IdeationPhase["1. Ideation & Backlog Discovery"]
        A["Product Needs & GitHub Issues"] --> B["Ideation Specialist Agent"]
        B --> C["Software Factory Readiness Rubric (>=6/8 pts)"]
        C --> D["Record Proposals to ROADMAP.md & gh issue create"]
    end

    subgraph TriagePhase["2. Triage & Disjoint Partitioning"]
        D --> E["Triage Coordinator Agent"]
        E --> F["Partition Disjoint Task Slices (1..N)"]
    end

    subgraph MakerLoop["3. Maker - Self-Healing Verifier Loop"]
        F --> G["Maker Agent (workspace=inherit or share)"]
        G --> H["Self-Healing + Host Deterministic Verifier"]
        H -- "Failures detected" --> I["Automated Repair Turn (<= 3 retries)"]
        I --> H
    end

    subgraph CriticPhase["4. Independent Adversarial Critic"]
        H -- "Green Gates" --> J["Adversarial Critic Subagent"]
        J -- "Audit 7 Invariants + Visual Check" --> K{"Approved?"}
        K -- "1 Bounded Repair Turn" --> G
    end

    subgraph ReconcilePhase["5. Reconciler & Pull Request Lifecycle"]
        K -- "Passed" --> L["Docs, CHANGELOG & ROADMAP.md [x] on Feature Branch"]
        L --> M["Push Feature Branch & Open PR (Closes #num)"]
        M --> N["Pause for Human Review & Merge (Sole Approval Gate)"]
    end

    subgraph ReleaseDecisionPhase["6. Resume Gate & Separate Release PR"]
        N -- "Next Run: gh pr view" --> O{"PR Merged or Closed?"}
        O -- "Merged" --> P["Sync & Fast-Forward main; Continue Loop"]
        O -- "Closed Unmerged" --> Q["Record Rejection & Unblock Next Run"]
        P --> R["Invoke /software-release Separately When Ready -> Release PR"]
    end
```

---

## 1.1 Quick-Reference CLI Cheat Sheet

Use these copy-pasteable slash command invocations or the `./scripts/factory.sh` developer CLI for common engineering workflows:

| Developer Scenario | Slash Command Invocation | Developer CLI (`scripts/factory.sh`) | Description |
|---|---|---|---|
| **Agent-Runtime Autonomous Loop** | `/software-factory mode="autonomous" stages="full" max_iterations=3` | — | Runs the agent-backed loop only in a host that injects the `agent` runtime. |
| **Budget-Capped Run (Weekly Limit)** | `/software-factory mode="autonomous" budget_profile="eco" weekly_run_limit=5` | `./scripts/factory.sh run "<focus>" 1 --budget-profile=eco --weekly-run-limit=5` | Enforces `eco` model routing and stops cleanly with zero agent calls once 5 non-dry-run runs occurred in the last 7 days. |
| **Local CLI Smoke Run** | — | `./scripts/factory.sh run "<focus>" 3` | Standalone CLI uses stub agents; it does not ideate, implement, critique, commit, create PRs, or close issues. |
| **Release Readiness Threshold** | `/software-factory release_cadence="milestone" release_threshold=3` | — | Recommends release preparation after verified feature PRs merge and the threshold is met; GitHub milestone completion is not evaluated. |
| **Simulation / Dry-Run** | `/software-factory dry_run=true stages="full"` | `./scripts/factory.sh dry-run "<focus>"` | Simulates a cycle without writing files, state, metrics, or commits (full output requires `run_workflow`). |
| **Step-by-Step Interactive (Pause Each Phase)** | `/software-factory mode="interactive" stages="single" max_iterations=1` (inline in chat) | — | Runs 1 cycle inline in chat, pausing for confirmation after Ideation, Triage/Spec, Maker + Tests, Critic, and Docs/PR preparation. |
| **Single-Item Interactive** | `/software-implementation mode="interactive" focus="<title>"` | `./scripts/factory.sh interactive "<title>"` | The skill guides a focused interactive implementation; standalone CLI remains stubbed and does not provide an agent approval UI. |
| **Ideation & Backlog Discovery** | `/software-ideation focus="agentic trading"` | `./scripts/factory.sh dry-run "agentic trading"` | Evaluates backlog candidates against the 8-point Readiness Rubric and records qualified proposals. |
| **Context Schema Validation** | — | `./scripts/factory.sh context check` | Validates templates and live context for schemas and Zero-PII compliance. |
| **Mock Context Generation** | — | `./scripts/factory.sh context sample telemetry` | Scaffolds mock telemetry or user feedback fixtures for offline testing. |
| **Telemetry Dashboard** | — | `./scripts/factory.sh metrics [--ascii]` | Displays execution performance dashboard, pass rates, and cycle latency. |
| **Release Plan Preview** | `/software-release plan` | `./scripts/factory.sh release-plan` | Previews `release_planner.py` PR cohort grouping & TestFlight version plan. |
| **Release & Promotion** | `/software-release` | `gh workflow run cd.yml -f force_release=true` | Automated TestFlight & Play Internal CD runs on `main` via `cd.yml`; Production promotion (`promote.yml`) is a separate human decision. |
| **Documentation Synchronization** | `/update-docs` | — | Reconciles `ROADMAP.md` Quick Stats, bounds Key Highlights ($\le 5$), and updates `CHANGELOG.md`. |
| **Disaster Recovery (Resume)** | `/software-factory resume=true` | `./scripts/factory.sh run "<focus>" 3` (auto) / `--fresh` (reset) | Unfinished healthy runs resume automatically in `autonomous` mode; pass `--fresh` to start clean. |
| **Reset Saved Run State** | — | `./scripts/factory.sh reset` | Removes the persisted checkpoint so the next run starts from iteration 1. |

> [!NOTE]
> Outside `run_workflow`, `factory.sh` runs the pipeline with **stubbed agents**: it exercises control flow, context validation, summary reporting, and webhook formatting, without implementing code. Dry-runs do not mutate files, `.factory_run_state.json`, or `.factory_metrics.json`. On GitHub-hosted runners, `software-factory-dispatch.yml` runs the pipeline CLI with stubbed agents while publishing sticky PR summaries and optional team webhooks.

Parallel multi-item execution via `run_workflow` (real agents):

```python
call_tool("run_workflow",
  ScriptPath=".github/skills/software-factory/scripts/factory_workflow.py",
  Description="Execute autonomous software factory loop for v0.62.x",
  Args={
    "mode": "autonomous",
    "stages": "full",
    "dry_run": False,
    "max_parallel": 2,
    "max_iterations": 3,
    "failure_limit": 2,
    "focus": "v0.62.x"
  }
)
```

---

## 1.2 What Is Implemented in Code vs. Agent-Guided

| Capability | Enforcement |
|---|---|
| Companion-test path heuristic, task-plan shape/count/path-overlap validation, config validation (`auto_ideate="when_empty"`, `model_tiering`, `budget_profile`, `weekly_run_limit`), rolling 7-day credit guard, unfinished-run auto-resume (`--fresh` override), PR merge/rejection gate + `main` fast-forward sync, pre-flight Flutter runtime detection, host-side `verify_maker_outputs` (screenshot existence, format/analyze/tests), unexpected-file rollback, run-state atomic persistence, metrics summary (including `Runs (Last 7 Days)`), sticky PR comment / webhook formatting, changelog prefix categorization | **Deterministic code** (`factory_pipeline.py`, `metrics_summary.py`), helper-tested |
| Context schema/PII validation at ingestion and in CI, Python syntax, roadmap bounds, plaintext-token scan, no committed live context | **Deterministic code + CI** (`factory_pipeline.py`, `validate_context.py`, `software-factory-verify.yml`) |
| Dart formatting/analyzer and impacted Flutter tests (or full suite on manual opt-in); Cloud Functions lint/build/tests | **CI** (`software-factory-verify.yml`) |
| Ideation, rubric scoring, deduplication judgment, file selection, running-app Demo/Paper screenshots, release grouping & version bump | **Agent-guided** under an injected `run_workflow` host |
| Model fallback on quota exhaustion, release blackout around macro events | **Manual / planned** — not automated today |

---

## 1.3 Token Budget & AI Vendor Tiering

The factory supports vendor-neutral **budget profiles** and an optional **rolling 7-day run cap** (`--budget-profile=` / `--weekly-run-limit=`) so teams can manage weekly credit or quota allowances across AI providers without weakening safety invariants:

| Profile | `Ideation` | `Triage` / `Reconciler` / `Lifecycle` | `Maker` / `Critic` | Default `max_iterations` |
|---|---|---|---|---|
| **`eco` (default)** | `flash` | `flash` | `inherit` | `1` |
| **`balanced`** | `inherit` | `flash` | `inherit` | `3` (`autonomous`) / `1` (`interactive`) |
| **`max`** | `inherit` | `inherit` | `inherit` | `3` (`autonomous`) / `1` (`interactive`) |

- Setting `model_tiering="inherit"` overrides any profile and forces all roles onto the active session model.
- Setting `weekly_run_limit=<N>` (`N > 0`) stops new runs cleanly with **zero agent calls** once `.agents/.factory_metrics.json` records `N` non-dry-run executions in the last 7 days. View rolling usage with `./scripts/factory.sh metrics` (or `factory_pipeline.py --metrics`).

### How to Configure It

**1. Slash command (interactive or autonomous):**
```text
/software-factory mode="autonomous" budget_profile="eco" weekly_run_limit=5 max_iterations=1 focus="options"
```

**2. `run_workflow` script arguments:**
```python
call_tool("run_workflow",
  ScriptPath=".github/skills/software-factory/scripts/factory_workflow.py",
  Description="Budget-capped software factory run",
  Args={
    "mode": "autonomous",
    "budget_profile": "eco",      # "eco" | "balanced" | "max"
    "weekly_run_limit": 5,        # 0 = unlimited; rolling 7-day cap
    "max_iterations": 1,
    "focus": "options"
  }
)
```

**3. Developer CLI (`scripts/factory.sh`) & direct Python invocation:**
```bash
# Run with eco profile and a rolling 7-day cap of 5 runs
./scripts/factory.sh run "options" 1 --budget-profile=eco --weekly-run-limit=5

# Preview / dry-run without counting against the weekly limit
python3 .github/skills/software-factory/scripts/factory_pipeline.py \
  --dry-run --budget-profile=eco --weekly-run-limit=5

# Check how many runs have been used in the last 7 days
./scripts/factory.sh metrics
```

> **Persistent local config (`.agents/.factory_config.json`):** Create this gitignored file to set defaults once (precedence: explicit args > `FACTORY_*` env vars > `.agents/.factory_config.json` > built-in defaults):
> ```json
> {
>   "budget_profile": "eco",
>   "weekly_run_limit": 5,
>   "weekly_weight_limit": 12.0,
>   "max_parallel": 1
> }
> ```
>
> **Automatic safeguards built in:**
> - **Complexity-based Maker tiering:** In `eco` mode, `Maker` automatically uses `flash` for `small` tasks and `inherit` for `medium`/`large` tasks (`Critic` always stays on `inherit`).
> - **Adaptive downshift:** At `>= 60%` of either `weekly_run_limit` or `weekly_weight_limit`, the factory automatically steps down to `eco` (`max_iterations=1`). At `100%`, it pauses cleanly with **zero agent calls**.
> - **Weighted cost units:** Each run records `estimated_cost_units` (based on stage, `max_parallel`, iterations, and profile multiplier) and surfaces `Cost Units (Last 7 Days)` in `./scripts/factory.sh metrics`.
> - **Pre-flight estimate:** Before invoking agents, `factory_pipeline.py` prints a 3-line budget estimate showing effective profile, per-role model tiers, estimated cost units, and rolling 7-day usage.
- **Branch freshness & open-PR overlap check:** `check_branch_freshness()` warns when `HEAD` is behind `origin/main`, and `check_open_pr_file_overlap()` detects target files already touched by open PRs.
- **Scoped invariants & diff-only Critic:** `build_applicable_invariants()` selects only the `AGENTS.md` invariants relevant to a task's files, and `build_critic_diff_prompt()` feeds a bounded `git diff` (12,000-char cap) so the Critic avoids re-reading full multi-thousand-line files.
- **Stale context & closed-issue dedup:** `filter_stale_context()` drops `developer_brief.json` entries older than 14 days and topics matching closed GitHub issues.
- **Failure-mode taxonomy:** `classify_failure_reason()` buckets failures (`widget_overflow`, `format`, `analyze`, `unit_test`, `ui_missing_runtime`, `pr_rejected`, `critic_invariant`, `other`) and renders a breakdown table in `metrics_summary.py`.
- **Weekly digest workflow:** `.github/workflows/software-factory-weekly-digest.yml` runs every Monday (`0 13 * * 1`, zero LLM calls) to publish rolling 7-day metrics, cost units, open PRs awaiting review, and optional Slack/Teams/Discord notifications.

### AI Vendor-Specific Options

| AI Vendor / Plan Style | Fast Tier (`flash`) Mapping | High-Reasoning Tier (`inherit`) Mapping | Recommended Configuration |
|---|---|---|---|
| **Google AI / Gemini** | Fast tier (`flash` / `flash-lite`) | Pro / active session model | `budget_profile="eco"`, `weekly_run_limit=5` |
| **Anthropic / Claude** | Haiku / fast tier (host-mapped) | Sonnet / Opus | `budget_profile="eco"`, `max_iterations=1` |
| **OpenAI / Codex** | Mini / fast tier (host-mapped) | Reasoning / flagship | `budget_profile="balanced"` or `"eco"`, `weekly_run_limit` |
| **Local / Unlimited / BYOK** | Active model | Active model | `budget_profile="max"` or `model_tiering="inherit"` |

---

## 2. The Autonomous Loop Engine & Execution Topology

In `mode=autonomous`, the factory operates as a continuous closed loop, driving work forward until the target horizon is completed or maximum iterations are reached.

```mermaid
sequenceDiagram
    autonumber
    actor Dev as Developer / Scheduled Trigger
    participant SF as Software Factory Orchestrator
    participant State as Run State (.factory_run_state.json)
    participant Ideate as Ideation Specialist Agent
    participant Triage as Triage & Planner Agent
    participant Maker as Maker Agent (workspace=branch)
    participant Gate as Self-Healing Quality Gate
    participant Critic as Adversarial Critic Agent
    participant Sync as Reconciler Agent
    participant Git as Git & GitHub Lifecycle

    Dev->>SF: Trigger Autonomous Loop (mode=autonomous, stages=full, max_iterations=3)
    SF->>State: Load / Initialize Run State
    
    loop Autonomous Cycle Iteration (1..max_iterations)
        Note over SF,Ideate: Phase 1: Ideation & Backlog Discovery
        SF->>Ideate: Scan PRODUCT.md, ROADMAP.md, and open issues
        Ideate->>Ideate: Score candidates against Factory Readiness Rubric (>=6/8)
        Ideate-->>SF: Record qualified items in ROADMAP.md & create tracking issues

        Note over SF,Triage: Phase 2: Triage & Disjoint Partitioning
        SF->>Triage: Triage unchecked roadmap tasks
        Triage-->>SF: Selected Disjoint Task Slices (1..N)

        Note over SF,Gate: Phase 3: Maker - Verifier - Critic Execution
        loop For Each Disjoint Slice (Parallel or Pipeline)
            SF->>Maker: Spawn Maker with Criteria, Suggested Tests & 7 Invariants
            Maker->>Maker: Author code and unit/widget tests
            Maker->>Gate: Execute verification commands
            alt Test / Lint Failure
                Gate-->>Maker: Error Diagnostics
                Maker->>Maker: Apply self-healing fix (up to 3 retries)
            end
            Gate-->>SF: Verification Green
            SF->>Critic: Spawn fresh Adversarial Critic Subagent
            Critic->>Critic: Audit git diff against 7 Safety Invariants
            alt Safety Violation
                Critic-->>Maker: Rejection & remediation items
                Maker->>Maker: Remediate violation
            end
            Critic-->>SF: Approval Verdict
        end

        SF->>State: Update completed/failed tasks (Circuit Breaker check)

        Note over SF,Git: Phase 4 & 5: Reconciliation & Pull Request Lifecycle
        SF->>Sync: Reconcile docs/, CHANGELOG.md & ROADMAP.md [x] on feature branch
        Sync-->>SF: Branch ready (main stays unchecked until PR merge)
        SF->>Git: Commit and push feature branch, open PR with Closes #num
        Git-->>Dev: Pause with PR URL (human review & merge is the sole approval gate)

        Note over SF,Dev: Phase 6: Resume Sync & Separate Release Workflow
        Dev-->>SF: Next autonomous invocation (after PR merged or closed)
        SF->>Git: gh pr view -> fast-forward main (or record closed-unmerged rejection)
        Note right of Dev: /software-release is invoked separately to open a release PR
    end
    
    SF-->>Dev: Autonomous Loop Completed (Summary report & PR ready)
```

### 2.1 Full-Cycle Phases
When invoked through an agent host that injects the `agent` runtime with `stages="full"`, each loop iteration executes these phases (Phase 3 uses the Maker/Verifier/Critic sequence in §4):
1. **Conditional Ideation & Backlog Discovery (`auto_ideate="when_empty"`)**: By default, skips upfront ideation when `ROADMAP.md` already has actionable items and runs Ideation automatically only when Triage finds 0 matching tasks (or when `stages="ideate"` / `auto_ideate=true`). Scores proposals against the **Software Factory Readiness Rubric**.
2. **Pre-Flight Runtime Check & Triage Partitioning**: Probes `flutter devices --machine` before Triage (steering to non-UI tasks when headless without marking issues `blocked`), then selects up to `max_parallel` unchecked tasks with mutually disjoint file boundaries.
3. **Implementation, Host Verification & Bounded Repair**: Maker implements code and tests (using `workspace="share"` on `feature/issue-<num>-<slug>` when `max_parallel > 1`, Demo/Paper mode for UI screenshots, and `firestore-rules-author` / `flutter_a11y_agent` specialists where applicable). Host-side `verify_maker_outputs` deterministically validates formatting, analyzer, tests, and non-empty untracked screenshot files on disk.
4. **Adversarial Critique & 1-Turn Remediation**: Critic audits the diff against the 8 invariant checks (`7` safety invariants + `visual_validation`). If host verification or Critic finds fixable issues, Maker gets **1 bounded remediation turn** before rolling back target + unexpected dirtied files.
5. **Reconciliation & Pull Request Lifecycle**: Single-PR runs update `docs/`, `CHANGELOG.md`, and `ROADMAP.md` (`[x]` + `Quick Stats`) **inside the feature branch** so `main` stays unchecked while open and updates atomically on merge. Lifecycle pushes the branch, opens a PR with `Closes #<num>`, records `pending_prs`, and pauses. The next autonomous run checks `gh pr view`: `MERGED` fast-forwards `main`, `OPEN` pauses, and `CLOSED` unmerged records a human rejection in `rejected_prs` / `failed_tasks`.
6. **Automated TestFlight CD & Human Production Promotion**: Automated TestFlight & Google Play `internal` releases are driven on `main` by `.github/workflows/cd.yml` and `.github/skills/software-factory/scripts/release_planner.py` (grouping merged PRs, holding for coupled open cohort PRs, bumping `pubspec.yaml`, and promoting `CHANGELOG.md` `[Unreleased]`). Production App Store / Google Play promotion via `.github/workflows/promote.yml` (`environment: production`) remains strictly a separate human decision.

### 2.2 Disjoint Ownership Partitioning Rule
When running multiple tasks in parallel (`max_parallel > 1` via `workspace="branch"` or `workspace="share"`):
- Workers may only touch **mutually disjoint source files** in `src/robinhood_options_mobile/lib/` and `src/robinhood_options_mobile/functions/src/`. For example, Task A modifying `portfolio_analytics_controller.dart` cannot run concurrently with Task B modifying the same controller.
- Shared top-level files (`ROADMAP.md`, `CHANGELOG.md`, `PRODUCT.md`, `pubspec.yaml`) are **never edited by concurrent workers**. Instead, the coordinator reconciles shared files once in the final aggregation phase to eliminate git merge conflicts.

---

### 2.3 Release Cadence & TestFlight Cohort Grouping
Automated TestFlight & Google Play `internal` CD runs on `main` in `.github/workflows/cd.yml` via `release_planner.py`:
- **Queue-Drained CD:** Cuts a TestFlight build automatically when $\ge 1$ mobile-runtime PR has landed and zero coupled active open mobile PRs are in flight.
- **Related Cohort Hold:** Holds (up to `5` merged mobile PRs / `24h` freshness) when an active non-draft, non-`blocked` open mobile PR shares the same milestone, conventional scope, or topic, or is labeled `release-next`.
- **Hotfix Fast-Track & Non-Mobile Skip:** `hotfix`/`security` PRs bypass holds and cut immediately; docs/CI/Functions-only commits skip binary builds while `deploy_firebase` still runs.
- **Production Promotion:** App Store / Google Play Production rollout via `.github/workflows/promote.yml` is strictly a separate human decision (`workflow_dispatch` under `environment: production`). Rationale: [ADR-003](adr/0003-in-workflow-release-cadence.md).

### Run State and Workspace Safety

- Autonomous runs resume unfinished state by default. Pass `--fresh` to start a new run and reset saved task/iteration state, or `--resume` to request resumption explicitly (for example, `./scripts/factory.sh run "<focus>" 3 --resume`).
- State JSON is validated when loaded and written using an atomic replace. A malformed or unreadable state is an error; inspect or back it up before resetting it.
- The pipeline validates task count, target paths, and duplicate target ownership before starting a batch. In a shared workspace, a Maker-reported failure or failed critic review rolls back only that task's snapshotted target files and companion tests; parallel branch workspaces are discarded independently.
- Standalone CLI runs use stub agents unless an agent runtime is injected as documented in §1. Dispatch defaults to dry-run but can be configured for non-dry runs; it can also publish/update a PR summary comment and send an optional team webhook, so dry-run does not suppress those external notifications.

---

## 3. Software Factory Readiness Rubric Matrix

Candidate items discovered during ideation or pulled from GitHub issues must be evaluated against this 4-dimension scoring rubric before autonomous implementation:

| Rubric Dimension | 0 Points (Disqualified) | 1 Point (Marginal) | 2 Points (Factory-Ready) |
|---|---|---|---|
| **Scope & Boundaries** | Crosses multiple platform layers or repositories | Touches $>5$ major state stores or screens | Isolated to $1-3$ related files with clear interfaces |
| **Hermetic Testability** | Requires live brokerage OAuth credentials or real money | Requires complex external server emulation | Fully testable with `fake_cloud_firestore`, `package:test`, and mocks |
| **Safety Invariants** | Violates or bypasses core risk controls | Requires elevated human admin override | Strictly complies with all 7 safety invariants |
| **Code Ownership** | Unclear architecture or brand-new tech stack | Extends legacy unmaintained components | Clear existing `ChangeNotifier` store, widget, or service owner |

> [!IMPORTANT]
> **Promotion Threshold**: An item must achieve a total score $\ge 6/8$ points with **0 points in zero categories** to be automatically added to `ROADMAP.md` and scheduled for execution in autonomous mode.

---

## 4. Per-Task 5-Stage State Machine (Phase 3)

### Stage 1: Specification, Ideation & Triage
- **Source of Truth**: `ROADMAP.md` and open GitHub issues (`gh issue list --state open --limit 1000 --json number,title,body,labels,milestone,updatedAt`).
- **Ideation Discovery**: Identifies unaddressed gaps, validates proposals against the Software Factory Readiness Rubric, and creates structured tracking issues.
- **Triage**: Actionable unchecked items (`- [ ]`) are filtered by milestone, priority, and clear code ownership.
- **Safety Invariant Extraction**: Extracts the applicable RealizeAlpha core safety invariants from `AGENTS.md` before writing code.

### Stage 2: Maker (Code & Tests)
- Implements the minimal, complete change satisfying the criteria.
- Adheres to repository architectural patterns:
  - Mobile app: `src/robinhood_options_mobile/lib/`
  - Cloud Functions: `src/robinhood_options_mobile/functions/src/`
  - Firestore security rules: `src/robinhood_options_mobile/firebase/firestore.rules`
- Authors focused unit and widget tests covering standard flows, edge cases, and regression boundaries using impact-based companion test mapping.

### Stage 3: Self-Healing Verification Gate
The agent automatically executes targeted verification with an automated repair loop (up to 3 bounded retries):
1. **Dart Code Formatting**:
   ```bash
   cd src/robinhood_options_mobile && dart format --output=none --set-exit-if-changed .
   ```
2. **Strict Dart Static Analysis**:
   ```bash
   cd src/robinhood_options_mobile && dart analyze
   ```
3. **Targeted Flutter Tests**:
   ```bash
   cd src/robinhood_options_mobile && flutter test test/<impacted_test_file>.dart
   ```
4. **Cloud Functions Lint, Build & Tests**:
   ```bash
   cd src/robinhood_options_mobile/functions && npm run lint && npm run build && npm test
   ```
If any check fails, the agent inspects the stack trace, diagnoses root causes, applies a targeted patch, and re-tests.

### Stage 4: Independent Adversarial Critic (7 Core Safety Invariants)
Before concluding any implementation task, the changes are audited against RealizeAlpha's 7 Core Safety Invariants (either via a dedicated critic subagent or an explicit adversarial audit table):

| # | Invariant | Verification Standard |
|---|---|---|
| **1** | **Zero Plaintext Credentials** | Brokerage OAuth tokens and API secrets must be stored exclusively via `SecureTokenStorage` (`flutter_secure_storage`). Never write secrets to `SharedPreferences` or Firestore. |
| **2** | **Feature Access Hierarchy** | Precedence follows Remote Config `disabled` kill switch $\to$ explicit per-user overrides $\to$ `adminOnly` / `beta` / `public` stage in `FeatureAccessService`. |
| **3** | **Trading Safeguards & Quote Isolation** | Live-quote BUY guard ($> 3\%$ deviation block), Paper TP/SL exits isolated through simulated ledger (`account == null`), and dynamic sizing boundaries respected. |
| **4** | **Balance Masking & Privacy** | Masked portfolio balances (`AccountStore`) respected across all charts, widgets, and tooltips; multi-broker tax lots stay on-device. |
| **5** | **Cloud Functions Security & $O(1)$ Space** | All callables authenticate `request.auth` and validate inputs; technical indicator and backtest loops maintain $O(1)$ auxiliary space without slicing arrays per bar. |
| **6** | **UI Polish & Accessibility** | Financial rows consolidate spoken screen-reader text via `Semantics(label: ...)`; layouts do not overflow down to `320px` viewports. |
| **7** | **Zero Compile Errors & Strict Types** | Verification with `dart analyze` and `npm run build` shows zero warnings treated as errors or type mismatches. |

### Stage 5: Reconciler & Pull Request Lifecycle
- Synchronizes documentation across `docs/`, `PRODUCT.md`, `CHANGELOG.md`, and `ROADMAP.md`.
- Maintains `ROADMAP.md` invariants: bounded `Key Highlights` ($\le 5$ items), bounded `Completed Features ✅` focused on recent minor releases, and verified `Quick Stats`. Single-PR runs commit the `- [x]` update inside the feature PR so `main` remains unchecked until the human merges the PR and updates atomically on merge; do not count open PRs on `main` as completed.
- **Dual-Mode Execution**:
  - **Interactive Mode**: Executes inline in the main chat conversation with step checkpoints and presents all diffs, tests, and documentation updates to the developer. Does not commit, push a branch, create/merge a PR, or close GitHub issues unless requested.
  - **Autonomous / Factory Mode (`mode=autonomous`)**: Creates a conventional commit on a dedicated feature branch, pushes that branch, opens a PR against the repository's default base, includes verification evidence and `Closes #<issue-num>`, and comments on the issue with the PR link. The issue stays open until GitHub closes it on merge. The factory pauses here; the human reviews and merges the PR, which is the sole approval gate. On its next autonomous invocation, the runner verifies pending PR status via `gh pr view` (`MERGED` fast-forwards `main`, `OPEN` pauses, and `CLOSED` unmerged records a human rejection in `rejected_prs` / `failed_tasks`).

> The standalone CLI remains stubbed and does not create PRs. Agent-backed runs persist pending PR numbers and pause. The next autonomous invocation resumes by default and uses `gh pr view` to verify pending PR status; if any PR is still open or cannot be verified, the runner stops. The merge itself is the human approval signal. Automated merge-approval rules are not implemented.

---

## 5. Agent Roles & Model Topology

To balance reasoning capability, latency, and token efficiency, the Software Factory assigns specific models to distinct subagent roles:

| Agent Role | Model Recommendation | Tooling Mode | Primary Focus |
|---|---|---|---|
| **Ideation Specialist** | `inherit` / Pro | Read-only + GitHub CLI | Backlog discovery, product principle alignment, rubric scoring |
| **Triage Coordinator** | `flash` (`model_tiering="auto"`) | Read-only | Disjoint file partitioning, dependency resolution, acceptance spec |
| **Maker Agent** | `inherit` / Pro (`workspace="share"` when parallel) | Read-Write (or `firestore-rules-author` / `flutter_a11y_agent`) | Minimal complete implementation, unit/widget tests, Demo/Paper screenshots |
| **Adversarial Critic** | `inherit` / Pro (Isolated Context) | Read-only | Diff inspection, 8-field `CriticAuditVerdict`, edge-case probing |
| **Docs Reconciler** | `flash` (`model_tiering="auto"`) | Read-Write | Documentation sync, `ROADMAP.md` formatting, Quick Stats arithmetic |
| **Lifecycle Manager** | `flash` (`model_tiering="auto"`) | Read-Write | Conventional commits, feature branch push, PR creation & issue link |

### Machine-Readable Critic Audit Verdict Schema (`CriticAuditVerdict`)

To ensure deterministic gating without natural language ambiguity, the Adversarial Critic produces a structured JSON verdict:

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
  "audit_notes": "All 7 core trading safety invariants and visual validation confirmed clean."
}
```

### Quota Limits (Manual Procedure)
There is no automatic model fallback. If a `pro` agent hits quota mid-run, the iteration fails and run state in `.agents/.factory_run_state.json` is preserved. Either wait for quota to reset and re-run `./scripts/factory.sh run`, or re-launch with lighter models for the affected roles.

### Token Cost & Throughput Optimization
- **Tiering Strategy**: Keep high-volume iterative repair loops (format, analyze, fix) on fast, cost-effective models (`flash`), reserving reasoning-dense models (`pro`) for initial architecture specification and independent adversarial safety auditing.
- **Prompt Token Isolation**: Maker subagents execute inside isolated branch workspaces (`workspace="branch"`) with clean context windows, preventing bloated turn histories from degrading analysis speed.

---

## 6. Feature Flag & Progressive Rollout Lifecycle (`FeatureAccessService`)

Every new user-facing capability implemented by the Software Factory must integrate into RealizeAlpha's **4-tier progressive rollout architecture** ([`docs/feature-access-and-beta-gating.md`](feature-access-and-beta-gating.md)):

```mermaid
flowchart LR
    A["Tier 1: Remote Config Kill Switch"] --> B["Tier 2: Per-User Feature Flags"]
    B --> C["Tier 3: Admin-Only / Beta Labs Opt-In"]
    C --> D["Tier 4: General Availability (Public)"]
```

### 1. Progressive Rollout Stages
1. **Stage 1 (Admin Only)**:
   - Add the capability to `FeatureBundle` in `src/robinhood_options_mobile/lib/enums.dart`, including its `remoteConfigKey`, and add a `FeatureAccessService.defaultModes` fallback of `FeatureRolloutMode.adminOnly` in `src/robinhood_options_mobile/lib/services/feature_access_service.dart`.
   - Only admin accounts with explicit opt-in can access the feature, protecting standard users during initial deployment.
2. **Stage 2 (Beta Labs Self-Serve Opt-In)**:
   - Once verified, set the bundle's Remote Config rollout value to `beta_opt_in` (`FeatureRolloutMode.betaOptIn`).
   - Surfaced inside `BetaLabsWidget` under User Settings, allowing early-adopter traders to voluntarily opt in, test, and provide feedback.
3. **Stage 3 (General Availability)**:
   - Following stable telemetry and zero safety incidents across a release cycle, set the bundle's Remote Config rollout value to `public` (`FeatureRolloutMode.public`).
   - Turned on by default for all users, with instant remote kill-switch protection via Firebase Remote Config.

### 2. Maker Agent Implementation Checklist
When authoring a new feature, the Maker agent must:
- Declare the feature bundle and Remote Config key in `src/robinhood_options_mobile/lib/enums.dart`, and add its initial rollout fallback to `FeatureAccessService.defaultModes` in `src/robinhood_options_mobile/lib/services/feature_access_service.dart`. A missing fallback defaults to `FeatureRolloutMode.disabled`.
- Wrap UI entry points with `FeatureAccessService.instance.isFeatureEnabled(FeatureBundle.<feature>, userRole: userRole, user: user)` so explicit `User.featureFlags` grants and opt-outs are honored.
- Author a dedicated unit test in `test/feature_access_service_test.dart` asserting that unauthenticated or non-beta users cannot access the gated screens.
- Confirm Invariant 2 compliance in the `CriticAuditVerdict` output.

---

## 7. Operational Runbook & Troubleshooting

### Handling Self-Healing Gate Exhaustion (3 Failed Retries)
When a task fails verification 3 times consecutively:
1. The Maker agent halts and logs the diagnostic failure stack trace.
2. The orchestrator records the task ID in `.agents/.factory_run_state.json` under `failed_tasks`.
3. If parallel workers are active, other disjoint tasks continue unaffected.
4. The task is preserved in `ROADMAP.md` as unchecked (`- [ ]`) and the GitHub issue remains open with failure details.

### Cleaning Up Temporary Parallel Workspaces
Parallel agents run in shared worktrees (`workspace="share"`) on per-task `feature/...` branches. Failed parallel tasks delete their temporary branch; to manually inspect or clean up stale worktrees:
```bash
git worktree list
git worktree prune
```

### Troubleshooting Matrix

When autonomous cycles encounter environment anomalies or gate rejections, consult this diagnostic reference matrix:

| Failure Mode / Symptom | Diagnostic Cause | Immediate Resolution Command | Prevention / Best Practice |
|---|---|---|---|
| **Circuit Breaker Tripped**<br>`CircuitBreaker: True`<br>`consecutive_failures >= 2` | Critic rejected changes across 2 consecutive iterations due to safety invariant violations or gate timeouts. | `./scripts/factory.sh reset`<br>`/software-factory mode="autonomous"` | Inspect `.factory_run_state.json` for specific failed tasks; address underlying invariant breach before resuming. |
| **Git Index Lock Collision**<br>`Unable to create '.git/index.lock'` | A parallel git operation or previous process terminated uncleanly while holding the index lock. | Confirm no git process is running, then `./scripts/factory.sh reset --force-unlock` | Avoid concurrent manual git commands while an autonomous loop is actively executing. |
| **Companion Test Not Found**<br>`Warning: No companion test found` | Source file in a nested directory (`lib/services/`, `lib/widgets/`) lacks a mirrored or flat test file. | Dual-path resolution automatically checks `test/<name>_test.dart` and `test/<dir>/<name>_test.dart`. Maker agent creates `test/<name>_test.dart`. | Follow standard naming conventions: `lib/<path>/<name>.dart` $\to$ `test/<name>_test.dart`. |
| **Disjoint Partitioning Collision**<br>`Tasks touch non-disjoint files` | Multiple unreleased tasks modify overlapping state stores (e.g. `PortfolioStore`) or shared widgets. | The Triage agent is instructed to defer colliding tasks to later iterations; verify in the triage output. | Keep feature scope focused on 1–3 files to maximize parallel partition capacity. |
| **Staged Context PII Leak**<br>`validate_context.py failed` | Signals contain unscrubbed emails, Bearer tokens, API keys, or customer account identifiers. | `python3 .agents/context/scripts/validate_context.py --check-staged`<br>Sanitize violating tokens in `.agents/context/*.json`. | Always scrub identifiers and verify `pii_scrubbed: true` before staging runtime telemetry. |
| **Release Threshold Not Reached**<br>`No package created` | Current run has fewer approved tasks than `release_threshold`, or cadence is `manual`. | Lower the threshold for a future run or use the manual release process. | `milestone` currently uses the same verified-task threshold; active GitHub milestone completion is not evaluated. |

---

## 8. Signals Ingestion & Team Feedback Loops

To prevent operating in an insular vacuum, the Software Factory connects directly to real-world operational context through a **Staged Context Adapter Pattern** ([`.agents/context/`](../.agents/context/README.md)):

```mermaid
flowchart TD
    subgraph ExternalSources["Signal Streams"]
        A["Developer Messaging (Slack, Teams, WhatsApp)"]
        B["Production Telemetry (Crashlytics, Cloud Logging)"]
        C["User Feedback (App Store, Beta Labs Surveys)"]
        D["Market Infrastructure (Economic Calendar, OCC Memos)"]
    end

    subgraph StagingAdapter["Staged Context Adapter (.agents/context/)"]
        E["PII & Sensitive Token Scrubbing"]
        F["Structured Staging (.agents/context/*.json)"]
    end

    subgraph FactoryPipeline["Autonomous Factory Ingestion"]
        G["Phase 1: Context-Enriched Ideation (prompt context)"]
    end

    subgraph OutboundBroadcast["Outbound Team Notification (CI webhooks)"]
        J["Slack / Teams / Discord Cycle Summary Cards"]
    end

    ExternalSources --> StagingAdapter
    StagingAdapter --> FactoryPipeline
    FactoryPipeline --> OutboundBroadcast
```

### 1. Ingested External Streams
1. **Developer & Team Messaging Digests (`developer_brief.json`)**:
   - Integrates conversation digests from Slack, Microsoft Teams, WhatsApp, and Discord.
   - Converts high-priority architectural discussions and temporary workarounds into structured candidate proposals.
   - **WhatsApp Export Collector (Option B, local compaction):** Use `.agents/context/scripts/collect_whatsapp_digest.py` to parse an exported `.txt` or `.zip` chat, anonymize senders (`Dev A`, `Dev B`, …), scrub PII/tokens/UIDs/balances (`>= $1,000`, with or without commas) before summarization, generate a compaction-style agent prompt (`--mode prompt`, allowing only brief sanitized quotes when critical) or invoke a CLI summarizer (`--mode command --summarizer-cmd "..."`), and fail-closed validate into `.agents/context/developer_brief.json` via `validate_context.py` (never staging raw verbatim transcripts).
   - **Local Linked-Device Bridge (automated option):** Use `.agents/context/scripts/whatsapp_bridge/` via `./scripts/factory.sh context whatsapp <install|pair|list-groups|listen|status|flush|test|service-install|service-uninstall|uninstall>` to stream only allowlisted `@g.us` group messages (with optional `jid=channel` labels) from a companion-device session stored outside git (`~/.config/realizealpha/whatsapp-bridge/auth`), deduplicate hashed message IDs, preserve quoted-reply context, anonymize senders in memory, and flush periodically (with retry/backoff, `SIGUSR1` on-demand flush, and `--dry-run`) through `collect_whatsapp_digest.py`.
2. **Production Crash Telemetry (`telemetry_crashes.json`)**:
   - Ingests high-velocity crash and exception clusters from Firebase Crashlytics and GCP Cloud Logging.
   - Passed to the Ideation agent, which is instructed to propose high-severity crash clusters as hotfix candidates (with stack trace and file) ahead of feature work.
3. **End-User Feedback & Beta Labs Voice (`user_feedback.json`)**:
   - Ingests App Store reviews, Google Play user comments, and Beta Labs surveys.
   - Pre-clustered friction points are passed to the Ideation agent to inform UI polish and accessibility proposals.
4. **Market Calendar & Economic Infrastructure (`market_calendar.json`)**:
   - Staged macro dates (FOMC rate decisions, CPI releases, quadruple witching, exchange holidays) and OCC corporate action memos.
   - Loaded as context for the Ideation agent only. **Not enforced:** it does not block release packaging; check the calendar manually before promoting trading-engine changes.

### 2. Privacy & PII Scrubbing Rules
- Signal collectors must scrub customer identifiers, private account balances, passwords, and brokerage OAuth credentials before writing to `.agents/context/`.
- Live context files (`.agents/context/*.json`) are ignored by `.gitignore`, ensuring transient runtime telemetry is never committed to repository history.

### 3. Outbound Team Webhooks
Upon completion in `software-factory-dispatch.yml`, if any repository secret `SLACK_WEBHOOK_URL`, `TEAMS_WEBHOOK_URL`, or `DISCORD_WEBHOOK_URL` is configured, the workflow formats an adapter-specific payload (`build_webhook_payload`) and dispatches a sanitized cycle summary card to the team's messaging channel.

---

## 9. Tooling & Skills Directory

RealizeAlpha organizes its software factory capabilities into modular skills located in `.github/skills/`:

### 1. `software-factory`
- **Location**: [`.github/skills/software-factory/SKILL.md`](../.github/skills/software-factory/SKILL.md)
- **Workflow Script**: [`.github/skills/software-factory/scripts/factory_pipeline.py`](../.github/skills/software-factory/scripts/factory_pipeline.py)
- **Role**: Top-level autonomous closed-loop factory orchestrator. Runs the closed loop: Ideate $\to$ Triage $\to$ Parallel Maker/Critic Implementation $\to$ Docs Sync $\to$ Feature PR Lifecycle across multiple iterations.

### 2. `software-implementation`
- **Location**: [`.github/skills/software-implementation/SKILL.md`](../.github/skills/software-implementation/SKILL.md)
- **Role**: Single-item focused implementation engine. Executes the 5-stage Maker-Verifier-Critic loop, self-healing quality gates, invariant audits, and Dual-Mode git lifecycle.

### 3. `bug-finder`
- **Location**: [`.github/skills/bug-finder/SKILL.md`](../.github/skills/bug-finder/SKILL.md) (helpers: [`annotate_screenshot.swift`](../.github/skills/bug-finder/scripts/annotate_screenshot.swift), [`lint_widget_tree.py`](../.github/skills/bug-finder/scripts/lint_widget_tree.py))
- **Role**: **Simulator E2E Explorer & Auto-Fix** skill. Connects to the running simulator/device via `flutter_dart-mcp-server` in **Demo Mode**, **Paper Trading**, or strictly read-only **Live** mode (`account=demo|paper|both|live_readonly|all`), crawls core flows (`Portfolio`, `Options`, `Instrument`, `History`, `Search`, `Signals`, `Investors`, `Defense Playbook`, with optional `theme=both` and `viewport=compact`), runs automated widget-tree checks (`lint_widget_tree.py`), deduplicates against open issues (including `bug-finder:backlog`) and open PR file lists, applies minimal root-cause fixes + regression tests, verifies live via `hot_reload`, and generates highlighted **Before / After** and `--side-by-side` / `--crop` comparison screenshots via the bundled macOS Swift annotator. Skips `CHANGELOG.md` edits in bug-finder PRs to avoid merge conflicts, and defaults to `mode=interactive` and `auto_pr=false` (stops for approval before committing/pushing/opening PRs unless `auto_pr=true` is explicitly passed for scheduled `/automation` runs with `budget_profile=eco` and `max_fixes=1`).

### 4. `software-ideation`
- **Location**: [`.github/skills/software-ideation/SKILL.md`](../.github/skills/software-ideation/SKILL.md)
- **Role**: Discovers, shapes, and ranks candidate roadmap proposals by cross-referencing `ROADMAP.md` and GitHub issues. Evaluates proposals against the **Software Factory Readiness Rubric** (bounded scope, testable without external live credentials, adheres to 7 safety invariants).

### 5. `update-docs`
- **Location**: [`.github/skills/update-docs/SKILL.md`](../.github/skills/update-docs/SKILL.md)
- **Role**: Automated documentation synchronization and roadmap invariant checking. Verifies `Quick Stats`, caps `Key Highlights` at $3-5$ items, and ensures `pubspec.yaml` semantic version consistency.

### 6. `software-release`
- **Location**: [`.github/skills/software-release/SKILL.md`](../.github/skills/software-release/SKILL.md)
- **Role**: Prepares semantic releases (`pubspec.yaml`, `CHANGELOG.md`, `ROADMAP.md`) from merged feature work, verifies all claimed `[x]` items have tests, then pushes a release branch and opens a PR against `main`. A human must review and merge the PR to trigger CI/CD; there is no separate pre-publication approval, and the workflow never pushes release commits/tags directly to `main` or merges the PR.

---

## 10. CI/CD Integration & Automated Gates

The Software Factory integrates directly into GitHub Actions workflows:

1. **`software-factory-verify.yml`**:
   - Fast PR and branch verification workflow with concurrency cancellation and path-filtered execution (`dorny/paths-filter@v3`).
   - Runs static safety invariant checks (e.g. scanning for plaintext tokens written to `SharedPreferences`), validates workflow YAML files, verifies Python script syntax, and checks `ROADMAP.md` structural invariants.
   - Executes strict `dart format`, `flutter analyze --no-fatal-infos`, impacted tests, and Cloud Functions `npm run lint && npm run build && npm test`.

2. **`software-factory-dispatch.yml`**:
   - Parameterized `workflow_dispatch` trigger supporting `mode`, `stages`, `dry_run`, `fresh`, `max_iterations`, `failure_limit`, `focus`, `release_cadence`, and `release_threshold` (passed exclusively through environment variables to avoid script injection).
   - Writes a Markdown step summary, uploads run artifacts, updates a sticky summary comment (`<!-- software-factory-summary -->`) on an active open PR for the branch, and optionally notifies Slack/Teams/Discord webhooks. Note that on GitHub-hosted runners without an Antigravity agent runtime, agents run in stubbed control-flow mode.

3. **`cd.yml`**:
   - Enforces strict static analysis (with `continue-on-error: true` removed from `flutter analyze`) and Cloud Functions TypeScript compilation on all pushes to `main` and release builds.
   - Automatically extracts categorized release notes from `CHANGELOG.md` for Google Play (`distribution/whatsnew/whatsnew-en-US`) and TestFlight (`WhatToTest.en-US.txt`).

---

## 11. Step-by-Step Execution Walkthrough Case Study

The following concrete case study illustrates how a candidate feature (*"Option Volatility Skew Real-Time Alert"*) progresses through Phases 1–5 (no release cut in this example):

### Phase 1: Ideation & Rubric Scoring
- **Discovery**: The Ideation agent scans `PRODUCT.md` and discovers that while higher-order Greeks (Charm, Vanna) exist, traders lack automated push notifications when 30-day IV skew diverges past historical percentiles.
- **Rubric Evaluation**:
  - *Scope & Boundaries*: Touches `PortfolioAlertService` and `OptionPositionStore` (2 files) $\to$ **2 pts**.
  - *Testability*: Deterministic math tested with fake quotes in `test/portfolio_alert_service_test.dart` $\to$ **2 pts**.
  - *Safety Invariants*: No token storage, respects balance masking, $O(1)$ scalar calculation $\to$ **2 pts**.
  - *Code Ownership*: Clear ownership under `lib/services/portfolio_alert_service.dart` $\to$ **1 pt**.
  - **Total Score**: **7/8 (Qualified $\ge 6$)**.
- **Backlog Recording**: The agent appends the item to `ROADMAP.md` under `v0.62.x` and creates GitHub issue `#354`.

### Phase 2: Triage & Disjoint Partitioning
- **Coordinator Assignment**: Triage selects `#354` and maps disjoint files:
  - Source: `src/robinhood_options_mobile/lib/services/portfolio_alert_service.dart`
  - Inferred Companion Test: `src/robinhood_options_mobile/test/portfolio_alert_service_test.dart`
- **Isolation**: Work is partitioned to an isolated branch workspace (`workspace="branch"`).

### Phase 3: Maker – Verifier – Critic Execution
- **Maker Agent**: Implements skew threshold calculations in `portfolio_alert_service.dart` and authors 3 unit tests in `portfolio_alert_service_test.dart`.
- **Self-Healing Verification Gate**:
  - *Attempt 1*: `dart format --set-exit-if-changed` fails due to trailing comma placement on line 84.
  - *Repair Turn*: The Maker agent parses the diagnostic output, formats the block, and re-executes.
  - *Attempt 2*: `dart format`, `dart analyze`, and `flutter test test/portfolio_alert_service_test.dart` all return exit code 0 (**Green Gate**).
- **Adversarial Critic Subagent**: An independent fresh-context agent reviews `git diff`, confirms zero credential leakage, validates alert throttling, and outputs `approved: true` with all 7 invariant checks marked `true`.

### Phase 4: Reconciliation
- On the feature branch, the Reconciler agent updates `ROADMAP.md` marking the checklist item complete (`- [x] ... (#354)`), increments `Quick Stats` completed count, appends an entry to `CHANGELOG.md` under `### Added`, and updates `docs/custom-alerts.md` (`main` stays unchecked until the PR is merged).

### Phase 5: Pull Request Lifecycle
- In autonomous mode, the Lifecycle agent commits the changes (`feat(alerts): add option volatility skew real-time notifications (#354)`) on a feature branch, pushes that branch, and opens a PR containing the verification summary and test logs with `Closes #354`. It comments on issue `#354` with the PR URL and leaves the issue open until the PR is merged; GitHub then closes it automatically. The factory pauses here. The human reviews and merges the PR as the sole approval gate. On the next autonomous invocation, the runner verifies the merge before starting another iteration.
- Cycle metrics are saved to `.agents/.factory_metrics.json`, and the loop iterates to the next backlog item.

---

## 12. Architecture Decision Records

Design decisions are recorded as ADRs in [`docs/adr/`](adr/README.md):

| ADR | Decision |
|---|---|
| [ADR-001](adr/0001-stage-boundary-gates.md) | Retire per-tool hooks in favor of stage-boundary quality gates and canonical `software-*` skills. |
| [ADR-002](adr/0002-staged-external-context.md) | Feed external signals through a scrubbed, gitignored filesystem buffer (`.agents/context/`) instead of live API access. |
| [ADR-003](adr/0003-in-workflow-release-cadence.md) | Decide release cuts inside the loop (cadence + horizon isolation) instead of waiting for an empty backlog. |
