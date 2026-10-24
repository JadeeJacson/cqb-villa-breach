"""Regression for P19 fixtures poisoning the full Godot project's class cache."""
import importlib.util
from pathlib import Path
import tempfile
import unittest

spec = importlib.util.spec_from_file_location("regression", Path(__file__).with_name("run_regression.py"))
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)

class ClassIsolation(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)

    def write(self, path, text):
        target = self.root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text, encoding="utf-8")

    def test_duplicate_is_rejected(self):
        self.write("scripts/player.gd", "class_name Player\nextends Node\n")
        self.write("tests/fixtures/player.gd", "extends Node\nclass_name Player\n")
        self.assertEqual(runner.duplicate_global_classes(self.root), {
            "Player": ["scripts/player.gd", "tests/fixtures/player.gd"]})

    def test_gdignore_excludes_entire_subtree(self):
        self.write("scripts/player.gd", "class_name Player\n")
        self.write("tests/training/.gdignore", "")
        self.write("tests/training/fixtures/player.gd", "class_name Player\n")
        self.assertEqual(runner.duplicate_global_classes(self.root), {})

    def test_ignored_sibling_does_not_hide_duplicate(self):
        self.write("tests/isolated/.gdignore", "")
        self.write("scripts/a.gd", "class_name Enemy\n")
        self.write("scripts/b.gd", "class_name Enemy\n")
        self.assertIn("Enemy", runner.duplicate_global_classes(self.root))

    def test_comments_and_non_scripts_are_not_classes(self):
        self.write("a.gd", "# class_name Player\nclass_name Enemy, 'res://icon.svg'\n")
        self.write("b.txt", "class_name Enemy\n")
        self.write("c.gd", "class_name Player\n")
        self.assertEqual(runner.duplicate_global_classes(self.root), {})

    def test_hidden_generated_cache_is_not_imported(self):
        self.write("scripts/a.gd", "class_name Player\n")
        self.write(".godot/copy.gd", "class_name Player\n")
        self.assertEqual(runner.duplicate_global_classes(self.root), {})

    def test_repository_has_no_imported_duplicate_classes(self):
        self.assertEqual(runner.duplicate_global_classes(runner.ROOT), {})

    def test_training_fixture_boundary_is_required(self):
        self.assertTrue((runner.ROOT / "tests/training/.gdignore").is_file())
        for name in ["player", "enemy", "hostage", "evidence", "door", "hud", "effects"]:
            self.assertTrue((runner.ROOT / f"tests/training/fixtures/{name}.gd").is_file())

if __name__ == "__main__":
    unittest.main()
