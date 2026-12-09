"""Unit tests for Software Factory helper scripts (stdlib unittest, no deps).

Run from anywhere:
    python3 -m unittest discover -s .github/skills/software-factory/tests -v
"""

import contextlib
import io
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

REPO_ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(REPO_ROOT / ".github/skills/software-factory/scripts"))
sys.path.insert(0, str(REPO_ROOT / ".agents/context/scripts"))

STATE_FILE = REPO_ROOT / ".agents/.factory_run_state.json"
METRICS_FILE = REPO_ROOT / ".agents/.factory_metrics.json"


def _snapshot(path):
    return path.read_bytes() if path.exists() else None


# Importing must not run the pipeline or touch state/metrics files.
_before = (_snapshot(STATE_FILE), _snapshot(METRICS_FILE))
with contextlib.redirect_stdout(io.StringIO()) as _import_out:
    import factory_pipeline as fp  # noqa: E402
_after = (_snapshot(STATE_FILE), _snapshot(METRICS_FILE))

import metrics_summary  # noqa: E402
import validate_context  # noqa: E402


class ImportSideEffectsTest(unittest.TestCase):
    def test_import_has_no_side_effects(self):
        self.assertEqual(_before, _after)
        self.assertNotIn("Starting Software Factory pipeline", _import_out.getvalue())


class FactoryCliTest(unittest.TestCase):
    def _run_and_capture(self, arguments):
        with tempfile.TemporaryDirectory() as directory:
            temp_dir = Path(directory)
            fake_bin = temp_dir / "bin"
            fake_bin.mkdir()
            capture = temp_dir / "args.txt"
            fake_python = fake_bin / "python3"
            fake_python.write_text(
                '#!/bin/sh\nprintf "%s\\n" "$@" > "$FACTORY_ARGS_CAPTURE"\n',
                encoding="utf-8",
            )
            fake_python.chmod(0o755)
            env = os.environ.copy()
            env["PATH"] = f"{fake_bin}:{env['PATH']}"
            env["FACTORY_ARGS_CAPTURE"] = str(capture)

            subprocess.run(
                [str(REPO_ROOT / "scripts/factory.sh"), "run", *arguments],
                cwd=REPO_ROOT,
                env=env,
                check=True,
                capture_output=True,
                text=True,
            )
            return capture.read_text(encoding="utf-8").splitlines()

    def test_run_switches_are_independent_of_optional_positionals(self):
        defaults = self._run_and_capture([])
        self.assertIn("--max-iterations=3", defaults)
        self.assertFalse(any(arg in ("--fresh", "--resume") for arg in defaults))

        fresh_only = self._run_and_capture(["--fresh"])
        self.assertIn("--fresh", fresh_only)
        self.assertIn("--max-iterations=3", fresh_only)
        self.assertFalse(any(arg.startswith("--focus=") for arg in fresh_only))

        focus_and_fresh = self._run_and_capture(["portfolio", "--fresh"])
        self.assertIn("--focus=portfolio", focus_and_fresh)
        self.assertIn("--fresh", focus_and_fresh)
        self.assertIn("--max-iterations=3", focus_and_fresh)

        resume_only = self._run_and_capture(["--resume"])
        self.assertIn("--resume", resume_only)
        self.assertIn("--max-iterations=3", resume_only)

        resume_after_merge = self._run_and_capture([
            "portfolio", "2", "--resume",
        ])
        self.assertIn("--resume", resume_after_merge)
        self.assertNotIn("--approve-merged-prs", resume_after_merge)

    def test_removed_merge_approval_switch_is_rejected(self):
        result = subprocess.run(
            [
                str(REPO_ROOT / "scripts/factory.sh"),
                "run",
                "--approve-merged-prs",
            ],
            cwd=REPO_ROOT,
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 2)
        self.assertIn("human PR merge is the approval gate", result.stderr)


