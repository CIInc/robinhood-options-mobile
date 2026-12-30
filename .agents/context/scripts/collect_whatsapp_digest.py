#!/usr/bin/env python3
"""
collect_whatsapp_digest.py — WhatsApp Export Compaction Collector

Parses a WhatsApp chat export (.txt or .zip), anonymizes senders and scrubs
PII/credentials BEFORE summarization, generates a compaction-style agent prompt
(never staging verbatim transcripts), optionally invokes an external agent CLI
via --summarizer-cmd, validates the resulting DeveloperConversationBrief via
validate_context.py, and writes .agents/context/developer_brief.json.

Usage:
  # 1. Print compaction prompt for your IDE / AI agent session (zero API keys)
  python3 .agents/context/scripts/collect_whatsapp_digest.py \
    --input ~/Downloads/whatsapp_export.zip --mode prompt

  # 2. Run through any CLI agent that accepts prompt on stdin & returns JSON
  python3 .agents/context/scripts/collect_whatsapp_digest.py \
    --input ~/Downloads/_chat.txt --mode command \
    --summarizer-cmd "gemini-api generate --model gemini-2.5-flash" --merge

  # 3. Ingest an agent-compacted JSON file directly (validates & merges)
  python3 .agents/context/scripts/collect_whatsapp_digest.py \
    --ingest-json compacted_topics.json --merge
"""

import argparse
from datetime import datetime, timedelta, timezone
import json
import os
import re
import shlex
import subprocess
import sys
import zipfile

SCRIPTS_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPTS_DIR not in sys.path:
    sys.path.insert(0, SCRIPTS_DIR)

import validate_context  # noqa: E402

DEFAULT_OUTPUT = os.path.join(
    os.path.dirname(SCRIPTS_DIR), "developer_brief.json"
)

# iOS export: [12/19/26, 3:45:12 PM] Name: message
IOS_LINE_RE = re.compile(
    r"^\[(\d{1,2}/\d{1,2}/\d{2,4}),\s*(\d{1,2}:\d{2}(?::\d{2})?(?:\s*[APMapm]{2})?)\]\s+([^:]+?):\s*(.*)$"
)
# Android export: 12/19/26, 15:45 - Name: message
ANDROID_LINE_RE = re.compile(
    r"^(\d{1,2}/\d{1,2}/\d{2,4}),\s*(\d{1,2}:\d{2}(?:\s*[APMapm]{2})?)\s+-\s+([^:]+?):\s*(.*)$"
)

SYSTEM_NOISE_PATTERNS = (
    "messages and calls are end-to-end encrypted",
    "<media omitted>",
    "image omitted",
    "video omitted",
    "audio omitted",
    "sticker omitted",
    "document omitted",
    "this message was deleted",
    "you deleted this message",
)

SCRUB_PATTERNS = [
    (r"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,24}\b", "[EMAIL]"),
    (r"\b\d{3}-\d{2}-\d{4}\b", "[SSN]"),
    (r"(?i)\bbearer\s+[A-Za-z0-9\-_=]{20,}\b", "[BEARER_TOKEN]"),
    (r"(?i)\b(?:ghp_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{82})\b", "[GH_TOKEN]"),
    (r"(?i)\bAIza[0-9A-Za-z\-_]{35}\b", "[GOOGLE_API_KEY]"),
    (r"(?i)\bsk-[A-Za-z0-9]{20,}\b", "[API_KEY]"),
    # International / US phone numbers (avoid matching short numbers/strikes)
    (r"(?<!\w)(?:\+?\d{1,3}[\s.-]?)?\(?\d{3}\)?[\s.-]\d{3}[\s.-]\d{4}(?!\w)", "[PHONE]"),
    # Raw WhatsApp @-mentions (e.g. @15551234567)
    (r"(?<!\w)@\d{7,15}\b", "@[MEMBER]"),
    # Dollar balances >= $1,000 (with or without commas, any decimal precision)
    (r"\$\d{1,3}(?:,\d{3})+(?:\.\d+)?|\$\d{4,}(?:\.\d+)?", "[AMOUNT]"),
    # Firebase / opaque user IDs (e.g. uid: LUNvWnggPjYHtfzekOOQyJyLZNl2)
    (r"(?i)\buid\s*[:=]\s*[A-Za-z0-9_-]{16,}\b", "uid: [UID]"),
]

VALID_PRIORITIES = {"P0", "P1", "P2", "P3"}


def read_export_text(input_path: str) -> str:
    """Read raw chat text from a WhatsApp .txt file or .zip archive."""
    if input_path.lower().endswith(".zip"):
        with zipfile.ZipFile(input_path, "r") as zf:
            txt_names = [n for n in zf.namelist() if n.lower().endswith(".txt")]
            if not txt_names:
                raise ValueError(f"No .txt chat transcript found in {input_path}")
            preferred = next(
                (n for n in txt_names if os.path.basename(n).lower() == "_chat.txt"),
                txt_names[0],
            )
            return zf.read(preferred).decode("utf-8", errors="replace")
    with open(input_path, "r", encoding="utf-8", errors="replace") as f:
        return f.read()


