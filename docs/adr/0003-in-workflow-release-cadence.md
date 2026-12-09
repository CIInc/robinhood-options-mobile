# ADR-003: In-Workflow Release Cadence & Milestone Horizon Isolation

- **Status:** Accepted
- **Date:** 2026-11-24
- **Context doc:** [Software Factory architecture](../software-factory.md)

## Context & Problem Statement
In an autonomous closed-loop software factory, **Ideation & Backlog Discovery** runs alongside **Maker–Verifier Implementation**. If release cuts depend on backlog exhaustion (i.e. waiting until all roadmap tasks are unchecked and complete), the factory enters an **infinite execution loop**: every iteration discovers and records new qualified feature proposals faster than the implementation phase can ship them. As a result, software is never packaged into a semantic release or promoted to users.

## Decision
1. **3-Tier Delivery Separation**:
   - **Code Merge Gate (Human):** Feature PRs merge into `main` with `CHANGELOG.md` notes under `## [Unreleased]` and without modifying `pubspec.yaml`.
   - **TestFlight & Play Internal Release Train (Automated CD):** `.github/workflows/cd.yml` runs `.github/skills/software-factory/scripts/release_planner.py` on `main` after `analyze_and_test` passes to decide which merged PRs release together, bumps `pubspec.yaml` + promotes `CHANGELOG.md` `[Unreleased]`, uploads to **Apple TestFlight** and **Google Play `internal`**, and pushes tag `vX.Y.Z`.
   - **Production Promotion (Separate Human Decision Only):** `.github/workflows/promote.yml` remains strictly `workflow_dispatch`-only under `environment: production` and is never triggered automatically.
2. **PR Cohort Grouping Rules**:
   - **Queue-Drained CD:** Release immediately when $\ge 1$ mobile-runtime PR has landed and zero coupled active open mobile PRs are in flight.
   - **Related Cohort Hold:** Hold (up to `max_batch_size=5` PRs / `24h` freshness) only for active non-draft, non-`blocked` open mobile PRs sharing the same milestone, conventional scope, topic similarity, or labeled `release-next`.
   - **Hotfix Fast-Track & Non-Mobile Skip:** `hotfix`/`security` changes bypass holds and ship immediately; docs/CI/Functions-only changes skip binary builds while `deploy_firebase` still runs.
   - **Default Version Cadence:** Automated cuts increment `patch + build` (`0.62.x`), reserving `minor` bumps for `minor-release`/`milestone-complete` or explicit dispatch.
3. **Milestone Horizon Isolation**: During Phase 1 (Ideation), newly discovered features are classified by horizon. Proposals queued for future releases are tagged with `future_horizon: True` and recorded under future milestone headings in `ROADMAP.md` without expanding the active release milestone scope.
4. **Keep-a-Changelog Categorization**: `release_planner.py` promotes `## [Unreleased]` and categorizes any unmentioned merged PRs by conventional prefixes (`feat`, `fix`, `perf`, `sec`) into standard Keep-a-Changelog sections (`### Added`, `### Fixed`, `### Changed`, `### Security`).
5. **Feature PR Merge Boundary**: Feature branches are delivered as PRs with verification evidence, `CHANGELOG.md` (`[Unreleased]`) / `ROADMAP.md` (`- [x]`) updates on the branch, and an issue-closing keyword such as `Closes #123`. Because those edits live on the feature branch, `main` keeps the GitHub issue open and the roadmap item unchecked until merge, updating atomically on merge. The factory pauses at each feature PR. After a human merges all pending PRs, the next autonomous invocation resumes, verifies their merged state, fast-forwards `main`, and continues (closed-unmerged PRs are recorded as human rejections without deadlocking); no separate post-merge approval flag is required.

## Consequences & Benefits
- **Bounded Release Batches**: Release preparation can group merged feature work without waiting for backlog exhaustion. Release cadence and timing remain human-controlled.
- **Backlog Scope Protection**: Ongoing ideation continues to enrich the long-term product roadmap without delaying the current release cycle.
- **Reviewable Delivery**: Feature and release changes receive CI and human review through PRs; open PRs are not reported as merged or released work.
