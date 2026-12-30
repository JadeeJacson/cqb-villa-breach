import base64,hashlib,json,pathlib,unittest,numpy as np
ROOT=pathlib.Path(__file__).resolve().parents[2]
class V4AssetTests(unittest.TestCase):
 @classmethod
 def setUpClass(cls):
  cls.directory=ROOT/'assets/fps/ak/hands_v4';cls.doc=json.loads((cls.directory/'arms_ads.gltf').read_text(encoding="utf-8"));cls.src=json.loads((ROOT/'assets/fps/ak/hands_v3/arms_ads.gltf').read_text(encoding="utf-8"));cls.manifest=json.loads((cls.directory/'build_manifest.json').read_text(encoding="utf-8"))
 def raw(self,doc,index):
  a=doc['accessors'][index];v=doc['bufferViews'][a['bufferView']];b=base64.b64decode(doc['buffers'][0]['uri'].split(',')[1]);offset=v.get('byteOffset',0)+a.get('byteOffset',0);n={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[a['type']];dt={5126:'<f4',5123:'<u2',5121:'u1'}[a['componentType']];return np.frombuffer(b,dtype=dt,count=a['count']*n,offset=offset).reshape(a['count'],n)
 def test_bind_rig_and_animation_are_preserved(self):
  self.assertEqual(self.doc['nodes'],self.src['nodes'])
  for a,b in zip(self.doc['skins'],self.src['skins']):np.testing.assert_array_equal(self.raw(self.doc,a['inverseBindMatrices']),self.raw(self.src,b['inverseBindMatrices']))
  for a,b in zip(self.doc['animations'],self.src['animations']):
   self.assertEqual(a['channels'],b['channels'])
   for x,y in zip(a['samplers'],b['samplers']):
    for key in ['input','output']:np.testing.assert_array_equal(self.raw(self.doc,x[key]),self.raw(self.src,y[key]))
 def test_new_hand_topology_is_closed_and_connected(self):
  for hand in self.manifest['gloves']:
   self.assertTrue(hand['watertight']);self.assertEqual(hand['components'],1);self.assertEqual(hand['euler_number'],2)
  self.assertNotEqual(self.manifest['input_rig_sha256'],self.manifest['output_sha256'])
  self.assertEqual(hashlib.sha256((self.directory/'arms_ads.gltf').read_bytes()).hexdigest(),self.manifest['output_sha256'])
 def test_fresh_skin_weights_are_valid(self):
  for mesh in self.doc['meshes']:
   for p in mesh['primitives']:
    a=p['attributes'];w=self.raw(self.doc,a['WEIGHTS_0']);v=self.raw(self.doc,a['POSITION']);j=self.raw(self.doc,a['JOINTS_0']);self.assertTrue(np.isfinite(v).all());self.assertTrue(np.isfinite(w).all());self.assertTrue((w>=0).all());np.testing.assert_allclose(w.sum(1),1,atol=2e-6);self.assertLess(j.max(),len(self.doc['skins'][0]['joints']))
 def test_no_legacy_palm_compensation_in_v4(self):
  j=json.loads((self.directory/'grip_shapes.json').read_text(encoding="utf-8"));self.assertFalse(any(k.startswith('metacarpal') for k in j['shapes']['grip_L']))
if __name__=='__main__':unittest.main()
