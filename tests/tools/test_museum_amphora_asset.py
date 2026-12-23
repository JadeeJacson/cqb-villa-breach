"""Source-level pottery art gates, separate from the runtime and native GLB comparison."""
import sys
import tempfile
import unittest
from pathlib import Path
import numpy as np
from PIL import Image

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/"tools/art"))
import build_museum_amphora as art


class MuseumPottery(unittest.TestCase):
    def test_two_compact_reproducible_paint_sources(self):
        with tempfile.TemporaryDirectory() as temp:
            target=Path(temp);art.build(target)
            for name,size,limit in [("reed_slip_color.jpg",(1024,512),150000),
                                     ("reed_slip_roughness.png",(512,256),75000)]:
                expected=art.OUT/name
                a=np.array(Image.open(expected),dtype=float);b=np.array(Image.open(target/name),dtype=float)
                self.assertEqual(a.shape[:2],(size[1],size[0]))
                self.assertLess(expected.stat().st_size,limit)
                self.assertLess(np.mean(abs(a-b)),.6)

    def test_eight_complete_reed_fans_around_wrap(self):
        dark,buff=art.paint_masks()
        row=round((.035+.735*.42)*art.H)
        binary=buff[row]>.7
        # Distinct reed tips; a rolled comparison also covers the seam.
        centers=np.flatnonzero(binary & ~np.roll(binary,1))
        self.assertEqual(len(centers),8)
        self.assertTrue(np.all(abs(np.diff(np.r_[centers,centers[0]+art.W])-art.W/8)<=1))
        self.assertGreater(np.mean(dark[row]),.9)

    def test_plain_interior_and_painted_exterior_are_separate(self):
        masks=art.paint_masks()
        for mask in masks:
            self.assertEqual(mask[int(.81*art.H):].max(),0)
            self.assertGreater(mask[:int(.77*art.H)].max(),.99)
        data=np.array(Image.open(art.OUT/"reed_slip_color.jpg"))
        self.assertGreater(data[:int(.77*art.H),:,0].std(),22)
        self.assertLess(data[int(.81*art.H):,:,0].std(),6)

    def test_nonmetallic_pigment_varies_roughness_not_self_illumination(self):
        rough=np.array(Image.open(art.OUT/"reed_slip_roughness.png"))
        h=lambda y:round((.035+.735*y)*rough.shape[0])
        self.assertLess(rough[h(.32):h(.40)].mean(),rough[h(.52):h(.61)].mean()-20)
        mat=(art.OUT/"reed_slip.tres").read_text()
        self.assertIn("metallic = 0.0",mat)
        self.assertNotIn("emission_enabled = true",mat)

    def test_both_imports_use_compression_and_mipmaps(self):
        for name in ("reed_slip_color.jpg","reed_slip_roughness.png"):
            config=(art.OUT/(name+".import")).read_text()
            self.assertIn("mipmaps/generate=true",config)
            self.assertIn("compress/mode=2",config)


if __name__=="__main__":
    unittest.main()
