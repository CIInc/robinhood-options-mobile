# Signals Staging (`.agents/context/`)

This directory serves as the **Staged Context Adapter** for the RealizeAlpha Autonomous AI Software Factory. It allows external signals—production telemetry, end-user feedback, developer team chats, and market events—to feed directly into the factory's **Phase 1: Ideation & Backlog Discovery** and **Phase 2: Incident Triage**.

---

## 1. Directory Schemas & Templates

| File | Template | Source | Ingestion Purpose |
|---|---|---|---|
| `telemetry_crashes.json` | [`telemetry_crashes.template.json`](telemetry_crashes.template.json) | Firebase Crashlytics, Sentry, GCP Cloud Logging | High-velocity error clusters trigger accelerated hotfix tasks with exact stack traces and companion tests. |
| `user_feedback.json` | [`user_feedback.template.json`](user_feedback.template.json) | iOS App Store, Google Play Reviews, Beta Labs Surveys | Natural language sentiment clusters identify repeated friction points and guide UI/UX optimization tasks. |
| `developer_brief.json` | [`developer_brief.template.json`](developer_brief.template.json) | Slack, Microsoft Teams, WhatsApp, Discord Digests | High-priority architectural decisions and feature requests discussed by the engineering team. |
| `market_calendar.json` | [`market_calendar.template.json`](market_calendar.template.json) | Economic Calendar, FOMC, OCC corporate action memos | Provides advisory planning context; operators must manually check deployment blackouts and option-contract compliance. |

---

## 2. Privacy & Security Invariants

> [!CAUTION]
> **Zero Plaintext Credentials & PII Invariant:**
> Raw customer identifiers, private account balances, passwords, brokerage OAuth tokens, and sensitive personal data must **NEVER** be written to this directory.
> All signal collectors must scrub PII (anonymizing user IDs and replacing sensitive numbers with placeholders) before writing to `.agents/context/`.

---

## 3. Version Control Policy

- Template files (`*.template.json`) and this `README.md` are checked into git as schema definitions.
- Live context files (`*.json` excluding `*.template.json`) are ignored by `.gitignore` to ensure transient runtime telemetry is never committed to repository history.

---

## 4. Local Validation Tooling

Use `scripts/validate_context.py` to validate context schemas and verify Zero-PII cleanliness:

```bash
# Validate all schema templates
python3 .agents/context/scripts/validate_context.py --check-templates

# Validate live staged context files before running the software factory
python3 .agents/context/scripts/validate_context.py --check-staged

# Generate sample mock fixtures for offline simulation & dry-runs
python3 .agents/context/scripts/validate_context.py --generate-sample all
```

The factory runs both template and staged-file validation automatically before
loading this context into an agent prompt. Invalid context prevents ingestion.

---

## 5. WhatsApp Export Compaction Collector

Use `scripts/collect_whatsapp_digest.py` to convert an exported WhatsApp `.txt` or `.zip` chat into a sanitized, compaction-summarized `developer_brief.json` (never staging raw verbatim transcripts):

```bash
# 1. Print a compaction prompt for an AI/IDE session (zero API keys)
python3 .agents/context/scripts/collect_whatsapp_digest.py \
  --input ~/Downloads/whatsapp_export.zip --mode prompt

# 2. Run through a CLI summarizer that reads stdin and returns JSON
python3 .agents/context/scripts/collect_whatsapp_digest.py \
  --input ~/Downloads/_chat.txt --mode command \
  --summarizer-cmd "gemini-api generate --model gemini-2.5-flash" --merge

# 3. Validate and merge compacted JSON directly into developer_brief.json
python3 .agents/context/scripts/collect_whatsapp_digest.py \
  --ingest-json compacted_topics.json --merge
```

- Anonymizes senders (`Dev A`, `Dev B`, …) and scrubs emails, SSNs, phone numbers, Firebase UIDs, bearer/API tokens, Luhn-valid cards, and dollar balances `>= $1,000` (with or without commas) **before** summarization.
- Forbids verbatim transcript dumps while allowing brief, sanitized quotes that preserve critical context or exact technical phrasing.
- Atomically writes `developer_brief.json` only after `validate_context.py` passes (fail-closed).

---

## 6. Automated Local WhatsApp Linked-Device Bridge

For continuous group-chat ingestion without manual phone exports, use the isolated local bridge in `scripts/whatsapp_bridge/` (Baileys):

```bash
# 1. Install isolated bridge dependencies (outside Flutter/Cloud Functions)
./scripts/factory.sh context whatsapp install

# 2. Pair as a WhatsApp Linked Device (QR code) and print group JIDs
./scripts/factory.sh context whatsapp pair

#    (Later, list joined group JIDs again without re-pairing)
./scripts/factory.sh context whatsapp list-groups

# 3. Listen to an allowlisted group JID and periodically compact into developer_brief.json
./scripts/factory.sh context whatsapp listen \
  --group-jid "120363...@g.us" \
  --summarizer-cmd "gemini-api generate --model gemini-2.5-flash" \
  --flush-interval-min 60 \
  --enable-image-ocr \
  --enable-doc-extract

#    (Optional: run without --summarizer-cmd to write a compaction prompt file)
./scripts/factory.sh context whatsapp listen \
  --group-jid "120363...@g.us" \
  --prompt-out /tmp/wa_prompt.txt

# 4. Run bridge unit tests / inspect status & brief staleness / trigger immediate flush
./scripts/factory.sh context whatsapp test
./scripts/factory.sh context whatsapp status
./scripts/factory.sh context whatsapp flush

# 5. (Optional, macOS) Run in the background on login via launchd
./scripts/factory.sh context whatsapp service-install \
  --group-jid "120363...@g.us" \
  --summarizer-cmd "gemini-api generate --model gemini-2.5-flash" \
  --flush-interval-min 60 \
  --enable-image-ocr \
  --enable-doc-extract
#    Stop & remove only the launchd agent:
./scripts/factory.sh context whatsapp service-uninstall

# 6. Uninstall dependencies, launchd agent, and local linked-device session state
./scripts/factory.sh context whatsapp uninstall
#    (Add --keep-auth to remove only node_modules and keep the paired session)
```

- **Unlinking:** after running `uninstall` (without `--keep-auth`), also remove the linked device in WhatsApp on your phone (**WhatsApp → Linked Devices**).
- **ADR-002 isolation:** runs outside the factory runtime; session credentials live outside git at `~/.config/realizealpha/whatsapp-bridge/auth`.
- **Allowlist-only:** ignores DMs, status broadcasts, and non-allowlisted groups; requires explicit `@g.us` group JIDs.
- **Zero-transcript retention:** anonymizes senders in memory with a per-process salt, passes lines to `collect_whatsapp_digest.py`, and deletes the temporary buffer immediately after compaction.
- **Image OCR (`--enable-image-ocr`):** downloads allowlisted images to a `0600` temp file (max 10 MB), extracts text locally via macOS Vision (`scripts/whatsapp_bridge/ocr_image.swift`, or custom `--ocr-cmd` / `tesseract`), deletes the image immediately, and passes only the text through `scrub_text()`.
- **Caveat:** unofficial WhatsApp Web linked-device clients carry a non-zero Meta account-restriction risk and may periodically require QR re-linking.
