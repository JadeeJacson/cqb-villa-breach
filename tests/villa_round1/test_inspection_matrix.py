import copy
import importlib.util
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('matrix', ROOT / 'tools/villa_m1/inspection_matrix.py')
matrix = importlib.util.module_from_spec(spec)
spec.loader.exec_module(matrix)


class InspectionMatrix(unittest.TestCase):
    def setUp(self):
        self.topology, self.hashes = matrix.load_topology()
        self.rows = matrix.seed_rows(self.topology)

    def test_actual_37_rooms(self):
        self.assertEqual(len(self.topology['rooms']), 37)
        self.assertEqual(sum(r['kind'] == 'region' for r in self.rows), 148)

    def test_30_doors_both_sides_all_views(self):
        self.assertEqual(sum(r['kind'] == 'door' for r in self.rows), 240)

    def test_46_routes_both_ways(self):
        self.assertEqual(sum(r['kind'] == 'route' for r in self.rows), 92)

    def test_no_automatic_passes(self):
        self.assertEqual(matrix.validate_rows(self.rows, self.rows), {'not_checked': 480})
        self.assertTrue(all(r['retest_status'] == 'not_run' for r in self.rows))

    def test_missing_check_rejected(self):
        with self.assertRaises(ValueError):
            matrix.validate_rows(self.rows[:-1], self.rows)

    def test_duplicate_check_rejected(self):
        with self.assertRaises(ValueError):
            matrix.validate_rows(self.rows + [self.rows[0]], self.rows)

    def test_pass_requires_evidence(self):
        rows = copy.deepcopy(self.rows)
        rows[0]['status'] = 'passed'
        with self.assertRaisesRegex(ValueError, 'without evidence'):
            matrix.validate_rows(rows, self.rows)

    def test_failure_requires_issue(self):
        rows = copy.deepcopy(self.rows)
        rows[0]['status'] = 'failed'
        with self.assertRaisesRegex(ValueError, 'without issue'):
            matrix.validate_rows(rows, self.rows)

    def test_cannot_change_region_identity(self):
        rows = copy.deepcopy(self.rows)
        rows[0]['region'] = 'different'
        with self.assertRaisesRegex(ValueError, 'identity'):
            matrix.validate_rows(rows, self.rows)

    def test_original_spec_fingerprints(self):
        self.assertEqual(len(self.hashes), 4)
        self.assertTrue(all(len(h) == 64 for h in self.hashes.values()))

    def test_seed_cannot_overwrite(self):
        with tempfile.TemporaryDirectory() as d:
            out = Path(d) / 'matrix.csv'
            matrix.main(['seed', '--output', str(out)])
            original = out.read_bytes()
            with self.assertRaises(FileExistsError):
                matrix.main(['seed', '--output', str(out)])
            self.assertEqual(out.read_bytes(), original)

    def test_fresh_ledger_fails_acceptance_check(self):
        with tempfile.TemporaryDirectory() as d:
            out = Path(d) / 'matrix.csv'
            matrix.main(['seed', '--output', str(out)])
            self.assertEqual(matrix.main(['check', '--output', str(out)]), 1)


if __name__ == '__main__':
    unittest.main()
