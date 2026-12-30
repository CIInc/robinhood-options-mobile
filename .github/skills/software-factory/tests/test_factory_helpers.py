"""Unit tests for Software Factory helper scripts (stdlib unittest, no deps).

Run from anywhere:
    python3 -m unittest discover -s .github/skills/software-factory/tests -v
"""

import contextlib
from datetime import datetime, timezone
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
import release_planner as rp  # noqa: E402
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


class WorkflowHardeningImprovementsTest(unittest.TestCase):
    def setUp(self):
        fp.configure({})

    def tearDown(self):
        fp.configure({})

    def test_auto_ideate_and_model_tiering_defaults_and_validation(self):
        self.assertEqual(fp.auto_ideate, "when_empty")
        self.assertEqual(fp.model_tiering, "auto")
        self.assertEqual(fp.budget_profile, "eco")
        self.assertEqual(fp.max_iterations, 1)
        self.assertEqual(fp.weekly_run_limit, 0)
        self.assertEqual(fp.role_model("flash"), "flash")
        self.assertEqual(fp.role_model("inherit"), "inherit")

        # eco profile keeps only maker and critic on inherit
        self.assertEqual(fp.role_model_for("ideation"), "flash")
        self.assertEqual(fp.role_model_for("triage"), "flash")
        self.assertEqual(fp.role_model_for("reconciler"), "flash")
        self.assertEqual(fp.role_model_for("lifecycle"), "flash")
        self.assertEqual(fp.role_model_for("maker"), "inherit")
        self.assertEqual(fp.role_model_for("critic"), "inherit")

        # balanced restores ideation to inherit and default 3 autonomous iterations
        fp.configure({"budget_profile": "balanced"})
        self.assertEqual(fp.max_iterations, 3)
        self.assertEqual(fp.role_model_for("ideation"), "inherit")
        self.assertEqual(fp.role_model_for("triage"), "flash")
        self.assertEqual(fp.role_model_for("maker"), "inherit")

        # max uses inherit across all roles
        fp.configure({"budget_profile": "max"})
        self.assertEqual(fp.role_model_for("triage"), "inherit")
        self.assertEqual(fp.role_model_for("reconciler"), "inherit")

        # model_tiering=inherit overrides eco
        fp.configure({"budget_profile": "eco", "model_tiering": "inherit"})
        self.assertEqual(fp.role_model("flash"), "inherit")
        self.assertEqual(fp.role_model_for("triage"), "inherit")

        with self.assertRaisesRegex(ValueError, "auto_ideate"):
            fp.configure({"auto_ideate": "sometimes"})
        with self.assertRaisesRegex(ValueError, "model_tiering"):
            fp.configure({"model_tiering": "turbo"})
        with self.assertRaisesRegex(ValueError, "budget_profile"):
            fp.configure({"budget_profile": "ultra"})
        with self.assertRaisesRegex(ValueError, "weekly_run_limit"):
            fp.configure({"weekly_run_limit": -1})

    def test_weekly_run_budget_counts_only_recent_non_dry_runs(self):
        from datetime import datetime, timedelta, timezone
        now = datetime(2026, 12, 19, 12, 0, tzinfo=timezone.utc)
        metrics = {
            "runs": [
                {"timestamp": (now - timedelta(days=1)).isoformat(), "dry_run": False},
                {"timestamp": (now - timedelta(days=3)).isoformat(), "dry_run": False},
                {"timestamp": (now - timedelta(days=2)).isoformat(), "dry_run": True},
                {"timestamp": (now - timedelta(days=10)).isoformat(), "dry_run": False},
            ]
        }
        with tempfile.TemporaryDirectory() as tmpdir:
            metrics_path = os.path.join(tmpdir, "metrics.json")
            with open(metrics_path, "w", encoding="utf-8") as f:
                json.dump(metrics, f)

            allowed, used, limit = fp.check_weekly_run_budget(
                metrics_file=metrics_path, limit=2, now=now
            )
            self.assertFalse(allowed)
            self.assertEqual(used, 2)
            self.assertEqual(limit, 2)

            allowed3, used3, _ = fp.check_weekly_run_budget(
                metrics_file=metrics_path, limit=3, now=now
            )
            self.assertTrue(allowed3)
            self.assertEqual(used3, 2)

    def test_persistent_config_and_env_precedence(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            cfg_path = os.path.join(tmpdir, "factory_config.json")
            with open(cfg_path, "w", encoding="utf-8") as f:
                json.dump({
                    "budget_profile": "balanced",
                    "weekly_run_limit": 7,
                    "weekly_weight_limit": 12.5,
                }, f)

            with patch.dict(os.environ, {"FACTORY_WEEKLY_RUN_LIMIT": "4"}, clear=False):
                fp.configure({"config_file": cfg_path, "budget_profile": "eco"})
                self.assertEqual(fp.budget_profile, "eco")          # explicit wins
                self.assertEqual(fp.weekly_run_limit, 4)            # env beats config
                self.assertEqual(fp.weekly_weight_limit, 12.5)      # config fallback

    def test_complexity_auto_tiering_and_adaptive_downshift_and_weights(self):
        from datetime import datetime, timedelta, timezone
        fp.configure({"budget_profile": "eco"})
        self.assertEqual(fp.role_model_for("maker", task_size="small"), "flash")
        self.assertEqual(fp.role_model_for("maker", task_size="medium"), "inherit")
        self.assertEqual(fp.role_model_for("maker", task_size="large"), "inherit")
        self.assertEqual(fp.role_model_for("critic", task_size="small"), "inherit")

        # Weighted run cost units
        w_eco = fp.estimate_run_weight("single", 1, 1, "eco", repair_turns=0)
        w_par = fp.estimate_run_weight("implement-batch", 2, 1, "max", repair_turns=2)
        self.assertLess(w_eco, w_par)

        now = datetime(2026, 12, 19, 12, 0, tzinfo=timezone.utc)
        metrics = {
            "runs": [
                {
                    "timestamp": (now - timedelta(days=1)).isoformat(),
                    "dry_run": False,
                    "estimated_cost_units": 3.5,
                },
                {
                    "timestamp": (now - timedelta(days=2)).isoformat(),
                    "dry_run": False,
                    "estimated_cost_units": 3.5,
                },
            ]
        }
        with tempfile.TemporaryDirectory() as tmpdir:
            metrics_path = os.path.join(tmpdir, "metrics.json")
            with open(metrics_path, "w", encoding="utf-8") as f:
                json.dump(metrics, f)

            # 7.0 / 10.0 = 70% -> allowed, auto-downshift balanced -> eco
            status = fp.resolve_effective_budget_profile(
                metrics_file=metrics_path,
                profile="balanced",
                run_limit=0,
                weight_limit=10.0,
                now=now,
            )
            self.assertTrue(status["allowed"])
            self.assertTrue(status["downshifted"])
            self.assertEqual(status["effective_profile"], "eco")
            self.assertEqual(status["used_weight"], 7.0)

            preflight = fp.format_budget_preflight(status)
            self.assertIn("auto-downshifted", preflight)
            self.assertIn("7.0/10.0 units", preflight)

            # 7.0 / 7.0 = 100% -> blocked
            blocked = fp.resolve_effective_budget_profile(
                metrics_file=metrics_path,
                profile="balanced",
                run_limit=0,
                weight_limit=7.0,
                now=now,
            )
            self.assertFalse(blocked["allowed"])

    def test_efficiency_upgrades_overlap_invariants_diff_stale_and_taxonomy(self):
        from datetime import datetime, timedelta, timezone

        # 1. Open PR file overlap detection
        open_prs = [
            {
                "number": 390,
                "title": "Spread Payoff Chart",
                "files": [{"path": "src/robinhood_options_mobile/lib/widgets/spread_payoff_chart_widget.dart"}],
            }
        ]
        overlaps = fp.check_open_pr_file_overlap(
            ["src/robinhood_options_mobile/lib/widgets/spread_payoff_chart_widget.dart"],
            open_prs=open_prs,
        )
        self.assertEqual(len(overlaps), 1)
        self.assertEqual(overlaps[0]["pr"], 390)

        # 2. Scoped invariants omit unrelated Cloud Functions rules for pure widget tasks
        ui_invs = fp.build_applicable_invariants(
            ["src/robinhood_options_mobile/lib/widgets/spread_payoff_chart_widget.dart"]
        )
        self.assertTrue(any("UI accessibility" in i for i in ui_invs))
        self.assertFalse(any("Cloud Functions" in i for i in ui_invs))

        fn_invs = fp.build_applicable_invariants(
            ["src/robinhood_options_mobile/functions/src/gamma-exposure.ts"]
        )
        self.assertTrue(any("Cloud Functions" in i for i in fn_invs))
        self.assertFalse(any("UI accessibility" in i for i in fn_invs))

        # 3. Diff-only Critic prompt truncates oversized diffs safely
        big_diff = "+line\n" * 5000
        critic_prompt = fp.build_critic_diff_prompt(
            title="Test",
            criteria=["Works"],
            target_files=["src/robinhood_options_mobile/lib/widgets/foo_widget.dart"],
            diff_text=big_diff,
            max_diff_chars=200,
        )
        self.assertIn("diff truncated at 200 chars", critic_prompt)
        self.assertIn("avoid re-reading full multi-thousand-line files", critic_prompt)

        # 4. External context staleness & closed-issue dedup
        now = datetime(2026, 12, 19, 12, 0, tzinfo=timezone.utc)
        fresh_digest = {
            "developer_brief": {
                "brief_date": (now - timedelta(days=2)).date().isoformat(),
                "topics": [
                    {"topic": "Interactive Multi-Leg Payoff Chart"},
                    {"topic": "Intraday Agentic Trading Cron Cost Spike"},
                ],
            }
        }
        filtered = fp.filter_stale_context(
            fresh_digest,
            closed_issue_titles=["Interactive Multi-Leg Payoff Chart"],
            max_age_days=14,
            now=now,
        )
        remaining = [t["topic"] for t in filtered["developer_brief"]["topics"]]
        self.assertEqual(remaining, ["Intraday Agentic Trading Cron Cost Spike"])

        stale_digest = {
            "developer_brief": {
                "brief_date": (now - timedelta(days=30)).date().isoformat(),
                "topics": [{"topic": "Old thread"}],
            }
        }
        self.assertNotIn(
            "developer_brief",
            fp.filter_stale_context(stale_digest, max_age_days=14, now=now),
        )

        mixed_age_digest = {
            "developer_brief": {
                "brief_date": now.date().isoformat(),
                "topics": [
                    {
                        "topic": "Fresh topic",
                        "first_seen": (now - timedelta(days=3)).date().isoformat(),
                        "last_updated": (now - timedelta(days=1)).date().isoformat(),
                    },
                    {
                        "topic": "Stale topic inside fresh file",
                        "first_seen": (now - timedelta(days=30)).date().isoformat(),
                        "last_updated": (now - timedelta(days=20)).date().isoformat(),
                    },
                ],
            }
        }
        mixed_filtered = fp.filter_stale_context(mixed_age_digest, max_age_days=14, now=now)
        self.assertEqual(
            [t["topic"] for t in mixed_filtered["developer_brief"]["topics"]],
            ["Fresh topic"],
        )

        # 5. Failure-mode taxonomy
        self.assertEqual(fp.classify_failure_reason(["RenderFlex overflowed"]), "widget_overflow")
        self.assertEqual(fp.classify_failure_reason(["dart format failed"]), "format")
        self.assertEqual(fp.classify_failure_reason(["dart analyze undefined_getter"]), "analyze")
        self.assertEqual(fp.classify_failure_reason(["flutter test failed"]), "unit_test")
        self.assertEqual(fp.classify_failure_reason(["missing screenshot"]), "ui_missing_runtime")
        self.assertEqual(fp.classify_failure_reason(["PR closed without merging"]), "pr_rejected")
        self.assertEqual(fp.classify_failure_reason(["balance masking violation"]), "critic_invariant")

    def test_pr_json_states_merged_open_and_closed_rejection(self):
        merged_proc = subprocess.CompletedProcess(
            args=["gh"],
            returncode=0,
            stdout=json.dumps({
                "state": "MERGED",
                "mergedAt": "2026-12-08T12:00:00Z",
                "url": "https://github.com/org/repo/pull/42",
                "baseRefName": "main",
            }),
            stderr="",
        )
        with patch.object(fp.subprocess, "run", return_value=merged_proc):
            outcome = fp.verify_merged_pull_requests([42])
        self.assertEqual(outcome["merged"], [42])
        self.assertEqual(outcome["rejected"], [])
        self.assertEqual(outcome["base_branch"], "main")

        open_proc = subprocess.CompletedProcess(
            args=["gh"],
            returncode=0,
            stdout=json.dumps({
                "state": "OPEN",
                "mergedAt": None,
                "url": "https://github.com/org/repo/pull/43",
                "baseRefName": "main",
            }),
            stderr="",
        )
        with patch.object(fp.subprocess, "run", return_value=open_proc):
            with self.assertRaisesRegex(RuntimeError, "PR #43 is not merged"):
                fp.verify_merged_pull_requests([43])

        closed_proc = subprocess.CompletedProcess(
            args=["gh"],
            returncode=0,
            stdout=json.dumps({
                "state": "CLOSED",
                "mergedAt": None,
                "url": "https://github.com/org/repo/pull/44",
                "baseRefName": "main",
            }),
            stderr="",
        )
        state = {
            "pending_prs": [44],
            "pending_pr_issues": {"44": [355]},
            "failed_tasks": [],
            "rejected_prs": [],
        }
        with patch.object(fp.subprocess, "run", return_value=closed_proc), \
                patch.object(fp, "save_run_state") as save, \
                patch.object(fp, "sync_base_branch") as sync:
            fp.resume_pending_pull_requests(state, resume_enabled=True, sync_git=True)
        self.assertEqual(state["pending_prs"], [])
        self.assertEqual(state["pending_pr_issues"], {})
        self.assertEqual(state["rejected_prs"], [44])
        self.assertEqual(state["failed_tasks"], [355])
        save.assert_called_once_with(state)
        sync.assert_called_once_with("main")

    def test_sync_base_branch_checks_clean_tree_and_fast_forwards(self):
        dirty_proc = subprocess.CompletedProcess(
            args=["git"], returncode=0, stdout=" M lib/main.dart\n", stderr=""
        )
        with patch.object(fp.subprocess, "run", return_value=dirty_proc):
            with self.assertRaisesRegex(RuntimeError, "Tracked working-tree changes"):
                fp.sync_base_branch("main")

        clean = subprocess.CompletedProcess(args=["git"], returncode=0, stdout="", stderr="")
        on_feature = subprocess.CompletedProcess(
            args=["git"], returncode=0, stdout="feature/issue-42\n", stderr=""
        )
        with patch.object(
            fp.subprocess, "run", side_effect=[clean, on_feature, clean, clean]
        ) as run:
            fp.sync_base_branch("main", repo_root=".")
        self.assertEqual(run.call_count, 4)

    def test_verify_maker_outputs_validates_screenshot_files_on_disk(self):
        with tempfile.TemporaryDirectory() as directory:
            shot = Path(directory) / "artifacts" / "screen.png"
            shot.parent.mkdir(parents=True)
            shot.write_bytes(b"png-bytes")

            maker_ok = {
                "success": True,
                "visual_validation": {
                    "app_launched": True,
                    "runtime": "macOS desktop",
                    "screenshots": ["artifacts/screen.png"],
                    "ux_review": "Checked layout.",
                },
            }
            ok, issues = fp.verify_maker_outputs(
                maker_ok,
                ["src/robinhood_options_mobile/lib/widgets/home_widget.dart"],
                [],
                require_visual_validation=True,
                run_commands=False,
                repo_root=directory,
            )
            self.assertTrue(ok)
            self.assertEqual(issues, [])

            maker_missing = {
                "success": True,
                "visual_validation": {
                    "app_launched": True,
                    "runtime": "macOS desktop",
                    "screenshots": ["artifacts/missing.png"],
                    "ux_review": "Checked layout.",
                },
            }
            ok_missing, issues_missing = fp.verify_maker_outputs(
                maker_missing,
                ["src/robinhood_options_mobile/lib/widgets/home_widget.dart"],
                [],
                require_visual_validation=True,
                run_commands=False,
                repo_root=directory,
            )
            self.assertFalse(ok_missing)
            self.assertTrue(any("missing or empty" in msg for msg in issues_missing))

    def test_detect_flutter_runtimes_and_specialist_routing(self):
        devices_proc = subprocess.CompletedProcess(
            args=["flutter"],
            returncode=0,
            stdout=json.dumps([
                {"id": "macos", "name": "macOS", "isSupported": True},
                {"id": "bad", "name": "Unsupported", "isSupported": False},
            ]),
            stderr="",
        )
        with patch.object(fp.subprocess, "run", return_value=devices_proc):
            runtimes = fp.detect_available_flutter_runtimes()
        self.assertEqual([r["id"] for r in runtimes], ["macos"])

        self.assertEqual(
            fp.specialist_type_for_targets([
                "src/robinhood_options_mobile/firebase/firestore.rules"
            ]),
            "firestore-rules-author",
        )
        self.assertIsNone(
            fp.specialist_type_for_targets([
                "src/robinhood_options_mobile/lib/services/account_service.dart"
            ])
        )

    def test_factory_workflow_entrypoint_and_running_loop_guard(self):
        import ast
        import asyncio

        workflow_path = (
            Path(__file__).resolve().parent.parent / "scripts" / "factory_workflow.py"
        )
        source = workflow_path.read_text(encoding="utf-8")
        # Must compile cleanly under run_workflow's top-level-await mode.
        compile(source, str(workflow_path), "exec", flags=ast.PyCF_ALLOW_TOP_LEVEL_AWAIT)
        self.assertIn('await _ns["run_pipeline"]()', source)

        # Calling factory_pipeline.main() inside an active event loop must raise
        # an actionable error pointing to factory_workflow.py.
        async def call_main_in_loop():
            fp.main(["--dry-run"])

        with self.assertRaisesRegex(RuntimeError, "factory_workflow\\.py"):
            asyncio.run(call_main_in_loop())


class ReleasePlannerCohortTest(unittest.TestCase):
    def test_pubspec_parsing_bump_and_update(self):
        sample = "name: app\nversion: 0.62.12+219\nenvironment:\n"
        ver, ver_tuple, build = rp.parse_pubspec_version(sample)
        self.assertEqual(ver, "0.62.12")
        self.assertEqual(ver_tuple, (0, 62, 12))
        self.assertEqual(build, 219)

        next_patch, next_build = rp.compute_next_version(ver_tuple, build, "patch")
        self.assertEqual((next_patch, next_build), ("0.62.13", 220))

        next_minor, minor_build = rp.compute_next_version(ver_tuple, build, "minor")
        self.assertEqual((next_minor, minor_build), ("0.63.0", 220))

        updated = rp.update_pubspec_version(sample, next_patch, next_build)
        self.assertIn("version: 0.62.13+220\n", updated)

    def test_existing_untagged_bump_and_non_mobile_skip(self):
        existing_plan = rp.evaluate_release_plan(
            current_version="0.62.13",
            version_tuple=(0, 62, 13),
            current_build=220,
            latest_tag="v0.62.12",
            tag_exists_for_current=False,
            changed_files=["src/robinhood_options_mobile/pubspec.yaml"],
            commit_subjects=["chore: bump version"],
            merged_prs=[],
            open_prs=[],
        )
        self.assertTrue(existing_plan["should_release"])
        self.assertFalse(existing_plan["needs_file_update"])
        self.assertEqual(existing_plan["decision"], "release_existing_bump")
        self.assertEqual(existing_plan["target_version"], "0.62.13")

        retry_plan = rp.evaluate_release_plan(
            current_version="0.62.13",
            version_tuple=(0, 62, 13),
            current_build=220,
            latest_tag="v0.62.12",
            tag_exists_for_current=False,
            pubspec_changed_in_head=False,
            changed_files=["src/robinhood_options_mobile/lib/main.dart"],
            commit_subjects=["fix: follow-up"],
            merged_prs=[],
            open_prs=[],
        )
        self.assertTrue(retry_plan["should_release"])
        self.assertTrue(retry_plan["needs_file_update"])
        self.assertEqual(retry_plan["target_version"], "0.62.13")
        self.assertEqual(retry_plan["target_build"], 221)

        skip_plan = rp.evaluate_release_plan(
            current_version="0.62.12",
            version_tuple=(0, 62, 12),
            current_build=219,
            latest_tag="v0.62.12",
            tag_exists_for_current=True,
            changed_files=["docs/software-factory.md", "src/robinhood_options_mobile/functions/src/index.ts"],
            commit_subjects=["docs: update factory guide"],
            merged_prs=[],
            open_prs=[],
        )
        self.assertFalse(skip_plan["should_release"])
        self.assertEqual(skip_plan["decision"], "skip_no_mobile_changes")

    def test_coupled_open_pr_holds_while_unrelated_or_draft_or_stale_does_not(self):
        now = datetime(2026, 12, 9, 12, 0, 0, tzinfo=timezone.utc)
        merged = [{
            "number": 401,
            "title": "feat(trading): add spread guard",
            "labels": [],
            "milestone": {"title": "v0.63"},
            "files": [{"path": "src/robinhood_options_mobile/lib/widgets/trade.dart"}],
        }]

        # Coupled by scope within 24h -> holds
        held_plan = rp.evaluate_release_plan(
            current_version="0.62.12",
            version_tuple=(0, 62, 12),
            current_build=219,
            latest_tag="v0.62.12",
            tag_exists_for_current=True,
            changed_files=["src/robinhood_options_mobile/lib/widgets/trade.dart"],
            commit_subjects=["feat(trading): add spread guard"],
            merged_prs=merged,
            open_prs=[{
                "number": 402,
                "title": "fix(trading): align spread guard tooltip",
                "isDraft": False,
                "labels": [],
                "milestone": None,
                "updatedAt": "2026-12-09T10:00:00Z",
                "files": [{"path": "src/robinhood_options_mobile/lib/widgets/trade_sheet.dart"}],
            }],
            now_utc=now,
        )
        self.assertFalse(held_plan["should_release"])
        self.assertEqual(held_plan["decision"], "hold_for_open_cohort")
        self.assertEqual(held_plan["holding_open_prs"][0]["number"], 402)

        # Unrelated scope, draft, or stale (>24h) -> releases immediately
        ready_plan = rp.evaluate_release_plan(
            current_version="0.62.12",
            version_tuple=(0, 62, 12),
            current_build=219,
            latest_tag="v0.62.12",
            tag_exists_for_current=True,
            changed_files=["src/robinhood_options_mobile/lib/widgets/trade.dart"],
            commit_subjects=["feat(trading): add spread guard"],
            merged_prs=merged,
            open_prs=[
                {
                    "number": 403,
                    "title": "feat(settings): dark theme",
                    "isDraft": False,
                    "labels": [],
                    "milestone": None,
                    "updatedAt": "2026-12-09T11:00:00Z",
                    "files": [{"path": "src/robinhood_options_mobile/lib/widgets/settings.dart"}],
                },
                {
                    "number": 404,
                    "title": "feat(trading): draft follow-up",
                    "isDraft": True,
                    "labels": [],
                    "milestone": {"title": "v0.63"},
                    "updatedAt": "2026-12-09T11:30:00Z",
                    "files": [{"path": "src/robinhood_options_mobile/lib/widgets/trade.dart"}],
                },
                {
                    "number": 405,
                    "title": "fix(trading): stale pr",
                    "isDraft": False,
                    "labels": [],
                    "milestone": None,
                    "updatedAt": "2026-12-07T08:00:00Z",
                    "files": [{"path": "src/robinhood_options_mobile/lib/widgets/trade.dart"}],
                },
            ],
            now_utc=now,
        )
        self.assertTrue(ready_plan["should_release"])
        self.assertEqual(ready_plan["decision"], "release_cohort_ready")
        self.assertEqual(ready_plan["target_version"], "0.62.13")
        self.assertEqual(ready_plan["target_build"], 220)

    def test_hotfix_and_anti_starvation_cap_and_minor_override(self):
        now = datetime(2026, 12, 9, 12, 0, 0, tzinfo=timezone.utc)
        coupled_open = [{
            "number": 410,
            "title": "feat(trading): follow-up",
            "isDraft": False,
            "labels": [],
            "milestone": None,
            "updatedAt": "2026-12-09T11:00:00Z",
            "files": [{"path": "src/robinhood_options_mobile/lib/widgets/trade.dart"}],
        }]

        hotfix_plan = rp.evaluate_release_plan(
            current_version="0.62.12",
            version_tuple=(0, 62, 12),
            current_build=219,
            latest_tag="v0.62.12",
            tag_exists_for_current=True,
            changed_files=["src/robinhood_options_mobile/lib/widgets/trade.dart"],
            commit_subjects=["fix(trading): urgent crash"],
            merged_prs=[{
                "number": 409,
                "title": "fix(trading): urgent crash",
                "labels": [{"name": "hotfix"}],
                "files": [{"path": "src/robinhood_options_mobile/lib/widgets/trade.dart"}],
            }],
            open_prs=coupled_open,
            now_utc=now,
        )
        self.assertTrue(hotfix_plan["should_release"])
        self.assertEqual(hotfix_plan["decision"], "release_hotfix")

        many_merged = [
            {
                "number": 411 + i,
                "title": f"feat(trading): item {i}",
                "labels": [{"name": "minor-release"}] if i == 0 else [],
                "files": [{"path": "src/robinhood_options_mobile/lib/widgets/trade.dart"}],
            }
            for i in range(5)
        ]
        capped_plan = rp.evaluate_release_plan(
            current_version="0.62.12",
            version_tuple=(0, 62, 12),
            current_build=219,
            latest_tag="v0.62.12",
            tag_exists_for_current=True,
            changed_files=["src/robinhood_options_mobile/lib/widgets/trade.dart"],
            commit_subjects=["feat(trading): batch"],
            merged_prs=many_merged,
            open_prs=coupled_open,
            max_batch_size=5,
            now_utc=now,
        )
        self.assertTrue(capped_plan["should_release"])
        self.assertEqual(capped_plan["target_version"], "0.63.0")
        self.assertEqual(capped_plan["target_build"], 220)

    def test_promote_changelog_unreleased_and_backfills_missing_prs(self):
        sample = (
            "# Changelog\n\n"
            "## [Unreleased]\n\n"
            "### Added\n"
            "- Spread guard (#401)\n\n"
            "## [0.62.12] - 2026-12-07\n\n"
            "### Fixed\n"
            "- Previous fix\n"
        )
        updated, notes = rp.promote_changelog_unreleased(
            sample,
            "0.62.13",
            "2026-12-09",
            [
                {"number": 401, "title": "feat(trading): spread guard", "url": "https://github.com/org/repo/pull/401"},
                {"number": 402, "title": "fix(trading): tooltip alignment", "url": "https://github.com/org/repo/pull/402"},
            ],
        )
        self.assertIn("## [Unreleased]\n\n## [0.62.13] - 2026-12-09", updated)
        self.assertIn("Spread guard (#401)", notes)
        self.assertIn("fix(trading): tooltip alignment ([#402](https://github.com/org/repo/pull/402))", notes)
        self.assertEqual(notes.count("#401"), 1)

    def test_roadmap_version_inference_and_monotonic_fallback(self):
        roadmap = (
            "### v0.65.0: Capital Protection (Target: Mar 2027)\n"
            "- [x] Bracket orders (#108)\n"
            "- [x] Drift monitor (#337)\n\n"
            "### v0.66.0: Earnings Intelligence (Target: Q2 2027)\n"
            "- [x] Implied move (#301)\n"
            "- [x] Blackout gate (#340)\n\n"
            "### v0.67.0: Schwab Parity (Target: Q2 2027)\n"
            "- [ ] Schwab parity (#138)\n"
            "- [ ] Batch rebalancing (#302)\n"
        )
        inferred = rp.infer_roadmap_version(
            roadmap,
            commit_subjects=["feat(agentic-trading): blackout gate (#340)"],
        )
        self.assertEqual(inferred, ("0.66.0", (0, 66, 0)))

        plan = rp.evaluate_release_plan(
            current_version="0.62.15",
            version_tuple=(0, 62, 15),
            current_build=223,
            latest_tag="v0.62.15",
            tag_exists_for_current=True,
            changed_files=["src/robinhood_options_mobile/lib/main.dart"],
            commit_subjects=["feat(agentic-trading): blackout gate (#340)"],
            merged_prs=[],
            open_prs=[],
            roadmap_text=roadmap,
        )
        self.assertEqual(plan["target_version"], "0.66.0")
        self.assertEqual(plan["target_build"], 224)
        self.assertEqual(plan["bump_applied"], "roadmap")

        # Monotonic fallback: once already at 0.66.0, follow-up fix bumps patch.
        patch_plan = rp.evaluate_release_plan(
            current_version="0.66.0",
            version_tuple=(0, 66, 0),
            current_build=224,
            latest_tag="v0.66.0",
            tag_exists_for_current=True,
            changed_files=["src/robinhood_options_mobile/lib/main.dart"],
            commit_subjects=["fix(ui): adjust padding"],
            merged_prs=[],
            open_prs=[],
            roadmap_text=roadmap,
        )
        self.assertEqual(patch_plan["target_version"], "0.66.1")
        self.assertEqual(patch_plan["target_build"], 225)
        self.assertEqual(patch_plan["bump_applied"], "patch")

    def test_roadmap_version_ignores_unchecked_items_and_docs_commits(self):
        roadmap = (
            "### v0.68.0: Signal Quality (Target: Q2 2027)\n"
            "- [x] Macro catalyst blackout (#363)\n\n"
            "### v0.70.0: AI Strategy Copilot (Target: Q3 2027)\n"
            "- [ ] Lock-screen privacy (#365)\n"
            "- [ ] Investor groups 2.0 (#366)\n"
        )
        inferred = rp.infer_roadmap_version(
            roadmap,
            commit_subjects=[
                "docs(roadmap): record ideated v0.68-v0.70 items (#363, #364, #365, #366)",
                "feat(trading): add scheduled macro catalyst blackout guard (#363)",
            ],
        )
        self.assertEqual(inferred, ("0.68.0", (0, 68, 0)))


class RoadmapReconciliationGateTest(unittest.TestCase):
    def test_requires_reconciled_true(self):
        ok, issues = fp.verify_roadmap_reconciliation(
            [{"issue_number": 346, "title": "AI Strategy Copilot"}],
            {"reconciled": False, "summary": "skipped"},
            diff_text="+ - [x] AI Strategy Copilot (#346)\n",
        )
        self.assertFalse(ok)
        self.assertTrue(any("reconciled=True" in i for i in issues))

    def test_rejects_empty_roadmap_diff(self):
        ok, issues = fp.verify_roadmap_reconciliation(
            [{"issue_number": 346, "title": "AI Strategy Copilot"}],
            {"reconciled": True},
            diff_text="",
        )
        self.assertFalse(ok)
        self.assertTrue(any("not modified" in i for i in issues))

    def test_rejects_remaining_unchecked_issue_and_missing_checked(self):
        with tempfile.TemporaryDirectory() as tmp:
            roadmap = Path(tmp) / "ROADMAP.md"
            roadmap.write_text(
                "- [ ] Natural Language AI Strategy Copilot "
                "([#346](https://github.com/CIInc/robinhood-options-mobile/issues/346))\n",
                encoding="utf-8",
            )
            ok, issues = fp.verify_roadmap_reconciliation(
                [{"issue_number": 346, "title": "AI Strategy Copilot"}],
                {"reconciled": True},
                repo_root=tmp,
                diff_text="+ some unrelated edit\n",
            )
            self.assertFalse(ok)
            self.assertTrue(any("unchecked" in i and "#346" in i for i in issues))
            self.assertTrue(any("does not contain a checked" in i and "#346" in i for i in issues))

    def test_passes_when_issue_checked_off_in_roadmap(self):
        with tempfile.TemporaryDirectory() as tmp:
            roadmap = Path(tmp) / "ROADMAP.md"
            roadmap.write_text(
                "- [x] Natural Language AI Strategy Copilot "
                "([#346](https://github.com/CIInc/robinhood-options-mobile/issues/346))\n",
                encoding="utf-8",
            )
            ok, issues = fp.verify_roadmap_reconciliation(
                [{"issue_number": 346, "title": "AI Strategy Copilot"}],
                {"reconciled": True},
                repo_root=tmp,
                diff_text=(
                    "- - [ ] Natural Language AI Strategy Copilot ([#346](...))\n"
                    "+ - [x] Natural Language AI Strategy Copilot ([#346](...))\n"
                ),
            )
            self.assertTrue(ok)
            self.assertEqual(issues, [])

    def test_title_only_task_requires_new_checked_line_in_diff(self):
        with tempfile.TemporaryDirectory() as tmp:
            ok_fail, issues_fail = fp.verify_roadmap_reconciliation(
                [{"title": "Polish portfolio header"}],
                {"reconciled": True},
                repo_root=tmp,
                diff_text="+ updated intro paragraph\n",
            )
            self.assertFalse(ok_fail)
            self.assertTrue(any("newly checked" in i for i in issues_fail))

            ok_pass, issues_pass = fp.verify_roadmap_reconciliation(
                [{"title": "Polish portfolio header"}],
                {"reconciled": True},
                repo_root=tmp,
                diff_text="+ - [x] Polish portfolio header\n",
            )
            self.assertTrue(ok_pass)
            self.assertEqual(issues_pass, [])


if __name__ == "__main__":
    unittest.main()
