"""The exploratory instrument is never a map acceptance certificate."""
import importlib.util
import json
from pathlib import Path
import unittest
from unittest import mock
import tempfile

SPEC = importlib.util.spec_from_file_location("runner", Path(__file__).resolve().parents[1] / "run_regression.py")
RUNNER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(RUNNER)


class AuditGateTests(unittest.TestCase):
    def payload(self):
        return dict(protocol=1, requested_maps=[0, 1, 2, 3], completed_maps=[0, 1, 2, 3],
                    requested_categories=list(RUNNER.AUDIT_CATEGORIES),
                    completed_checks={str(i): list(RUNNER.AUDIT_CATEGORIES) for i in range(4)},
                    map_acceptance="not_assessed", fatal_errors=[], candidate_groups={"0:doors": 2},
                    query_counts={"0:reachable": 10}, samples={f"{i}:readiness": {"ready": True} for i in range(4)})

    def text(self, payload=None):
        return "[MAP-AUDIT] " + json.dumps(self.payload() if payload is None else payload) + "\n"

    def result(self, payload=None, prefix="", code=0, **kwargs):
        return RUNNER.assess("map_audit", code, prefix + self.text(payload), **kwargs)

    def test_completed_instrument_is_not_map_acceptance(self):
        result = self.result()
        self.assertTrue(result["passed"])
        self.assertEqual(result["map_acceptance"], "not_assessed")
        self.assertEqual(result["candidate_summary_groups"], 2)

    def test_native_error_rejects_zero_exit_and_complete_report(self):
        self.assertFalse(self.result(prefix="ERROR: native nav failure\n")["passed"])

    def test_missing_report_fails(self):
        self.assertFalse(RUNNER.assess("map_audit", 0, "all maps fine\n")["passed"])

    def test_duplicate_report_fails(self):
        self.assertFalse(RUNNER.assess("map_audit", 0, self.text() * 2)["passed"])

    def test_invalid_json_fails(self):
        self.assertFalse(RUNNER.assess("map_audit", 0, "[MAP-AUDIT] {bad}\n")["passed"])

    def test_missing_map_fails(self):
        p = self.payload(); p["completed_maps"] = [0, 1, 2]
        self.assertFalse(self.result(p)["passed"])

    def test_duplicate_map_is_not_full_coverage(self):
        p = self.payload(); p["completed_maps"] = [0, 1, 2, 2, 3]
        self.assertFalse(self.result(p)["passed"])

    def test_wrong_request_cannot_certify_coverage(self):
        p = self.payload(); p["requested_maps"] = [3]
        self.assertFalse(self.result(p)["passed"])

    def test_missing_category_fails(self):
        p = self.payload(); p["completed_checks"]["2"].remove("holes")
        self.assertFalse(self.result(p)["passed"])

    def test_invalid_fixture_fails(self):
        p = self.payload(); p["fatal_errors"] = ["invalid_origin"]
        self.assertFalse(self.result(p)["passed"])

    def test_lost_readiness_evidence_fails(self):
        p = self.payload(); p["samples"] = {}
        self.assertFalse(self.result(p)["passed"])

    def test_claiming_map_pass_fails(self):
        p = self.payload(); p["map_acceptance"] = "passed"
        self.assertFalse(self.result(p)["passed"])

    def test_boolean_protocol_is_not_integer_one(self):
        p = self.payload(); p["protocol"] = True
        self.assertFalse(self.result(p)["passed"])

    def test_nonzero_exit_and_timeout_fail(self):
        self.assertFalse(self.result(code=1)["passed"])
        self.assertFalse(self.result(timed_out=True)["passed"])

    def test_focused_run_requires_explicit_scope(self):
        p = self.payload(); p.update(requested_maps=[3], completed_maps=[3],
            requested_categories=["islands"], completed_checks={"3": ["islands"]})
        self.assertFalse(self.result(p)["passed"])
        self.assertTrue(self.result(p, expected_maps=[3], expected_categories=["islands"])["passed"])

    def test_compile_failure_stops_dependent_scenes(self):
        with tempfile.TemporaryDirectory() as output, \
                mock.patch("sys.argv", ["runner", "--godot", "godot", "--no-import", "--suites", "compile", "foundation", "--output", output]), \
                mock.patch.object(RUNNER.shutil, "which", return_value="/fake/godot"), \
                mock.patch.object(RUNNER.subprocess, "check_output", return_value="4.7.2.stable.test"), \
                mock.patch.object(RUNNER, "execute", return_value={"suite": "compile", "passed": False}) as execute:
            self.assertEqual(RUNNER.main(), 1)
            self.assertEqual(execute.call_count, 1)
            self.assertEqual(execute.call_args.args[0], "compile")

    def test_negative_candidate_count_is_invalid(self):
        p = self.payload(); p["candidate_groups"] = {"0:doors": -1}
        self.assertFalse(self.result(p)["passed"])


if __name__ == "__main__":
    unittest.main()
