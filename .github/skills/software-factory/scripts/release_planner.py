"""
Deterministic PR Cohort & Release Planner for RealizeAlpha TestFlight CD.

Evaluates merged commits/PRs since the latest semantic release tag (vX.Y.Z)
alongside active open PRs to decide:
- When to hold a release to bundle coupled sibling PRs together,
- When to cut a TestFlight & Google Play Internal build (patch/minor + build),
- How to promote CHANGELOG.md [Unreleased] entries into a dated release section.

Production promotion (.github/workflows/promote.yml) remains strictly a separate
human-triggered decision.
"""

import argparse
from datetime import datetime, timezone
import json
import os
import re
import subprocess
import sys

MOBILE_RUNTIME_PREFIXES = (
    "src/robinhood_options_mobile/lib/",
    "src/robinhood_options_mobile/ios/",
    "src/robinhood_options_mobile/android/",
    "src/robinhood_options_mobile/assets/",
)
MOBILE_RUNTIME_FILES = {
    "src/robinhood_options_mobile/pubspec.yaml",
    "src/robinhood_options_mobile/pubspec.lock",
}
DEFAULT_PUBSPEC_PATH = "src/robinhood_options_mobile/pubspec.yaml"
DEFAULT_CHANGELOG_PATH = "CHANGELOG.md"
DEFAULT_ROADMAP_PATH = "ROADMAP.md"

HOTFIX_LABELS = {"hotfix", "security", "urgent", "release-now"}
HOLD_EXCLUSION_LABELS = {"blocked", "do-not-release", "future-horizon", "wip"}
COUPLED_OPEN_LABELS = {"release-next", "hold-release"}
MINOR_BUMP_LABELS = {"minor-release", "milestone-complete"}

_STOP_WORDS = {
    "a", "an", "the", "in", "on", "for", "and", "or", "to", "with",
    "of", "from", "into", "add", "new", "fix", "feat", "chore", "update",
}


def is_mobile_runtime_path(path: str) -> bool:
    """Return True if a repository path affects the compiled mobile app."""
    normalized = str(path or "").replace("\\", "/").lstrip("./")
    if normalized in MOBILE_RUNTIME_FILES:
        return True
    return any(normalized.startswith(prefix) for prefix in MOBILE_RUNTIME_PREFIXES)


def parse_pubspec_version(pubspec_text: str) -> tuple[str, tuple[int, int, int], int]:
    """Parse `version: X.Y.Z+BUILD` from pubspec.yaml."""
    match = re.search(
        r"^version:\s*(\d+)\.(\d+)\.(\d+)\+(\d+)\b",
        pubspec_text,
        re.MULTILINE,
    )
    if not match:
        raise ValueError("Unable to parse semantic version+build from pubspec.yaml")
    major, minor, patch, build = (int(group) for group in match.groups())
    version_str = f"{major}.{minor}.{patch}"
    return version_str, (major, minor, patch), build


def update_pubspec_version(
    pubspec_text: str, next_version: str, next_build: int
) -> str:
    """Replace the `version:` line in pubspec.yaml preserving surrounding text."""
    new_line = f"version: {next_version}+{next_build}"
    updated, count = re.subn(
        r"^version:\s*\d+\.\d+\.\d+\+\d+.*$",
        new_line,
        pubspec_text,
        count=1,
        flags=re.MULTILINE,
    )
    if count != 1:
        raise ValueError("Unable to locate `version:` line in pubspec.yaml")
    return updated


def compute_next_version(
    version_tuple: tuple[int, int, int], build_number: int, bump: str = "patch"
) -> tuple[str, int]:
    """Compute the next semantic version and monotonic build number."""
    major, minor, patch = version_tuple
    if bump == "minor":
        return f"{major}.{minor + 1}.0", build_number + 1
    if bump == "patch":
        return f"{major}.{minor}.{patch + 1}", build_number + 1
    raise ValueError(f"Unsupported bump level: {bump}")


