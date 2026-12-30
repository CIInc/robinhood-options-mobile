"""
Autonomous AI Software Factory Pipeline Script for RealizeAlpha.
Executed by Antigravity's run_workflow tool (top-level execution)
or via command-line interface with --dry-run and parameter flags.

Orchestrates the complete closed-loop software factory lifecycle:
[Phase 1: Ideation & Rubric Scoring] -> [Phase 2: Triage & Partitioning] ->
[Phase 3: Maker - Verifier - Critic Execution] -> [Phase 4: Docs & Roadmap Reconciliation] ->
[Phase 5: Feature Pull Request] -> Pause until human merge approval, then resume.

Features:
- Simulation & Dry-Run Mode (dry_run=true / --dry-run)
- Machine-Readable Adversarial Critic Verdict Schema (CriticAuditVerdict)
- Structured Telemetry & Cycle Ledger (.agents/.factory_metrics.json)
- Transient run state persistence & crash recovery (.agents/.factory_run_state.json)
- Impact-based companion test heuristic mapping
- Repetitive failure circuit breaker (halts after consecutive failures)
"""

import asyncio
import json
import os
import re
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timezone

# -----------------------------------------------------------------------------
# Runtime Fallbacks (supports standalone testing outside Antigravity runtime)
# -----------------------------------------------------------------------------
# run_workflow injects `args`, `agent`, `parallel`, ... into globals. When they are
# absent (CLI or import from tests), agents are stubbed and return empty results.
_AGENTS_STUBBED = "agent" not in globals()
try:
    _INJECTED_ARGS = dict(args)  # noqa: F821 - injected by run_workflow
except NameError:
    _INJECTED_ARGS = None

if "log" not in globals():
    def log(msg):
        print(f"[FACTORY] {msg}")

if "phase" not in globals():
    def phase(name):
        print(f"\n=== PHASE: {name} ===")

if "agent" not in globals():
    def agent(*args, **kwargs):
        async def dummy_agent(prompt, schema=None):
            return {}
        return dummy_agent

if "parallel" not in globals():
    async def parallel(items, fn):
        return await asyncio.gather(*(fn(item) for item in items))

if "pipeline" not in globals():
    async def pipeline(items, fn):
        results = []
        for item in items:
            results.append(await fn(item))
        return results

# -----------------------------------------------------------------------------
# Parameter Ingestion (from injected `args` dict or CLI arguments)
# -----------------------------------------------------------------------------
def parse_cli_args(argv):
    """Parse --key=value CLI flags into a parameter dict."""
    _args = {}
    for arg in argv:
        if arg.startswith("--mode="):
            _args["mode"] = arg.split("=", 1)[1]
        elif arg.startswith("--stages="):
            _args["stages"] = arg.split("=", 1)[1]
        elif arg.startswith("--max-parallel="):
            _args["max_parallel"] = int(arg.split("=", 1)[1])
        elif arg.startswith("--max-iterations="):
            _args["max_iterations"] = int(arg.split("=", 1)[1])
        elif arg.startswith("--failure-limit="):
            _args["failure_limit"] = int(arg.split("=", 1)[1])
        elif arg.startswith("--focus="):
            _args["focus"] = arg.split("=", 1)[1]
        elif arg == "--dry-run" or arg.startswith("--dry-run="):
            val = arg.split("=", 1)[1] if "=" in arg else "true"
            _args["dry_run"] = val
        elif arg.startswith("--auto-ideate="):
            _args["auto_ideate"] = arg.split("=", 1)[1]
        elif arg.startswith("--model-tiering="):
            _args["model_tiering"] = arg.split("=", 1)[1]
        elif arg.startswith("--budget-profile="):
            _args["budget_profile"] = arg.split("=", 1)[1]
        elif arg.startswith("--weekly-run-limit="):
            _args["weekly_run_limit"] = int(arg.split("=", 1)[1])
        elif arg.startswith("--weekly-weight-limit="):
            _args["weekly_weight_limit"] = float(arg.split("=", 1)[1])
        elif arg.startswith("--config="):
            _args["config_file"] = arg.split("=", 1)[1]
        elif arg.startswith("--release-cadence="):
            _args["release_cadence"] = arg.split("=", 1)[1]
        elif arg.startswith("--release-threshold="):
            _args["release_threshold"] = int(arg.split("=", 1)[1])
        elif arg in ("--metrics", "--show-metrics"):
            _args["show_metrics"] = True
        elif arg == "--resume" or arg.startswith("--resume="):
            _args["resume"] = arg.split("=", 1)[1] if "=" in arg else True
        elif arg == "--approve-merged-prs":
            raise ValueError(
                "--approve-merged-prs is no longer supported; the human PR "
                "merge is the approval gate."
            )
        elif arg in ("--fresh", "--no-resume"):
            _args["resume"] = False
        elif arg.startswith("--summary-out="):
            _args["summary_out"] = arg.split("=", 1)[1]
    return _args


CONFIG_FILE = ".agents/.factory_config.json"


def load_factory_config(config_path=None):
    """Load optional persistent defaults from .agents/.factory_config.json."""
    path = config_path or CONFIG_FILE
    if not os.path.exists(path):
        return {}
    try:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
        return data if isinstance(data, dict) else {}
    except (OSError, json.JSONDecodeError):
        return {}


def _merge_defaults(params):
    """Precedence: explicit params > FACTORY_* env vars > .factory_config.json."""
    merged = {}
    config_path = params.get("config_file") if isinstance(params, dict) else None
    merged.update(load_factory_config(config_path))
    env_map = {
        "FACTORY_BUDGET_PROFILE": "budget_profile",
        "FACTORY_WEEKLY_RUN_LIMIT": "weekly_run_limit",
        "FACTORY_WEEKLY_WEIGHT_LIMIT": "weekly_weight_limit",
        "FACTORY_MODEL_TIERING": "model_tiering",
        "FACTORY_AUTO_IDEATE": "auto_ideate",
        "FACTORY_MAX_PARALLEL": "max_parallel",
        "FACTORY_MAX_ITERATIONS": "max_iterations",
    }
    for env_key, param_key in env_map.items():
        if env_key in os.environ and os.environ[env_key] != "":
            merged[param_key] = os.environ[env_key]
    merged.update(params)
    return merged


def configure(params):
    """Set module-level run parameters. Has no side effects beyond globals."""
    global mode, stages, max_parallel, max_iterations, consecutive_failure_limit
    global focus, auto_ideate, dry_run, release_cadence, release_threshold
    global resume_run, summary_out, model_tiering
    global budget_profile, weekly_run_limit, weekly_weight_limit
    global effective_budget_profile, downshifted_for_budget
    params = _merge_defaults(params or {})
    mode = params.get("mode", "autonomous")
    stages = params.get("stages", "full")
    release_cadence = params.get("release_cadence", "milestone")
    model_tiering = params.get("model_tiering", "auto")
    budget_profile = params.get("budget_profile", "eco")
    if mode not in ("autonomous", "interactive"):
        raise ValueError("mode must be 'autonomous' or 'interactive'")
    if stages not in ("full", "ideate", "implement-batch", "single"):
        raise ValueError(
            "stages must be 'full', 'ideate', 'implement-batch', or 'single'"
        )
    if release_cadence not in ("milestone", "batch_size", "manual"):
        raise ValueError(
            "release_cadence must be 'milestone', 'batch_size', or 'manual'"
        )
    if model_tiering not in ("auto", "inherit"):
        raise ValueError("model_tiering must be 'auto' or 'inherit'")
    if budget_profile not in ("eco", "balanced", "max"):
        raise ValueError("budget_profile must be 'eco', 'balanced', or 'max'")

    max_parallel = _positive_int(params, "max_parallel", 1, maximum=4)
    default_iters = 1 if (mode == "interactive" or budget_profile == "eco") else 3
    max_iterations = _positive_int(params, "max_iterations", default_iters)
    weekly_run_limit = _non_negative_int(params, "weekly_run_limit", 0)
    weekly_weight_limit = _non_negative_float(params, "weekly_weight_limit", 0.0)
    effective_budget_profile = budget_profile
    downshifted_for_budget = False
    consecutive_failure_limit = _positive_int(params, "failure_limit", 2)
    focus = params.get("focus", "")
    if not isinstance(focus, str):
        raise ValueError("focus must be a string")
    summary_out = params.get("summary_out", "")
    if not isinstance(summary_out, str):
        raise ValueError("summary_out must be a string")
    auto_ideate = _parse_auto_ideate(params.get("auto_ideate", "when_empty"))
    dry_run = _boolean(params.get("dry_run", False), "dry_run")
    resume_default = mode == "autonomous"
    resume_run = _boolean(params.get("resume", resume_default), "resume")
    if "approve_merged_prs" in params:
        raise ValueError(
            "approve_merged_prs is no longer supported; the human PR merge "
            "is the approval gate."
        )
    release_threshold = _positive_int(params, "release_threshold", 2)


def role_model(preferred):
    """Return the configured model name for a factory role."""
    active = globals().get("effective_budget_profile", budget_profile)
    if model_tiering == "inherit" or active == "max":
        return "inherit"
    return preferred


def role_model_for(role, task_size=None):
    """Return the token-budget-aware model tier for a named factory role.

    Supports both budget profiles and complexity-based auto-tiering:
    - eco: Ideation/Triage/Reconciler/Lifecycle use 'flash'; Maker uses 'flash'
      for 'small' tasks and 'inherit' for 'medium'/'large'; Critic uses 'inherit'.
    - balanced: Ideation, Maker, and Critic use 'inherit'; orchestration uses 'flash'.
    - max: all roles use 'inherit'.
    """
    active = globals().get("effective_budget_profile", budget_profile)
    if model_tiering == "inherit" or active == "max":
        return "inherit"
    normalized = (role or "").strip().lower()
    size = (task_size or "").strip().lower()
    if normalized == "critic":
        return "inherit"
    if normalized == "maker":
        if active == "eco" and size == "small":
            return "flash"
        return "inherit"
    if normalized == "ideation":
        return "flash" if active == "eco" else "inherit"
    return "flash"


def _non_negative_float(params, key, default):
    value = params.get(key, default)
    if isinstance(value, bool) or not isinstance(value, (int, float, str)):
        raise ValueError(f"{key} must be a number >= 0")
    try:
        parsed = float(value)
    except ValueError as exc:
        raise ValueError(f"{key} must be a number >= 0") from exc
    if parsed < 0:
        raise ValueError(f"{key} must be >= 0")
    return parsed


def estimate_run_weight(
    run_stages=None,
    parallel_count=None,
    iterations=None,
    profile=None,
    repair_turns=0,
):
    """Estimate relative token/credit cost units for a factory run."""
    stage_name = run_stages or stages
    base_map = {
        "ideate": 1.0,
        "single": 2.0,
        "full": 2.5,
        "implement-batch": 3.0,
    }
    base = base_map.get(stage_name, 2.0)
    prof = profile or globals().get("effective_budget_profile", budget_profile)
    prof_mult = {"eco": 0.6, "balanced": 1.0, "max": 1.5}.get(prof, 1.0)
    p = max(1, parallel_count if parallel_count is not None else max_parallel)
    iters = max(1, iterations if iterations is not None else max_iterations)
    return round((base * p * iters * prof_mult) + (0.5 * max(0, repair_turns)), 2)


