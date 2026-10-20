import json,pathlib,unittest,math
ROOT=pathlib.Path(__file__).resolve().parents[2]
class LeftGripPreviewTests(unittest.TestCase):
    def test_only_left_thumb_and_pinky_rotations_changed(self):
        old=json.loads((ROOT/'assets/fps/ak/hands_v2/grip_shapes.json').read_text());new=json.loads((ROOT/'assets/fps/ak/hands_v3/grip_shapes.json').read_text())
        changed=[]
        for shape,bones in old['shapes'].items():
            allowed={f'finger{finger}-{k}.L' for finger in (1,5) for k in (1,2,3)} if shape=='grip_L' else set()
            self.assertFalse((set(new['shapes'][shape])-set(bones))-allowed)
            self.assertFalse(set(bones)-set(new['shapes'][shape]))
            for bone in sorted(set(bones)|set(new['shapes'][shape])):
                q=bones.get(bone,[0,0,0,1])
                nq=new['shapes'][shape][bone]
                if q!=nq:changed.append((shape,bone))
                self.assertTrue(all(math.isfinite(x) for x in nq))
                self.assertAlmostEqual(sum(x*x for x in nq),1,places=5)
        self.assertCountEqual(changed,[('grip_L',f'finger{finger}-{k}.L') for finger in (1,5) for k in (1,2,3)])
        self.assertEqual(old['standoff_wrist_local_m'],new['standoff_wrist_local_m'])
if __name__=='__main__':unittest.main()
