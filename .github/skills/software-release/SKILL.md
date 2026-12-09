---
name: software-release
description: "Prepare and audit a RealizeAlpha release: review changes, bump versions, audit safety invariants and roadmap completion, run quality gates, and verify the CI/CD deployment pipeline."
---

# Release & Store Promotion

RealizeAlpha separates **automated TestFlight / Play Internal CD** from **human-gated Production store promotion**:

1. **Automated TestFlight & Play Internal CD (`.github/workflows/cd.yml` + `release_planner.py`):**
   - Feature PRs merge to `main` with `CHANGELOG.md` entries under `## [Unreleased]` and without modifying `pubspec.yaml`.
   - After `analyze_and_test` passes on `main`, `cd.yml` runs `.github/skills/software-factory/scripts/release_planner.py` to decide whether merged PRs should **hold** to group with coupled active open PRs (same milestone, same conventional scope, related topic, or `release-next`) or **cut a release** now (queue-drained CD, `hotfix` fast-track, or `max_batch_size=5` reached).
   - When cutting a release, `cd.yml` bumps `src/robinhood_options_mobile/pubspec.yaml` (`patch + build` by default; `minor` on `minor-release`/`milestone-complete` or `bump=minor`), promotes `## [Unreleased]` in `CHANGELOG.md`, pushes `chore(release): cut vX.Y.Z+BUILD for TestFlight [skip ci]`, builds signed iOS `.ipa` and Android `.aab`, uploads automatically to **Apple TestFlight** and **Google Play `internal`**, and creates git tag `vX.Y.Z` + GitHub Release.
2. **Production Promotion (`.github/workflows/promote.yml` — Separate Human Decision Only):**
   - Production App Store / Google Play promotion is **never** automated. Agents must never trigger `promote.yml` or promote builds to Production without explicit human instruction.

## Arguments

Optional parameters:
- Action or version: e.g., `plan`, `force` (trigger `cd.yml` with `force_release=true`), or an explicit `version build` (e.g., `0.63.0 220` for a milestone minor cut).

## Workflow

1. **Check repository state and live release cohort plan.**
   - Run `git status --short` and `./scripts/factory.sh release-plan` (or `python3 .github/skills/software-factory/scripts/release_planner.py`).
   - Review the latest tag (`git describe --tags --abbrev=0`), unreleased commits/PRs, and any coupled open PRs currently holding the cohort. Preserve all pre-existing worktree changes.

2. **Decide whether to let `cd.yml` automate, force a TestFlight cut, or prepare a manual minor PR.**
   - **Preview / Routine:** If `./scripts/factory.sh release-plan` shows `hold_for_open_cohort`, verify whether the coupled open sibling PR should land first or whether to override with `--force`.
   - **Immediate Automated TestFlight Cut (no local edits needed):** Dispatch `cd.yml`:
     ```bash
     gh workflow run cd.yml -f force_release=true -f bump=auto
     ```
     (Use `-f bump=minor` for an explicit minor release such as `0.63.0`.)
   - **Manual Release PR (when auditing a milestone minor release before `cd.yml` builds):**
     - Update `src/robinhood_options_mobile/pubspec.yaml` (`version: X.Y.Z+BUILD`), promote `## [Unreleased]` in `CHANGELOG.md`, reconcile `ROADMAP.md` (`Quick Stats`, `Key Highlights <= 5`, bounded `Completed Features`), cross-check the 7 safety invariants and iOS/Android entitlements, and run local quality gates:
       ```bash
       cd src/robinhood_options_mobile && dart format --output=none --set-exit-if-changed . && flutter analyze --no-fatal-infos
       cd src/robinhood_options_mobile/functions && npm run lint && npm run build && npm test
       ```
     - Open a PR against `main`. When a human merges that PR, `cd.yml` sees the untagged version in `pubspec.yaml` (`release_existing_bump`) and builds/uploads to TestFlight + Play Internal without double-bumping.

3. **Monitor TestFlight & Internal Delivery.**
   - Monitor `gh run list --workflow=cd.yml` until `plan_release`, `build_ios`, `build_android`, and `create_release` succeed and tag `vX.Y.Z` is pushed.

4. **Production Promotion (Human Decision Only).**
   - Once a human has tested the TestFlight / Play Internal build and explicitly decides to promote to Production, they (or an explicitly instructed run) dispatch `.github/workflows/promote.yml` under `environment: production` with `release_tag=vX.Y.Z`, `platform`, `android_rollout`, `ios_phased_release`, and `ios_submit_for_review`.

## Completion Report

Summarize the `release-plan` cohort decision, included PRs / held open PRs, `pubspec.yaml` version decision, `CHANGELOG.md` notes, `cd.yml` TestFlight/Internal status, and note clearly that Production promotion via `promote.yml` remains a separate human decision.
