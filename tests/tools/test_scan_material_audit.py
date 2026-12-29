import hashlib
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

from PIL import Image

MODULE_PATH = Path(__file__).resolve().parents[2] / "tools/audit_scan_materials.py"
SPEC = importlib.util.spec_from_file_location("audit_scan_materials", MODULE_PATH)
AUDIT = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(AUDIT)


class ScanAuditTests(unittest.TestCase):
    def test_encoding_and_normalization(self):
        self.assertAlmostEqual(AUDIT.srgb_linear(.5), .21404114)
        self.assertEqual(AUDIT.srgb_linear(1), 1)
        hist = [0] * 256
        hist[64] = hist[192] = 1
        mean = AUDIT.weighted_mean(hist, AUDIT.LINEAR)
        self.assertLess(mean, .5)
        self.assertEqual(AUDIT.quantile(hist, AUDIT.RAW, .1), 64 / 255)
        self.assertEqual(AUDIT.quantile(hist, AUDIT.RAW, .9), 192 / 255)
        relative = AUDIT.relative_detail(hist, mean, .65, .45, 1.75)
        self.assertGreater(relative["clipped_fraction"], 0)
        self.assertGreater(relative["mean_multiplier"], .7)
        self.assertLess(relative["mean_multiplier"], 1.3)

    def test_actual_webp_encoding_and_manifest(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            files = {}
            for kind in ("albedo", "normal", "orm"):
                name = f"sample_{kind}.webp"
                path = root / name
                Image.new("RGB", (2, 2), (128, 64, 255)).save(path, lossless=True)
                data = path.read_bytes()
                files[name] = {"sha256": hashlib.sha256(data).hexdigest(), "bytes": len(data)}
            (root / "manifest.json").write_text(json.dumps({
                "sources": {"sample": {"asset": "test", "resolution": 2, "files": files}}
            }))
            data = AUDIT.audit(root)
            self.assertEqual(data["verified_files"], 3)
            maps = data["sets"]["sample"]["files"]
            self.assertAlmostEqual(maps["sample_albedo.webp"]["mean_rgb"][0], AUDIT.LINEAR[128])
            self.assertAlmostEqual(maps["sample_normal.webp"]["mean_rgb"][0], 128 / 255)
            self.assertAlmostEqual(maps["sample_orm.webp"]["mean_rgb"][1], 64 / 255)
            (root / "sample_orm.webp").write_bytes(b"bad")
            with self.assertRaisesRegex(ValueError, "manifest mismatch"):
                AUDIT.audit(root)


if __name__ == "__main__":
    unittest.main()