def extract_conventional_type_and_scope(title: str) -> tuple[str, str]:
    """Extract (type, scope) from a conventional commit/PR title."""
    match = re.match(
        r"^\s*([a-zA-Z]+)(?:\(([^)]+)\))?(?:!)?\s*:",
        str(title or ""),
    )
    if not match:
        return "", ""
    return match.group(1).strip().lower(), (match.group(2) or "").strip().lower()


def _normalize_labels(raw_labels) -> set[str]:
    labels = set()
    for item in raw_labels or []:
        if isinstance(item, dict):
            name = item.get("name", "")
        else:
            name = str(item)
        cleaned = str(name).strip().lower()
        if cleaned:
            labels.add(cleaned)
    return labels


def _extract_milestone_title(raw_milestone) -> str:
    if isinstance(raw_milestone, dict):
        return str(raw_milestone.get("title") or "").strip().lower()
    if raw_milestone is None:
        return ""
    return str(raw_milestone).strip().lower()


def _extract_pr_files(raw_files) -> list[str]:
    paths = []
    for item in raw_files or []:
        if isinstance(item, dict):
            path = item.get("path", "")
        else:
            path = str(item)
        if path:
            paths.append(str(path))
    return paths


def _token_similarity(title1: str, title2: str) -> float:
    cleaned1 = re.sub(r"^[a-z]+(?:\([^)]+\))?(?:!)?\s*:\s*", "", str(title1 or "").lower())
    cleaned2 = re.sub(r"^[a-z]+(?:\([^)]+\))?(?:!)?\s*:\s*", "", str(title2 or "").lower())
    tokens1 = {
        tok for tok in re.split(r"[^a-z0-9]+", cleaned1)
        if tok and tok not in _STOP_WORDS and len(tok) > 2
    }
    tokens2 = {
        tok for tok in re.split(r"[^a-z0-9]+", cleaned2)
        if tok and tok not in _STOP_WORDS and len(tok) > 2
    }
    if not tokens1 or not tokens2:
        return 0.0
    return len(tokens1 & tokens2) / len(tokens1 | tokens2)


def prs_are_coupled(
    merged_prs: list[dict],
    open_pr: dict,
    max_hold_hours: float = 24.0,
    now_utc: datetime | None = None,
) -> tuple[bool, str]:
    """Return (coupled, reason) if an active open PR should hold the cohort."""
    if open_pr.get("isDraft") is True:
        return False, ""

    labels = _normalize_labels(open_pr.get("labels"))
    if labels & HOLD_EXCLUSION_LABELS:
        return False, ""

    updated_raw = open_pr.get("updatedAt")
    if updated_raw:
        try:
            updated_dt = datetime.fromisoformat(
                str(updated_raw).replace("Z", "+00:00")
            )
            if updated_dt.tzinfo is None:
                updated_dt = updated_dt.replace(tzinfo=timezone.utc)
            ref_now = now_utc or datetime.now(timezone.utc)
            age_hours = (ref_now - updated_dt).total_seconds() / 3600.0
            if age_hours > max_hold_hours:
                return False, ""
        except ValueError:
            pass

    open_files = _extract_pr_files(open_pr.get("files"))
    if open_files and not any(is_mobile_runtime_path(p) for p in open_files):
        return False, ""

    if labels & COUPLED_OPEN_LABELS:
        return True, "labeled release-next/hold-release"

    open_ms = _extract_milestone_title(open_pr.get("milestone"))
    _, open_scope = extract_conventional_type_and_scope(open_pr.get("title", ""))
    open_title = open_pr.get("title", "")

    for merged in merged_prs or []:
        merged_files = _extract_pr_files(merged.get("files"))
        if merged_files and not any(is_mobile_runtime_path(p) for p in merged_files):
            continue
        merged_ms = _extract_milestone_title(merged.get("milestone"))
        if open_ms and merged_ms and open_ms == merged_ms:
            return True, f"shared milestone '{open_ms}'"
        _, merged_scope = extract_conventional_type_and_scope(merged.get("title", ""))
        if open_scope and merged_scope and open_scope == merged_scope:
            return True, f"shared scope '{open_scope}'"
        if _token_similarity(open_title, merged.get("title", "")) >= 0.45:
            return True, f"related topic to #{merged.get('number')}"

    return False, ""


