"""Offline provenance and source texture contracts for the original slab."""
import hashlib
import sys
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "art"))
from build_villa_stone_finish import OUT, build  # noqa: E402


class HonedSlab(unittest.TestCase):
    def test_rebuild(self):
        with tempfile.TemporaryDirectory() as tmp:
            build(Path(tmp))
            for name in ("slab_albedo.jpg", "slab_roughness.png"):
                expected = hashlib.sha256((OUT / name).read_bytes()).digest()
                self.assertEqual(hashlib.sha256((Path(tmp) / name).read_bytes()).digest(), expected)

    def test_repeat_and_direction(self):
        color = np.asarray(Image.open(OUT / "slab_albedo.jpg"), dtype=float)
        self.assertEqual(color.shape, (1024, 1024, 3))
        warm = color.mean(axis=(0, 1))
        self.assertGreater(warm[0] - warm[2], 22)
        # At the repeat boundary, adjacent pixels should be as close as
        # elsewhere; a wrapped UV or a hard tile border must not add a jump.
        for axis in (0, 1):
            step = abs(color - np.roll(color, 1, axis=axis)).mean(axis=2)
            self.assertLess(np.take(step, 0, axis=axis).mean(), step.mean() * 1.5)
            profile = step.mean(axis=1 - axis)
            # The tiled production floor measures 18.56x and 5.69x. A 2x
            # limit allows JPEG block boundaries while rejecting real grout.
            self.assertLess(float(profile.max()), float(np.median(profile)) * 2.0)
        contrast = np.percentile(color[:, :, 1], [1, 99])
        self.assertGreater(contrast[1] - contrast[0], 25)
        self.assertLess(contrast[1] - contrast[0], 63)

    def test_honed_finish(self):
        rough = np.asarray(Image.open(OUT / "slab_roughness.png"), dtype=float) / 255
        self.assertEqual(rough.shape, (512, 512))
        self.assertGreater(rough.min(), .39)
        self.assertLess(rough.max(), .67)
        self.assertGreater(rough.std(), .014)


if __name__ == "__main__":
    unittest.main()
