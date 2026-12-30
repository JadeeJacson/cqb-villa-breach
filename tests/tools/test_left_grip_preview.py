import json,pathlib,unittest,math
ROOT=pathlib.Path(__file__).resolve().parents[2]
class LeftGripPreviewTests(unittest.TestCase):
    def test_only_left_support_hand_rotations_changed(self):
        old=json.loads((ROOT/'assets/fps/ak/hands_v2/grip_shapes.json').read_text(encoding="utf-8"));new=json.loads((ROOT/'assets/fps/ak/hands_v3/grip_shapes.json').read_text(encoding="utf-8"))
        changed=[]
        for shape,bones in old['shapes'].items():
            allowed=({f'finger{finger}-{k}.L' for finger in range(1,6) for k in (1,2,3)}|{f'metacarpal{k}.L' for k in range(1,5)}) if shape=='grip_L' else set()
            self.assertFalse((set(new['shapes'][shape])-set(bones))-allowed)
            self.assertFalse(set(bones)-set(new['shapes'][shape]))
            for bone in sorted(set(bones)|set(new['shapes'][shape])):
                q=bones.get(bone,[0,0,0,1])
                nq=new['shapes'][shape][bone]
                if q!=nq:changed.append((shape,bone))
                self.assertTrue(all(math.isfinite(x) for x in nq))
                self.assertAlmostEqual(sum(x*x for x in nq),1,places=5)
        self.assertTrue(changed)
        self.assertTrue(all(shape=='grip_L' and bone.endswith('.L') and bone.startswith(('finger','metacarpal')) for shape,bone in changed))
        self.assertTrue(any(bone.startswith('metacarpal') for _,bone in changed))
        self.assertEqual(old['standoff_wrist_local_m'],new['standoff_wrist_local_m'])
if __name__=='__main__':unittest.main()