class FactoryConfigurationTest(unittest.TestCase):
    def setUp(self):
        fp.configure({})

    def test_bounds_parallelism_and_positive_limits(self):
        with self.assertRaisesRegex(ValueError, "max_parallel"):
            fp.configure({"max_parallel": 5})
        with self.assertRaisesRegex(ValueError, "release_threshold"):
            fp.configure({"release_threshold": 0})

    def test_invalid_mode_and_stage_are_rejected(self):
        with self.assertRaisesRegex(ValueError, "mode"):
            fp.configure({"mode": "surprise"})
        with self.assertRaisesRegex(ValueError, "stages"):
            fp.configure({"stages": "unknown"})

    def test_string_false_is_not_truthy(self):
        fp.configure({"dry_run": "false", "auto_ideate": "0"})
        self.assertFalse(fp.dry_run)
        self.assertFalse(fp.auto_ideate)

    def test_resume_defaults_and_fresh_override(self):
        fp.configure({"mode": "autonomous"})
        self.assertTrue(fp.resume_run)

        fp.configure({"mode": "interactive"})
        self.assertFalse(fp.resume_run)

        fresh = fp.parse_cli_args(["--fresh"])
        self.assertFalse(fresh["resume"])
        fp.configure(fresh)
        self.assertFalse(fp.resume_run)

        explicit_resume = fp.parse_cli_args(["--resume"])
        self.assertTrue(explicit_resume["resume"])
        fp.configure(explicit_resume)
        self.assertTrue(fp.resume_run)

        with self.assertRaisesRegex(ValueError, "human PR merge is the approval gate"):
            fp.parse_cli_args(["--approve-merged-prs"])
        with self.assertRaisesRegex(ValueError, "human PR merge is the approval gate"):
            fp.configure({"approve_merged_prs": True})

    def test_select_initial_state_resumes_only_unfinished_healthy_runs(self):
        unfinished = {
            "iteration": 1,
            "consecutive_failures": 0,
            "completed_tasks": [10],
            "failed_tasks": [],
            "verified_titles": ["feat: one"],
        }
        self.assertEqual(fp.select_initial_state(unfinished, True, 3, 2), unfinished)
        self.assertEqual(fp.select_initial_state(unfinished, False, 3, 2)["iteration"], 0)
        finished = {**unfinished, "iteration": 3}
        self.assertEqual(fp.select_initial_state(finished, True, 3, 2)["iteration"], 0)
        tripped = {**unfinished, "consecutive_failures": 2}
        self.assertEqual(fp.select_initial_state(tripped, True, 3, 2)["iteration"], 0)

    def test_resume_uses_human_merge_as_the_only_approval_gate(self):
        merged = subprocess.CompletedProcess(
            args=["gh"], returncode=0, stdout="2026-12-01T10:00:00Z\n", stderr=""
        )
        with patch.object(fp.subprocess, "run", return_value=merged) as run:
            fp.verify_merged_pull_requests([42])
        run.assert_called_once()

        unmerged = subprocess.CompletedProcess(
            args=["gh"], returncode=0, stdout="null\n", stderr=""
        )
        with patch.object(fp.subprocess, "run", return_value=unmerged):
            with self.assertRaisesRegex(RuntimeError, "PR #42 is not merged"):
                fp.verify_merged_pull_requests([42])

        state = {"pending_prs": [42]}
        with patch.object(fp, "verify_merged_pull_requests") as verify, \
                patch.object(fp, "save_run_state") as save:
            fp.resume_pending_pull_requests(state, resume_enabled=True)
        verify.assert_called_once_with([42])
        save.assert_called_once_with(state)
        self.assertEqual(state["pending_prs"], [])

        with patch.object(fp, "verify_merged_pull_requests") as verify:
            with self.assertRaisesRegex(RuntimeError, "use --resume instead of --fresh"):
                fp.resume_pending_pull_requests(
                    {"pending_prs": [42]}, resume_enabled=False
                )
        verify.assert_not_called()


class TaskPlanValidationTest(unittest.TestCase):
    def _task(self, title, targets):
        return {
            "title": title,
            "target_files": targets,
            "acceptance_criteria": ["Behavior is verified"],
        }

    def test_disjoint_tasks_pass(self):
        items = [
            self._task("First", ["lib/first.dart"]),
            self._task("Second", ["lib/second.dart"]),
        ]
        self.assertIsNone(fp.task_plan_error(items, 2))

    def test_overlapping_tasks_are_rejected(self):
        items = [
            self._task("First", ["lib/shared.dart"]),
            self._task("Second", ["lib/shared.dart"]),
        ]
        self.assertIn("both target", fp.task_plan_error(items, 2))

    def test_task_count_and_paths_are_bounded(self):
        items = [
            self._task("First", ["lib/first.dart"]),
            self._task("Second", ["lib/second.dart"]),
        ]
        self.assertIn("limit is 1", fp.task_plan_error(items, 1))
        self.assertIn(
            "outside the repository",
            fp.task_plan_error([self._task("Escape", ["../outside"])], 1),
        )


