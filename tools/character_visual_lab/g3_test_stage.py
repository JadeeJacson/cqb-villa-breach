import argparse,json,shutil,tempfile,unittest
from pathlib import Path
from g3_stage_wardrobe import stage,sha
ROOT=Path(__file__).parent
SOURCE=ROOT/"original"
CANDIDATE=ROOT.parent/"g2-work/shared/fine"
class Overlay(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.root=Path(self.tmp.name)
        self.source=self.root/"source";self.candidate=self.root/"candidate";self.out=self.root/"output"
        shutil.copytree(SOURCE,self.source)
        shutil.copytree(CANDIDATE,self.candidate)
    def tearDown(self):self.tmp.cleanup()
    def run_stage(self):stage(self.source/"manifest.json",self.candidate,self.out)
    def test_source_exact_and_manifest_only_changes_two(self):
        orig={p.relative_to(self.source):sha(p) for p in self.source.rglob("*") if p.is_file()}
        self.run_stage()
        assert orig=={p.relative_to(self.source):sha(p) for p in self.source.rglob("*") if p.is_file()}
        a=json.loads((self.source/"manifest.json").read_text());b=json.loads((self.out/"manifest.json").read_text())
        changed=[x for x,y in zip(a["modules"],b["modules"]) if x!=y]
        self.assertEqual(len(changed),2)
        self.assertEqual((self.out/"manifest.original.json").read_bytes(),(self.source/"manifest.json").read_bytes())
        for r in b["modules"]:
            if r["path"] in ("parts/02_Combat_Shirt_Left.gltf","parts/02_Combat_Shirt_Right.gltf"):self.assertEqual(r["sha256"],sha(self.out/r["path"]))
    def test_stale_input_rejected(self):
        p=self.source/"parts/02_Combat_Shirt_Left.gltf";p.write_bytes(p.read_bytes()+b" ")
        with self.assertRaises(AssertionError):self.run_stage()
        self.assertFalse(self.out.exists())
    def test_geometry_change_rejected(self):
        p=self.candidate/"02_Combat_Shirt_Left.gltf";j=json.loads(p.read_text());j["nodes"][0]["translation"][0]+=0.1;p.write_text(json.dumps(j))
        with self.assertRaises(AssertionError):self.run_stage()
        self.assertFalse(self.out.exists())
    def test_extra_material_change_rejected(self):
        p=self.candidate/"02_Combat_Shirt_Right.gltf";j=json.loads(p.read_text());j["materials"][0]["pbrMetallicRoughness"]["metallicFactor"]=1;p.write_text(json.dumps(j))
        with self.assertRaises(AssertionError):self.run_stage()
        self.assertFalse(self.out.exists())
    def test_external_texture_escape_rejected(self):
        p=self.candidate/"02_Combat_Shirt_Left.gltf";j=json.loads(p.read_text());j["images"][-1]["uri"]="../outside.png";p.write_text(json.dumps(j))
        with self.assertRaises(AssertionError):self.run_stage()
        self.assertFalse(self.out.exists())
    def test_existing_output_not_overwritten(self):
        self.out.mkdir();(self.out/"sentinel").write_text("preserve")
        with self.assertRaises(FileExistsError):self.run_stage()
        self.assertEqual((self.out/"sentinel").read_text(),"preserve")
if __name__=="__main__":
    parser=argparse.ArgumentParser();parser.add_argument("--source",type=Path,default=SOURCE);parser.add_argument("--candidate",type=Path,default=CANDIDATE)
    args=parser.parse_args();SOURCE=args.source;CANDIDATE=args.candidate
    unittest.main(argv=[__file__],verbosity=2)