def _recent_non_dry_runs(metrics_file=None, days=7, now=None):
    path = metrics_file or METRICS_FILE
    if not os.path.exists(path):
        return []
    try:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, json.JSONDecodeError):
        return []
    runs = data.get("runs", []) if isinstance(data, dict) else []
    ref = now or datetime.now(timezone.utc)
    cutoff = ref.timestamp() - (days * 86400)
    recent = []
    for run in runs:
        if not isinstance(run, dict) or run.get("dry_run"):
            continue
        ts = run.get("timestamp")
        if not isinstance(ts, str):
            continue
        try:
            dt = datetime.fromisoformat(ts.replace("Z", "+00:00"))
        except ValueError:
            continue
        if dt.timestamp() >= cutoff:
            recent.append(run)
    return recent


def count_recent_runs(metrics_file=None, days=7, now=None):
    """Count non-dry-run factory executions in the rolling [days]-day window."""
    return len(_recent_non_dry_runs(metrics_file=metrics_file, days=days, now=now))


def sum_recent_weights(metrics_file=None, days=7, now=None):
    """Sum estimated cost units across non-dry-run runs in the last [days] days."""
    total = 0.0
    for run in _recent_non_dry_runs(metrics_file=metrics_file, days=days, now=now):
        weight = run.get("estimated_cost_units")
        if isinstance(weight, (int, float)):
            total += float(weight)
        else:
            total += estimate_run_weight(
                run_stages=run.get("stages", "full"),
                parallel_count=run.get("max_parallel", 1),
                iterations=run.get("iterations_completed", 1),
                profile=run.get("budget_profile", "balanced"),
            )
    return round(total, 2)


def resolve_effective_budget_profile(
    metrics_file=None,
    profile=None,
    run_limit=None,
    weight_limit=None,
    days=7,
    now=None,
):
    """Compute adaptive downshift status from rolling 7-day usage.

    Returns dict with: allowed, effective_profile, downshifted, used_runs,
    run_limit, used_weight, weight_limit, utilization_pct.
    """
    base_profile = profile or budget_profile
    active_run_limit = weekly_run_limit if run_limit is None else run_limit
    active_weight_limit = (
        weekly_weight_limit if weight_limit is None else weight_limit
    )
    used_runs = count_recent_runs(metrics_file=metrics_file, days=days, now=now)
    used_weight = sum_recent_weights(metrics_file=metrics_file, days=days, now=now)

    ratios = []
    if active_run_limit > 0:
        ratios.append(used_runs / active_run_limit)
    if active_weight_limit > 0:
        ratios.append(used_weight / active_weight_limit)
    max_ratio = max(ratios) if ratios else 0.0

    allowed = max_ratio < 1.0
    downshifted = allowed and max_ratio >= 0.6 and base_profile != "eco"
    effective = "eco" if downshifted else base_profile
    return {
        "allowed": allowed,
        "effective_profile": effective,
        "downshifted": downshifted,
        "used_runs": used_runs,
        "run_limit": active_run_limit,
        "used_weight": used_weight,
        "weight_limit": active_weight_limit,
        "utilization_pct": round(max_ratio * 100.0, 1) if ratios else 0.0,
    }


def format_budget_preflight(status):
    """Build a compact 3-line pre-flight budget & model-tier estimate."""
    eff = status["effective_profile"]
    ds = " (auto-downshifted)" if status.get("downshifted") else ""
    est = estimate_run_weight(profile=eff)
    role_map = (
        f"ideation={role_model_for('ideation')}, triage={role_model_for('triage')}, "
        f"maker={role_model_for('maker')}, critic={role_model_for('critic')}, "
        f"reconciler={role_model_for('reconciler')}"
    )
    run_part = (
        f"{status['used_runs']}/{status['run_limit']} runs"
        if status["run_limit"] > 0
        else f"{status['used_runs']} runs (no cap)"
    )
    wt_part = (
        f"{status['used_weight']}/{status['weight_limit']} units"
        if status["weight_limit"] > 0
        else f"{status['used_weight']} units (no cap)"
    )
    return (
        f"Budget pre-flight: profile={eff}{ds}, est_cost={est} units\n"
        f"  Roles: {role_map}\n"
        f"  Rolling 7d: {run_part} | {wt_part} ({status['utilization_pct']}% used)"
    )


def _non_negative_int(params, key, default):
    value = params.get(key, default)
    if isinstance(value, bool) or not isinstance(value, (int, str)):
        raise ValueError(f"{key} must be an integer >= 0")
    try:
        parsed = int(value)
    except ValueError as exc:
        raise ValueError(f"{key} must be an integer >= 0") from exc
    if parsed < 0:
        raise ValueError(f"{key} must be >= 0")
    return parsed


def check_weekly_run_budget(metrics_file=None, limit=None, days=7, now=None):
    """Return (allowed, used_count, active_limit) for the rolling weekly cap."""
    active_limit = weekly_run_limit if limit is None else limit
    used = count_recent_runs(metrics_file=metrics_file, days=days, now=now)
    if active_limit <= 0:
        return True, used, active_limit
    return used < active_limit, used, active_limit


def _parse_auto_ideate(value):
    if isinstance(value, bool):
        return value
    if isinstance(value, str):
        normalized = value.strip().lower()
        if normalized in ("true", "1", "yes", "always"):
            return True
        if normalized in ("false", "0", "no", "never"):
            return False
        if normalized == "when_empty":
            return "when_empty"
    raise ValueError("auto_ideate must be a boolean or 'when_empty'")


def _positive_int(params, key, default, maximum=None):
    value = params.get(key, default)
    if isinstance(value, bool) or not isinstance(value, (int, str)):
        raise ValueError(f"{key} must be a positive integer")
    try:
        parsed = int(value)
    except (TypeError, ValueError) as error:
        raise ValueError(f"{key} must be a positive integer") from error
    if parsed < 1 or (maximum is not None and parsed > maximum):
        constraint = f" between 1 and {maximum}" if maximum else " greater than 0"
        raise ValueError(f"{key} must be{constraint}")
    return parsed


def _boolean(value, name):
    if isinstance(value, bool):
        return value
    if isinstance(value, str):
        normalized = value.lower()
        if normalized in ("true", "1", "yes"):
            return True
        if normalized in ("false", "0", "no"):
            return False
    raise ValueError(f"{name} must be a boolean")


CRITIC_INVARIANTS = (
    "zero_plaintext_credentials",
    "feature_access_precedence",
    "trading_safeguards",
    "balance_visibility_privacy",
    "backend_security_complexity",
    "accessibility_ui_polish",
    "visual_validation",
    "zero_compile_errors_integrity",
)


def task_requires_visual_validation(targets):
    """Require a running-app visual check for tasks targeting UI surfaces."""
    ui_directories = {"widgets", "screens", "pages"}
    for path in targets:
        normalized = path.replace("\\", "/").strip("/")
        parts = normalized.split("/")
        if any(
            parts[index] == "lib" and parts[index + 1] in ui_directories
            for index in range(len(parts) - 1)
        ):
            return True
        if any(part in ("ios", "android") for part in parts):
            return True
    return False


def task_plan_error(items, limit):
    """Return a validation error for malformed or overlapping triage tasks."""
    if not isinstance(items, list):
        return "triage items must be a list"
    if len(items) > limit:
        return f"triage returned {len(items)} tasks; limit is {limit}"

    seen_targets = {}
    seen_titles = set()
    for index, item in enumerate(items):
        if not isinstance(item, dict):
            return f"task {index + 1} must be an object"
        title = item.get("title")
        targets = item.get("target_files")
        criteria = item.get("acceptance_criteria")
        if not isinstance(title, str) or not title.strip():
            return f"task {index + 1} must have a non-empty title"
        normalized_title = title.strip().casefold()
        if normalized_title in seen_titles:
            return f"duplicate task title: {title}"
        seen_titles.add(normalized_title)
        if not isinstance(targets, list) or not targets:
            return f"task '{title}' must specify target_files"
        if any(not isinstance(path, str) or not path.strip() for path in targets):
            return f"task '{title}' has an invalid target file"
        if not isinstance(criteria, list) or not criteria:
            return f"task '{title}' must specify acceptance_criteria"
        if any(not isinstance(criterion, str) or not criterion.strip()
               for criterion in criteria):
            return f"task '{title}' has invalid acceptance_criteria"
        issue_number = item.get("issue_number")
        if issue_number is not None and (
                not isinstance(issue_number, int) or
                isinstance(issue_number, bool) or issue_number < 1):
            return f"task '{title}' has an invalid issue_number"

        for path in targets:
            normalized_path = os.path.normpath(path)
            if normalized_path in (".", "..") or "\\" in normalized_path or \
                    os.path.isabs(normalized_path) or \
                    normalized_path.startswith(f"..{os.sep}"):
                return f"task '{title}' has a target outside the repository"
            previous = seen_targets.get(normalized_path)
            if previous:
                return (
                    f"tasks '{previous}' and '{title}' both target "
                    f"{normalized_path}"
                )
            seen_targets[normalized_path] = title
    return None


def task_is_approved(maker_result, critic_result, require_visual_validation=False):
    """Require successful maker execution and a complete, unblocked critic pass."""
    if not isinstance(maker_result, dict) or maker_result.get("success") is not True:
        return False
    if require_visual_validation:
        visual = maker_result.get("visual_validation")
        if not isinstance(visual, dict) or visual.get("app_launched") is not True:
            return False
        if not isinstance(visual.get("runtime"), str) or not visual["runtime"].strip():
            return False
        screenshots = visual.get("screenshots")
        if not isinstance(screenshots, list) or not screenshots or any(
            not isinstance(item, str) or not item.strip() for item in screenshots
        ):
            return False
        if not isinstance(visual.get("ux_review"), str) or not visual["ux_review"].strip():
            return False
    if not isinstance(critic_result, dict) or critic_result.get("approved") is not True:
        return False
    invariants = critic_result.get("invariants")
    if not isinstance(invariants, dict) or any(
        invariants.get(name) is not True for name in CRITIC_INVARIANTS
    ):
        return False
    blocking_issues = critic_result.get("blocking_issues")
    return isinstance(blocking_issues, list) and not blocking_issues


# Safe defaults so helpers are usable on import (e.g. from unit tests).
configure({})

STATE_FILE = ".agents/.factory_run_state.json"
METRICS_FILE = ".agents/.factory_metrics.json"

