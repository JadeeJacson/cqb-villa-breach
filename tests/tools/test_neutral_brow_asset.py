"""Pure asset postprocess contract (no engine, no character game simulation)."""
import hashlib
import importlib.util
import json
import shutil
import tempfile
import unittest
from pathlib import Path

ROOT=Path(__file__).resolve().parents[2]
ASSETS=ROOT/'assets/characters/v2'
HEAD=ASSETS/'parts/00_Skin_HeadNeck.gltf'
DETAILS=ASSETS/'parts/08_Equipment_BoneBound.gltf'
TOOL=ROOT/'art_sources/characters/v2/tools/fit_eyebrows.py'
spec=importlib.util.spec_from_file_location('fit_eyebrows',TOOL)
fit=importlib.util.module_from_spec(spec)
spec.loader.exec_module(fit)

class NeutralBrowAssetTest(unittest.TestCase):
    def test_manifest_matches_both_modules(self):
        manifest=json.loads((ASSETS/'manifest.json').read_text())
        for path in (HEAD,DETAILS):
            row=next(e for e in manifest['modules'] if e['path']=='parts/'+path.name)
            data=path.read_bytes()
            self.assertEqual(row['bytes'],len(data))
            self.assertEqual(row['sha256'],hashlib.sha256(data).hexdigest())

    def test_fit_is_idempotent_in_packaging(self):
        with tempfile.TemporaryDirectory() as folder:
            dest=Path(folder)
            (dest/'parts').mkdir()
            for src in (HEAD,DETAILS):
                shutil.copy2(src,dest/'parts'/src.name)
            manifest=json.loads((ASSETS/'manifest.json').read_text())
            path=dest/'parts'/DETAILS.name
            before=path.read_bytes()
            fit.fit_package(dest,manifest['modules'])
            self.assertEqual(path.read_bytes(),before)
            self.assertEqual(json.loads(before)['extras'][fit.MARK],fit.VERSION)

    def test_only_neutral_brow_donor_geometry(self):
        h=fit.TextGltf(HEAD);d=fit.TextGltf(DETAILS)
        self.assertEqual(h.joints(),d.joints())
        donor=fit.surface_finder(h)
        a=d.primitive('Eyebrow')['attributes']
        verts=d.read(a['POSITION']); joints=d.read(a['JOINTS_0']); weights=d.read(a['WEIGHTS_0'])
        self.assertEqual(len(verts),60)
        sides=[0,0]
        for p,js,ws in zip(verts,joints,weights):
            z,donor_js,donor_ws=donor(p[0],p[1])
            # Small front clearance, never far from skin, weights follow the skin at that point.
            self.assertGreater(z-p[2],0.00002)
            self.assertLess(z-p[2],0.0015)
            self.assertAlmostEqual(sum(ws),1.0,places=5)
            actual={j:w for j,w in zip(js,ws) if w>1e-7}
            expected={j:w for j,w in zip(donor_js,donor_ws) if w>1e-7}
            for key in actual.keys()|expected.keys():
                self.assertAlmostEqual(actual.get(key,0),expected.get(key,0),delta=.003)
            sides[p[0]>0]+=1
        self.assertEqual(sides,[30,30])
        # The original eyes are still separate material surfaces, not synthesized targets.
        for name in ('Eye_Sclera','Eye_Iris','Eye_Pupil'):
            self.assertGreater(len(d.read(d.primitive(name)['attributes']['POSITION'])),0)

if __name__=='__main__':unittest.main()
