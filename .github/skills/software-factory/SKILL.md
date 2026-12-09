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
  - In `autonomous` mode, high-confidence ideation items are discovered, scored against the Factory Readiness Rubric, and recorded in `ROADMAP.md`; implementation tasks run through Maker-Verifier-Critic loops; verified changes are committed to a feature branch and submitted as pull requests. The run pauses after PR creation. A human reviews and merges the PR; that merge is the sole approval gate. On the next autonomous invocation, the runner verifies that every pending PR is merged before continuing. Issues remain open until merge; use a closing keyword in the PR body.
  - In `interactive` mode, commits, branch pushes, PR creation, and issue closures are held unless explicitly requested. Actual user prompts depend on the host agent runtime; the standalone CLI does not provide an approval UI.
- `stages`: `full`, `ideate`, `implement-batch`, or `single`. `single` limits triage to one task; `implement-batch` uses `max_parallel`. The pipeline defaults to `full`.
- `max_parallel`: `1..4` concurrent worker items (default: `1`); values outside that range are rejected.
  - **Disjoint Ownership Partitioning Rule**: The coordinator validates the task count and target-file overlap before execution. Shared repository files (`ROADMAP.md`, `CHANGELOG.md`, `PRODUCT.md`) should be reconciled once by the coordinator.
- `max_iterations`: Maximum continuous loop iterations in autonomous mode (default: `3` in `autonomous`, `1` in `interactive`).
- `failure_limit`: Number of consecutive failed iterations before the Repetitive Failure Circuit Breaker trips and halts the loop (default: `2`).
- `focus`: Optional product or architectural area (e.g., `"agentic trading"`, `"portfolio greeks"`, `"v0.62.x"`).
- `auto_ideate`: `true` (default) or `false`. When enabled, the factory automatically discovers and ranks candidate features from open issues and backlog gaps prior to implementation.
- `dry_run`: `true` or `false` (default: `false`). Simulates a cycle without writing files, run state, metrics, issues, or commits. Under `run_workflow` the dry-run logs candidate tasks, target files, companion tests, and applicable invariants; standalone CLI runs use stub agents and cannot implement work.
- `resume`: `true` or `false`. In `autonomous` mode, unfinished healthy run state (`0 < iteration < max_iterations` and circuit breaker clear) resumes by default (`--fresh` / `--no-resume` starts clean); `interactive` defaults to starting fresh (`--resume` opts in).
- `release_cadence`: `milestone` (default), `batch_size`, or `manual`. Release preparation is a separate `software-release` invocation after feature work is merged. Once verified, it publishes a release PR without a separate pre-publication approval; a human must merge it. The factory runner does not create or merge release PRs.
- `release_threshold`: Release-planning input (default: `2`); it does not automatically start release preparation in the factory runner.

---

## Architecture: Staged Maker–Verifier–Critic Loop

Every implementation task is intended to move through this 5-stage process:

```
[Stage 1: Spec & Invariants] -> [Stage 2: Maker (Code + Tests)] -> [Stage 3: Self-Healing Gate]
                                                                          |
                                                                Pass / Fix (<=3)
                                                                          v
[Stage 5: Reconciler & Git]  <-  [Stage 4: Adversarial Critic Subagent (Audits 7 Invariants)]
```

### Stage 1: Spec, Triage & Invariant Extraction
- Parse `ROADMAP.md` and open GitHub issues (`gh issue list --state open --limit 1000 --json number,title,body,labels,milestone,updatedAt`).
- Identify unchecked actionable tasks (`- [ ]`). Filter out speculative work and
  any GitHub issue labeled `blocked`; leave blocked issues open for human
  resolution and skip them until the blocker is cleared and the label removed.
- Extract concrete acceptance criteria, files to touch, and the applicable **RealizeAlpha Safety Invariants** from `AGENTS.md`.

### Stage 2: Maker Implementation
- Implement the minimal, complete change satisfying the criteria.
- Adhere strictly to the project layout:
  - Mobile app: `src/robinhood_options_mobile/lib/`
  - Cloud Functions: `src/robinhood_options_mobile/functions/src/`
  - Firestore rules: `src/robinhood_options_mobile/firebase/firestore.rules`