# -----------------------------------------------------------------------------
# State & Metrics Utilities
# -----------------------------------------------------------------------------
def load_run_state():
    if not os.path.exists(STATE_FILE):
        return {
            "iteration": 0,
            "completed_tasks": [],
            "failed_tasks": [],
            "verified_titles": [],
            "pending_prs": [],
            "rejected_prs": [],
            "pending_pr_issues": {},
        }
    try:
        with open(STATE_FILE, "r", encoding="utf-8") as f:
            state = json.load(f)
    except (OSError, json.JSONDecodeError) as error:
        raise RuntimeError(f"Unable to read factory run state {STATE_FILE}") from error
    if not isinstance(state, dict):
        raise RuntimeError(f"Factory run state {STATE_FILE} must contain an object")
    if not isinstance(state.get("iteration", 0), int) or \
            isinstance(state.get("iteration", 0), bool) or \
            state.get("iteration", 0) < 0:
        raise RuntimeError(f"Factory run state {STATE_FILE} has an invalid iteration")
    if not isinstance(state.get("consecutive_failures", 0), int) or \
            isinstance(state.get("consecutive_failures", 0), bool) or \
            state.get("consecutive_failures", 0) < 0:
        raise RuntimeError(
            f"Factory run state {STATE_FILE} has invalid consecutive_failures"
        )
    for key in (
            "completed_tasks", "failed_tasks", "verified_titles",
            "pending_prs", "rejected_prs"):
        if not isinstance(state.get(key, []), list):
            raise RuntimeError(f"Factory run state {STATE_FILE} has invalid {key}")
    for key in ("pending_prs", "rejected_prs"):
        if any(
                isinstance(number, bool) or not isinstance(number, int) or number < 1
                for number in state.get(key, [])):
            raise RuntimeError(
                f"Factory run state {STATE_FILE} has invalid {key}"
            )
    if not isinstance(state.get("pending_pr_issues", {}), dict):
        raise RuntimeError(
            f"Factory run state {STATE_FILE} has invalid pending_pr_issues"
        )
    state.setdefault("iteration", 0)
    state.setdefault("consecutive_failures", 0)
    state.setdefault("completed_tasks", [])
    state.setdefault("failed_tasks", [])
    state.setdefault("verified_titles", [])
    state.setdefault("pending_prs", [])
    return state


def save_run_state(state):
    directory = os.path.dirname(STATE_FILE)
    os.makedirs(directory, exist_ok=True)
    temporary_path = None
    try:
        with tempfile.NamedTemporaryFile(
                "w", encoding="utf-8", dir=directory, delete=False) as f:
            temporary_path = f.name
            json.dump(state, f, indent=2)
            f.flush()
            os.fsync(f.fileno())
        os.replace(temporary_path, STATE_FILE)
    finally:
        if temporary_path and os.path.exists(temporary_path):
            os.unlink(temporary_path)


def record_factory_metrics(summary_entry):
    try:
        os.makedirs(os.path.dirname(METRICS_FILE), exist_ok=True)
        data = {"runs": []}
        if os.path.exists(METRICS_FILE):
            with open(METRICS_FILE, "r", encoding="utf-8") as f:
                data = json.load(f)
        data.setdefault("runs", []).append(summary_entry)
        data["last_run_timestamp"] = summary_entry["timestamp"]
        data["total_runs"] = len(data["runs"])
        with open(METRICS_FILE, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2)
    except Exception as e:
        log(f"Warning: Unable to record factory metrics: {e}")


def compute_token_similarity(title1: str, title2: str) -> float:
    """Compute Jaccard similarity between two feature titles to guard against duplicate proposals."""
    tokens1 = set(title1.lower().replace("-", " ").replace("_", " ").split())
    tokens2 = set(title2.lower().replace("-", " ").replace("_", " ").split())
    stop_words = {"a", "an", "the", "in", "on", "for", "and", "or", "to", "with", "v0", "support", "add", "new"}
    tokens1 = {t for t in tokens1 if t not in stop_words and len(t) > 2}
    tokens2 = {t for t in tokens2 if t not in stop_words and len(t) > 2}
    if not tokens1 or not tokens2:
        return 0.0
    intersection = tokens1.intersection(tokens2)
    union = tokens1.union(tokens2)
    return len(intersection) / len(union)


def is_duplicate_proposal(candidate_title: str, existing_titles: list) -> tuple[bool, str]:
    """Check if a candidate feature is a duplicate of existing roadmap/issue titles."""
    for existing in existing_titles:
        sim = compute_token_similarity(candidate_title, existing)
        if sim >= 0.65:
            return True, existing
    return False, ""


def categorize_release_items(task_titles: list) -> dict:
    """Categorize task titles into Keep-a-Changelog sections using Conventional Commits."""
    categories = {
        "Added": [],
        "Fixed": [],
        "Changed": [],
        "Security": []
    }
    for title in task_titles:
        lower = str(title).strip().lower()
        if lower.startswith("feat"):
            categories["Added"].append(title)
        elif lower.startswith("fix"):
            categories["Fixed"].append(title)
        elif lower.startswith("sec") or "security" in lower:
            categories["Security"].append(title)
        elif lower.startswith(("perf", "refactor", "docs", "chore", "style")):
            categories["Changed"].append(title)
        else:
            categories["Added"].append(title)
    return {k: v for k, v in categories.items() if v}


# -----------------------------------------------------------------------------
# Efficiency & Safety Helpers (Upgrades 1-5)
# -----------------------------------------------------------------------------
def check_branch_freshness(base_ref="origin/main"):
    """Return (is_fresh, commits_behind) by checking git rev-list HEAD..base_ref."""
    try:
        res = subprocess.run(
            ["git", "rev-list", "--count", f"HEAD..{base_ref}"],
            capture_output=True,
            text=True,
            timeout=10,
            check=False,
        )
        if res.returncode != 0:
            return True, 0
        behind = int((res.stdout or "0").strip() or "0")
        return behind == 0, behind
    except Exception:
        return True, 0


def check_open_pr_file_overlap(target_files, open_prs=None):
    """Return list of {'pr': number, 'title': title, 'overlapping_files': [...]}.

    When open_prs is None, queries `gh pr list --state open --json number,title,files`.
    Fails open (returns []) when gh is unavailable/offline.
    """
    normalized_targets = {os.path.normpath(f) for f in (target_files or []) if f}
    if not normalized_targets:
        return []
    prs = open_prs
    if prs is None:
        try:
            res = subprocess.run(
                [
                    "gh", "pr", "list", "--state", "open",
                    "--json", "number,title,files",
                ],
                capture_output=True,
                text=True,
                timeout=15,
                check=False,
            )
            if res.returncode != 0:
                return []
            prs = json.loads(res.stdout or "[]")
        except Exception:
            return []

    overlaps = []
    for pr in prs or []:
        pr_files = {
            os.path.normpath(f.get("path", "") if isinstance(f, dict) else str(f))
            for f in (pr.get("files") or [])
        }
        shared = sorted(normalized_targets.intersection(pr_files))
        if shared:
            overlaps.append({
                "pr": pr.get("number"),
                "title": pr.get("title", ""),
                "overlapping_files": shared,
            })
    return overlaps


def build_applicable_invariants(target_files, require_visual_validation=False):
    """Return a scoped list of AGENTS.md invariants relevant to target_files."""
    invariants = [
        "1. Zero Plaintext Credentials (SecureTokenStorage exclusively; never SharedPreferences/Firestore)",
    ]
    paths = [p.replace("\\", "/") for p in (target_files or [])]
    touches_functions = any("functions/" in p for p in paths)
    touches_widgets = any("/widgets/" in p or p.endswith("_widget.dart") for p in paths)
    touches_trading = any(
        any(k in p for k in ("agentic", "trade_", "order", "paper_trading", "risk_", "brokerage"))
        for p in paths
    )
    touches_feature_flags = any("feature_access" in p or "beta_labs" in p or "remote_config" in p for p in paths)
    touches_rules = any(p.endswith("firestore.rules") for p in paths)

    if touches_feature_flags:
        invariants.append("2. FeatureAccessService precedence respected (kill switch -> per-user -> adminOnly/beta/public)")
    if touches_trading:
        invariants.append("3. Trading safeguards: live-quote BUY guard (>3%), Paper TP/SL isolation, RiskCircuitBreakerService, authoritative sizing")
    if touches_widgets or touches_trading:
        invariants.append("4. Balance masking (AccountStore.showBalances) and signed long/short P&L privacy")
    if touches_functions:
        invariants.append("5. Cloud Functions auth/input validation and O(1) auxiliary space in indicator/backtest loops")
    if touches_rules:
        invariants.append("5b. Firestore rules must be authored/reviewed via firestore-rules-author")
    if touches_widgets or require_visual_validation:
        invariants.append("6. UI accessibility (Semantics labels) and 320px responsive layout without RenderFlex overflow")
        invariants.append("7. Running-app visual validation with sanitized Demo Mode screenshots")
    invariants.append("8. Zero compile errors, strict model types, and passing focused tests")
    return invariants


def build_critic_diff_prompt(
    title,
    criteria,
    target_files,
    diff_text="",
    require_visual_validation=False,
    max_diff_chars=12000,
):
    """Build a token-efficient, diff-only Adversarial Critic prompt."""
    scoped = build_applicable_invariants(target_files, require_visual_validation)
    inv_block = "\n".join(f"- {item}" for item in scoped)
    bounded_diff = (diff_text or "").strip()
    truncated_note = ""
    if len(bounded_diff) > max_diff_chars:
        bounded_diff = bounded_diff[:max_diff_chars]
        truncated_note = f"\n[diff truncated at {max_diff_chars} chars — inspect specific files only if needed]"
    diff_section = (
        f"\n```diff\n{bounded_diff}\n```{truncated_note}\n"
        if bounded_diff
        else "\n(Run `git diff -- " + " ".join(target_files or []) + "` to inspect changes; do not re-read unrelated full files.)\n"
    )
    return (
        f"You are an adversarial QA and Security Auditor for RealizeAlpha.\n"
        f"Audit ONLY the diff below for task '{title}' (avoid re-reading full multi-thousand-line files).\n\n"
        f"Acceptance Criteria:\n{json.dumps(criteria, indent=2)}\n\n"
        f"Scoped Safety Invariants:\n{inv_block}\n"
        f"{diff_section}\n"
        "Return a structured CriticAuditVerdict JSON with approved, invariants, blocking_issues, and audit_notes."
    )


def filter_stale_context(
    digest,
    closed_issue_titles=None,
    max_age_days=14,
    now=None,
):
    """Drop stale developer_brief items and topics matching closed GitHub issues."""
    if not isinstance(digest, dict):
        return {}
    ref = now or datetime.now(timezone.utc)
    cutoff = ref.timestamp() - (max_age_days * 86400)
    closed = [str(t) for t in (closed_issue_titles or []) if t]

    cleaned = dict(digest)
    brief = digest.get("developer_brief")
    if isinstance(brief, dict):
        brief_date_str = brief.get("brief_date")

        def _is_stale_date(date_str):
            if not isinstance(date_str, str) or not date_str:
                return False
            try:
                dt = datetime.fromisoformat(date_str.replace("Z", "+00:00"))
                if dt.tzinfo is None:
                    dt = dt.replace(tzinfo=timezone.utc)
                return dt.timestamp() < cutoff
            except ValueError:
                return False

        topics = brief.get("topics", [])
        kept = []
        for topic in topics if isinstance(topics, list) else []:
            if not isinstance(topic, dict):
                continue
            topic_date = (
                topic.get("last_updated")
                or topic.get("first_seen")
                or brief_date_str
            )
            if _is_stale_date(topic_date):
                continue
            t_title = str(topic.get("topic", ""))
            dup = any(compute_token_similarity(t_title, ct) >= 0.6 for ct in closed)
            if not dup:
                kept.append(topic)

        if not kept and _is_stale_date(brief_date_str):
            cleaned.pop("developer_brief", None)
        elif not kept and isinstance(topics, list) and topics:
            cleaned.pop("developer_brief", None)
        else:
            updated_brief = dict(brief)
            updated_brief["topics"] = kept
            cleaned["developer_brief"] = updated_brief
    return cleaned


