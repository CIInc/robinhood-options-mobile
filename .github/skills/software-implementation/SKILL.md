---
name: software-implementation
description: "Choose and implement the next suitable RealizeAlpha roadmap item by weighing ROADMAP.md against open GitHub issues, then verify the implementation and reconcile local roadmap status."
---

# Roadmap Implementation

Select one valuable, implementable item from the RealizeAlpha roadmap and
open GitHub issues, implement it end to end through a staged Maker-Verifier-Critic loop,
and report the evidence for the selection and verification. Use this workflow when asked
to work on the next roadmap item, pick the next feature, or continue planned product work.

## Argument Hint

Optional parameters:
- Constraints or a roadmap area to prioritize (e.g., "focus on portfolio analytics", "options flow", or "pick the smallest safe item").
- `mode`: `interactive` (default) or `autonomous` (creates a verified feature-branch pull request after green verification; issues close only when the PR is merged).
- `count`: number of items to implement in sequence or parallel (defaults to 1; for multi-item concurrent fan-out, also consider the `software-factory` skill).

## Workflow

1. **Understand the current worktree and project rules.** Read `AGENTS.md`,
   `PRODUCT.md`, and any domain-specific documentation in `docs/`. Run
   `git status --short` and inspect the current branch. Preserve all existing
   changes; do not overwrite, stage, or revert unrelated work. Note the project layout:
   - Flutter mobile app in `src/robinhood_options_mobile/`
   - Cloud Functions backend in `src/robinhood_options_mobile/functions/`
   - Firestore security rules and configuration in `src/robinhood_options_mobile/firebase/`

2. **Gather GitHub issue candidates.** Determine the repository context
   (`https://github.com/CIInc/robinhood-options-mobile`). When GitHub CLI
   access is available, list open issues with their titles, bodies, labels,
   URLs, milestones, and update times:
   ```bash
   gh issue list --state open --limit 1000 --json number,title,body,url,labels,milestone,updatedAt
   ```
   Otherwise use available GitHub tools. Read candidate issue details and comments
   (e.g., `gh issue view <num>`) to clarify scope, constraints, and dependencies.
   If issues cannot be accessed, state that limitation clearly and proceed using
   `ROADMAP.md`.

3. **Build and rank a small candidate set.** Include unchecked (`[ ]`),
   actionable roadmap tasks and relevant open issues. Treat a roadmap task and
   issue as one candidate when they describe the same work. Exclude completed
   items, closed issues, duplicates, blocked work, and speculative future
   proposals. Prioritize candidates in this order:
   - Explicit user constraints supplied with this prompt (e.g., focus area or specific capability)
   - Items tied to an active, high-priority open GitHub issue
   - The earliest unreleased version or active milestone
   - A concrete item with a clear existing code owner and manageable scope
   - Dependencies and safety: prefer work that can be implemented and tested without credentials, production data, or unrelated migrations
   - User value, then smallest independently testable and shippable slice

4. **Choose one item and state the rationale.** Before coding, briefly identify
   the selected roadmap entry and/or issue, its acceptance criteria, relevant
   dependencies, and why it is the best ready candidate. State a short hypothesis
   about the missing behavior and one focused check that could disprove it. If no
   candidate is actionable, explain the blocker rather than inventing work. Ask the user
   only when a material product, financial safety, risk limit, or broker integration
   decision is required; otherwise make conservative choices consistent with
   `PRODUCT.md` and `AGENTS.md`.

5. **Stage 1 (Maker): Implement only that item.** Inspect the owning code path and
   neighboring tests, then make the smallest complete change that satisfies the criteria:
   - **Descriptive & Non-Advisory Trading**: Trading suggestions must remain
     descriptive and analytical; manual order tickets require user confirmation,
     and auto-trading must respect all safety gates.
   - **Zero Plaintext Credentials**: Store brokerage tokens exclusively via
     `SecureTokenStorage` (`flutter_secure_storage`). Never write secrets to
     `SharedPreferences` or Firestore.
   - **Auto-Trade & Order Safeguards**: Enforce live-quote BUY guards, dynamic
     sizing limits, circuit breaker lockouts, and aggregate multi-account view locks.
   - **Privacy & Masking**: Respect balance masking across portfolio widgets and
     keep multi-broker tax lots on-device.
   - **Cloud Functions Security & Efficiency**: Authenticate all callables, validate
     client inputs, and maintain $O(1)$ auxiliary space in technical indicator
     and backtest loops.
   - **Accessibility & Responsive UI**: Provide `Semantics` labels on financial rows
     and prevent layout overflows down to `320px` viewports.

   Add or update focused unit and widget tests for the new behavior. Fix
   regressions caused by this change; do not rewrite unrelated failures.