- Add or update focused unit and widget tests covering positive behavior, edge cases, and regression boundaries.
- For UI or other user-visible changes, run the actual app on an available simulator, emulator, or device and exercise the changed flow; widget tests alone do not count as a running-app check. Use a guest/demo/paper or read-only path—never place live brokerage orders or expose credentials while testing.
- Capture and surface screenshots for the changed states as run artifacts (do not commit generated screenshots); a short video is optional when it demonstrates an interaction better. Record the runtime/device and the evidence locations. UI tasks without a successful app run and screenshot evidence are not approved.
- Review the running experience for practical UX improvements, including accessibility, clear loading/empty/error states, balance masking, and narrow layouts. Make small, directly relevant improvements when warranted; report what was reviewed and when no change was appropriate. Do not expand feature scope just to redesign unrelated screens.
- For backend-only or non-visual tasks, explicitly report visual validation as not applicable and why.
- If an item cannot proceed because it needs human approval, permissions, or an external prerequisite, apply the GitHub `blocked` label to its issue if it is not already present, leave the issue open, and report the blocker for human resolution. Do not retry or work around that blocker; subsequent triage must skip the issue until a human resolves it and removes the label. If the label cannot be applied, stop and report that escalation itself is blocked.

### Stage 3: Self-Healing Verification Gate
Execute the narrowest relevant checks with an automated repair loop (up to 3 bounded retries). These retries are only for implementation or verification failures; a human approval, permissions, or external-prerequisite blocker must be labeled and stopped, not retried:
1. **Flutter / Dart Quality Gate:**
   ```bash
   cd src/robinhood_options_mobile && dart format --output=none --set-exit-if-changed .
   cd src/robinhood_options_mobile && dart analyze
   cd src/robinhood_options_mobile && flutter test test/<specific_test_file>.dart
   ```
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

The coordinator accepts an item only when the Maker reports success, the critic
approves, all eight audit fields are explicitly `true`, and the blocker list is
empty. In sequential mode (`workspace="inherit"`), failed or rejected tasks
roll back **only** their pre-snapshotted `target_files` and companion test files
(never running `git clean -fd` or touching unrelated user files); parallel workers
discard their isolated `workspace="branch"` clone.

### Stage 5: Reconciler, Documentation & Git Lifecycle
- Update dedicated feature documentation in `docs/` and `PRODUCT.md` for new architectural capabilities or services.
- Reconcile documentation in the PR, but keep the roadmap item unchecked until its PR is merged. After merge, record completed features (`[x]`) in `ROADMAP.md` with issue links, keeping `## Completed Features ✅` bounded to recent minor releases and `### Key Highlights` capped at 3–5 items; reconcile `Quick Stats`.
- Update `CHANGELOG.md` with categorized bullet points (`Added`, `Changed`, `Fixed`, `Performance`).
- In `autonomous` mode:
  - Commit the verified changes on a dedicated feature branch using the repository's conventional commit style and issue reference.
  - Push that branch and create a pull request against the repository's default base branch. Include a summary, acceptance criteria, verification evidence (and visual evidence for UI work), and `Closes #<issue-num>` in the PR body when linked to an issue.
  - Add a verification note and PR link to the issue, but do not close it or merge the PR. GitHub closes the issue when the PR with its closing keyword is merged.
  - Save the PR numbers as pending run state, report the PR URLs, and stop the loop. Leave the roadmap item unchecked until merge. If branch publication or PR creation is blocked, apply the `blocked` label and leave the issue open.
  - After a human merges all pending PRs, the next autonomous invocation resumes by default. The runner checks each PR's `mergedAt` status via `gh pr view`; it refuses to continue if any PR is still open or the status cannot be verified. No separate post-merge approval flag is required.

### Stage 6: Release Cadence & Feature Grouping Decision
Release work is not performed as part of the feature loop:
- **Eligibility**: Consider release preparation only after the relevant feature PRs have merged.
- **Release Packaging**: Invoke the separate `software-release` workflow to prepare and publish a release branch and PR after verification. A human must review and merge the PR to trigger CI/CD; no separate pre-publication approval or automated merge is used. The factory does not push release commits/tags directly to `main` or merge PRs. Automated merge-approval rules may be considered in the future but are not implemented today.
- **Continue the Factory**: After a release PR is merged, start or resume the factory as appropriate. Feature PR merges are verified by the runner; release PR merge confirmation remains part of the separate release workflow.

---

## Workflow Script Execution (`run_workflow`)

For multi-item parallel execution or staged pipeline chaining, run the Python workflow script located at:
```
.github/skills/software-factory/scripts/factory_pipeline.py
```

Pass arguments via `Args`:
```python
# Example run_workflow invocation
call_tool("run_workflow",
  ScriptPath=".github/skills/software-factory/scripts/factory_pipeline.py",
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