class TaskApprovalTest(unittest.TestCase):
    def _verdict(self):
        return {
            "approved": True,
            "invariants": {key: True for key in fp.CRITIC_INVARIANTS},
            "blocking_issues": [],
        }

    def test_requires_maker_success_and_all_critic_invariants(self):
        self.assertTrue(fp.task_is_approved({"success": True}, self._verdict()))
        self.assertFalse(fp.task_is_approved({"success": False}, self._verdict()))
        verdict = self._verdict()
        verdict["invariants"]["trading_safeguards"] = False
        self.assertFalse(fp.task_is_approved({"success": True}, verdict))

    def test_blockers_prevent_approval(self):
        verdict = self._verdict()
        verdict["blocking_issues"] = ["Missing test evidence"]
        self.assertFalse(fp.task_is_approved({"success": True}, verdict))

    def test_ui_tasks_require_running_app_screenshots_and_ux_review(self):
        verdict = self._verdict()
        self.assertFalse(
            fp.task_is_approved(
                {"success": True},
                verdict,
                require_visual_validation=True,
            )
        )

        maker_result = {
            "success": True,
            "visual_validation": {
                "app_launched": True,
                "runtime": "iOS simulator",
                "screenshots": ["artifacts/settings-screen.png"],
                "ux_review": "Checked responsive layout and accessibility.",
            },
        }
        self.assertTrue(
            fp.task_is_approved(
                maker_result,
                verdict,
                require_visual_validation=True,
            )
        )

        maker_result["visual_validation"]["screenshots"] = []
        self.assertFalse(
            fp.task_is_approved(
                maker_result,
                verdict,
                require_visual_validation=True,
            )
        )


class VisualValidationScopeTest(unittest.TestCase):
    def test_ui_surfaces_require_visual_validation(self):
        self.assertTrue(fp.task_requires_visual_validation([
            "src/robinhood_options_mobile/lib/widgets/home_widget.dart",
        ]))
        self.assertTrue(fp.task_requires_visual_validation(["ios/Runner/AppDelegate.swift"]))

    def test_non_ui_files_do_not_require_visual_validation(self):
        self.assertFalse(fp.task_requires_visual_validation([
            "src/robinhood_options_mobile/functions/src/macro-agent.ts",
        ]))
        self.assertFalse(fp.task_requires_visual_validation([
            "src/robinhood_options_mobile/lib/services/market_data_service.dart",
        ]))


class RunStatePersistenceTest(unittest.TestCase):
    def test_state_is_written_atomically_and_bad_json_is_reported(self):
        with tempfile.TemporaryDirectory() as directory:
            state_path = Path(directory) / "nested" / "state.json"
            with patch.object(fp, "STATE_FILE", str(state_path)):
                expected = {
                    "iteration": 2,
                    "consecutive_failures": 0,
                    "completed_tasks": [17],
                    "failed_tasks": [],
                    "verified_titles": [],
                    "pending_prs": [42],
                }
                fp.save_run_state(expected)
                self.assertEqual(fp.load_run_state(), expected)
                state_path.write_text("{", encoding="utf-8")
                with self.assertRaisesRegex(RuntimeError, "Unable to read"):
                    fp.load_run_state()


class InferTestFilesTest(unittest.TestCase):
    def setUp(self):
        self._cwd = os.getcwd()
        os.chdir(REPO_ROOT)

    def tearDown(self):
        os.chdir(self._cwd)

    def test_flat_test_resolution(self):
        src = "src/robinhood_options_mobile/lib/services/portfolio_alert_service.dart"
        self.assertEqual(
            fp.infer_test_files([src]),
            ["src/robinhood_options_mobile/test/portfolio_alert_service_test.dart"],
        )

    def test_missing_test_warns_and_returns_empty(self):
        src = "src/robinhood_options_mobile/lib/widgets/does_not_exist_xyz.dart"
        with contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(fp.infer_test_files([src]), [])
        self.assertIn("No companion test found", out.getvalue())

    def test_deduplicates(self):
        src = "src/robinhood_options_mobile/lib/services/portfolio_alert_service.dart"
        self.assertEqual(len(fp.infer_test_files([src, src])), 1)