def infer_roadmap_version(
    roadmap_text: str,
    commit_subjects: list[str] | None = None,
    merged_prs: list[dict] | None = None,
) -> tuple[str, tuple[int, int, int]] | None:
    """Infer the target semantic version from ROADMAP.md milestones.

    A `### vX.Y.Z:` section is selected as a candidate when either:
    1. Any issue `#N` referenced in `commit_subjects` or `merged_prs` appears in
       that milestone section, or
    2. All checklist items in that section are completed (`- [x]` with no `- [ ]`).

    Returns the highest matching `(version_str, (major, minor, patch))` or None.
    """
    if not roadmap_text:
        return None

    referenced_issues: set[str] = set()
    for subj in commit_subjects or []:
        text = str(subj or "").strip()
        if re.match(r"^(?:docs|chore\(release\))\b", text, re.IGNORECASE):
            continue
        referenced_issues.update(re.findall(r"#(\d+)\b", text))
    for pr in merged_prs or []:
        referenced_issues.update(
            re.findall(r"#(\d+)\b", str(pr.get("title", "") or ""))
        )

    section_pattern = re.compile(
        r"^###\s+v(\d+)\.(\d+)\.(\d+)\s*:.*$", re.MULTILINE
    )
    heading_boundary_pattern = re.compile(r"^#{1,3}\s+", re.MULTILINE)
    matches = list(section_pattern.finditer(roadmap_text))
    if not matches:
        return None

    best: tuple[tuple[int, int, int], str] | None = None
    for match in matches:
        start = match.end()
        next_heading = heading_boundary_pattern.search(roadmap_text, pos=start)
        end = next_heading.start() if next_heading else len(roadmap_text)
        body = roadmap_text[start:end]
        ver_tuple = tuple(int(g) for g in match.groups())
        ver_str = f"{ver_tuple[0]}.{ver_tuple[1]}.{ver_tuple[2]}"

        checked_lines = re.findall(r"^- \[x\].*$", body, re.MULTILINE)
        section_issues = set(re.findall(r"#(\d+)\b", "\n".join(checked_lines)))
        matches_issue = bool(referenced_issues & section_issues)

        checked_count = len(checked_lines)
        unchecked_count = len(re.findall(r"^- \[ \]", body, re.MULTILINE))
        milestone_complete = checked_count > 0 and unchecked_count == 0

        if matches_issue or milestone_complete:
            if best is None or ver_tuple > best[0]:
                best = (ver_tuple, ver_str)

    if best is None:
        return None
    return best[1], best[0]


def _determine_bump_level(
    requested_bump: str, merged_prs: list[dict]
) -> str:
    if requested_bump in ("patch", "minor"):
        return requested_bump
    for pr in merged_prs or []:
        labels = _normalize_labels(pr.get("labels"))
        if labels & MINOR_BUMP_LABELS:
            return "minor"
    return "patch"


def _is_hotfix_batch(
    merged_prs: list[dict], commit_subjects: list[str]
) -> bool:
    for pr in merged_prs or []:
        labels = _normalize_labels(pr.get("labels"))
        if labels & HOTFIX_LABELS:
            return True
        conv_type, _ = extract_conventional_type_and_scope(pr.get("title", ""))
        if conv_type in ("sec", "security", "hotfix"):
            return True
    for subj in commit_subjects or []:
        conv_type, _ = extract_conventional_type_and_scope(subj)
        if conv_type in ("sec", "security", "hotfix"):
            return True
    return False