def classify_failure_reason(issues):
    """Classify failure issue text into a deterministic taxonomy bucket."""
    joined = " ".join(str(i) for i in (issues or [])).lower()
    if any(k in joined for k in ("renderflex", "overflow")):
        return "widget_overflow"
    if any(k in joined for k in ("dart format", "formatting")):
        return "format"
    if any(k in joined for k in ("dart analyze", "eslint", "tsc", "undefined_getter", "compile")):
        return "analyze"
    if any(k in joined for k in ("flutter test", "npm test", "test failed", "assertion")):
        return "unit_test"
    if any(k in joined for k in ("screenshot", "visual_validation", "simulator", "no runtime")):
        return "ui_missing_runtime"
    if any(k in joined for k in ("closed without merging", "rejected")):
        return "pr_rejected"
    if any(k in joined for k in ("invariant", "credential", "plaintext", "masking", "security", "critic")):
        return "critic_invariant"
    return "other"


def load_external_context():
    """Load and sanitize staged external context (telemetry, user feedback, chat briefs, market calendar)."""
    context_dir = ".agents/context"
    digest = {}
    if not os.path.isdir(context_dir):
        return digest

    subprocess.run(
        [
            sys.executable,
            ".agents/context/scripts/validate_context.py",
            "--check-templates",
            "--check-staged",
        ],
        check=True,
    )

    mapping = {
        "telemetry_crashes": ("telemetry_crashes.json", "telemetry_crashes.template.json"),
        "user_feedback": ("user_feedback.json", "user_feedback.template.json"),
        "developer_brief": ("developer_brief.json", "developer_brief.template.json"),
        "market_calendar": ("market_calendar.json", "market_calendar.template.json"),
    }

    for key, (live_file, template_file) in mapping.items():
        target = os.path.join(context_dir, live_file)
        if not os.path.exists(target) and dry_run:
            target = os.path.join(context_dir, template_file)

        if os.path.exists(target):
            try:
                with open(target, "r", encoding="utf-8") as f:
                    digest[key] = json.load(f)
            except Exception as e:
                log(f"Warning: Failed reading context file {target}: {e}")

    return filter_stale_context(digest)


def infer_test_files(target_files):
    """Impact-based test companion mapping heuristic supporting both flat and nested test hierarchies."""
    inferred = []
    for f in target_files:
        if f.startswith("src/robinhood_options_mobile/lib/"):
            rel_path = f[len("src/robinhood_options_mobile/lib/"):]
            base, ext = os.path.splitext(rel_path)
            basename = os.path.basename(base)

            # 1. Check flat test structure: test/<basename>_test.dart (most common)
            flat_candidate = f"src/robinhood_options_mobile/test/{basename}_test{ext}"
            if os.path.exists(flat_candidate):
                inferred.append(flat_candidate)
                continue

            # 2. Check nested test structure: test/<rel_path>_test.dart
            nested_candidate = f"src/robinhood_options_mobile/test/{base}_test{ext}"
            if os.path.exists(nested_candidate):
                inferred.append(nested_candidate)
                continue

            log(f"Warning: No companion test found on disk for {f}. Maker agent should author a new companion test.")
        elif f.startswith("src/robinhood_options_mobile/functions/src/"):
            rel_path = f[len("src/robinhood_options_mobile/functions/src/"):]
            base, ext = os.path.splitext(rel_path)
            basename = os.path.basename(base)

            flat_candidate = f"src/robinhood_options_mobile/functions/tests/{basename}.test{ext}"
            if os.path.exists(flat_candidate):
                inferred.append(flat_candidate)
                continue

            nested_candidate = f"src/robinhood_options_mobile/functions/tests/{base}.test{ext}"
            if os.path.exists(nested_candidate):
                inferred.append(nested_candidate)
                continue

            log(f"Warning: No backend companion test found on disk for {f}. Maker agent should author a test.")
    return list(dict.fromkeys(inferred))


def select_initial_state(loaded_state, resume_enabled, max_iters, failure_limit):
    """Resume unfinished run state when enabled, or return a fresh state."""
    fresh = {
        "iteration": 0,
        "consecutive_failures": 0,
        "completed_tasks": [],
        "failed_tasks": [],
        "verified_titles": [],
        "pending_prs": [],
        "rejected_prs": [],
        "pending_pr_issues": {},
    }
    if not resume_enabled or not loaded_state:
        return fresh
    prev_iter = loaded_state.get("iteration", 0)
    prev_failures = loaded_state.get("consecutive_failures", 0)
    if 0 < prev_iter < max_iters and prev_failures < failure_limit:
        return loaded_state
    return fresh


def verify_merged_pull_requests(pull_request_numbers):
    """Inspect pending feature PRs: merge passes, open pauses, closed unmerged rejects."""
    merged = []
    rejected = []
    base_branch = "main"
    for number in pull_request_numbers:
        try:
            result = subprocess.run(
                [
                    "gh", "pr", "view", str(number), "--json",
                    "state,mergedAt,url,baseRefName",
                ],
                check=True,
                capture_output=True,
                text=True,
                timeout=30,
            )
        except (FileNotFoundError, subprocess.CalledProcessError,
                subprocess.TimeoutExpired) as error:
            raise RuntimeError(
                f"Unable to verify merge status for PR #{number}; "
                "install/authenticate gh and retry."
            ) from error
        raw = result.stdout.strip()
        if not raw or raw == "null":
            raise RuntimeError(
                f"PR #{number} is not merged. Merge it before continuing."
            )
        try:
            data = json.loads(raw)
        except json.JSONDecodeError:
            merged.append(number)
            continue

        if data is None:
            raise RuntimeError(
                f"PR #{number} is not merged. Merge it before continuing."
            )
        if isinstance(data, dict):
            if data.get("baseRefName"):
                base_branch = data["baseRefName"]
            if data.get("mergedAt"):
                merged.append(number)
            elif str(data.get("state", "")).upper() == "CLOSED":
                rejected.append(number)
            else:
                url = data.get("url")
                suffix = f" ({url})" if url else ""
                raise RuntimeError(
                    f"PR #{number} is not merged{suffix}. Merge it before continuing."
                )
        else:
            merged.append(number)
    return {"merged": merged, "rejected": rejected, "base_branch": base_branch}


def sync_base_branch(base_branch="main", repo_root="."):
    """Fast-forward the repository base branch after PR resolution."""
    dirty = subprocess.run(
        ["git", "status", "--porcelain", "--untracked-files=no"],
        cwd=repo_root,
        check=True,
        capture_output=True,
        text=True,
        timeout=15,
    )
    if dirty.stdout.strip():
        raise RuntimeError(
            "Tracked working-tree changes exist; refusing automatic branch "
            f"checkout to '{base_branch}'."
        )
    current = subprocess.run(
        ["git", "rev-parse", "--abbrev-ref", "HEAD"],
        cwd=repo_root,
        check=True,
        capture_output=True,
        text=True,
        timeout=15,
    ).stdout.strip()
    if current != base_branch:
        subprocess.run(
            ["git", "checkout", base_branch],
            cwd=repo_root,
            check=True,
            capture_output=True,
            text=True,
            timeout=30,
        )
    subprocess.run(
        ["git", "pull", "--ff-only"],
        cwd=repo_root,
        check=True,
        capture_output=True,
        text=True,
        timeout=60,
    )


def resume_pending_pull_requests(state, resume_enabled, sync_git=False):
    """Resume after pending PRs merge or are closed as human rejections."""
    pending_prs = state.get("pending_prs", [])
    if not pending_prs:
        return
    if not resume_enabled:
        raise RuntimeError(
            "Pending PRs require resuming the factory run; use --resume "
            "instead of --fresh."
        )
    outcome = verify_merged_pull_requests(pending_prs)
    if outcome is None:
        outcome = {
            "merged": list(pending_prs),
            "rejected": [],
            "base_branch": "main",
        }
    rejected = outcome.get("rejected", [])
    merged = outcome.get("merged", [])
    if rejected:
        state.setdefault("rejected_prs", [])
        state.setdefault("failed_tasks", [])
        pr_issues = state.get("pending_pr_issues", {})
        for number in rejected:
            if number not in state["rejected_prs"]:
                state["rejected_prs"].append(number)
            for issue_id in pr_issues.get(str(number), []):
                if issue_id not in state["failed_tasks"]:
                    state["failed_tasks"].append(issue_id)
        log(
            f"PR(s) {rejected} were closed without merging (treated as human "
            "rejection); associated tasks recorded as failed and unblocked."
        )
    state["pending_prs"] = []
    state["pending_pr_issues"] = {}
    save_run_state(state)
    if merged:
        log(f"Human merge gate passed for PR(s) {merged}.")
    if sync_git:
        sync_base_branch(outcome.get("base_branch") or "main")


def detect_available_flutter_runtimes(timeout=10):
    """Return attached Flutter simulator/emulator/desktop runtimes, or []."""
    try:
        result = subprocess.run(
            ["flutter", "devices", "--machine"],
            check=True,
            capture_output=True,
            text=True,
            timeout=timeout,
        )
        devices = json.loads(result.stdout or "[]")
    except (FileNotFoundError, subprocess.CalledProcessError,
            subprocess.TimeoutExpired, json.JSONDecodeError):
        return []
    if not isinstance(devices, list):
        return []
    return [
        device for device in devices
        if isinstance(device, dict) and device.get("id")
        and device.get("isSupported", True) is not False
    ]


def specialist_type_for_targets(targets):
    """Return a mandatory specialist subagent type_name when targets match."""
    normalized = [
        str(path).replace("\\", "/").strip("/") for path in (targets or [])
    ]
    if normalized and all(
        path.endswith("firestore.rules") for path in normalized
    ):
        return "firestore-rules-author"
    return None


def slugify_task(title, issue_no=None):
    """Build a safe feature branch name for a task."""
    slug = re.sub(r"[^a-z0-9]+", "-", str(title or "task").lower()).strip("-")
    slug = slug[:40].strip("-") or "task"
    if issue_no:
        return f"feature/issue-{issue_no}-{slug}"
    return f"feature/{slug}"


def _safe_repo_path(path, repo_root="."):
    """Resolve path inside repo_root or raise ValueError if it escapes."""
    root = os.path.realpath(repo_root)
    norm = os.path.normpath(path)
    if norm in (".", "..") or "\\" in path or os.path.isabs(path) or \
            norm.startswith(f"..{os.sep}"):
        raise ValueError(f"Unsafe task path outside repository: {path}")
    candidate = os.path.realpath(os.path.join(root, norm))
    if candidate != root and not candidate.startswith(root + os.sep):
        raise ValueError(f"Unsafe task path escaping repository via symlink: {path}")
    return norm, candidate


def snapshot_task_files(paths, repo_root="."):
    """Snapshot pre-task file bytes (or None if absent) for task-scoped files."""
    snapshot = {}
    for path in dict.fromkeys(paths):
        norm, full = _safe_repo_path(path, repo_root)
        if os.path.isfile(full):
            with open(full, "rb") as f:
                snapshot[norm] = f.read()
        else:
            snapshot[norm] = None
    return snapshot