class CategorizeReleaseItemsTest(unittest.TestCase):
    def test_conventional_prefixes(self):
        result = fp.categorize_release_items([
            "feat(alerts): skew alert",
            "fix(portfolio): mask flicker",
            "perf(gex): faster loop",
            "sec(auth): rotate tokens",
        ])
        self.assertEqual(result["Added"], ["feat(alerts): skew alert"])
        self.assertEqual(result["Fixed"], ["fix(portfolio): mask flicker"])
        self.assertEqual(result["Changed"], ["perf(gex): faster loop"])
        self.assertEqual(result["Security"], ["sec(auth): rotate tokens"])

    def test_unprefixed_defaults_to_added_and_empty_sections_dropped(self):
        self.assertEqual(fp.categorize_release_items(["Volatility cone card"]),
                         {"Added": ["Volatility cone card"]})


class SimilarityTest(unittest.TestCase):
    def test_identical_titles_are_duplicates(self):
        dup, match = fp.is_duplicate_proposal(
            "Option volatility skew alert", ["Option Volatility Skew Alert"])
        self.assertTrue(dup)
        self.assertEqual(match, "Option Volatility Skew Alert")

    def test_unrelated_titles_are_not_duplicates(self):
        dup, _ = fp.is_duplicate_proposal("Carry trade optimizer", ["Tax lot matching"])
        self.assertFalse(dup)

    def test_empty_tokens_score_zero(self):
        self.assertEqual(fp.compute_token_similarity("a the", "an or"), 0.0)


class MetricsSummaryTest(unittest.TestCase):
    def test_empty_runs(self):
        stats = metrics_summary.calculate_stats([])
        self.assertEqual(stats["total_runs"], 0)
        self.assertIsNone(stats["success_rate"])
        self.assertIn("`N/A`", metrics_summary.format_markdown(stats, [], 5))

    def test_mixed_runs(self):
        runs = [
            {"items_completed": 3, "items_failed": 1, "duration_seconds": 10.0,
             "iterations_completed": 2},
            {"items_completed": 1, "items_failed": 0, "duration_seconds": 20.0,
             "iterations_completed": 1, "circuit_breaker_tripped": True},
        ]
        stats = metrics_summary.calculate_stats(runs)
        self.assertEqual(stats["items_completed"], 4)
        self.assertAlmostEqual(stats["success_rate"], 80.0)
        self.assertAlmostEqual(stats["avg_duration"], 15.0)
        self.assertEqual(stats["cb_trips"], 1)


class ValidateContextTest(unittest.TestCase):
    def test_templates_pass(self):
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertTrue(validate_context.check_templates(
                str(REPO_ROOT / ".agents/context")))

    def _validate(self, payload):
        with tempfile.NamedTemporaryFile("w", suffix="_user_feedback.json",
                                         delete=False) as f:
            json.dump(payload, f)
        try:
            return validate_context.validate_file(f.name)
        finally:
            os.unlink(f.name)

    def _base(self, **extra):
        payload = {"schema_version": "1.0.0", "source": "test", "sanitized": True,
                   "pii_scrubbed": True, "feedback_clusters": []}
        payload.update(extra)
        return payload

    def test_clean_payload_passes(self):
        ok, errors = self._validate(self._base())
        self.assertTrue(ok, errors)

    def test_stream_container_must_be_a_list_of_complete_objects(self):
        ok, errors = self._validate(self._base(feedback_clusters="not a list"))
        self.assertFalse(ok)
        self.assertTrue(any("must be a list" in error for error in errors))

        ok, errors = self._validate(self._base(feedback_clusters=["not an object"]))
        self.assertFalse(ok)
        self.assertTrue(any("must be an object" in error for error in errors))

        ok, errors = self._validate(self._base(feedback_clusters=[{"topic": "UI"}]))
        self.assertFalse(ok)
        self.assertTrue(any("missing required key" in error for error in errors))

    def test_email_is_flagged(self):
        ok, errors = self._validate(self._base(note="contact jane.doe@example.com"))
        self.assertFalse(ok)
        self.assertTrue(any("Email" in e for e in errors))

    def test_escaped_email_in_nested_key_and_value_is_flagged(self):
        payload = (
            r'{"schema_version":"1.0.0","source":"test","sanitized":true,'
            r'"pii_scrubbed":true,"feedback_clusters":['
            r'{"jane.doe\u0040example.com":"jane.doe\u0040example.com"}]}'
        )
        with tempfile.NamedTemporaryFile("w", suffix="_user_feedback.json",
                                         delete=False) as f:
            f.write(payload)
        try:
            ok, errors = validate_context.validate_file(f.name)
        finally:
            os.unlink(f.name)

        self.assertFalse(ok)
        self.assertEqual(sum("Email" in error for error in errors), 2)

    def test_luhn_valid_card_is_flagged(self):
        ok, _ = self._validate(self._base(note="card 4111 1111 1111 1111"))
        self.assertFalse(ok)

    def test_non_luhn_number_is_not_flagged(self):
        ok, errors = self._validate(self._base(note="order 1234 5678 9012 3456"))
        self.assertTrue(ok, errors)

    def test_missing_pii_flag_fails(self):
        ok, _ = self._validate(self._base(pii_scrubbed=False))
        self.assertFalse(ok)

    def test_sanitization_flags_must_be_boolean_true(self):
        for flag in ("sanitized", "pii_scrubbed"):
            for value in (False, "true", 1):
                with self.subTest(flag=flag, value=value):
                    ok, errors = self._validate(self._base(**{flag: value}))
                    self.assertFalse(ok)
                    self.assertTrue(any(flag in error for error in errors))

    def test_sample_generation_preserves_existing_staged_file(self):
        with tempfile.TemporaryDirectory() as directory:
            context_dir = Path(directory)
            template = context_dir / "user_feedback.template.json"
            staged = context_dir / "user_feedback.json"
            template.write_text('{"sample":true}', encoding="utf-8")
            staged.write_text('{"production":true}', encoding="utf-8")

            with contextlib.redirect_stdout(io.StringIO()) as output:
                validate_context.generate_sample(directory, "feedback")

            self.assertEqual(staged.read_text(encoding="utf-8"), '{"production":true}')
            self.assertIn("preserved", output.getvalue())


