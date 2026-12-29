"""Physical landmarks and source-to-pixel reproducibility for the authored plate."""
import hashlib
import json
from pathlib import Path
import sys
import tempfile
import unittest
import numpy as np
from PIL import Image

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'tools/art'))
from build_dining_glaze import OUT, build

class DiningGlaze(unittest.TestCase):
    def test_images_are_rebuildable(self):
        with tempfile.TemporaryDirectory() as t:
            dest=Path(t)
            build(dest)
            files=sorted(p.name for p in dest.iterdir())
            self.assertEqual(files,['shoreline_glaze.png','shoreline_roughness.png'])
            for name in files:
                self.assertEqual((dest/name).read_bytes(),(OUT/name).read_bytes())

    def test_stock_table_and_six_plate_profile_unchanged(self):
        path=ROOT/'assets/environment/villa_living/dining_props.gltf'
        self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest(),
            '570a2ab11ef9ee94aef6f2e0c89f156cd65d790db2286c208b5c65f753ac6f19')
        j=json.loads(path.read_bytes())
        self.assertEqual(sum(n.get('name')=='dining_props__VL_Ceramic' for n in j['nodes']),1)

    def test_rims_are_continuous_and_ground_is_quiet(self):
        rgb=np.asarray(Image.open(OUT/'shoreline_glaze.png'),dtype=float)
        rough=np.asarray(Image.open(OUT/'shoreline_roughness.png'),dtype=float)
        h=lambda mm:int((.95-mm/32)*256)
        for mm in (18,24):
            row=rgb[h(mm)]
            self.assertLess(np.quantile(row[:,0]/row[:,1],.95),.90)
        # The original angular UV has a single closing wedge, so keep colour
        # constancy around U rather than paint a motif that would smear there.
        self.assertLess(np.abs(rgb[:,0]-rgb[:,-1]).mean(),3)
        self.assertLess(np.abs(rgb[h(24)].mean(axis=1)-rgb[h(24)].mean()).max(),12)
        self.assertGreater(np.median(rough[h(12)])-np.median(rough[h(24)]),18)
        self.assertLess(np.std(rgb[h(12),:,0]),4)

if __name__=='__main__':
    unittest.main()
