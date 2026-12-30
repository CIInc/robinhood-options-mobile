"""Unit tests for collect_whatsapp_digest.py."""

from datetime import datetime, timezone
import json
import os
import sys
import tempfile
import unittest
import zipfile

SCRIPTS_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPTS_DIR not in sys.path:
    sys.path.insert(0, SCRIPTS_DIR)

import collect_whatsapp_digest as cwd  # noqa: E402


class TestCollectWhatsAppDigest(unittest.TestCase):
    def setUp(self):
        self.now = datetime(2026, 12, 19, 18, 0, tzinfo=timezone.utc)

    def test_parses_ios_and_android_with_anonymization_and_pii_scrubbing(self):
        raw = (
            "[12/18/26, 10:00:00 AM] Alice Realname: Messages and calls are end-to-end encrypted.\n"
            "[12/18/26, 10:01:00 AM] Alice Realname: Email me at alice@example.com or +1 512-555-0199\n"
            "about the $44,488.32, $83,443.440000, and $104000 account reconnect bug\n"
            "[12/18/26, 10:02:00 AM] Bob Realname: <Media omitted>\n"
            "12/19/26, 11:15 - Bob Realname: Let's add jittered backoff with token sk-1234567890abcdefghijkl (uid: LUNvWnggPjYHtfzekOOQyJyLZNl2)\n"
            "12/01/26, 09:00 - Alice Realname: Very old message outside window\n"
        )
        msgs = cwd.parse_whatsapp_export(raw, since_days=7, now=self.now)
        self.assertEqual(len(msgs), 2)
        self.assertEqual(msgs[0]["sender"], "Dev A")
        self.assertNotIn("Alice Realname", json.dumps(msgs))
        self.assertNotIn("alice@example.com", msgs[0]["text"])
        self.assertNotIn("512-555-0199", msgs[0]["text"])
        self.assertNotIn("$44,488.32", msgs[0]["text"])
        self.assertNotIn("$83,443.440000", msgs[0]["text"])
        self.assertNotIn("0000", msgs[0]["text"])
        self.assertNotIn("$104000", msgs[0]["text"])
        self.assertNotRegex(msgs[0]["text"], r"\[AMOUNT\]\d+")
        self.assertIn("[EMAIL]", msgs[0]["text"])
        self.assertIn("[PHONE]", msgs[0]["text"])
        self.assertIn("[AMOUNT]", msgs[0]["text"])
        self.assertIn("account reconnect bug", msgs[0]["text"])

        self.assertEqual(msgs[1]["sender"], "Dev B")
        self.assertNotIn("sk-1234567890", msgs[1]["text"])
        self.assertNotIn("LUNvWnggPjYHtfzekOOQyJyLZNl2", msgs[1]["text"])
        self.assertIn("[API_KEY]", msgs[1]["text"])
        self.assertIn("uid: [UID]", msgs[1]["text"])

    def test_scrubs_raw_whatsapp_phone_mentions(self):
        cleaned = cwd.scrub_text("Ping @15551234567 and @447911123456 about reconnect backoff.")
        self.assertNotIn("15551234567", cleaned)
        self.assertNotIn("447911123456", cleaned)
        self.assertEqual(cleaned, "Ping @[MEMBER] and @[MEMBER] about reconnect backoff.")

    def test_reads_zip_export_archive(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            zip_path = os.path.join(tmpdir, "export.zip")
            with zipfile.ZipFile(zip_path, "w") as zf:
                zf.writestr(
                    "_chat.txt",
                    "[12/19/26, 9:00:00 AM] Carol: Fix spread payoff overflow on 320px.\n",
                )
            text = cwd.read_export_text(zip_path)
            self.assertIn("spread payoff overflow", text)

    def test_build_compaction_prompt_forbids_verbatim_and_hides_names(self):
        msgs = [
            {"date": "12/19/26", "sender": "Dev A", "text": "Use Wrap in ActionCenterWidget."},
        ]
        prompt = cwd.build_compaction_prompt(msgs, channel="whatsapp-eng")
        self.assertIn("Do NOT dump raw chat transcripts verbatim", prompt)
        self.assertIn("Brief, sanitized quotes are allowed ONLY", prompt)
        self.assertIn("whatsapp-eng", prompt)
        self.assertIn("Dev A", prompt)

    def test_normalize_merge_and_validate_brief(self):
        raw_agent = (
            "```json\n"
            + json.dumps({
                "topics": [
                    {
                        "channel": "whatsapp-eng",
                        "topic": "ActionCenterWidget Wrap Fix",
                        "summary": "Replace bottom Row with Wrap to prevent overflow.",
                        "consensus": "Ship in next patch with widget test.",
                        "suggested_files": [
                            "src/robinhood_options_mobile/lib/widgets/portfolio/action_center_widget.dart"
                        ],
                        "priority": "p1",
                    }
                ]
            })
            + "\n```"
        )
        topics = cwd.normalize_topics(cwd.extract_json_object(raw_agent), "whatsapp-eng")
        self.assertEqual(topics[0]["priority"], "P1")

        with tempfile.TemporaryDirectory() as tmpdir:
            out_path = os.path.join(tmpdir, "developer_brief.json")
            existing = {
                "schema_version": "1.0.0",
                "channel": "slack-eng",
                "sanitized": True,
                "pii_scrubbed": True,
                "topics": [
                    {
                        "channel": "slack-eng",
                        "topic": "Existing Slack Topic",
                        "summary": "Already tracked.",
                        "consensus": "Keep as-is.",
                        "suggested_files": [],
                        "priority": "P2",
                    }
                ],
            }
            with open(out_path, "w", encoding="utf-8") as f:
                json.dump(existing, f)

            brief = cwd.build_brief(
                topics,
                channel_label="whatsapp-eng",
                team="Core Trading",
                existing_path=out_path,
                merge=True,
                brief_date="2026-12-19",
            )
            cwd.write_and_validate_brief(brief, out_path)

            with open(out_path, "r", encoding="utf-8") as f:
                saved = json.load(f)
            self.assertEqual(len(saved["topics"]), 2)
            self.assertTrue(saved["sanitized"])
            self.assertTrue(saved["pii_scrubbed"])
            self.assertEqual(saved["topics"][0]["first_seen"], "2026-12-19")
            self.assertEqual(saved["topics"][0]["last_updated"], "2026-12-19")

    def test_merge_preserves_first_seen_updates_consensus_prunes_stale_and_sorts(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            out_path = os.path.join(tmpdir, "developer_brief.json")
            existing = {
                "schema_version": "1.0.0",
                "brief_date": "2026-12-10",
                "channel": "whatsapp-eng",
                "sanitized": True,
                "pii_scrubbed": True,
                "topics": [
                    {
                        "channel": "whatsapp-eng",
                        "topic": "Schwab Reconnect Backoff",
                        "summary": "Initial report.",
                        "consensus": "Investigate.",
                        "suggested_files": [],
                        "priority": "P2",
                        "first_seen": "2026-12-08",
                        "last_updated": "2026-12-10",
                    },
                    {
                        "channel": "whatsapp-eng",
                        "topic": "Expired Legacy Thread",
                        "summary": "Old topic.",
                        "consensus": "Drop after 14d.",
                        "suggested_files": [],
                        "priority": "P3",
                        "first_seen": "2026-11-01",
                        "last_updated": "2026-11-02",
                    },
                    {
                        "channel": "whatsapp-eng",
                        "topic": "Recent Unchanged Topic",
                        "summary": "Still fresh.",
                        "consensus": "Keep.",
                        "suggested_files": [],
                        "priority": "P2",
                        "first_seen": "2026-12-15",
                        "last_updated": "2026-12-16",
                    },
                ],
            }
            with open(out_path, "w", encoding="utf-8") as f:
                json.dump(existing, f)

            new_topics = [
                {
                    "channel": "whatsapp-eng",
                    "topic": "Schwab Reconnect Backoff",
                    "summary": "Confirmed root cause.",
                    "consensus": "Ship jittered backoff.",
                    "suggested_files": [],
                    "priority": "P1",
                }
            ]
            brief = cwd.build_brief(
                new_topics,
                channel_label="whatsapp-eng",
                team="Core Trading",
                existing_path=out_path,
                merge=True,
                brief_date="2026-12-19",
                prune_days=14,
            )
            names = [t["topic"] for t in brief["topics"]]
            # Stale topic pruned; updated topic sorted ahead of older fresh topic
            self.assertEqual(names, ["Schwab Reconnect Backoff", "Recent Unchanged Topic"])
            updated = brief["topics"][0]
            self.assertEqual(updated["first_seen"], "2026-12-08")
            self.assertEqual(updated["last_updated"], "2026-12-19")
            self.assertEqual(updated["consensus"], "Ship jittered backoff.")
            self.assertEqual(updated["priority"], "P1")


if __name__ == "__main__":
    unittest.main()
