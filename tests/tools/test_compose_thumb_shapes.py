import json,pathlib,sys,tempfile,unittest
import numpy as np
ROOT=pathlib.Path(__file__).resolve().parents[2];sys.path.insert(0,str(ROOT/'tools/fps'))
from compose_thumb_shapes import compose
from handlib import axis_angle,m_to_quat,quat_to_m
class ComposeTests(unittest.TestCase):
    def test_compose_against_shaped_start_not_rest(self):
        baked=axis_angle([0,1,0],.7);old=axis_angle([1,0,0],.3);start=baked@old;target=start@axis_angle([0,0,1],-.4)
        with tempfile.TemporaryDirectory() as tmp:
            p=pathlib.Path(tmp);(p/'rig.json').write_text(json.dumps({'bones':[{'name':'finger1-1.R','parent':-1}],'meshes':{}}));(p/'header.json').write_text(json.dumps({'samples':[{'label':'ads','local_pose':[[0,0,0,*m_to_quat(start),1,1,1]]}]}))
            source={'shapes':{'grip_R':{'finger1-1.R':m_to_quat(old).tolist(),'finger2-1.R':[0,0,0,1]},'mag_L':{'preserve':[1,2,3,4]}},'standoff_wrist_local_m':{'grip_R':[.001,0,0]}}
            (p/'old.json').write_text(json.dumps(source));(p/'solve.json').write_text(json.dumps({'side':'R','sample':'ads','seed':1,'target_names':['BakeliteGrip'],'local_rotations':{'finger1-1.R':m_to_quat(target).tolist()}}))
            compose(p/'old.json',p,p/'out.json',[p/'solve.json']);out=json.loads((p/'out.json').read_text(encoding="utf-8"))
            self.assertTrue(np.allclose(baked@quat_to_m(out['shapes']['grip_R']['finger1-1.R']),target,atol=1e-7))
            self.assertEqual(out['shapes']['grip_R']['finger2-1.R'],source['shapes']['grip_R']['finger2-1.R'])
            self.assertEqual(out['shapes']['mag_L'],source['shapes']['mag_L']);self.assertEqual(out['standoff_wrist_local_m'],source['standoff_wrist_local_m'])
if __name__=='__main__':unittest.main()