def evaluate_release_plan(
    *,
    current_version: str,
    version_tuple: tuple[int, int, int],
    current_build: int,
    latest_tag: str | None,
    tag_exists_for_current: bool,
    changed_files: list[str],
    commit_subjects: list[str],
    merged_prs: list[dict],
    open_prs: list[dict],
    requested_bump: str = "auto",
    force: bool = False,
    pubspec_changed_in_head: bool = True,
    roadmap_text: str | None = None,
    max_batch_size: int = 5,
    max_hold_hours: float = 24.0,
    now_utc: datetime | None = None,
) -> dict:
    """Evaluate PR cohort rules and return the structured release decision."""
    mobile_files = [p for p in (changed_files or []) if is_mobile_runtime_path(p)]
    bump_level = _determine_bump_level(requested_bump, merged_prs)

    # Rule 0: Idempotent cut if pubspec.yaml already has an untagged version.
    # If pubspec.yaml was NOT updated in HEAD (or --force is set), increment
    # the build number so re-cutting an untagged version never fails with a
    # duplicate TestFlight / Google Play build number.
    if not tag_exists_for_current:
        if pubspec_changed_in_head and not force:
            return {
                "should_release": True,
                "needs_file_update": False,
                "decision": "release_existing_bump",
                "reason": (
                    f"pubspec.yaml already defines untagged version "
                    f"v{current_version}+{current_build}; proceeding with TestFlight cut."
                ),
                "latest_tag": latest_tag,
                "current_version": current_version,
                "current_build": current_build,
                "target_version": current_version,
                "target_build": current_build,
                "tag_name": f"v{current_version}",
                "bump_applied": "existing",
                "included_prs": merged_prs,
                "holding_open_prs": [],
                "mobile_changed_files_count": len(mobile_files),
            }
        next_build = current_build + 1
        return {
            "should_release": True,
            "needs_file_update": True,
            "decision": "release_existing_bump",
            "reason": (
                f"pubspec.yaml defines untagged version v{current_version}+{current_build} "
                f"without a pubspec bump in HEAD; incrementing build to +{next_build} "
                "to avoid duplicate store upload."
            ),
            "latest_tag": latest_tag,
            "current_version": current_version,
            "current_build": current_build,
            "target_version": current_version,
            "target_build": next_build,
            "tag_name": f"v{current_version}",
            "bump_applied": "build",
            "included_prs": merged_prs,
            "holding_open_prs": [],
            "mobile_changed_files_count": len(mobile_files),
        }

    roadmap_match = (
        infer_roadmap_version(
            roadmap_text,
            commit_subjects=commit_subjects,
            merged_prs=merged_prs,
        )
        if requested_bump == "auto" and roadmap_text
        else None
    )
    if roadmap_match is not None and roadmap_match[1] > version_tuple:
        next_version = roadmap_match[0]
        next_build = current_build + 1
        bump_level = "roadmap"
    else:
        next_version, next_build = compute_next_version(
            version_tuple, current_build, bump_level
        )

    if not force and not mobile_files:
        return {
            "should_release": False,
            "needs_file_update": False,
            "decision": "skip_no_mobile_changes",
            "reason": (
                "No mobile runtime files changed since "
                f"{latest_tag or 'HEAD'}; skipping TestFlight build."
            ),
            "latest_tag": latest_tag,
            "current_version": current_version,
            "current_build": current_build,
            "target_version": current_version,
            "target_build": current_build,
            "tag_name": f"v{current_version}",
            "bump_applied": "none",
            "included_prs": merged_prs,
            "holding_open_prs": [],
            "mobile_changed_files_count": 0,
        }

    if force:
        return {
            "should_release": True,
            "needs_file_update": True,
            "decision": "release_forced",
            "reason": "Forced release requested via --force / workflow_dispatch.",
            "latest_tag": latest_tag,
            "current_version": current_version,
            "current_build": current_build,
            "target_version": next_version,
            "target_build": next_build,
            "tag_name": f"v{next_version}",
            "bump_applied": bump_level,
            "included_prs": merged_prs,
            "holding_open_prs": [],
            "mobile_changed_files_count": len(mobile_files),
        }

    if _is_hotfix_batch(merged_prs, commit_subjects):
        return {
            "should_release": True,
            "needs_file_update": True,
            "decision": "release_hotfix",
            "reason": "Hotfix/security change detected; fast-tracking TestFlight cut.",
            "latest_tag": latest_tag,
            "current_version": current_version,
            "current_build": current_build,
            "target_version": next_version,
            "target_build": next_build,
            "tag_name": f"v{next_version}",
            "bump_applied": bump_level,
            "included_prs": merged_prs,
            "holding_open_prs": [],
            "mobile_changed_files_count": len(mobile_files),
        }

    mobile_merged_prs = [
        pr for pr in (merged_prs or [])
        if not _extract_pr_files(pr.get("files"))
        or any(is_mobile_runtime_path(p) for p in _extract_pr_files(pr.get("files")))
    ]
    holding = []
    for open_pr in open_prs or []:
        coupled, why = prs_are_coupled(
            mobile_merged_prs,
            open_pr,
            max_hold_hours=max_hold_hours,
            now_utc=now_utc,
        )
        if coupled:
            holding.append({
                "number": open_pr.get("number"),
                "title": open_pr.get("title"),
                "reason": why,
            })

    batch_count = len(mobile_merged_prs) if mobile_merged_prs else 1
    if holding and batch_count < max_batch_size:
        hold_desc = ", ".join(
            f"#{item['number']} ({item['reason']})" for item in holding
        )
        return {
            "should_release": False,
            "needs_file_update": False,
            "decision": "hold_for_open_cohort",
            "reason": (
                f"Holding release to group with active coupled open PR(s): "
                f"{hold_desc}."
            ),
            "latest_tag": latest_tag,
            "current_version": current_version,
            "current_build": current_build,
            "target_version": current_version,
            "target_build": current_build,
            "tag_name": f"v{current_version}",
            "bump_applied": "none",
            "included_prs": merged_prs,
            "holding_open_prs": holding,
            "mobile_changed_files_count": len(mobile_files),
        }

    if holding and batch_count >= max_batch_size:
        reason = (
            f"Anti-starvation cap reached ({batch_count} >= {max_batch_size} "
            "merged mobile PRs); cutting TestFlight release now."
        )
    else:
        reason = (
            f"Queue-drained CD ready: {len(mobile_files)} mobile file(s) changed "
            "and zero coupled open mobile PRs holding the cohort."
        )

    return {
        "should_release": True,
        "needs_file_update": True,
        "decision": "release_cohort_ready",
        "reason": reason,
        "latest_tag": latest_tag,
        "current_version": current_version,
        "current_build": current_build,
        "target_version": next_version,
        "target_build": next_build,
        "tag_name": f"v{next_version}",
        "bump_applied": bump_level,
        "included_prs": merged_prs,
        "holding_open_prs": holding,
        "mobile_changed_files_count": len(mobile_files),
    }


