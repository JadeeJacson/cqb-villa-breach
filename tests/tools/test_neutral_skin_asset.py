"""Neutral head authoring/packing, independently of gameplay or render hardware."""
import hashlib
import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path
from PIL import Image

ROOT=Path(__file__).resolve().parents[2]
TOOLS=ROOT/'art_sources/characters/v2/tools'
sys.path.insert(0,str(TOOLS))
from fit_eyebrows import TextGltf
import bake_skin_detail as bake
import skin_detail as detail
if __package__:
    from .test_neutral_blink_asset import source_without_blink
else:
    from test_neutral_blink_asset import source_without_blink
BASE=ROOT/'assets/characters/v2'
HEAD=BASE/detail.TARGET
DATA=BASE/detail.SUBDIR

class NeutralSkinAssetTest(unittest.TestCase):
    def test_asset_manifest_and_original_binary(self):
        file=HEAD.read_bytes();doc=json.loads(file)
        manifest=json.loads((BASE/'manifest.json').read_text())
        self.assertEqual(detail.BASE_GLB_SHA256,manifest['source_glb_sha256'])
        row=next(r for r in manifest['modules'] if r['path']==detail.TARGET)
        self.assertEqual((row['bytes'],row['sha256']),(len(file),hashlib.sha256(file).hexdigest()))
        self.assertLessEqual(len(file),880000)
        # Remove ONLY the material overlay and its two references; the previous
        # accepted head must be byte-for-byte recoverable (not just same vertex count).
        base=self._without_detail(source_without_blink(doc))
        untouched=json.dumps(base,ensure_ascii=False,separators=(',',':')).encode()
        self.assertEqual(hashlib.sha256(untouched).hexdigest(),'54efe189baf70268b0c6f6603a71d88a7cf892f11944ab7c704f9b9e446be81e')

    @staticmethod
    def _without_detail(doc):
        m=next(m for m in doc['materials'] if m['name']=='Skin_PBR')
        del m['normalTexture'];p=m['pbrMetallicRoughness'];del p['metallicRoughnessTexture']
        p['roughnessFactor']=.6200000047683716
        doc['images']=doc['images'][:-2];doc['textures']=doc['textures'][:-2];del doc['extras'][detail.MARK]
        if not doc['extras']:del doc['extras']
        return doc

    def test_pack_repeat_and_preserve_future_artist_maps(self):
        with tempfile.TemporaryDirectory() as folder:
            out=Path(folder);head=out/detail.TARGET;head.parent.mkdir();row={'path':detail.TARGET}
            packed=json.dumps(source_without_blink(json.loads(HEAD.read_bytes())),ensure_ascii=False,separators=(',',':')).encode()
            raw=self._without_detail(json.loads(packed))
            head.write_text(json.dumps(raw,separators=(',',':')))
            self.assertTrue(detail.apply_package(out,[row],DATA))
            self.assertEqual(packed,head.read_bytes())
            self.assertFalse(detail.apply_package(out,[row],DATA))
            for name in detail.FILES:self.assertEqual((out/detail.SUBDIR/name).read_bytes(),(DATA/name).read_bytes())
            original=next(m for m in raw['materials'] if m['name']=='Skin_PBR')
            original['normalTexture']={'index':0,'scale':.12}  # hypothetical independent artist source
            original['pbrMetallicRoughness']['metallicRoughnessTexture']={'index':0}
            value=json.dumps(raw).encode();head.write_bytes(value)
            self.assertFalse(detail.apply_package(out,[row],DATA))
            self.assertEqual(value,head.read_bytes())

    def test_regeneration_and_green_roughness_neutral_metal(self):
        with tempfile.TemporaryDirectory() as t:
            bake.bake(HEAD,Path(t))
            for name in detail.FILES:
                with Image.open(Path(t)/name) as fresh, Image.open(DATA/name) as committed:
                    self.assertEqual(fresh.tobytes(),committed.tobytes())
        g=TextGltf(HEAD);p=g.primitive('Skin_PBR')
        v=g.read(p['attributes']['POSITION']);uv=g.read(p['attributes']['TEXCOORD_0'])
        with Image.open(DATA/detail.FILES[1]) as rough:
            self.assertEqual(rough.getchannel('R').getextrema(),(255,255))
            self.assertEqual(rough.getchannel('B').getextrema(),(0,0))
            def sample(point):
                i=min(range(len(v)),key=lambda i:sum((a-b)**2 for a,b in zip(v[i],point)))
                x,y=uv[i];return rough.getpixel((int(x*rough.width),int(y*rough.height)))[1]/255
            nose=sample((0,1.65,-.177));forehead=sample((0,1.72,-.164))
            l=sample((-.06,1.633,-.146));r=sample((.06,1.633,-.146));neck=sample((0,1.555,.005))
            self.assertGreater(min(r,l)-nose,.11);self.assertGreater(neck-forehead,.08)
            self.assertAlmostEqual(r,l,delta=.015)
            self.assertTrue(all(.48<=v<=.70 for v in (nose,forehead,l,r,neck)))

    def test_normal_is_filtered_balanced_and_low_relief(self):
        with Image.open(DATA/detail.FILES[0]) as img:
            self.assertEqual(img.size,(1024,1024))
            # Compare decoded pixel data independent of PNG codec differences.
            p=img.crop((0,0,128,128));self.assertEqual(p.tobytes(),img.crop((128,0,256,128)).tobytes())
            it=iter(p.tobytes());pixels=list(zip(it,it,it));x=[(r/127.5-1) for r,g,b in pixels];y=[(g/127.5-1) for r,g,b in pixels];z=[(b/127.5-1) for r,g,b in pixels]
            self.assertLess(abs(sum(x)/len(x)),.005);self.assertLess(abs(sum(y)/len(y)),.005)
            self.assertGreater(min(z),.89)
            self.assertLess(max(abs(a*a+b*b+c*c-1) for a,b,c in zip(x,y,z)),.013)
            self.assertGreater(sum(a*a+b*b for a,b in zip(x,y))/len(x),.002)
            self.assertLess(max(a*a+b*b for a,b in zip(x,y)),.13)
            # Wrapped border deltas must not spike beyond the normal changes inside.
            for axis in [0,1]:
                edge=[];inner=[]
                for i in range(128):
                    at=lambda j:p.getpixel((i,j) if axis else (j,i))
                    edge+= [abs(a-b) for a,b in zip(at(127),at(0))]
                    inner+= [abs(a-b) for a,b in zip(at(63),at(64))]
                self.assertLess(sum(edge)/len(edge),2*sum(inner)/len(inner)+.5)

if __name__=='__main__':unittest.main()
