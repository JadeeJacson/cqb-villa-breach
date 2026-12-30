"""The printed scale is real image content, not 60 new drawables."""
import importlib.util
import math
import unittest
from pathlib import Path
import numpy as np
from PIL import Image
ROOT=Path(__file__).resolve().parents[2]
SPEC=importlib.util.spec_from_file_location("dial_maker",ROOT/"tools/art/build_archive_dial.py")
MAKE=importlib.util.module_from_spec(SPEC);SPEC.loader.exec_module(MAKE)
PATH=ROOT/"assets/environment/archive_clock/dial.png"

class DialArt(unittest.TestCase):
    @classmethod
    def setUpClass(cls):cls.rgb=np.array(Image.open(PATH).convert("RGB"))
    def test_reproduction(self):
        self.assertTrue(np.array_equal(self.rgb,np.array(MAKE.build())))
    def test_package(self):
        self.assertEqual(self.rgb.shape,(512,512,3))
        self.assertLess(PATH.stat().st_size,220_000)
        imported=Path(str(PATH)+".import").read_text(encoding="utf-8")
        self.assertIn("mipmaps/generate=true",imported)
        self.assertIn("compress/mode=0",imported)
    def test_sixty_unique_minute_marks(self):
        # Probe actual image at 120 equally spaced angles: tick, blank, repeat.
        dark=self.rgb[:,:,:3].mean(axis=2)<110
        bits=[]
        for i in range(120):
            a=i*2*math.pi/120
            x=round(256+226*math.sin(a));y=round(256-226*math.cos(a))
            bits.append(dark[y-1:y+2,x-1:x+2].mean()>.32)
        self.assertEqual(bits,[i%2==0 for i in range(120)])
    def test_numerals_and_ink(self):
        g=self.rgb.mean(axis=2)
        for n in range(1,13):
            a=n*math.tau/12;x=round(256+164*math.sin(a));y=round(255-164*math.cos(a))
            patch=g[y-16:y+17,x-22:x+23]
            self.assertGreater((patch<115).sum(),45)
            self.assertGreater((patch>185).sum(),440)
        # All four larger cardinal glyphs have enough dark coverage when distant.
        tiny=Image.open(PATH).convert('L').resize((128,128),Image.Resampling.LANCZOS)
        for x,y in [(64,23),(105,64),(64,105),(23,64)]:
            self.assertLess(np.array(tiny)[y-6:y+7,x-6:x+7].min(),95)
        self.assertTrue(np.all(self.rgb[115,256]>170))

if __name__=="__main__":unittest.main()
