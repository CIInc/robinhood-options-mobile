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
            whatsapp)
                WA_BRIDGE_DIR="${SCRIPT_DIR}/../.agents/context/scripts/whatsapp_bridge"
                WA_AUTH_DIR="${WHATSAPP_AUTH_DIR:-${HOME}/.config/realizealpha/whatsapp-bridge}"
                shift || true
                WA_CMD="${1:-help}"
                shift || true
                case "${WA_CMD}" in
                    install)
                        npm --prefix "${WA_BRIDGE_DIR}" install
                        if [ "$(uname -s)" = "Darwin" ] && command -v swiftc >/dev/null 2>&1; then
                            echo "==> Pre-compiling macOS Vision OCR helper..."
                            swiftc -O "${WA_BRIDGE_DIR}/ocr_image.swift" -o "${WA_BRIDGE_DIR}/ocr_image"
                        fi
                        ;;
                    pair|list-groups|listen)
                        node "${WA_BRIDGE_DIR}/bridge.mjs" "${WA_CMD}" "$@"
                        ;;
                    test)
                        node --test "${WA_BRIDGE_DIR}/bridge.test.mjs"
                        ;;
                    status)
                        echo "==> WhatsApp Bridge Status"
                        if [ -d "${WA_AUTH_DIR}/auth" ]; then
                            echo "  Auth dir:    present (${WA_AUTH_DIR}/auth)"
                        else
                            echo "  Auth dir:    missing (run 'factory.sh context whatsapp pair')"
                        fi
                        WA_PLIST_DST="${HOME}/Library/LaunchAgents/com.realizealpha.whatsapp-bridge.plist"
                        if launchctl list com.realizealpha.whatsapp-bridge >/dev/null 2>&1; then
                            echo "  launchd:     running"
                        elif [ -f "${WA_PLIST_DST}" ]; then
                            echo "  launchd:     installed (not running)"
                        else
                            echo "  launchd:     not installed"
                        fi
                        python3 - "${WA_AUTH_DIR}/state.json" "${SCRIPT_DIR}/../.agents/context/developer_brief.json" <<'PY'
from datetime import datetime, timezone
import json, os, sys
state_path, brief_path = sys.argv[1], sys.argv[2]
if os.path.isfile(state_path):
    with open(state_path, "r", encoding="utf-8") as f:
        s = json.load(f)
    print(f"  Last flush:  {s.get('last_flush_at') or 'never'} ({s.get('last_flush_count', 0)} msg)")
    print(f"  Total flush: {s.get('total_flushed', 0)} msg | seen IDs: {len(s.get('seen_ids', []))} | consecutive failures: {s.get('consecutive_failures', 0)}")
else:
    print("  State file:  not created yet")
if os.path.isfile(brief_path):
    with open(brief_path, "r", encoding="utf-8") as f:
        b = json.load(f)
    bd = b.get("brief_date", "")
    topics = len(b.get("topics", []))
    age_note = ""
    if bd:
        try:
            age_days = (datetime.now(timezone.utc).date() - datetime.fromisoformat(bd).date()).days
            age_note = f", {age_days}d old"
            if age_days >= 12:
                age_note += " [WARNING: nearing 14d staleness cutoff]"
        except ValueError:
            pass
    print(f"  Brief file:  {topics} topic(s), date={bd or 'unknown'}{age_note}")
else:
    print("  Brief file:  not created yet")
