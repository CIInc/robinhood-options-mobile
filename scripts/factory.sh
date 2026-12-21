#!/usr/bin/env bash
# ==============================================================================
# factory.sh — RealizeAlpha Software Factory Developer CLI
#
# Thin wrapper around the software factory scripts for local use: dry-runs,
# autonomous/interactive runs, external context validation, metrics, and
# run-state reset.
#
# Note: when run outside Antigravity's run_workflow, agents are stubbed, so
# dry-run/run exercise the control flow and context loading only.
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

cd "${REPO_ROOT}"

FACTORY_PY=".github/skills/software-factory/scripts/factory_pipeline.py"
CONTEXT_PY=".agents/context/scripts/validate_context.py"

usage() {
    cat <<EOF
Usage: ./scripts/factory.sh <command> [options]

Commands:
    dry-run [focus]              Simulate a cycle without writing files, state, or metrics.
    run [focus] [iterations] [--fresh|--resume] [--budget-profile=eco|balanced|max] [--weekly-run-limit=N]
                                 Run the autonomous loop (default: 3 iterations);
                                 resumes unfinished state automatically. Stops at each
                                 feature PR and continues on the next run after it is merged.
    interactive [focus]          Run one interactive iteration with user checkpoints.
    context check                Validate context templates and staged files (schema + PII).
    context sample [stream]      Generate a mock context file (telemetry|feedback|brief|calendar|all).
    metrics [--ascii] [--limit N] Show the metrics dashboard (Markdown by default).
    release-plan [--force] [--bump=auto|patch|minor]
                                 Preview TestFlight PR cohort grouping & version plan.
    reset [--force-unlock]       Clear .agents/.factory_run_state.json. With --force-unlock,
                                 also remove a stale .git/index.lock if no git process is running.
    help                         Show this help.

Examples:
    ./scripts/factory.sh dry-run "agentic trading"
    ./scripts/factory.sh run "portfolio greeks" 2
    ./scripts/factory.sh run "portfolio greeks" 2 --fresh
    ./scripts/factory.sh run "portfolio greeks" 1 --budget-profile=eco --weekly-run-limit=5
    ./scripts/factory.sh metrics --ascii
    ./scripts/factory.sh context sample telemetry
EOF
}

CMD="${1:-help}"
shift || true

case "${CMD}" in
    dry-run)
        ARGS=(--mode=autonomous --stages=ideate --dry-run)
        if [ -n "${1:-}" ]; then
            ARGS+=("--focus=${1}")
        fi
        echo "==> Running Software Factory simulation (dry-run)..."
        python3 "${FACTORY_PY}" "${ARGS[@]}"
        ;;

    run)
        POSITIONAL_ARGS=()
        RUN_MODE_ARGS=()
        for arg in "$@"; do
            case "${arg}" in
                --fresh|--no-resume)
                    RUN_MODE_ARGS+=(--fresh)
                    ;;
                --resume)
                    RUN_MODE_ARGS+=(--resume)
                    ;;
                --approve-merged-prs)
                    echo "--approve-merged-prs is no longer supported; the human PR merge is the approval gate." >&2
                    exit 2
                    ;;
                --auto-ideate=*|--model-tiering=*|--budget-profile=*|--weekly-run-limit=*|--weekly-weight-limit=*|--config=*)
                    RUN_MODE_ARGS+=("${arg}")
                    ;;
                *)
                    POSITIONAL_ARGS+=("${arg}")
                    ;;
            esac
        done

        FOCUS="${POSITIONAL_ARGS[0]:-}"
        ITERS="${POSITIONAL_ARGS[1]:-3}"
        ARGS=(--mode=autonomous --stages=full "--max-iterations=${ITERS}")
        if [ -n "${FOCUS}" ]; then
            ARGS+=("--focus=${FOCUS}")
        fi
        if [ "${#RUN_MODE_ARGS[@]}" -gt 0 ]; then
            ARGS+=("${RUN_MODE_ARGS[@]}")
        fi
        echo "==> Launching autonomous factory loop (${ITERS} iterations)..."
        python3 "${FACTORY_PY}" "${ARGS[@]}"
        ;;

    interactive)
        ARGS=(--mode=interactive --stages=full --max-iterations=1)
        if [ -n "${1:-}" ]; then
            ARGS+=("--focus=${1}")
        fi
        echo "==> Launching interactive factory task..."
        python3 "${FACTORY_PY}" "${ARGS[@]}"
        ;;

    context)
        SUBCMD="${1:-check}"
        case "${SUBCMD}" in
            check|validate)
                echo "==> Validating external context schemas and Zero-PII invariant..."
                python3 "${CONTEXT_PY}" --check-templates --check-staged
                ;;
            sample|generate)
                STREAM="${2:-all}"
                echo "==> Generating mock context sample (${STREAM})..."
                python3 "${CONTEXT_PY}" --generate-sample "${STREAM}"
                ;;
            *)
                echo "Unknown context subcommand: ${SUBCMD}. Use 'check' or 'sample'." >&2
                exit 1
                ;;
        esac
        ;;

    metrics)
        MARGS=()
        for a in "$@"; do
            if [ "${a}" = "--ascii" ]; then
                MARGS+=(--format ascii)
            else
                MARGS+=("${a}")
            fi
        done
        python3 "${FACTORY_PY}" --metrics ${MARGS[@]+"${MARGS[@]}"}
        ;;

    release-plan)
        python3 "${SCRIPT_DIR}/../.github/skills/software-factory/scripts/release_planner.py" "$@"
        ;;

    reset)
        echo "==> Clearing Software Factory run state..."
        rm -f .agents/.factory_run_state.json
        if [ -f .git/index.lock ]; then
            if [ "${1:-}" = "--force-unlock" ]; then
                if pgrep -x git >/dev/null 2>&1; then
                    echo "!! A git process is running; refusing to remove .git/index.lock." >&2
                    exit 1
                fi
                rm -f .git/index.lock
                echo "==> Removed stale .git/index.lock."
            else
                echo "!! .git/index.lock exists. If no git command is running, re-run with --force-unlock." >&2
            fi
        fi
        echo "==> Run state cleared."
        ;;

    help|--help|-h)
        usage
        ;;

    *)
        echo "Unknown command: ${CMD}" >&2
        echo "" >&2
        usage
        exit 1
        ;;
esac
