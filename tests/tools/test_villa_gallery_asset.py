"""Independent source/print and placement gates; the actual material path is tested in Godot."""
import hashlib
import json
import sys
import tempfile
import unittest
from pathlib import Path
from PIL import Image, ImageChops, ImageStat

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT/"tools/art"))
from build_villa_gallery import build


class GalleryEditions(unittest.TestCase):
    def setUp(self):
        self.folder=ROOT/"assets/environment/villa_gallery"
        self.master=self.folder/"editions.jpg"

    def test_same_source_builds_the_shipped_four_prints(self):
        with tempfile.TemporaryDirectory() as tmp:
            regenerated=Path(tmp)/"new.jpg";build(regenerated)
            a=Image.open(regenerated).convert("RGB");b=Image.open(self.master).convert("RGB")
            self.assertEqual(a.size,(1536,904));self.assertEqual(a.size,b.size)
            # Decode pixels, not encoder metadata. Allow minor libjpeg variation.
            self.assertLess(max(ImageStat.Stat(ImageChops.difference(a,b)).mean),1.1)
        self.assertLess(self.master.stat().st_size,360_000)

    def test_contrasting_editions_with_uncropped_blank_print_margins(self):
        im=Image.open(self.master).convert("RGB")
        images=[im.crop((x,y,x+768,y+452)) for x,y in ((0,0),(768,0),(0,452),(768,452))]
        for i,art in enumerate(images):
            for other in images[i+1:]:
                self.assertGreater(sum(ImageStat.Stat(ImageChops.difference(art,other)).mean)/3,32)
            margin=art.crop((3,3,765,15));field=art.crop((45,35,723,337))
            self.assertLess(max(ImageStat.Stat(margin).stddev),6)
            self.assertGreater(max(ImageStat.Stat(field).stddev),20)

    def test_original_relief_signature_and_five_production_placements(self):
        folder=ROOT/"assets/environment/villa_living"
        entry=next(x for x in json.loads((folder/"manifest.json").read_text())['assets'] if x['id']=='relief_art')
        self.assertEqual(hashlib.sha256((folder/"relief_art.gltf").read_bytes()).hexdigest(),entry['sha256'])
        level=json.loads((ROOT/'data/levels/villa_living_wing.json').read_text())
        actual={x['id'] for x in level['instances'] if x['asset']=='relief_art'}
        self.assertEqual(actual, {k+'.wall_art' for k in ['dining','entry','gallery','upper','upper_gallery']})

    def test_one_mipmapped_gpu_atlas_and_no_additional_texture_assets(self):
        self.assertEqual([p.name for p in self.folder.glob('*.jpg')],['editions.jpg'])
        imports=(self.folder/'editions.jpg.import').read_text()
        self.assertIn('mipmaps/generate=true',imports)
        self.assertIn('compress/mode=2',imports)
        material=(self.folder/'print_paper.tres').read_text()
        self.assertEqual(material.count('type="Texture2D"'),1)
        self.assertIn('texture_repeat = false',material)


if __name__=='__main__':
    unittest.main()