PY
                        if [ -f "${WA_AUTH_DIR}/bridge.err.log" ]; then
                            echo "  Recent errors (last 5 lines of bridge.err.log):"
                            tail -n 5 "${WA_AUTH_DIR}/bridge.err.log" | sed 's/^/    /'
                        fi
                        for logfile in "${WA_AUTH_DIR}/bridge.log" "${WA_AUTH_DIR}/bridge.err.log"; do
                            if [ -f "${logfile}" ]; then
                                log_bytes="$(wc -c < "${logfile}" | tr -d ' ')"
                                if [ "${log_bytes}" -gt 5242880 ]; then
                                    echo "  [WARNING] ${logfile} is $((log_bytes / 1048576)) MB (>5 MB); consider truncating/rotating it."
                                fi
                            fi
                        done
                        ;;
                    flush)
                        if pkill -USR1 -f "whatsapp_bridge/bridge.mjs"; then
                            echo "==> Sent SIGUSR1 to trigger immediate flush."
                        else
                            echo "No running whatsapp_bridge/bridge.mjs process found." >&2
                            exit 1
                        fi
                        ;;
                    service-install)
                        WA_GROUP_JID=""
                        WA_SUMMARIZER_CMD="${WHATSAPP_SUMMARIZER_CMD:-}"
                        WA_FLUSH_MIN="${WHATSAPP_FLUSH_INTERVAL_MIN:-60}"
                        WA_ENABLE_OCR="${WHATSAPP_ENABLE_IMAGE_OCR:-0}"
                        WA_OCR_CMD="${WHATSAPP_OCR_CMD:-}"
                        WA_ENABLE_DOC="${WHATSAPP_ENABLE_DOC_EXTRACT:-0}"
                        while [ "$#" -gt 0 ]; do
                            case "$1" in
                                --group-jid) WA_GROUP_JID="$2"; shift 2 ;;
                                --summarizer-cmd) WA_SUMMARIZER_CMD="$2"; shift 2 ;;
                                --flush-interval-min) WA_FLUSH_MIN="$2"; shift 2 ;;
                                --enable-image-ocr) WA_ENABLE_OCR="1"; shift ;;
                                --ocr-cmd) WA_OCR_CMD="$2"; shift 2 ;;
                                --enable-doc-extract) WA_ENABLE_DOC="1"; shift ;;
                                *) echo "Unknown flag for service-install: $1" >&2; exit 1 ;;
                            esac
                        done
                        if [ -z "${WA_GROUP_JID}" ]; then
                            echo "Error: --group-jid is required for service-install." >&2
                            exit 1
                        fi
                        WA_PLIST_SRC="${WA_BRIDGE_DIR}/com.realizealpha.whatsapp-bridge.plist.template"
                        WA_PLIST_DST="${HOME}/Library/LaunchAgents/com.realizealpha.whatsapp-bridge.plist"
                        WA_NODE_BIN="$(command -v node)"
                        WA_REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
                        mkdir -p "${HOME}/Library/LaunchAgents" "${WA_AUTH_DIR}"
                        python3 - "${WA_PLIST_SRC}" "${WA_PLIST_DST}" \
                            "${WA_NODE_BIN}" "${WA_REPO_ROOT}" "${WA_GROUP_JID}" \
                            "${WA_FLUSH_MIN}" "${WA_SUMMARIZER_CMD}" "${WA_ENABLE_OCR}" \
                            "${WA_OCR_CMD}" "${WA_ENABLE_DOC}" "${WA_AUTH_DIR}/auth" "${WA_AUTH_DIR}" <<'PY'
import html, sys
src, dst, node_bin, repo_dir, group_jid, flush_min, summarizer_cmd, enable_ocr, ocr_cmd, enable_doc, auth_dir, log_dir = sys.argv[1:]
with open(src, "r", encoding="utf-8") as f:
    tpl = f.read()
for k, v in {
    "__NODE_BIN__": node_bin,
    "__REPO_DIR__": repo_dir,
    "__GROUP_JID__": group_jid,
    "__FLUSH_INTERVAL_MIN__": flush_min,
    "__SUMMARIZER_CMD__": summarizer_cmd,
    "__ENABLE_IMAGE_OCR__": enable_ocr,
    "__OCR_CMD__": ocr_cmd,
    "__ENABLE_DOC_EXTRACT__": enable_doc,
    "__AUTH_DIR__": auth_dir,
    "__LOG_DIR__": log_dir,
}.items():
    tpl = tpl.replace(k, html.escape(v, quote=False))
with open(dst, "w", encoding="utf-8") as f:
    f.write(tpl)
PY
                        launchctl bootout "gui/$(id -u)/com.realizealpha.whatsapp-bridge" 2>/dev/null || true
                        launchctl bootstrap "gui/$(id -u)" "${WA_PLIST_DST}"
                        echo "==> Installed and started launchd agent: ${WA_PLIST_DST}"
                        echo "==> Logs: ${WA_AUTH_DIR}/bridge.log and ${WA_AUTH_DIR}/bridge.err.log"
                        ;;
                    service-uninstall)
                        WA_PLIST_DST="${HOME}/Library/LaunchAgents/com.realizealpha.whatsapp-bridge.plist"
                        launchctl bootout "gui/$(id -u)/com.realizealpha.whatsapp-bridge" 2>/dev/null || true
                        rm -f "${WA_PLIST_DST}"
                        echo "==> Stopped and removed launchd agent (if installed)."
                        ;;
                    uninstall)
                        WA_PLIST_DST="${HOME}/Library/LaunchAgents/com.realizealpha.whatsapp-bridge.plist"
                        launchctl bootout "gui/$(id -u)/com.realizealpha.whatsapp-bridge" 2>/dev/null || true
                        rm -f "${WA_PLIST_DST}"
                        rm -rf "${WA_BRIDGE_DIR}/node_modules" "${WA_BRIDGE_DIR}/ocr_image"
                        echo "==> Removed ${WA_BRIDGE_DIR}/node_modules and compiled ocr_image binary"
                        if [ "${1:-}" = "--keep-auth" ]; then
                            echo "==> Kept linked-device auth at ${WA_AUTH_DIR}"
                        else
                            rm -rf "${WA_AUTH_DIR}"
                            echo "==> Removed linked-device auth at ${WA_AUTH_DIR}"
                            echo "==> Also unlink the device in WhatsApp -> Linked Devices."
                        fi
                        ;;
                    *)
                        node "${WA_BRIDGE_DIR}/bridge.mjs" --help
                        ;;
                esac
                ;;
            *)
                echo "Unknown context subcommand: ${SUBCMD}. Use 'check', 'sample', or 'whatsapp'." >&2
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