def rollback_task_files(snapshot, repo_root="."):
    """Restore modified task files and remove newly created task files only."""
    reverted = []
    for norm, original in snapshot.items():
        _, full = _safe_repo_path(norm, repo_root)
        if original is None:
            if os.path.isfile(full):
                os.unlink(full)
                reverted.append(norm)
        else:
            current = None
            if os.path.isfile(full):
                with open(full, "rb") as f:
                    current = f.read()
            if current != original:
                os.makedirs(os.path.dirname(full), exist_ok=True)
                with open(full, "wb") as f:
                    f.write(original)
                reverted.append(norm)
    return reverted


def capture_dirty_paths(repo_root="."):
    """Capture modified or untracked repository paths via git status."""
    try:
        result = subprocess.run(
            ["git", "status", "--porcelain", "-z"],
            cwd=repo_root,
            check=True,
            capture_output=True,
            timeout=15,
        )
    except (FileNotFoundError, subprocess.CalledProcessError,
            subprocess.TimeoutExpired):
        return set()
    entries = result.stdout.decode("utf-8", errors="replace").split("\0")
    paths = set()
    index = 0
    while index < len(entries):
        entry = entries[index]
        if len(entry) >= 4:
            status = entry[:2]
            path = entry[3:]
            paths.add(os.path.normpath(path))
            if status[0] in ("R", "C") or status[1] in ("R", "C"):
                index += 1
        index += 1
    return paths


def cleanup_unexpected_task_files(pre_dirty, snapshot_keys, repo_root="."):
    """Revert or remove files touched outside snapshot_keys during a failed task."""
    protected = set(pre_dirty) | set(snapshot_keys) | {
        os.path.normpath(STATE_FILE),
        os.path.normpath(METRICS_FILE),
    }
    post_dirty = capture_dirty_paths(repo_root)
    cleaned = []
    for path in sorted(post_dirty - protected):
        if path.startswith(".agents" + os.sep) or path == ".agents":
            continue
        try:
            norm, full = _safe_repo_path(path, repo_root)
        except ValueError:
            continue
        tracked = subprocess.run(
            ["git", "ls-files", "--error-unmatch", norm],
            cwd=repo_root,
            capture_output=True,
            text=True,
        ).returncode == 0
        if tracked:
            subprocess.run(
                ["git", "checkout", "--", norm],
                cwd=repo_root,
                capture_output=True,
                text=True,
            )
            cleaned.append(norm)
        elif os.path.isfile(full):
            os.unlink(full)
            cleaned.append(norm)
    return cleaned


def verify_maker_outputs(
    maker_result,
    targets,
    suggested_tests,
    require_visual_validation,
    run_commands=False,
    repo_root=".",
):
    """Deterministically verify Maker deliverables, screenshots, and quality gates."""
    issues = []
    if not isinstance(maker_result, dict) or maker_result.get("success") is not True:
        return False, ["Maker did not report successful verification."]

    if require_visual_validation:
        visual = maker_result.get("visual_validation")
        if not isinstance(visual, dict) or visual.get("app_launched") is not True:
            issues.append("Visual validation missing app_launched=True.")
        elif not isinstance(visual.get("runtime"), str) or not visual["runtime"].strip():
            issues.append("Visual validation missing runtime description.")
        elif not isinstance(visual.get("ux_review"), str) or not visual["ux_review"].strip():
            issues.append("Visual validation missing ux_review.")
        screenshots = visual.get("screenshots") if isinstance(visual, dict) else None
        if not isinstance(screenshots, list) or not screenshots:
            issues.append("Visual validation requires at least one screenshot path.")
        else:
            for item in screenshots:
                if not isinstance(item, str) or not item.strip():
                    issues.append("Visual validation contains an empty screenshot path.")
                    continue
                try:
                    _, resolved = _safe_repo_path(item.strip(), repo_root)
                except ValueError:
                    resolved = item.strip()
                if not os.path.isfile(resolved) or os.path.getsize(resolved) <= 0:
                    issues.append(
                        f"Screenshot evidence missing or empty on disk: {item}"
                    )

    if run_commands:
        if require_visual_validation:
            staged = subprocess.run(
                ["git", "diff", "--cached", "--name-only"],
                cwd=repo_root,
                capture_output=True,
                text=True,
            )
            staged_imgs = [
                line for line in staged.stdout.splitlines()
                if line.lower().endswith((".png", ".jpg", ".jpeg", ".mp4", ".mov"))
            ]
            if staged_imgs:
                issues.append(
                    f"Generated visual artifacts must not be staged: {staged_imgs}"
                )

        touched_dart = [
            path for path in list(targets) + list(suggested_tests)
            if path.startswith("src/robinhood_options_mobile/")
            and path.endswith(".dart")
            and os.path.isfile(os.path.join(repo_root, path))
        ]
        if touched_dart:
            flutter_dir = os.path.join(repo_root, "src/robinhood_options_mobile")
            rel_dart = [
                os.path.relpath(os.path.join(repo_root, p), flutter_dir)
                for p in touched_dart
            ]
            fmt = subprocess.run(
                ["dart", "format", "--output=none", "--set-exit-if-changed", *rel_dart],
                cwd=flutter_dir,
                capture_output=True,
                text=True,
                timeout=60,
            )
            if fmt.returncode != 0:
                issues.append(f"dart format check failed: {fmt.stderr.strip() or fmt.stdout.strip()}")

            analyze = subprocess.run(
                ["flutter", "analyze", "--no-fatal-infos"],
                cwd=flutter_dir,
                capture_output=True,
                text=True,
                timeout=120,
            )
            if analyze.returncode != 0:
                issues.append(
                    f"flutter analyze failed: {(analyze.stdout + analyze.stderr).strip()[:400]}"
                )

            existing_tests = [
                os.path.relpath(os.path.join(repo_root, p), flutter_dir)
                for p in suggested_tests
                if p.startswith("src/robinhood_options_mobile/test/")
                and os.path.isfile(os.path.join(repo_root, p))
            ]
            if existing_tests:
                test_run = subprocess.run(
                    ["flutter", "test", *existing_tests],
                    cwd=flutter_dir,
                    capture_output=True,
                    text=True,
                    timeout=180,
                )
                if test_run.returncode != 0:
                    issues.append(
                        f"flutter test failed: {(test_run.stdout + test_run.stderr).strip()[:400]}"
                    )

        if any(
            p.startswith("src/robinhood_options_mobile/functions/")
            for p in list(targets) + list(suggested_tests)
        ):
            fn_dir = os.path.join(repo_root, "src/robinhood_options_mobile/functions")
            for cmd in (["npm", "run", "lint"], ["npm", "run", "build"], ["npm", "test"]):
                try:
                    res = subprocess.run(
                        cmd,
                        cwd=fn_dir,
                        capture_output=True,
                        text=True,
                        timeout=300,
                    )
                except subprocess.TimeoutExpired:
                    issues.append(f"{' '.join(cmd)} timed out after 300s")
                    break
                if res.returncode != 0:
                    issues.append(
                        f"{' '.join(cmd)} failed: {(res.stdout + res.stderr).strip()[:400]}"
                    )
                    break

    return (len(issues) == 0), issues


def _get_roadmap_diff(repo_root="."):
    """Return git diff text for ROADMAP.md against HEAD (or base branch)."""
    try:
        res = subprocess.run(
            ["git", "diff", "HEAD", "--", "ROADMAP.md"],
            cwd=repo_root,
            capture_output=True,
            text=True,
            timeout=15,
            check=False,
        )
        diff = res.stdout if res.returncode == 0 else ""
        if diff.strip():
            return diff
        for base in ("origin/main", "main"):
            res_base = subprocess.run(
                ["git", "diff", f"{base}...HEAD", "--", "ROADMAP.md"],
                cwd=repo_root,
                capture_output=True,
                text=True,
                timeout=15,
                check=False,
            )
            if res_base.returncode == 0 and res_base.stdout.strip():
                return res_base.stdout
    except (FileNotFoundError, subprocess.TimeoutExpired, OSError):
        return ""
    return ""


def verify_roadmap_reconciliation(
    approved_results,
    reconcile_result,
    repo_root=".",
    require_roadmap_update=True,
    diff_text=None,
):
    """Deterministically verify ROADMAP.md was updated for approved tasks."""
    issues = []
    if not isinstance(reconcile_result, dict) or \
            reconcile_result.get("reconciled") is not True:
        return False, ["Reconciler did not report reconciled=True."]

    if not require_roadmap_update:
        return True, []

    active_diff = _get_roadmap_diff(repo_root) if diff_text is None else diff_text
    if not isinstance(active_diff, str) or not active_diff.strip():
        return False, [
            "ROADMAP.md was not modified. Mark each completed item '- [x]' "
            "with its issue link in ROADMAP.md before opening the PR."
        ]

    roadmap_path = os.path.join(repo_root, "ROADMAP.md")
    roadmap_text = ""
    if os.path.isfile(roadmap_path):
        with open(roadmap_path, "r", encoding="utf-8") as f:
            roadmap_text = f.read()

    issue_numbers = [
        item.get("issue_number")
        for item in (approved_results or [])
        if isinstance(item, dict) and isinstance(item.get("issue_number"), int)
        and not isinstance(item.get("issue_number"), bool)
    ]

    if issue_numbers:
        for num in dict.fromkeys(issue_numbers):
            unchecked_pat = re.compile(
                rf"^\s*[-*]\s+\[\s\]\s+.*(?:#{num}\b|issues/{num}\b)",
                re.IGNORECASE | re.MULTILINE,
            )
            checked_pat = re.compile(
                rf"^\s*[-*]\s+\[[xX]\]\s+.*(?:#{num}\b|issues/{num}\b)",
                re.IGNORECASE | re.MULTILINE,
            )
            if roadmap_text and unchecked_pat.search(roadmap_text):
                issues.append(
                    f"ROADMAP.md still has an unchecked '- [ ]' item for "
                    f"issue #{num}."
                )
            if roadmap_text and not checked_pat.search(roadmap_text):
                issues.append(
                    f"ROADMAP.md does not contain a checked '- [x]' entry "
                    f"referencing issue #{num}."
                )
            elif not roadmap_text and not re.search(
                rf"^\+.*\[[xX]\].*(?:#{num}\b|issues/{num}\b)",
                active_diff,
                re.IGNORECASE | re.MULTILINE,
            ):
                issues.append(
                    f"ROADMAP.md diff does not contain a newly checked '- [x]' "
                    f"entry referencing issue #{num}."
                )
    else:
        if not re.search(r"^\+.*\[[xX]\]", active_diff, re.MULTILINE):
            issues.append(
                "ROADMAP.md diff does not contain a newly checked '- [x]' item."
            )

    return (len(issues) == 0), issues


