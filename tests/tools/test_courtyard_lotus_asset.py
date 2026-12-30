"""Rebuild the small atlas and independently inspect its three art regions."""
import sys,unittest
from pathlib import Path
import numpy as np
from PIL import Image
ROOT=Path(__file__).resolve().parents[2];sys.path.insert(0,str(ROOT/"tools/art"))
from build_courtyard_lotus import make

class LotusArt(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.out=ROOT/"assets/environment/courtyard_lotus"
        cls.color=np.asarray(Image.open(cls.out/"lotus_color.png"))
        cls.rough=np.asarray(Image.open(cls.out/"lotus_roughness.png"))
    def test_source_maps_rebuild_identically(self):
        color,rough=make()
        np.testing.assert_array_equal(self.color,np.asarray(color))
        np.testing.assert_array_equal(self.rough,np.asarray(rough.resize((256,128),Image.Resampling.BOX)))
    def test_leaf_has_a_readable_hub_and_radiating_spokes(self):
        a=np.arange(360)*np.pi/180
        values=self.color[np.rint(128+80*np.sin(a)).astype(int),np.rint(128+80*np.cos(a)).astype(int),0].astype(float)
        self.assertGreater(self.color[126:130,126:130,0].mean(),values.mean()+16)
        self.assertGreater(np.percentile(values,98)-np.percentile(values,30),16)
        hub=self.color[128,128];self.assertGreater(int(hub[1]),int(hub[0]))
    def test_petal_tip_is_rosier_and_pod_holds_ochre_sockets(self):
        base=self.color[11:24,360:401].mean(axis=(0,1));tip=self.color[153:170,360:401].mean(axis=(0,1))
        self.assertGreater((tip[0]-tip[1])-(base[0]-base[1]),45)
        center=self.color[214:218,380:384].astype(float).mean(axis=(0,1))
        shoulder=self.color[224:227,392:395].astype(float).mean(axis=(0,1))
        self.assertGreater(shoulder[0]-center[0],20)
        self.assertTrue(shoulder[0]>shoulder[1]>shoulder[2])
    def test_mips_no_alpha_renderer_or_texture_duplicates(self):
        self.assertEqual(self.color.shape,(256,512,3))
        self.assertEqual(self.rough.shape,(128,256))
        for path in self.out.glob("*.import"):
            self.assertIn("mipmaps/generate=true",path.read_text())
        art=(self.out/"lotus.tres").read_text()
        self.assertEqual(art.count('[ext_resource'),2)
        self.assertNotIn('transparency =',art)
        self.assertNotIn('emission_enabled',art)
if __name__=="__main__":unittest.main()
