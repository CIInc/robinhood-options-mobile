# ADR-003: In-Workflow Release Cadence & Milestone Horizon Isolation

- **Status:** Accepted
- **Date:** 2026-11-24
- **Context doc:** [Software Factory architecture](../software-factory.md)

## Context & Problem Statement
In an autonomous closed-loop software factory, **Ideation & Backlog Discovery** runs alongside **Maker–Verifier Implementation**. If release cuts depend on backlog exhaustion (i.e. waiting until all roadmap tasks are unchecked and complete), the factory enters an **infinite execution loop**: every iteration discovers and records new qualified feature proposals faster than the implementation phase can ship them. As a result, software is never packaged into a semantic release or promoted to users.

## Decision
1. **Human Merge Approval Gate**: Feature delivery and release preparation are separate workflows. Release preparation is considered only after feature PRs merge. A release PR may be published after its quality checks without a separate approval; a human must merge it. No automated merge-approval rules exist today.
2. **Human-Controlled Release Timing**: The factory runner does not create or merge release PRs or automatically trigger release packaging. The human chooses when to invoke `software-release`; its release PR is reviewed and merged by a human, and that merge triggers CI/CD.
3. **Milestone Horizon Isolation**: During Phase 1 (Ideation), newly discovered features are classified by horizon. Proposals queued for future releases are tagged with `future_horizon: True` and recorded under future milestone headings in `ROADMAP.md` without expanding the active release milestone scope.
4. **Keep-a-Changelog Categorization**: Categorize merged task titles by conventional prefixes (`feat`, `fix`, `perf`, `sec`) into standard Keep-a-Changelog sections (`### Added`, `### Fixed`, `### Changed`, `### Security`) during release preparation.
5. **Pull-Request-Only Release Delivery**: After verification, prepare a release branch and open a PR against `main`. Never push release commits or tags directly to `main`, and never merge the release PR automatically. CI/CD deployment begins only after a human reviews and merges the PR; that merge is the sole approval gate.
6. **Feature PR Merge Boundary**: Feature branches are delivered as PRs with verification evidence and an issue-closing keyword such as `Closes #123`. Keep the GitHub issue open and the roadmap item unchecked until merge; GitHub closes the issue after merge. The factory pauses at each feature PR. After a human merges all pending PRs, the next autonomous invocation resumes and verifies their merged state before continuing; no separate post-merge approval flag is required.

## Consequences & Benefits
- **Bounded Release Batches**: Release preparation can group merged feature work without waiting for backlog exhaustion. Release cadence and timing remain human-controlled.
- **Backlog Scope Protection**: Ongoing ideation continues to enrich the long-term product roadmap without delaying the current release cycle.
- **Reviewable Delivery**: Feature and release changes receive CI and human review through PRs; open PRs are not reported as merged or released work.