class SafeTaskRollbackTest(unittest.TestCase):
    def test_reverts_modified_removes_created_and_preserves_unrelated_files(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            modified = root / "lib" / "existing.dart"
            modified.parent.mkdir(parents=True)
            modified.write_text("original", encoding="utf-8")

            unrelated = root / "lib" / "user_wip.dart"
            unrelated.write_text("user work", encoding="utf-8")

            created = root / "test" / "new_test.dart"

            snap = fp.snapshot_task_files(
                ["lib/existing.dart", "test/new_test.dart"], repo_root=directory
            )

            modified.write_text("broken change", encoding="utf-8")
            created.parent.mkdir(parents=True)
            created.write_text("bad test", encoding="utf-8")
            unrelated.write_text("user work still dirty", encoding="utf-8")

            reverted = fp.rollback_task_files(snap, repo_root=directory)
            self.assertEqual(sorted(reverted), ["lib/existing.dart", "test/new_test.dart"])
            self.assertEqual(modified.read_text(encoding="utf-8"), "original")
            self.assertFalse(created.exists())
            self.assertEqual(unrelated.read_text(encoding="utf-8"), "user work still dirty")

    def test_rejects_path_traversal(self):
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaisesRegex(ValueError, "outside repository"):
                fp.snapshot_task_files(["../outside.dart"], repo_root=directory)


class RunSummaryAndWebhookTest(unittest.TestCase):
    def test_format_run_summary_markdown_includes_marker(self):
        md = metrics_summary.format_run_summary_markdown({
            "mode": "autonomous",
            "stages": "full",
            "dry_run": True,
            "focus": "agentic trading",
            "duration_seconds": 1.5,
            "iterations_completed": 1,
            "items_completed": 2,
            "items_failed": 0,
            "circuit_breaker_tripped": False,
            "release_cadence": "milestone",
            "release_threshold": 2,
        })
        self.assertIn(metrics_summary.SUMMARY_COMMENT_MARKER, md)
        self.assertIn("agentic trading", md)
        self.assertIn("`2`", md)

    def test_build_webhook_payload_adapts_slack_and_discord(self):
        entry = {"mode": "autonomous", "stages": "full", "dry_run": False}
        slack = metrics_summary.build_webhook_payload(
            entry, "https://hooks.slack.com/services/T00/B00/XXX"
        )
        self.assertIn("text", slack)
        self.assertNotIn("content", slack)

        discord = metrics_summary.build_webhook_payload(
            entry, "https://discord.com/api/webhooks/123/abc"
        )
        self.assertIn("content", discord)
        self.assertNotIn("text", discord)


if __name__ == "__main__":
    unittest.main()