def _categorize_title(title: str) -> str:
    conv_type, _ = extract_conventional_type_and_scope(title)
    if conv_type in ("fix", "bugfix", "hotfix"):
        return "Fixed"
    if conv_type in ("sec", "security") or "security" in str(title).lower():
        return "Security"
    if conv_type in ("perf", "refactor", "chore", "docs", "style", "ci", "build"):
        return "Changed"
    return "Added"


def _format_categorized_bullets(items: list[tuple[str, str]]) -> str:
    grouped: dict[str, list[str]] = {
        "Added": [],
        "Changed": [],
        "Fixed": [],
        "Security": [],
    }
    for text, ref in items:
        category = _categorize_title(text)
        clean_text = str(text).strip()
        bullet = f"- {clean_text} ({ref})" if ref else f"- {clean_text}"
        grouped[category].append(bullet)
    blocks = []
    for section in ("Added", "Changed", "Fixed", "Security"):
        if grouped[section]:
            blocks.append(f"### {section}\n" + "\n".join(grouped[section]))
    return "\n\n".join(blocks)


def promote_changelog_unreleased(
    changelog_text: str,
    target_version: str,
    release_date: str,
    included_prs: list[dict],
    fallback_subjects: list[str] | None = None,
) -> tuple[str, str]:
    """Promote CHANGELOG.md ## [Unreleased] into ## [target_version] - date."""
    unreleased_match = re.search(
        r"^## \[Unreleased\][ \t]*\n(.*?)(?=^## \[|\Z)",
        changelog_text,
        flags=re.MULTILINE | re.DOTALL,
    )
    existing_body = unreleased_match.group(1).strip() if unreleased_match else ""

    missing_items: list[tuple[str, str]] = []
    for pr in included_prs or []:
        num = pr.get("number")
        title = str(pr.get("title") or "").strip()
        if not num or not title:
            continue
        if re.search(rf"#\b{num}\b", existing_body):
            continue
        url = pr.get("url")
        ref = f"[#{num}]({url})" if url else f"#{num}"
        missing_items.append((title, ref))

    extra_block = _format_categorized_bullets(missing_items)
    if existing_body and extra_block:
        notes = f"{existing_body}\n\n{extra_block}".strip()
    elif existing_body:
        notes = existing_body
    elif extra_block:
        notes = extra_block
    else:
        subjects = [
            (subj, "")
            for subj in (fallback_subjects or [])
            if subj and not subj.startswith("chore(release):") and "[skip ci]" not in subj
        ]
        notes = _format_categorized_bullets(subjects) or (
            f"### Changed\n- Automated TestFlight release v{target_version}."
        )

    new_section = f"## [{target_version}] - {release_date}\n\n{notes}\n\n"
    if unreleased_match:
        start, end = unreleased_match.span()
        updated = (
            changelog_text[:start]
            + "## [Unreleased]\n\n"
            + new_section
            + changelog_text[end:].lstrip("\n")
        )
    else:
        first_ver = re.search(r"^## \[", changelog_text, flags=re.MULTILINE)
        if first_ver:
            idx = first_ver.start()
            updated = (
                changelog_text[:idx]
                + "## [Unreleased]\n\n"
                + new_section
                + changelog_text[idx:]
            )
        else:
            updated = (
                changelog_text.rstrip()
                + "\n\n## [Unreleased]\n\n"
                + new_section
            )
    return updated, notes


