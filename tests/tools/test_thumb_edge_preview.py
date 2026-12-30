import hashlib,json,math,pathlib,unittest
ROOT=pathlib.Path(__file__).resolve().parents[2]
THUMB={f'finger1-{k}.L' for k in (1,2,3)}
def stable(value):return hashlib.sha256(json.dumps(value,sort_keys=True,separators=(',',':')).encode()).hexdigest()
def protected_shapes(value):return {shape:{n:q for n,q in bones.items() if not(shape=='grip_L' and n in THUMB)} for shape,bones in value['shapes'].items()}
class ThumbEdgePreviewTests(unittest.TestCase):
 def setUp(self):
  self.data=json.loads((ROOT/'assets/fps/ak/hands_v3/grip_shapes.json').read_text(encoding="utf-8"))
  self.fixture=json.loads((ROOT/'docs/qa/fps-hands-feel/thumb-edge-boundary.json').read_text(encoding="utf-8"))
 def test_only_three_thumb_rotations_are_in_scope(self):
  self.assertEqual(stable(protected_shapes(self.data)),self.fixture['non_thumb_shapes_sha256'])
  self.assertEqual(self.data['standoff_wrist_local_m'],self.fixture['standoff_wrist_local_m'])
 def test_palm_profile_and_stage2_are_untouched(self):
  for path,digest in self.fixture['protected_files_sha256'].items():self.assertEqual(hashlib.sha256((ROOT/path).read_bytes()).hexdigest(),digest,path)
 def test_clean_reference_recomposition_matches_runtime(self):
  import sys;sys.path.insert(0,str(ROOT/'tools/fps'))
  from rebase_support_grip import compose
  author=json.loads((ROOT/'docs/qa/fps-hands-feel/thumb-edge-authoring.json').read_text(encoding="utf-8"))
  delta=compose(author['reference_local_rotations'],author['target_local_rotations'])
  self.assertEqual(set(delta),THUMB)
  for name,q in delta.items():
   actual=self.data['shapes']['grip_L'][name]
   self.assertLess(min(sum((a-b)**2 for a,b in zip(q,actual)),sum((a+b)**2 for a,b in zip(q,actual))),1e-10)
   self.assertTrue(all(math.isfinite(x) for x in actual));self.assertAlmostEqual(sum(x*x for x in actual),1,places=5)

class ThumbEdgeScreenTests(unittest.TestCase):
 def test_crossing_to_opposite_side_is_rejected(self):
  import sys;sys.path.insert(0,str(ROOT/'tools/fps'))
  from audit_thumb_edge import evaluate
  self.assertFalse(evaluate([-.03,.094,-.273],.023,.001,.001)['near_side_only'])
 def test_clearance_does_not_replace_contact(self):
  import sys;sys.path.insert(0,str(ROOT/'tools/fps'))
  from audit_thumb_edge import evaluate
  self.assertFalse(evaluate([-.03,.094,-.273],-.016,.018,0)['wood_contact'])

if __name__=='__main__':unittest.main()