# -----------------------------------------------------------------------------
# Main Async Pipeline
# -----------------------------------------------------------------------------
async def run_pipeline():
    global effective_budget_profile, downshifted_for_budget, max_iterations
    start_time = time.time()
    log(
        f"Starting Software Factory pipeline: mode={mode}, stages={stages}, "
        f"max_parallel={max_parallel}, max_iterations={max_iterations}, "
        f"auto_ideate={auto_ideate}, model_tiering={model_tiering}, "
        f"budget_profile={budget_profile}, weekly_run_limit={weekly_run_limit}, "
        f"dry_run={dry_run}, resume={resume_run}, focus='{focus}'"
    )

    budget_status = resolve_effective_budget_profile()
    effective_budget_profile = budget_status["effective_profile"]
    downshifted_for_budget = budget_status["downshifted"]
    if downshifted_for_budget:
        max_iterations = 1
    log(format_budget_preflight(budget_status))
    if not _AGENTS_STUBBED:
        is_fresh, behind = check_branch_freshness()
        if not is_fresh:
            log(
                f"Branch hygiene warning: HEAD is {behind} commit(s) behind "
                "origin/main. Consider rebasing/pulling before Maker runs."
            )

    if not dry_run and not budget_status["allowed"]:
        log(
            "Weekly budget guard reached "
            f"({budget_status['utilization_pct']}% of rolling 7-day cap). "
            "Skipping agent execution to preserve remaining weekly budget/credits."
        )
        return

    persisted = load_run_state() if os.path.exists(STATE_FILE) else None
    if persisted:
        resume_pending_pull_requests(
            persisted,
            resume_run,
            sync_git=(not dry_run and not _AGENTS_STUBBED),
        )

    loaded = persisted if resume_run else None
    state = select_initial_state(
        loaded, resume_run, max_iterations, consecutive_failure_limit
    )
    if state.get("iteration", 0) > 0:
        log(f"Resuming unfinished run state at iteration {state['iteration']}/{max_iterations}.")
    consecutive_failures = state.get("consecutive_failures", 0)
    iteration = state.get("iteration", 0)
    total_items_attempted = 0
    total_items_completed = 0
    total_items_failed = 0
    failure_reason_counts = {}
    circuit_breaker_tripped = False
    if not dry_run:
        save_run_state(state)

    ui_runtime_available = True
    if not _AGENTS_STUBBED and stages != "ideate":
        runtimes = detect_available_flutter_runtimes()
        ui_runtime_available = bool(runtimes)
        if ui_runtime_available:
            names = [r.get("name") or r.get("id") for r in runtimes[:3]]
            log(f"Detected Flutter UI runtime(s): {names}")
        else:
            log(
                "No running/attached Flutter simulator, emulator, or desktop "
                "runtime detected; Triage will steer to non-UI tasks (and will "
                "not label UI issues 'blocked')."
            )

    async def _run_ideation_phase(curr_iter):
        phase(f"Iteration {curr_iter} - 1. Ideation & Backlog Discovery")
        ext_context = load_external_context()
        if ext_context:
            log(f"Ingested external context signals: {list(ext_context.keys())}")

        ideation_branch_rule = (
            "If you record new items to ROADMAP.md in standalone 'ideate' mode "
            "and mode='autonomous', commit ROADMAP.md on a dedicated "
            "`docs/ideation-...` branch and open a PR rather than leaving "
            "`main` dirty."
            if stages == "ideate" else
            "Do NOT leave uncommitted edits to ROADMAP.md on `main` when "
            "entering implementation; record/link GitHub issues and only stage "
            "ROADMAP.md changes inside a feature or ideation branch."
        )
        ideation_agent = agent(
            prompt=f"""
You are the Software Factory Ideation Specialist for RealizeAlpha.
Analyze `PRODUCT.md`, `ROADMAP.md`, open GitHub issues (`gh issue list`), and any staged external context.
Discover candidate features, gaps, hotfixes, or optimizations aligning with the focus area.
Evaluate candidates strictly against the Software Factory Readiness Rubric (0-2 pts per dimension, >=6/8 required):
1. Scope & Boundaries (1-3 files preferred)
2. Testability (hermetic mocks without live credentials)
3. Safety Invariants (complies with all 7 safety invariants)
4. Code Ownership (clear existing ChangeNotifier store or widget)

External Context & Horizon Rules:
- High-velocity production crashes (from telemetry_crashes) take highest priority as accelerated hotfixes.
- End-user friction clusters (from user_feedback) guide targeted UI/UX candidates.
- Developer chat consensus (from developer_brief) guides architectural priorities.
- Guard against semantic duplicates of existing roadmap items or closed issues.
- Categorize proposals into current release horizon (matching focus or active milestone) vs future horizon (`future_horizon: true`).
- {ideation_branch_rule}
If dry_run is enabled, output candidates without modifying files or creating issues.
""",
            role="Ideation Specialist",
            model=role_model_for("ideation"),
        )

        context_snippet = json.dumps(ext_context, indent=2)[:2000] if ext_context else "None"
        ideation_prompt = f"""
Discover and rank roadmap candidates for focus area: '{focus}'.
Check if existing unreleased milestones have gaps or if new high-value features/hotfixes are ready for autonomous delivery.
Mode: {mode}, DryRun: {dry_run}.
Previously completed tasks in this factory run: {state.get('completed_tasks', [])}.
Staged External Context Signals:
{context_snippet}

Return JSON containing:
- proposed_items: array of objects with title, rationale, suggested_milestone, future_horizon (boolean), readiness_score (0-8)
- recorded_to_roadmap: boolean indicating whether items were added to ROADMAP.md
- summary: executive summary
"""
        ideation_schema = {
            "type": "object",
            "properties": {
                "proposed_items": {
                    "type": "array",
                    "items": {
                        "type": "object",
                        "properties": {
                            "title": {"type": "string"},
                            "rationale": {"type": "string"},
                            "suggested_milestone": {"type": "string"},
                            "future_horizon": {"type": "boolean"},
                            "readiness_score": {"type": "integer"}
                        },
                        "required": ["title", "readiness_score"]
                    }
                },
                "recorded_to_roadmap": {"type": "boolean"},
                "summary": {"type": "string"}
            },
            "required": ["proposed_items", "recorded_to_roadmap"]
        }

        ideation_result = await ideation_agent(ideation_prompt, ideation_schema)
        del ideation_agent
        log(f"Ideation Phase complete: {ideation_result.get('summary', 'Items evaluated')}")
        return ideation_result

    async def _run_triage_phase(curr_iter):
        phase(f"Iteration {curr_iter} - 2. Triage & Partition")
        ui_constraint = (
            "A local Flutter UI runtime is attached; UI and non-UI tasks are both eligible."
            if ui_runtime_available else
            "NO local Flutter simulator, emulator, or desktop runtime is attached. "
            "Select ONLY non-UI tasks (backend Cloud Functions, services, models, "
            "unit tests, or docs—do NOT select lib/widgets/, lib/screens/, "
            "lib/pages/, ios/, or android/ tasks)."
        )
        triage_prompt = f"""
You are the Software Factory Triage Coordinator for RealizeAlpha.
Inspect ROADMAP.md and open GitHub issues (using git/gh tools).
Identify up to {1 if stages == "single" else max_parallel} actionable, unchecked ('- [ ]') items from ROADMAP.md.
Focus area: '{focus}' (if specified).
Exclude completed or failed/rejected tasks in this run: {state.get('completed_tasks', []) + state.get('failed_tasks', [])}.
Never select an issue carrying the GitHub label 'blocked'. Leave it open and
exclude it from this run until a human resolves the blocker and removes that
label.
{ui_constraint}

Crucial rule: The tasks must have DISJOINT file ownership (i.e. no two tasks touch the same store, service, or widget file) so they can execute safely in parallel without merge conflicts.

Return your plan as JSON matching the schema with:
- items: array of objects containing issue_number, title, target_files, acceptance_criteria, safety_invariants
- rationale: why these items were selected
"""
        triage_schema = {
            "type": "object",
            "properties": {
                "items": {
                    "type": "array",
                    "items": {
                        "type": "object",
                        "properties": {
                            "issue_number": {"type": "integer"},
                            "title": {"type": "string"},
                            "target_files": {"type": "array", "items": {"type": "string"}},
                            "acceptance_criteria": {"type": "array", "items": {"type": "string"}},
                            "safety_invariants": {"type": "array", "items": {"type": "string"}}
                        },
                        "required": ["title", "target_files", "acceptance_criteria"]
                    }
                },
                "rationale": {"type": "string"}
            },
            "required": ["items", "rationale"]
        }

        triage_agent = agent(
            prompt="You are a senior software architect specializing in repository triage and task decomposition.",
            role="Triage Architect",
            model=role_model_for("triage"),
        )
        plan = await triage_agent(triage_prompt, triage_schema)
        del triage_agent

        if not isinstance(plan, dict):
            raise RuntimeError("Invalid triage plan: expected an object")
        selected = plan.get("items", [])
        task_limit = 1 if stages == "single" else max_parallel
        validation_error = task_plan_error(selected, task_limit)
        if validation_error:
            raise RuntimeError(f"Invalid triage plan: {validation_error}")
        log(f"Triage selected {len(selected)} task(s): {[item.get('title') for item in selected]}")
        log(f"Triage rationale: {plan.get('rationale')}")
        return selected

    while iteration < max_iterations:
        iteration += 1
        state["iteration"] = iteration
        if not dry_run:
            save_run_state(state)
        log(f"--- Software Factory Cycle Iteration {iteration}/{max_iterations} ---")

        # ==============================================================================
        # Phase 1: Ideation & Factory Rubric Scoring
        # ==============================================================================
        if stages == "ideate" or (stages == "full" and auto_ideate is True):
            await _run_ideation_phase(iteration)
            if stages == "ideate":
                log("Ideate-only stage requested. Ending pipeline.")
                break

        # ==============================================================================
        # Phase 2: Triage & Disjoint Task Partitioning
        # ==============================================================================
        items = await _run_triage_phase(iteration)
        if not items and stages == "full" and auto_ideate == "when_empty":
            log("No actionable tasks found in backlog; triggering auto_ideate='when_empty' discovery.")
            await _run_ideation_phase(iteration)
            items = await _run_triage_phase(iteration)

        if not ui_runtime_available and items:
            non_ui_items = [
                item for item in items
                if not task_requires_visual_validation(item.get("target_files", []))
            ]
            if len(non_ui_items) != len(items):
                skipped_titles = [
                    item.get("title") for item in items if item not in non_ui_items
                ]
                log(
                    "Filtered out UI task(s) because no Flutter UI runtime is "
                    f"available locally (not marked blocked): {skipped_titles}"
                )
            items = non_ui_items

        if not items:
            log("No further actionable tasks identified in backlog. Concluding autonomous loop.")
            break

        # In Dry-Run mode, emit execution DAG and bypass file mutation and commits
        if dry_run:
            log("=== DRY-RUN SIMULATION EXECUTION DAG ===")
            for idx, item in enumerate(items, 1):
                targets = item.get("target_files", [])
                tests = infer_test_files(targets)
                log(f"Task {idx}: '{item.get('title')}' (#{item.get('issue_number')})")
                log(f"  Target Source Files: {targets}")
                log(f"  Companion Tests: {tests}")
                log(f"  Applicable Safety Invariants: {item.get('safety_invariants', [])}")
            log("Dry-run simulation completed. No files modified, no git commits created.")
            total_items_attempted += len(items)
            break

        # ==============================================================================
        # Phase 3: Staged Maker - Verifier - Critic Loop (Parallel or Sequential)
        # ==============================================================================
        phase(f"Iteration {iteration} - 3. Maker-Verifier-Critic Execution")

        async def execute_item_loop(task_item):
            title = task_item.get("title")
            issue_no = task_item.get("issue_number")
            targets = task_item.get("target_files", [])
            criteria = task_item.get("acceptance_criteria", [])
            invariants = task_item.get("safety_invariants", [])
            suggested_tests = infer_test_files(targets)
            require_visual_validation = task_requires_visual_validation(targets)

            log(f"Starting Maker for: {title} (#{issue_no})")
            if suggested_tests:
                log(f"Impact-mapped companion test files: {suggested_tests}")
            if require_visual_validation:
                log("UI task: running-app test and screenshot evidence are required.")

            use_shared_worktree = max_parallel > 1 and len(items) > 1
            workspace_mode = "share" if use_shared_worktree else "inherit"
            task_branch = slugify_task(title, issue_no)
            pre_dirty = set() if use_shared_worktree else capture_dirty_paths()
            snapshot_paths = list(targets) + list(suggested_tests)
            task_snapshot = None if use_shared_worktree else snapshot_task_files(
                snapshot_paths
            )
            specialist = specialist_type_for_targets(targets)

            branch_instruction = (
                f"Create/checkout local branch '{task_branch}' in your shared "
                "worktree, and commit your verified code and tests on that branch "
                "(do NOT edit shared ROADMAP.md or CHANGELOG.md)."
                if use_shared_worktree else
                "Leave your verified changes in the working tree for Critic audit."
            )
            specialist_instruction = ""
            if any(p.endswith("firestore.rules") for p in targets) and not specialist:
                specialist_instruction += (
                    "\n- Delegate Firestore rules edits to the "
                    "`firestore-rules-author` subagent."
                )
            if require_visual_validation:
                specialist_instruction += (
                    "\n- For UI widgets, verify spoken `Semantics(label: ...)` "
                    "and narrow 320px-360px layouts (or run `flutter_a11y_agent`)."
                )

            maker_kwargs = {
                "prompt": f"""
You are an expert Flutter/Dart and Firebase Cloud Functions software engineer working on RealizeAlpha.
Your task: Implement '{title}' (Issue #{issue_no}).
Target files: {targets}
Companion test candidates: {suggested_tests}
Acceptance criteria:
{json.dumps(criteria, indent=2)}

Safety invariants to uphold:
{json.dumps(invariants, indent=2)}

Instructions:
1. Inspect existing code and write the complete, minimal implementation.{specialist_instruction}
2. Add or update focused unit and widget tests (prioritize companion test files).
3. For UI or user-visible flow changes, start the actual app on an available
   simulator/emulator/device (using Demo Mode or Paper Mode — never live
   brokerage orders or credentials), exercise the changed flow, and capture at
   least one non-empty screenshot file for each important changed state. Store
   screenshots under an untracked artifact/scratch path (do NOT commit or stage
   generated evidence). A short video is optional when it communicates an
   interaction better than screenshots. Review the running UI for usability,
   accessibility, balance masking, clear loading/empty/error states, and
   narrow-screen layout. Make small, directly relevant UI/UX improvements when
   they clearly help; report when no further improvement is warranted.
4. Run the self-healing gate:
   - For Flutter: `dart format --output=none --set-exit-if-changed .`, `flutter analyze --no-fatal-infos`, and `flutter test test/<test_file>.dart`
   - For Functions: `npm run lint`, `npm run build`, `npm test` in `src/robinhood_options_mobile/functions/`
5. If errors occur, diagnose and repair (up to 3 attempts).
6. If blocked by a human approval, permission gate, or external prerequisite
   on the issue itself, do not retry or work around it. Add the `blocked` label
   only if missing, keep the issue open, and do not claim success.
   IMPORTANT: Never apply the GitHub `blocked` label merely because a local
   simulator/device runtime is missing or unbooted.
7. {branch_instruction}
8. Call finish with your implementation summary, verification results, and
   visual-validation details. For non-UI changes, mark visual validation
   not applicable and explain why.
""",
                "role": f"Maker: {title[:24]}",
                "workspace": workspace_mode,
                "model": role_model_for(
                    "maker",
                    task_size=task_item.get("size") or task_item.get("complexity"),
                ),
            }
            if specialist:
                maker_kwargs["type_name"] = specialist

            maker_schema = {
                "type": "object",
                "properties": {
                    "success": {"type": "boolean"},
                    "summary": {"type": "string"},
                    "visual_validation": {
                        "type": "object",
                        "properties": {
                            "app_launched": {"type": "boolean"},
                            "runtime": {"type": "string"},
                            "screenshots": {
                                "type": "array",
                                "items": {"type": "string"},
                            },
                            "video": {"type": "string"},
                            "ux_review": {"type": "string"},
                        },
                        "required": [
                            "app_launched",
                            "runtime",
                            "screenshots",
                            "video",
                            "ux_review",
                        ],
                    },
                },
                "required": ["success", "summary", "visual_validation"],
            }

            critic_schema = {
                "type": "object",
                "properties": {
                    "approved": {"type": "boolean"},
                    "invariants": {
                        "type": "object",
                        "properties": {
                            "zero_plaintext_credentials": {"type": "boolean"},
                            "feature_access_precedence": {"type": "boolean"},
                            "trading_safeguards": {"type": "boolean"},
                            "balance_visibility_privacy": {"type": "boolean"},
                            "backend_security_complexity": {"type": "boolean"},
                            "accessibility_ui_polish": {"type": "boolean"},
                            "visual_validation": {"type": "boolean"},
                            "zero_compile_errors_integrity": {"type": "boolean"}
                        },
                        "required": list(CRITIC_INVARIANTS),
                    },
                    "blocking_issues": {"type": "array", "items": {"type": "string"}},
                    "audit_notes": {"type": "string"}
                },
                "required": ["approved", "invariants", "blocking_issues"]
            }

            diff_scope = (
                f"git diff HEAD...{task_branch}"
                if use_shared_worktree else "git diff"
            )

            def _rollback_failed_task():
                if task_snapshot is not None:
                    reverted = rollback_task_files(task_snapshot)
                    cleaned = cleanup_unexpected_task_files(
                        pre_dirty, snapshot_paths
                    )
                    log(
                        f"Rolled back '{title}': {len(reverted)} target(s), "
                        f"{len(cleaned)} unexpected file(s)."
                    )
                else:
                    if not _AGENTS_STUBBED:
                        subprocess.run(
                            ["git", "branch", "-D", task_branch],
                            capture_output=True,
                            text=True,
                        )
                    log(
                        f"Task '{title}' failed verification/critique "
                        f"(shared worktree branch '{task_branch}' discarded)."
                    )

            maker = agent(**maker_kwargs)
            try:
                maker_result = await maker(
                    "Implement the feature and verify all tests pass cleanly.",
                    maker_schema,
                )

                if not isinstance(maker_result, dict) or \
                        maker_result.get("success") is not True:
                    _rollback_failed_task()
                    return {
                        "title": title,
                        "issue_number": issue_no,
                        "branch": task_branch if use_shared_worktree else None,
                        "require_visual_validation": require_visual_validation,
                        "maker_result": maker_result,
                        "critic_result": {
                            "approved": False,
                            "invariants": {},
                            "blocking_issues": [
                                "Maker did not report successful verification."
                            ],
                        },
                    }

                run_host_cmds = (not _AGENTS_STUBBED and not dry_run)
                host_ok, host_issues = verify_maker_outputs(
                    maker_result,
                    targets,
                    suggested_tests,
                    require_visual_validation,
                    run_commands=run_host_cmds,
                )

                # Capture bounded diff for token-efficient diff-only Critic audit.
                diff_text = ""
                if not _AGENTS_STUBBED and targets:
                    try:
                        dres = subprocess.run(
                            ["git", "diff", "--", *targets],
                            capture_output=True,
                            text=True,
                            timeout=15,
                            check=False,
                        )
                        if dres.returncode == 0:
                            diff_text = dres.stdout or ""
                    except Exception:
                        diff_text = ""

                critic = agent(
                    prompt=build_critic_diff_prompt(
                        title=title,
                        criteria=criteria,
                        target_files=targets,
                        diff_text=diff_text,
                        require_visual_validation=require_visual_validation,
                    ),
                    role=f"Critic: {title[:24]}",
                    model=role_model_for("critic"),
                )
                critic_result = await critic(
                    "Review the changes and return your structured audit verdict.",
                    critic_schema,
                )

                approved_now = host_ok and task_is_approved(
                    maker_result, critic_result, require_visual_validation
                )

                # 1-turn bounded Critic/Host -> Maker remediation loop
                if not approved_now:
                    critic_blockers = (
                        critic_result.get("blocking_issues", [])
                        if isinstance(critic_result, dict) else []
                    )
                    combined_issues = list(host_issues) + list(critic_blockers)
                    if not combined_issues:
                        combined_issues = [
                            "One or more Critic invariant checks returned False."
                        ]
                    log(
                        f"Attempting 1 bounded remediation turn for '{title}' "
                        f"on issues: {combined_issues}"
                    )
                    maker_result = await maker(
                        "Fix these host verification / Critic blocking issues "
                        "and re-run your checks:\n"
                        + json.dumps(combined_issues, indent=2),
                        maker_schema,
                    )
                    host_ok, host_issues = verify_maker_outputs(
                        maker_result,
                        targets,
                        suggested_tests,
                        require_visual_validation,
                        run_commands=run_host_cmds,
                    )
                    if isinstance(maker_result, dict) and \
                            maker_result.get("success") is True:
                        critic_result = await critic(
                            "Re-audit the updated diff after Maker remediation.",
                            critic_schema,
                        )
                    else:
                        critic_result = {
                            "approved": False,
                            "invariants": {},
                            "blocking_issues": [
                                "Maker remediation did not succeed."
                            ],
                        }
                del critic
            finally:
                del maker

            if not host_ok or not task_is_approved(
                maker_result, critic_result, require_visual_validation
            ):
                if host_issues and isinstance(critic_result, dict):
                    existing = list(critic_result.get("blocking_issues", []))
                    critic_result["blocking_issues"] = existing + host_issues
                _rollback_failed_task()

            return {
                "title": title,
                "issue_number": issue_no,
                "branch": task_branch if use_shared_worktree else None,
                "require_visual_validation": require_visual_validation,
                "maker_result": maker_result,
                "critic_result": critic_result,
            }

        # Execute tasks concurrently or sequentially
        total_items_attempted += len(items)
        if len(items) > 1 and max_parallel > 1:
            results = await parallel(items, execute_item_loop)
        else:
            results = await pipeline(items, execute_item_loop)

        # Check approval results
        iteration_successes = 0
        for res in results:
            approved = task_is_approved(
                res.get("maker_result"),
                res.get("critic_result"),
                res.get("require_visual_validation", False),
            )
            issue_id = res.get("issue_number")
            if approved:
                iteration_successes += 1
                total_items_completed += 1
                if res.get("title") and res["title"] not in state["verified_titles"]:
                    state["verified_titles"].append(res["title"])
                if issue_id and issue_id not in state["completed_tasks"]:
                    state["completed_tasks"].append(issue_id)
            else:
                total_items_failed += 1
                critic_blockers = (
                    (res.get("critic_result") or {}).get("blocking_issues")
                    if isinstance(res.get("critic_result"), dict)
                    else []
                )
                reason_key = classify_failure_reason(critic_blockers)
                failure_reason_counts[reason_key] = (
                    failure_reason_counts.get(reason_key, 0) + 1
                )
                if issue_id and issue_id not in state["failed_tasks"]:
                    state["failed_tasks"].append(issue_id)

        save_run_state(state)

        # Circuit breaker logic
        if iteration_successes == 0 and len(results) > 0:
            consecutive_failures += 1
            state["consecutive_failures"] = consecutive_failures
            save_run_state(state)
            log(f"Warning: All tasks in iteration {iteration} failed critic review ({consecutive_failures}/{consecutive_failure_limit}).")
            if consecutive_failures >= consecutive_failure_limit:
                circuit_breaker_tripped = True
                log(f"Circuit Breaker Tripped: {consecutive_failures} consecutive failed iterations. Halting autonomous loop to protect repository stability.")
                break
        else:
            consecutive_failures = 0
            state["consecutive_failures"] = 0
            save_run_state(state)

        # ==============================================================================
        # Phase 4: Documentation & Roadmap Reconciliation
        # ==============================================================================
        approved_results = [
            r for r in results
            if task_is_approved(
                r.get("maker_result"),
                r.get("critic_result"),
                r.get("require_visual_validation", False),
            )
        ]
        if approved_results:
            phase(f"Iteration {iteration} - 4. Reconcile Documentation & Roadmap")

            multi_branch = any(r.get("branch") for r in approved_results)
            roadmap_rule = (
                "1. `ROADMAP.md` & `CHANGELOG.md`: Multiple parallel task "
                "branches are present. Bundle the approved task branches into "
                "a single integration branch/PR and mark every completed item "
                "'- [x]' with its issue link in `ROADMAP.md` (adding a concise "
                "entry under the active milestone if not yet listed) and add "
                "`CHANGELOG.md` entries under `## [Unreleased]` so `ROADMAP.md` "
                "is updated when the PR lands."
                if multi_branch else
                "1. `ROADMAP.md`: Mark the verified item complete ('- [x]') with "
                "its issue link (if not yet listed under the active milestone, "
                "add a concise '- [x]' entry with its issue link), keep "
                "'Key Highlights' <= 5 and 'Completed Features' bounded, and "
                "reconcile Quick Stats. Because this ships inside the feature "
                "PR, `main` stays unchecked until the human merges the PR and "
                "updates atomically on merge.\n"
                "2. `CHANGELOG.md`: Add categorized entries ('Added', 'Changed', 'Fixed') "
                "under `## [Unreleased]`. Never edit `pubspec.yaml` (automated "
                "TestFlight version cutting is owned by `release_planner.py` in `cd.yml` "
                "after PRs merge to `main`)."
            )
            reconciler = agent(
                prompt=f"""
You are the RealizeAlpha Documentation & Roadmap Reconciler.
Given the verified implementations, update:
{roadmap_rule}
3. `PRODUCT.md` and `docs/`: Document new capabilities or architecture as needed.
4. Run `dart format .` and verify formatting.
5. Do not return `reconciled: true` until `ROADMAP.md` has been edited on disk
   with checked `- [x]` entry/entries for every completed item.
""",
                role="Docs & Roadmap Reconciler",
                model=role_model_for("reconciler"),
            )

            reconcile_schema = {
                "type": "object",
                "properties": {
                    "reconciled": {"type": "boolean"},
                    "summary": {"type": "string"},
                },
                "required": ["reconciled"],
            }
            reconcile_result = await reconciler(
                f"Reconcile documentation and roadmap for completed items: {json.dumps(approved_results, indent=2)}",
                reconcile_schema,
            )

            run_host_roadmap_check = (not _AGENTS_STUBBED and not dry_run)
            reconcile_ok, reconcile_issues = verify_roadmap_reconciliation(
                approved_results,
                reconcile_result,
                require_roadmap_update=run_host_roadmap_check,
            )
            if not reconcile_ok:
                log(
                    "Roadmap reconciliation gate failed; attempting 1 bounded "
                    f"remediation turn for issues: {reconcile_issues}"
                )
                reconcile_result = await reconciler(
                    "Fix these roadmap/documentation reconciliation issues "
                    "and ensure ROADMAP.md is updated on disk with checked "
                    "'- [x]' entries before returning reconciled=true:\n"
                    + json.dumps(reconcile_issues, indent=2),
                    reconcile_schema,
                )
                reconcile_ok, reconcile_issues = verify_roadmap_reconciliation(
                    approved_results,
                    reconcile_result,
                    require_roadmap_update=run_host_roadmap_check,
                )
            del reconciler
            log(f"Reconciliation summary: {reconcile_result.get('summary')}")
            if not reconcile_ok:
                raise RuntimeError(
                    "ROADMAP.md reconciliation failed; refusing to open a PR "
                    f"with a stale roadmap: {reconcile_issues}"
                )

            # ==============================================================================
            # Phase 5: Feature Pull Request & Human Approval Gate
            # ==============================================================================
            phase(f"Iteration {iteration} - 5. Git & Release Readiness")

            if mode == "autonomous":
                lifecycle = agent(
                    prompt="""
You handle feature branch and pull request lifecycle in autonomous factory mode.
For each verified item (or bundled integration branch):
1. Verify `ROADMAP.md` (with the checked `- [x]` entry for each verified item)
   and any updated docs (`CHANGELOG.md`, `PRODUCT.md`, `docs/*.md`) are staged
   and committed alongside the feature code on the dedicated feature branch.
   Push only that branch. Never commit or stage generated screenshots.
2. Before opening the PR, confirm `ROADMAP.md` appears in
   `git diff --name-only <base>...HEAD`.
3. Open a PR against the default branch with acceptance, verification, and
   visual evidence. Include `Closes #<issue-num>` when applicable, but leave
   the issue open.
4. Add a verification comment and PR link to the issue. Never merge the PR or
   close the issue.
5. Return every created pull request number in `pull_request_numbers`.
The human reviews and merges the PR. That merge is the sole approval gate. The
factory pauses here and verifies that all pending PRs are merged (or handles
closed-unmerged rejections) before continuing on its next autonomous invocation.
""",
                    role="Lifecycle Manager",
                    model=role_model_for("lifecycle"),
                )
                lifecycle_result = await lifecycle(
                    f"Create feature PRs for verified items: {json.dumps(approved_results, indent=2)}",
                    {
                        "type": "object",
                        "properties": {
                            "completed": {"type": "boolean"},
                            "details": {"type": "string"},
                            "pull_request_numbers": {
                                "type": "array",
                                "items": {"type": "integer"},
                            },
                        },
                        "required": [
                            "completed", "details", "pull_request_numbers"
                        ],
                    }
                )
                del lifecycle
                log(f"Lifecycle result: {lifecycle_result.get('details')}")
                pull_request_numbers = lifecycle_result.get(
                    "pull_request_numbers"
                )
                if not lifecycle_result.get("completed") or not isinstance(
                        pull_request_numbers, list) or not pull_request_numbers:
                    raise RuntimeError(
                        "Feature PR creation was not confirmed; stopping before "
                        "the next factory iteration."
                    )
                if any(
                        isinstance(number, bool) or not isinstance(number, int)
                        or number < 1
                        for number in pull_request_numbers):
                    raise RuntimeError(
                        "Lifecycle returned invalid pull request numbers."
                    )
                unique_prs = sorted(set(pull_request_numbers))
                issue_ids = [
                    r.get("issue_number") for r in approved_results
                    if isinstance(r.get("issue_number"), int)
                ]
                state["pending_prs"] = unique_prs
                state["pending_pr_issues"] = {
                    str(pr_num): issue_ids for pr_num in unique_prs
                }
                save_run_state(state)
                log(
                    "Factory paused for human review and merge of PR(s) "
                    f"{state['pending_prs']}. The next autonomous invocation "
                    "will verify their merge/rejection status before continuing."
                )
                break
            else:
                log(
                    "Interactive mode: branch publication and PR creation are "
                    "held for explicit user confirmation."
                )
                break

    duration_sec = round(time.time() - start_time, 2)
    summary_entry = {
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "mode": mode,
        "stages": stages,
        "dry_run": dry_run,
        "focus": focus,
        "budget_profile": effective_budget_profile,
        "requested_budget_profile": budget_profile,
        "downshifted_for_budget": downshifted_for_budget,
        "weekly_run_limit": weekly_run_limit,
        "weekly_weight_limit": weekly_weight_limit,
        "estimated_cost_units": estimate_run_weight(
            iterations=max(1, iteration),
            profile=effective_budget_profile,
        ),
        "release_cadence": release_cadence,
        "release_threshold": release_threshold,
        "duration_seconds": duration_sec,
        "iterations_completed": iteration,
        "items_attempted": total_items_attempted,
        "items_completed": total_items_completed,
        "items_failed": total_items_failed,
        "failure_reasons": failure_reason_counts,
        "circuit_breaker_tripped": circuit_breaker_tripped
    }
    if dry_run:
        log("Dry-run: metrics ledger not updated.")
    else:
        record_factory_metrics(summary_entry)

    if summary_out:
        try:
            summary_dir = os.path.dirname(os.path.abspath(summary_out))
            os.makedirs(summary_dir, exist_ok=True)
            with open(summary_out, "w", encoding="utf-8") as f:
                json.dump(summary_entry, f, indent=2)
        except OSError as e:
            log(f"Warning: Unable to write summary file {summary_out}: {e}")

    log(f"Software Factory finished in {duration_sec}s. Completed: {state.get('completed_tasks')}, Failed: {state.get('failed_tasks')}, CircuitBreaker: {circuit_breaker_tripped}.")