def _parse_export_date(date_str: str) -> datetime | None:
    for fmt in ("%m/%d/%y", "%m/%d/%Y", "%d/%m/%y", "%d/%m/%Y"):
        try:
            return datetime.strptime(date_str, fmt).replace(tzinfo=timezone.utc)
        except ValueError:
            continue
    return None


def _is_system_noise(body: str) -> bool:
    lower = body.strip().lower()
    if not lower:
        return True
    return any(p in lower for p in SYSTEM_NOISE_PATTERNS)


def scrub_text(text: str) -> str:
    """Scrub emails, SSNs, API tokens, phone numbers, and large balances."""
    cleaned = text
    for pattern, replacement in SCRUB_PATTERNS:
        cleaned = re.sub(pattern, replacement, cleaned)
    # Luhn-valid credit cards
    def _mask_cc(match: re.Match) -> str:
        return "[CARD]" if validate_context.luhn_valid(match.group(0)) else match.group(0)
    cleaned = re.sub(r"\b(?:\d{4}[ -]?){3}\d{4}\b", _mask_cc, cleaned)
    return cleaned


def parse_whatsapp_export(
    raw_text: str,
    since_days: int = 7,
    now: datetime | None = None,
) -> list[dict]:
    """Parse iOS/Android WhatsApp text into anonymized, scrubbed messages."""
    ref = now or datetime.now(timezone.utc)
    cutoff = ref - timedelta(days=since_days) if since_days > 0 else None

    sender_map: dict[str, str] = {}
    parsed: list[dict] = []

    def _alias(raw_sender: str) -> str:
        key = raw_sender.strip()
        if key not in sender_map:
            idx = len(sender_map)
            letter = chr(ord("A") + (idx % 26))
            suffix = "" if idx < 26 else str(idx // 26)
            sender_map[key] = f"Dev {letter}{suffix}"
        return sender_map[key]

    current: dict | None = None
    for raw_line in raw_text.splitlines():
        line = raw_line.replace("\u200e", "").replace("\u202f", " ").rstrip()
        match = IOS_LINE_RE.match(line) or ANDROID_LINE_RE.match(line)
        if match:
            if current is not None and not _is_system_noise(current["text"]):
                if cutoff is None or (current["dt"] and current["dt"] >= cutoff):
                    parsed.append({
                        "date": current["date_str"],
                        "sender": current["sender"],
                        "text": scrub_text(current["text"].strip()),
                    })
            date_str, _time_str, raw_sender, body = match.groups()
            current = {
                "date_str": date_str,
                "dt": _parse_export_date(date_str),
                "sender": _alias(raw_sender),
                "text": body,
            }
        elif current is not None and line.strip():
            # Continuation line of a multiline WhatsApp message.
            current["text"] += f" {line.strip()}"

    if current is not None and not _is_system_noise(current["text"]):
        if cutoff is None or (current["dt"] and current["dt"] >= cutoff):
            parsed.append({
                "date": current["date_str"],
                "sender": current["sender"],
                "text": scrub_text(current["text"].strip()),
            })
    return parsed


def build_compaction_prompt(messages: list[dict], channel: str) -> str:
    """Build a conversation-compaction prompt that forbids verbatim quotes."""
    transcript_lines = [
        f"[{m['date']}] {m['sender']}: {m['text']}" for m in messages
    ]
    joined = "\n".join(transcript_lines)
    return (
        "You are compacting an engineering WhatsApp conversation into a "
        "structured DeveloperConversationBrief JSON object for RealizeAlpha.\n\n"
        "COMPACTION RULES (strict):\n"
        "1. Do NOT dump raw chat transcripts verbatim. Brief, sanitized quotes "
        "are allowed ONLY when they preserve critical context, decisions, or "
        "exact technical phrasing.\n"
        "2. Discard greetings, chit-chat, reactions, emojis, and repetition.\n"
        "3. Synthesize only concrete engineering signal: problem context, "
        "decisions reached, open blockers, consensus actions, and likely repo files.\n"
        "4. Never include personal names, phone numbers, emails, account IDs, "
        "balances, or credentials.\n"
        "5. Output ONLY valid JSON matching this exact structure (no markdown fences):\n"
        "{\n"
        '  "topics": [\n'
        "    {\n"
        f'      "channel": "{channel}",\n'
        '      "topic": "<concise engineering topic title>",\n'
        '      "summary": "<compacted 1-2 sentence technical summary>",\n'
        '      "consensus": "<agreed next step or open decision>",\n'
        '      "suggested_files": ["src/robinhood_options_mobile/lib/..."],\n'
        '      "priority": "P0 | P1 | P2 | P3"\n'
        "    }\n"
        "  ]\n"
        "}\n\n"
        "SANITIZED & ANONYMIZED CONVERSATION INPUT:\n"
        f"{joined}\n"
    )


def extract_json_object(raw_output: str) -> dict:
    """Extract a JSON object from agent output (tolerates markdown fences)."""
    text = raw_output.strip()
    if text.startswith("```"):
        text = re.sub(r"^```(?:json)?\s*", "", text)
        text = re.sub(r"\s*```$", "", text)
    try:
        data = json.loads(text)
    except json.JSONDecodeError:
        start = text.find("{")
        end = text.rfind("}")
        if start == -1 or end <= start:
            raise ValueError("Agent output did not contain a valid JSON object.")
        data = json.loads(text[start : end + 1])
    if not isinstance(data, dict):
        raise ValueError("Compacted output must be a JSON object.")
    return data


def normalize_topics(payload: dict, default_channel: str) -> list[dict]:
    """Validate and normalize compacted topics without verbatim leakage."""
    raw_topics = payload.get("topics")
    if not isinstance(raw_topics, list):
        raise ValueError("Compacted JSON must contain a 'topics' array.")
    normalized = []
    for idx, item in enumerate(raw_topics):
        if not isinstance(item, dict):
            raise ValueError(f"Topic #{idx} must be an object.")
        topic = scrub_text(str(item.get("topic", "")).strip())
        summary = scrub_text(str(item.get("summary", "")).strip())
        consensus = scrub_text(str(item.get("consensus", "")).strip())
        if not topic or not summary or not consensus:
            raise ValueError(
                f"Topic #{idx} requires non-empty 'topic', 'summary', and 'consensus'."
            )
        priority = str(item.get("priority", "P2")).strip().upper()
        if priority not in VALID_PRIORITIES:
            priority = "P2"
        files = item.get("suggested_files", [])
        if not isinstance(files, list):
            files = []
        normalized.append({
            "channel": str(item.get("channel", default_channel)).strip() or default_channel,
            "topic": topic,
            "summary": summary,
            "consensus": consensus,
            "suggested_files": [str(f).strip() for f in files if str(f).strip()],
            "priority": priority,
        })
    return normalized


def _parse_iso_date(value: str | None) -> datetime | None:
    if not value or not isinstance(value, str):
        return None
    try:
        dt = datetime.fromisoformat(value.replace("Z", "+00:00"))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt
    except ValueError:
        return None


def build_brief(
    topics: list[dict],
    channel_label: str,
    team: str,
    existing_path: str | None = None,
    merge: bool = False,
    brief_date: str | None = None,
    prune_days: int = 14,
) -> dict:
    """Assemble a rolling DeveloperConversationBrief JSON with per-topic timeline.

    - Matching `(channel, topic.lower())` entries keep the earliest `first_seen`,
      bump `last_updated` to `brief_date`, and refresh summary/consensus/priority.
    - Existing unmatched entries keep their own timestamps (falling back to the
      previous top-level `brief_date` for legacy files) and are auto-pruned when
      older than `prune_days` (set `prune_days=0` to disable).
    - Output topics are sorted by `last_updated` descending.
    """
    effective_date = brief_date or datetime.now(timezone.utc).date().isoformat()
    ref_dt = _parse_iso_date(effective_date) or datetime.now(timezone.utc)
    cutoff_dt = (ref_dt - timedelta(days=prune_days)) if prune_days > 0 else None

    merged_by_key: dict[tuple, dict] = {}
    existing_brief_date: str | None = None
    if merge and existing_path and os.path.isfile(existing_path):
        with open(existing_path, "r", encoding="utf-8") as f:
            existing = json.load(f)
        existing_brief_date = existing.get("brief_date")
        for prev in existing.get("topics", []):
            if not isinstance(prev, dict):
                continue
            key = (prev.get("channel"), str(prev.get("topic", "")).lower())
            prev_copy = dict(prev)
            first_seen = prev_copy.get("first_seen") or existing_brief_date or effective_date
            last_updated = prev_copy.get("last_updated") or first_seen
            prev_copy["first_seen"] = str(first_seen)
            prev_copy["last_updated"] = str(last_updated)
            merged_by_key[key] = prev_copy

    # Insert/update newly compacted topics, preserving earlier first_seen on matches.
    for item in topics:
        t_copy = dict(item)
        key = (t_copy.get("channel"), str(t_copy.get("topic", "")).lower())
        prev = merged_by_key.get(key)
        if prev is not None:
            t_copy["first_seen"] = str(prev.get("first_seen") or effective_date)
        else:
            t_copy["first_seen"] = str(t_copy.get("first_seen") or effective_date)
        t_copy["last_updated"] = str(t_copy.get("last_updated") or effective_date)
        merged_by_key[key] = t_copy

    merged_topics: list[dict] = []
    for entry in merged_by_key.values():
        if cutoff_dt is not None:
            updated_dt = _parse_iso_date(entry.get("last_updated"))
            if updated_dt is not None and updated_dt < cutoff_dt:
                continue
        merged_topics.append(entry)

    merged_topics.sort(
        key=lambda t: str(t.get("last_updated") or ""),
        reverse=True,
    )

    return {
        "$schema": "https://json-schema.org/draft/2020-12/schema",
        "title": "DeveloperConversationBrief",
        "schema_version": "1.0.0",
        "brief_date": effective_date,
        "team": team,
        "channel": channel_label,
        "sanitized": True,
        "pii_scrubbed": True,
        "topics": merged_topics,
    }


def write_and_validate_brief(brief: dict, output_path: str) -> None:
    """Atomically write brief JSON and fail closed on schema/PII errors."""
    os.makedirs(os.path.dirname(os.path.abspath(output_path)), exist_ok=True)
    tmp_path = f"{output_path}.tmp"
    with open(tmp_path, "w", encoding="utf-8") as f:
        json.dump(brief, f, indent=2)
        f.write("\n")

    ok, errors = validate_context.validate_file(tmp_path, stream_type="developer_brief")
    if not ok:
        os.remove(tmp_path)
        raise ValueError(f"Validation failed (output discarded): {'; '.join(errors)}")
    os.replace(tmp_path, output_path)


def run_summarizer_command(prompt: str, command: str) -> str:
    """Pipe the compaction prompt to an external agent CLI via stdin."""
    args = shlex.split(command)
    if not args:
        raise ValueError("--summarizer-cmd cannot be empty.")
    proc = subprocess.run(
        args,
        input=prompt,
        capture_output=True,
        text=True,
        timeout=180,
        check=False,
    )
    if proc.returncode != 0:
        raise RuntimeError(
            f"Summarizer command failed ({proc.returncode}): "
            f"{(proc.stderr or proc.stdout).strip()[:400]}"
        )
    return proc.stdout


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(
        description="Compact a WhatsApp export into .agents/context/developer_brief.json"
    )
    parser.add_argument("--input", help="Path to WhatsApp .txt or .zip export.")
    parser.add_argument(
        "--ingest-json",
        help="Path to a compacted JSON file produced by an agent session.",
    )
    parser.add_argument(
        "--mode",
        choices=("prompt", "command"),
        default="prompt",
        help="'prompt' prints the compaction prompt; 'command' invokes --summarizer-cmd.",
    )
    parser.add_argument(
        "--summarizer-cmd",
        help="CLI agent command reading the compaction prompt on stdin and writing JSON to stdout.",
    )
    parser.add_argument("--channel", default="whatsapp-engineering")
    parser.add_argument("--team", default="Core Trading & Architecture")
    parser.add_argument("--since-days", type=int, default=7)
    parser.add_argument(
        "--prune-days",
        type=int,
        default=14,
        help="Prune existing topics older than N days during --merge (0 disables).",
    )
    parser.add_argument("--output", default=DEFAULT_OUTPUT)
    parser.add_argument("--merge", action="store_true")
    args = parser.parse_args(argv)

    if args.ingest_json:
        with open(args.ingest_json, "r", encoding="utf-8") as f:
            raw = f.read()
        topics = normalize_topics(extract_json_object(raw), args.channel)
        brief = build_brief(
            topics,
            channel_label=args.channel,
            team=args.team,
            existing_path=args.output,
            merge=args.merge,
            prune_days=args.prune_days,
        )
        write_and_validate_brief(brief, args.output)
        print(f"Validated and wrote {len(brief['topics'])} topic(s) to {args.output}")
        return 0

    if not args.input:
        parser.error("Either --input or --ingest-json is required.")

    raw_text = read_export_text(args.input)
    messages = parse_whatsapp_export(raw_text, since_days=args.since_days)
    if not messages:
        print("No engineering messages found in the selected time window.")
        return 0

    prompt = build_compaction_prompt(messages, channel=args.channel)
    if args.mode == "prompt":
        print(prompt)
        return 0

    if not args.summarizer_cmd:
        parser.error("--summarizer-cmd is required when --mode=command.")
    agent_output = run_summarizer_command(prompt, args.summarizer_cmd)
    topics = normalize_topics(extract_json_object(agent_output), args.channel)
    brief = build_brief(
        topics,
        channel_label=args.channel,
        team=args.team,
        existing_path=args.output,
        merge=args.merge,
        prune_days=args.prune_days,
    )
    write_and_validate_brief(brief, args.output)
    print(f"Compacted, validated, and wrote {len(brief['topics'])} topic(s) to {args.output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