def extract_changelog_section(changelog_text: str, version: str) -> str:
    """Extract release notes for an existing ## [version] section."""
    pattern = re.compile(
        rf"^## \[{re.escape(version)}\][^\n]*\n(.*?)(?=^## \[|\Z)",
        flags=re.MULTILINE | re.DOTALL,
    )
    match = pattern.search(changelog_text)
    if match and match.group(1).strip():
        return match.group(1).strip()
    return f"Release v{version}"


def format_release_plan_markdown(plan: dict) -> str:
    """Format a concise GitHub-flavored Markdown summary for CLI & CI."""
    decision = plan.get("decision", "unknown")
    should_release = "Yes" if plan.get("should_release") else "No"
    lines = [
        "### TestFlight Release Cohort Plan",
        "",
        "| Field | Value |",
        "|---|---|",
        f"| **Release Decision** | `{decision}` (Cut Release: **{should_release}**) |",
        f"| **Current Version** | `v{plan.get('current_version')}+{plan.get('current_build')}` |",
        f"| **Target Version** | `v{plan.get('target_version')}+{plan.get('target_build')}` |",
        f"| **Latest Git Tag** | `{plan.get('latest_tag') or 'none'}` |",
        f"| **Mobile Files Changed** | `{plan.get('mobile_changed_files_count', 0)}` |",
        f"| **Rationale** | {plan.get('reason', '')} |",
        "",
    ]
    included = plan.get("included_prs") or []
    if included:
        lines.append("#### Merged PRs Since Latest Tag")
        for pr in included:
            lines.append(f"- `#{pr.get('number')}` {pr.get('title')}")
        lines.append("")
    holding = plan.get("holding_open_prs") or []
    if holding:
        lines.append("#### Coupled Open PRs Holding Cohort")
        for pr in holding:
            lines.append(
                f"- `#{pr.get('number')}` {pr.get('title')} — _{pr.get('reason')}_"
            )
        lines.append("")
    return "\n".join(lines).rstrip() + "\n"


def _run_cmd(cmd: list[str], cwd: str = ".") -> str:
    return subprocess.check_output(cmd, cwd=cwd, text=True).strip()


def _tag_exists(tag_name: str, repo_root: str = ".") -> bool:
    local = subprocess.run(
        ["git", "tag", "-l", tag_name],
        cwd=repo_root,
        capture_output=True,
        text=True,
    )
    if local.returncode == 0 and tag_name in local.stdout.splitlines():
        return True
    remote = subprocess.run(
        ["git", "ls-remote", "--exit-code", "--tags", "origin", f"refs/tags/{tag_name}"],
        cwd=repo_root,
        capture_output=True,
        text=True,
    )
    return remote.returncode == 0