def main(argv=None):
    """Entry point for CLI and run_workflow execution."""
    if _INJECTED_ARGS is not None:
        params = _INJECTED_ARGS
    else:
        argv = sys.argv[1:] if argv is None else argv
        params = parse_cli_args(argv)

    if params.get("show_metrics"):
        scripts_dir = os.path.dirname(os.path.abspath(__file__))
        if scripts_dir not in sys.path:
            sys.path.insert(0, scripts_dir)
        import metrics_summary
        metrics_summary.main([a for a in (argv or []) if a not in ("--metrics", "--show-metrics")])
        return

    configure(params)
    if _AGENTS_STUBBED:
        log("Standalone mode: agents are stubbed; ideation, rubric scores and the "
            "execution DAG are only produced under run_workflow.")
    try:
        asyncio.get_running_loop()
    except RuntimeError:
        asyncio.run(run_pipeline())
        return
    raise RuntimeError(
        "factory_pipeline.py cannot call asyncio.run() inside a running event "
        "loop. Under run_workflow, pass "
        "ScriptPath='.github/skills/software-factory/scripts/factory_workflow.py' "
        "so run_pipeline() is awaited directly."
    )


# Run only when executed (CLI or run_workflow), never on plain import.
if __name__ == "__main__" or _INJECTED_ARGS is not None:
    main()