6. **Stage 2 (Self-Healing Quality Gate): Verify the change.** Run the narrowest
   relevant checks first, using an automated repair loop (up to 3 bounded retries):
   - **Flutter Mobile (`src/robinhood_options_mobile`):**
     ```bash
     cd src/robinhood_options_mobile && dart format --output=none --set-exit-if-changed lib test
     cd src/robinhood_options_mobile && dart analyze
     cd src/robinhood_options_mobile && flutter test test/<specific_test_file>.dart
     ```
     - **Impacted Existing Tests (Mandatory):** Search `test/` for every modified widget, service, or model (e.g., `rg -l "<ModifiedFileOrClass>" test/`) and run **all** matching existing test files alongside new tests before committing, so shared-widget regressions are caught locally before CD.
   - **Cloud Functions Backend (`src/robinhood_options_mobile/functions`):**
     ```bash
     cd src/robinhood_options_mobile/functions && npm run lint
     cd src/robinhood_options_mobile/functions && npm run build
     cd src/robinhood_options_mobile/functions && npm test
     ```
     *(Functions enforce Google ESLint rules with `max-len <= 80`; run `npm run lint -- --fix` to auto-resolve mechanical line-length and lint issues.)*
   - If connected to a running Flutter session, perform hot reload or hot restart
     to verify UI rendering.
   - If verification fails, inspect the stack trace, correct the error, and re-test.

7. **Stage 3 (Independent Adversarial Critic): Safety Invariants Audit.**
   Before proceeding to documentation and git lifecycle, audit the `git diff` against
   the 7 core invariants in `AGENTS.md` (or delegate to a dedicated critic subagent):
   - [ ] No plaintext tokens or secrets stored in unencrypted storage
   - [ ] Feature access hierarchy preserved (RemoteConfig $\to$ per-user $\to$ role)
   - [ ] Live-quote BUY guard ($>3\%$ deviation block) and Paper quote/exit isolation intact
   - [ ] Balance masking respected on all touched charts and widgets
   - [ ] Cloud Functions auth check and $O(1)$ scalar complexity maintained
   - [ ] Semantics labels consolidated; no RenderFlex overflows on 320px viewports
   - [ ] Clean analyzer check with zero compile errors or type mismatches

8. **Stage 4 (Reconciler): Reconcile local documentation.**
   - **Update Documentation & PRODUCT.md**: Add or update dedicated feature documentation
     in `docs/` (architecture, algorithms, configuration, or operational guides)
     whenever user-visible behavior, risk models, services, or workflows change.
     Update `PRODUCT.md` to reflect new product capabilities, domain models, or
     architectural additions. Update `README.md`, `.github/copilot-instructions.md`,
     or `CHANGELOG.md` when user-facing features, configuration keys, or developer
     conventions change. When updating `CHANGELOG.md`, group entries into standard
     categories (`Added`, `Changed`, `Fixed`, `Performance`) and link verified GitHub
     issues (`[#<num>](https://github.com/CIInc/robinhood-options-mobile/issues/<num>)`).
   - **Technical Accuracy & Link Consistency**: Verify that documented file paths,
     class names, API signatures, and configuration keys match the implementation
     across `src/robinhood_options_mobile/`, `src/robinhood_options_mobile/functions/`,
     and `src/robinhood_options_mobile/firebase/`. Validate relative markdown links
     and section anchors between touched documentation files.
   - **Firestore Rules & Composite Indexes**: If the feature introduces new Firestore
     collections, schema changes, or complex queries (e.g. multi-field ordering or filtering),
     ensure `src/robinhood_options_mobile/firebase/firestore.rules` is updated
     (delegate authoring to the `firestore-rules-author` subagent) and composite indexes
     are registered in `src/robinhood_options_mobile/firebase/firestore.indexes.json`.
   - **Update ROADMAP.md & Limit Completed Features Size**: Update `ROADMAP.md` only
     when the selected work corresponds to an entry and its completion is verified.
     Commit the `[x]` checkbox update and GitHub issue link
     (`[#<num>](https://github.com/CIInc/robinhood-options-mobile/issues/<num>)`)
     **inside the feature branch PR** so `main` stays unchecked while the PR is
     open and updates atomically when merged. Do not mark a parent item complete
     while child tasks remain. Keep `## Completed Features ✅` bounded in size:
     maintain focus on high-level capability blocks for recent minor releases,
     and consolidate or summarize older granular historical items so the roadmap
     remains readable and executive-focused, deferring exhaustive chronological
     version notes to `CHANGELOG.md`. Reconcile `Quick Stats` accordingly.

