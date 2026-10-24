"""Source-integrity checks for curated original asset-library PBR inputs.
These are not a replacement for engine or visual acceptance.
"""
from pathlib import Path
import base64, hashlib, json, unittest
ROOT = Path(__file__).resolve().parents[2]
class ArtAssets(unittest.TestCase):
    def setUp(self):
        self.inventory=json.loads((ROOT/'data/art/depot_reset_library.json').read_text(encoding="utf-8"))
    def test_fifteen_unique_sources(self):
        self.assertEqual(len(self.inventory['assets']),15)
        self.assertEqual(len({a['file'] for a in self.inventory['assets']}),15)
    def test_source_version(self):
        self.assertEqual(self.inventory['revision'],'e61c82914f739c2e0833f6f9e248d89e26468c10')
        for a in self.inventory['assets']:
            self.assertIn('/sha/'+self.inventory['revision']+'/contents/',a['source'])
    def test_original_bytes(self):
        for a in self.inventory['assets']:
            with self.subTest(asset=a['file']):
                b=(ROOT/a['file']).read_bytes()
                self.assertEqual(hashlib.sha256(b).hexdigest(),a['sha256'])
                self.assertEqual(hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest(),a['git_blob'])
    def test_embedded_payloads(self):
        for a in self.inventory['assets']:
            g=json.loads((ROOT/a['file']).read_text(encoding="utf-8"))
            for b in g['buffers']:
                self.assertTrue(b['uri'].startswith('data:application/octet-stream;base64,'))
                raw=base64.b64decode(b['uri'].split(',',1)[1],validate=True)
                self.assertEqual(len(raw),b['byteLength'])
            for v in g['bufferViews']:
                self.assertLessEqual(v.get('byteOffset',0)+v['byteLength'],g['buffers'][v['buffer']]['byteLength'])
    def test_baked_pbr_maps(self):
        for a in self.inventory['assets']:
            if a['file'].endswith('/fluorescent.gltf'): continue
            g=json.loads((ROOT/a['file']).read_text(encoding="utf-8")); material=g['materials'][0]
            self.assertIn('normalTexture',material)
            self.assertIn('baseColorTexture',material['pbrMetallicRoughness'])
            self.assertIn('metallicRoughnessTexture',material['pbrMetallicRoughness'])
            self.assertEqual(len(g['images']),3)
    def test_source_triangle_budgets(self):
        for a in self.inventory['assets']:
            g=json.loads((ROOT/a['file']).read_text(encoding="utf-8"))
            triangles=sum(g['accessors'][p['indices']]['count']//3 for m in g['meshes'] for p in m['primitives'])
            self.assertEqual(triangles,a['triangles']); self.assertLess(triangles,6000)
    def test_reference_not_redefined(self):
        d=json.loads((ROOT/'data/art/depot_reset_collision_baseline.json').read_text(encoding="utf-8"))
        self.assertEqual(d['source_blob'],'65e66fec9cb2a2c74da648225d3899279864322e')
        self.assertEqual(len(d['shapes']),586)
    def test_no_foreign_behavior_dependencies(self):
        for a in self.inventory['assets']:
            g=json.loads((ROOT/a['file']).read_text(encoding="utf-8"))
            self.assertNotIn('extensionsRequired',g)
            self.assertNotIn('animations',g)
if __name__=='__main__': unittest.main()
