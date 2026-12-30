"""Measure the authored neutral face package, including an upstream binary contract."""
import hashlib
import json
from pathlib import Path
import struct
import sys
import tempfile
import unittest

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "art_sources/characters/v2/tools"))
from bake_neutral_face_finish import build
from face_finish import ART, BANK, MARK, TARGET, apply_package
from fit_eyebrows import TextGltf

BASE = ROOT / "assets/characters/v2"


def protected_fingerprints(model):
    """Ignore only bytes of the three art UVs; hash all others, including rig matrices."""
    erased = set()
    for name in ART:
        i = model.primitive(name)["attributes"]["TEXCOORD_0"]
        erased.add(i)
        a, b, fmt, start, stride = model.accessor(i)
        width = struct.calcsize(fmt)
        for row in range(a["count"]):
            pos = start + row*stride
            b[pos:pos+width] = bytes(width)
    binary = hashlib.sha256(b"".join(model.data)).hexdigest()
    # Strip only reviewed additive image/texture references and changed materials;
    # mesh-to-material indices, nodes, skins, basis, all other surfaces remain.
    doc = model.doc
    unchanged = {k: v for k, v in doc.items() if k not in ("images","textures","materials","buffers","extras","accessors")}
    unchanged["materials"] = [m for m in doc["materials"] if m["name"] not in ART]
    unchanged["extras"] = {k:v for k,v in doc.get("extras",{}).items() if k != MARK}
    unchanged["accessors"] = [
        ({k:v for k,v in item.items() if k not in ("min","max")} if i in erased else item)
        for i,item in enumerate(doc["accessors"])]
    structure = hashlib.sha256(json.dumps(unchanged, sort_keys=True, separators=(",",":")).encode()).hexdigest()
    return binary, structure


class NeutralFaceFinish(unittest.TestCase):
    def test_original_untouched_outside_three_uvs(self):
        self.assertEqual(protected_fingerprints(TextGltf(BASE/TARGET)), ("a4176fc737be721e587e96baae02e2e30ab5c988f1fdd97f59db6f44f7f5d774","5b8b9b12d1443beec24b1abc947bf1ac8321097292c245727b7a277ed9a85a3e"))

    def test_bake_is_reproducible(self):
        with tempfile.TemporaryDirectory() as name:
            output = Path(name)
            build(output)
            for filename in ART.values():
                self.assertEqual((output/filename).read_bytes(), (BANK/filename).read_bytes())

    def test_idempotent_package_and_manifest(self):
        with tempfile.TemporaryDirectory() as tmp:
            dest = Path(tmp)
            path = dest/TARGET
            path.parent.mkdir()
            data = (BASE/TARGET).read_bytes()
            path.write_bytes(data)
            entries = json.loads((BASE/"manifest.json").read_text(encoding="utf-8"))["modules"]
            row = next(r for r in entries if r["path"] == TARGET)
            self.assertEqual(len(data), row["bytes"])
            self.assertEqual(hashlib.sha256(data).hexdigest(), row["sha256"])
            self.assertFalse(apply_package(dest, entries))
            self.assertEqual(path.read_bytes(), data)
            for filename in ART.values():
                self.assertEqual((dest/"neutral_detail"/filename).read_bytes(), (BANK/filename).read_bytes())
            (dest/"neutral_detail"/ART["Eyebrow"]).write_bytes(b"different author art")
            with self.assertRaises(ValueError):
                apply_package(dest, entries)

    def test_eye_pigment_and_brow_coverage(self):
        brow = np.asarray(Image.open(BANK/ART["Eyebrow"]), dtype=float)[:, :, 3] / 255
        self.assertGreater((brow > .32).mean(), .22)
        self.assertLess((brow > .32).mean(), .83)
        self.assertGreater(brow[:, 150:350].mean(), brow[:, :15].mean()*1.25)
        iris = np.asarray(Image.open(BANK/ART["Eye_Iris"]), dtype=float)
        y,x = np.indices(iris.shape[:2])
        radius = np.hypot((x-255.5)/256,(y-255.5)/256)
        mid = iris[(radius>.51)&(radius<.78)].mean(axis=0)
        outer = iris[radius>.97].mean(axis=0)
        self.assertGreater(mid[0], mid[2]+20)
        self.assertGreater(mid.mean(), outer.mean()+13)


if __name__ == "__main__":
    unittest.main()