9. **Stage 5: Dual-Mode Git & Pull Request Lifecycle.**
   - **Pre-Commit Gate:** Never commit, push, or open a PR until Stage 4 (`docs/*.md`, `PRODUCT.md`, `README.md`, `.github/copilot-instructions.md`, `ROADMAP.md`, and `CHANGELOG.md`) is completed.
   - **Interactive Mode (Default)**:
     - Review the final diff for accidental generated files, secrets, unrelated
       formatting, and incomplete references.
     - Present the completed work to the user. Do not commit, push, create a PR,
       or close GitHub issues unless explicitly requested.
   - **Autonomous / Factory Mode (`mode=autonomous`)**:
     - Stage only the touched source, test, and documentation files (never stage
       generated screenshots or videos).
     - Create or use a dedicated feature branch, commit the verified changes
       using the repository's conventional commit style and issue reference, and
       push only that branch.
     - Open a pull request against the repository's default base branch. Include
       a concise summary, acceptance criteria, test/analyzer evidence, and visual
       evidence for UI work. Add `Closes #<issue-num>` to the PR body when there
       is a linked issue.
     - Check for an already-booted/currently running simulator or device (`xcrun simctl list devices booted` / `xcrun simctl io <udid> screenshot ...`) before deciding to launch a new `flutter run` build & debug session, and reuse it whenever possible.
    - Comment on the issue with verification output, **full-screen** UI screenshots (avoid cropping; Definition of Done for UI tasks — use Demo Mode whenever possible and sign out of personal/admin Firebase accounts if needed, embed sanitized images under `docs/images/` in `docs/*.md` when visual context helps documentation, and keep raw run artifacts untracked; always remove, mask, or blur out any sensitive information such as account numbers, real balances, avatars/emails, admin panels, tokens, or PII from images before posting or committing to docs), and the PR link, but leave
       the issue open and do not merge the PR. GitHub closes the issue
       automatically after the PR is merged, and `ROADMAP.md` on `main` updates
       atomically on merge.
     - When invoked as part of `software-factory`, stop after creating the PR.
       A human reviews and merges it; that merge is the sole approval gate. The
       next autonomous invocation resumes by default, fast-forwards `main` after
       merge (or records closed-unmerged rejections), and continues.
     - If publishing the branch or creating the PR is blocked by permissions or
       another external prerequisite, apply the `blocked` label if missing,
       leave the issue open, report the blocker, and stop without retrying or
       working around it. (Never apply `blocked` solely because a local
       simulator/device runtime is missing or unbooted.)

## Completion Report

Report:
- The selected roadmap item and/or issue link, and why it was chosen over other candidates
- Execution mode (`interactive` vs. `autonomous`)
- Files modified and behavior delivered
- Tests and validation commands run, including self-healing retry counts (if any)
- Adversarial critic invariant checklist status
- Documentation updates made in `docs/`, `PRODUCT.md`, `README.md`, `.github/copilot-instructions.md`, and `ROADMAP.md` status/reconciliation
- Feature branch and pull request URL/status; linked issue remains open until PR merge
- For factory runs, whether the human merge gate passed and the next iteration resumed
- Any remaining dependency, credential, or follow-up that prevents the item from being fully complete
