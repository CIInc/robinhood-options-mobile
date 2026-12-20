#!/usr/bin/env python3
"""Lightweight automated checks over a Flutter widget_inspector JSON tree.

Flags common UI/copy defects before visual inspection:
- Raw SCREAMING_SNAKE_CASE enum strings (e.g., LONG_CALL, RISK_OFF)
- Pluralization glitches (e.g., "1 positions", "1 contracts", "1 spreads")
- Large dollar amounts missing thousand separators (e.g., $28750, -$77495)
- Repeated consecutive Text labels (e.g., "AXON" / "AXON")

Usage:
    python3 .github/skills/bug-finder/scripts/lint_widget_tree.py <tree.json>
"""

import json
import re
import sys

RAW_ENUM_RE = re.compile(r"\b[A-Z]{2,}_[A-Z0-9_]{2,}\b")
PLURAL_ONE_RE = re.compile(
    r"\b1\s+(positions|contracts|spreads|shares|orders|items|alerts|days|trades)\b",
    re.IGNORECASE,
)
UNFORMATTED_DOLLAR_RE = re.compile(r"-?\$[1-9]\d{3,}(?:\.\d+)?\b")

# Known legitimate uppercase tokens that should not trigger false positives.
ALLOWED_ENUM_LIKE = {
    "MAX_SAFE_INTEGER",
    "USD_JPY",
    "EUR_USD",
    "GBP_USD",
    "BTC_USD",
    "ETH_USD",
}


def collect_texts(node, out):
    if not isinstance(node, dict):
        return
    if node.get("widgetRuntimeType") == "Text":
        preview = node.get("textPreview")
        if isinstance(preview, str):
            text = preview.strip()
            if text:
                out.append(text)
    for child in node.get("children", []):
        collect_texts(child, out)


def lint(texts):
    findings = []
    seen = set()

    def add(kind, detail):
        key = (kind, detail)
        if key not in seen:
            seen.add(key)
            findings.append((kind, detail))

    prev = None
    for text in texts:
        for match in RAW_ENUM_RE.findall(text):
            if match not in ALLOWED_ENUM_LIKE:
                add("raw_enum", f"{match!r} in {text!r}")

        for match in PLURAL_ONE_RE.finditer(text):
            add("pluralization", f"{match.group(0)!r} in {text!r}")

        for match in UNFORMATTED_DOLLAR_RE.finditer(text):
            add("missing_comma", f"{match.group(0)!r} in {text!r}")

        if prev is not None and text == prev and len(text) >= 2:
            if not re.fullmatch(r"[\d$.,%\-+\s]+", text):
                add("duplicate_text", f"repeated adjacent {text!r}")
        prev = text

    return findings


def main():
    if len(sys.argv) != 2:
        print(f"usage: {sys.argv[0]} <widget_tree.json>", file=sys.stderr)
        sys.exit(2)

    with open(sys.argv[1], "r", encoding="utf-8") as fh:
        data = json.load(fh)

    texts = []
    collect_texts(data, texts)
    findings = lint(texts)

    if not findings:
        print(f"OK: 0 issues across {len(texts)} Text nodes.")
        return

    print(f"Found {len(findings)} potential issue(s) across {len(texts)} Text nodes:")
    for kind, detail in findings:
        print(f"  - [{kind}] {detail}")


if __name__ == "__main__":
    main()