def _collect_repo_inputs(repo_root: str = ".") -> dict:
    pubspec_path = os.path.join(repo_root, DEFAULT_PUBSPEC_PATH)
    with open(pubspec_path, "r", encoding="utf-8") as f:
        pubspec_text = f.read()
    current_version, version_tuple, current_build = parse_pubspec_version(pubspec_text)
    tag_exists_for_current = _tag_exists(f"v{current_version}", repo_root=repo_root)

    latest_tag = None
    tag_desc = subprocess.run(
        ["git", "describe", "--tags", "--abbrev=0", "--match", "v[0-9]*.[0-9]*.[0-9]*"],
        cwd=repo_root,
        capture_output=True,
        text=True,
    )
    if tag_desc.returncode == 0 and tag_desc.stdout.strip():
        latest_tag = tag_desc.stdout.strip()

    diff_range = f"{latest_tag}..HEAD" if latest_tag else "HEAD"
    changed_files: list[str] = []
    commit_shas: set[str] = set()
    commit_subjects: list[str] = []

    if latest_tag:
        diff_res = subprocess.run(
            ["git", "diff", "--name-only", diff_range],
            cwd=repo_root,
            capture_output=True,
            text=True,
        )
        if diff_res.returncode == 0:
            changed_files = [line for line in diff_res.stdout.splitlines() if line.strip()]

    log_res = subprocess.run(
        ["git", "log", diff_range, "--format=%H%x09%s"],
        cwd=repo_root,
        capture_output=True,
        text=True,
    )
    if log_res.returncode == 0:
        for line in log_res.stdout.splitlines():
            if "\t" in line:
                sha, subj = line.split("\t", 1)
                commit_shas.add(sha.strip())
                commit_subjects.append(subj.strip())

    merged_prs: list[dict] = []
    open_prs: list[dict] = []

    merged_gh = subprocess.run(
        [
            "gh", "pr", "list", "--state", "merged", "--base", "main",
            "--limit", "30",
            "--json", "number,title,labels,milestone,mergeCommit,mergedAt,url,files",
        ],
        cwd=repo_root,
        capture_output=True,
        text=True,
        timeout=20,
    )
    if merged_gh.returncode == 0 and merged_gh.stdout.strip():
        try:
            candidates = json.loads(merged_gh.stdout)
            for pr in candidates:
                merge_sha = (pr.get("mergeCommit") or {}).get("oid")
                if merge_sha and merge_sha in commit_shas:
                    merged_prs.append(pr)
        except json.JSONDecodeError:
            pass

    open_gh = subprocess.run(
        [
            "gh", "pr", "list", "--state", "open", "--base", "main",
            "--limit", "30",
            "--json", "number,title,labels,milestone,isDraft,updatedAt,files,url",
        ],
        cwd=repo_root,
        capture_output=True,
        text=True,
        timeout=20,
    )
    if open_gh.returncode == 0 and open_gh.stdout.strip():
        try:
            open_prs = json.loads(open_gh.stdout)
        except json.JSONDecodeError:
            pass

    head_diff = subprocess.run(
        ["git", "diff-tree", "--no-commit-id", "--name-only", "-r", "HEAD"],
        cwd=repo_root,
        capture_output=True,
        text=True,
    )
    pubspec_changed_in_head = (
        head_diff.returncode == 0
        and DEFAULT_PUBSPEC_PATH in head_diff.stdout.splitlines()
    )

    roadmap_path = os.path.join(repo_root, DEFAULT_ROADMAP_PATH)
    roadmap_text = None
    if os.path.exists(roadmap_path):
        with open(roadmap_path, "r", encoding="utf-8") as f:
            roadmap_text = f.read()

    return {
        "current_version": current_version,
        "version_tuple": version_tuple,
        "current_build": current_build,
        "latest_tag": latest_tag,
        "tag_exists_for_current": tag_exists_for_current,
        "pubspec_changed_in_head": pubspec_changed_in_head,
        "roadmap_text": roadmap_text,
        "changed_files": changed_files,
        "commit_subjects": commit_subjects,
        "merged_prs": merged_prs,
        "open_prs": open_prs,
    }


