"""Synthetic validator fixtures only; no hardware measurement."""
import copy
from pathlib import Path
import unittest
import tempfile,zipfile,hashlib,warnings
from unittest.mock import patch
import run as suite
from run import GROUPS,f1,validate,same_context

def make_report(group="body",quality="near"):
    pose={
        "body":{"clip":"Idle","phase_s":.8,"view":"full","budget":"near_art" if quality=="near" else "conservative_far"},
        "hands":{"clip":"OpenHandsLift","phase_s":.8,"profile":quality,"graphite":True},
        "collectible":{"clip":"OpenHandsLift","phase_s":1,"art_time_s":3,"art_rotation_degrees":22,"view":"hands"},
    }[group]
    tris,groups=GROUPS[group][quality]
    return dict(schema="character-art-acceptance-v1",mode="timing",group=group,quality=quality,version_hash=f1.HASH,renderer="forward_plus",
        display="windows",adapter_type=2,adapter="synthetic placeholder",vendor="test",api="mock",hardware_candidate=True,triangles=tris,mesh_groups=groups,
        resolution=[1280,720],requested_warmup_s=2,requested_sample_s=1,viewport_scale=1,vsync=0,max_fps=0,
        camera_transform="fixed",camera_size=2.0,camera_fov=48,camera_projection=0,pose=pose,status="native_timing",screenshot=None,columns=f1.COLUMNS,rows=[[50,2,1,20,100] for _ in range(20)],elapsed_s=1)

class SuiteValidator(unittest.TestCase):
    def validate(self,r):
        validate(r,r["mode"],r["group"],r["quality"],1280,720,2,1,Path("."))
    def test_all_groups(self):
        for group,profiles in GROUPS.items():
            for quality in profiles:self.validate(make_report(group,quality))
    def test_body_pose(self):
        r=make_report();r["pose"]["phase_s"]=.7
        with self.assertRaises(ValueError):self.validate(r)
    def test_hands_palette(self):
        r=make_report("hands","cloth");r["pose"]["graphite"]=False
        with self.assertRaises(ValueError):self.validate(r)
    def test_collectible_pose(self):
        r=make_report("collectible","high");r["pose"]["art_rotation_degrees"]=30
        with self.assertRaises(ValueError):self.validate(r)
    def test_wrong_geometry(self):
        r=make_report("collectible","low");r["triangles"]=7520
        with self.assertRaises(ValueError):self.validate(r)
    def test_hardware_gate(self):
        for adapter in ("llvmpipe","swiftshader","software renderer"):
            r=make_report();r["adapter"]=adapter
            with self.assertRaises(ValueError):self.validate(r)
    def test_timing_missing_gpu_is_null(self):
        r=make_report();r["rows"][0][1]=None;self.validate(r)
        self.assertIsNone(f1.summarize(r,"sample")["viewport_gpu_ms_p95"])
        r["rows"][0][1]=0
        with self.assertRaises(ValueError):self.validate(r)
    def test_smoke_only(self):
        r=make_report();r.update(mode="smoke",display="headless",hardware_candidate=False,rows=[],screenshot=None,status="load_only_no_native_metrics",gpu_viewport_ms=None,wall_frame_ms=None)
        self.validate(r);r["wall_frame_ms"]=0
        with self.assertRaises(ValueError):self.validate(r)
    def test_camera_and_pose_matched(self):
        a=make_report();b=make_report("body","far");same_context(a,b)
        b["camera_fov"]=52
        with self.assertRaises(ValueError):same_context(a,b)
    def test_capture_not_timing(self):
        r=make_report();r["screenshot"]="result.png"
        with self.assertRaises(ValueError):self.validate(r)

    def test_missing_archive_member_rejected(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp);packs=root/"packs";packs.mkdir();stage=root/"stage";stage.mkdir()
            rel=Path("artifacts/test.glb")
            with zipfile.ZipFile(packs/"sample.zip","w") as z:z.writestr("../unrelated.txt",b"not selected")
            with patch.object(suite,"e9_members",return_value={}),patch.object(suite,"PACK_FILES",{"sample.zip":[rel]}),patch.object(suite,"ASSETS",{rel:hashlib.sha256(b"data").hexdigest()}):
                with self.assertRaises(ValueError):suite.materialize_pack_inputs(root,packs,stage)
            self.assertFalse((root/"unrelated.txt").exists())
            self.assertFalse((stage/rel).exists())
    def test_duplicate_archive_member_rejected(self):
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp);packs=root/"packs";packs.mkdir();stage=root/"stage";stage.mkdir()
            rel=Path("artifacts/test.glb")
            with warnings.catch_warnings():
                warnings.simplefilter("ignore",UserWarning)
                with zipfile.ZipFile(packs/"sample.zip","w") as z:
                    z.writestr(rel.as_posix(),b"data");z.writestr(rel.as_posix(),b"data")
            with patch.object(suite,"e9_members",return_value={}),patch.object(suite,"PACK_FILES",{"sample.zip":[rel]}),patch.object(suite,"ASSETS",{rel:hashlib.sha256(b"data").hexdigest()}):
                with self.assertRaises(ValueError):suite.materialize_pack_inputs(root,packs,stage)
            self.assertFalse((stage/rel).exists())

if __name__=="__main__":unittest.main()