def apply_release_plan(plan: dict, repo_root: str = ".") -> str:
    """Apply pubspec.yaml + CHANGELOG.md updates for a release plan."""
    target_version = plan["target_version"]
    target_build = plan["target_build"]
    changelog_path = os.path.join(repo_root, DEFAULT_CHANGELOG_PATH)

    with open(changelog_path, "r", encoding="utf-8") as f:
        changelog_text = f.read()

    if not plan.get("needs_file_update"):
        return extract_changelog_section(changelog_text, target_version)

    pubspec_path = os.path.join(repo_root, DEFAULT_PUBSPEC_PATH)
    with open(pubspec_path, "r", encoding="utf-8") as f:
        pubspec_text = f.read()

    updated_pubspec = update_pubspec_version(
        pubspec_text, target_version, target_build
    )
    with open(pubspec_path, "w", encoding="utf-8") as f:
        f.write(updated_pubspec)

    if re.search(
        rf"^## \[{re.escape(target_version)}\]",
        changelog_text,
        flags=re.MULTILINE,
    ):
        return extract_changelog_section(changelog_text, target_version)

    release_date = datetime.now(timezone.utc).strftime("%Y-%m-%d")
    updated_changelog, notes = promote_changelog_unreleased(
        changelog_text,
        target_version,
        release_date,
        plan.get("included_prs") or [],
        fallback_subjects=plan.get("commit_subjects") or [],
    )
    with open(changelog_path, "w", encoding="utf-8") as f:
        f.write(updated_changelog)
    return notes


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Evaluate PR cohort grouping and prepare TestFlight releases."
    )
    parser.add_argument("--force", action="store_true")
    parser.add_argument(
        "--bump", choices=("auto", "patch", "minor"), default="auto"
    )
    parser.add_argument("--max-batch-size", type=int, default=5)
    parser.add_argument("--max-hold-hours", type=float, default=24.0)
    parser.add_argument("--plan-out", default="")
    parser.add_argument("--plan-in", default="")
    parser.add_argument("--summary-out", default="")
    parser.add_argument("--apply", action="store_true")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args(argv)

    if args.plan_in:
        with open(args.plan_in, "r", encoding="utf-8") as f:
            plan = json.load(f)
    else:
        collected = _collect_repo_inputs(".")
        plan = evaluate_release_plan(
            current_version=collected["current_version"],
            version_tuple=collected["version_tuple"],
            current_build=collected["current_build"],
            latest_tag=collected["latest_tag"],
            tag_exists_for_current=collected["tag_exists_for_current"],
            pubspec_changed_in_head=collected["pubspec_changed_in_head"],
            changed_files=collected["changed_files"],
            commit_subjects=collected["commit_subjects"],
            merged_prs=collected["merged_prs"],
            open_prs=collected["open_prs"],
            requested_bump=args.bump,
            force=args.force,
            roadmap_text=collected.get("roadmap_text"),
            max_batch_size=args.max_batch_size,
            max_hold_hours=args.max_hold_hours,
        )
        plan["commit_subjects"] = collected["commit_subjects"]

    if args.apply and plan.get("should_release"):
        notes = apply_release_plan(plan, ".")
        plan["release_notes"] = notes

    if args.plan_out:
        out_dir = os.path.dirname(os.path.abspath(args.plan_out))
        os.makedirs(out_dir, exist_ok=True)
        with open(args.plan_out, "w", encoding="utf-8") as f:
            json.dump(plan, f, indent=2)

    markdown = format_release_plan_markdown(plan)
    if args.summary_out:
        out_dir = os.path.dirname(os.path.abspath(args.summary_out))
        os.makedirs(out_dir, exist_ok=True)
        with open(args.summary_out, "w", encoding="utf-8") as f:
            f.write(markdown)

    if args.json:
        print(json.dumps(plan, indent=2))
    else:
        print(markdown)
    return 0


if __name__ == "__main__":
    sys.exit(main())
