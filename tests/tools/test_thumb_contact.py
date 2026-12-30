import pathlib,sys,unittest,math
sys.path.insert(0,str(pathlib.Path(__file__).resolve().parents[2]/'tools/fps'))
from audit_thumb_contact import evaluate
class ThumbGateTests(unittest.TestCase):
    def setUp(self):
        self.g={'pad_min_gap_mm':3.,'pad_median_abs_distance_mm':8.,'thumb_max_pen_mm':3.,'pad_vertices_min':12}
        self.v={'pad_min_gap_mm':1.,'pad_median_abs_distance_mm':4.,'thumb_max_pen_mm':0.5,'pad_vertices':20}
    def test_contact_passes(self):self.assertEqual(evaluate(self.v,self.g),[])
    def test_accidental_single_contact_not_wrap(self):
        v={**self.v,'pad_min_gap_mm':0.1,'pad_median_abs_distance_mm':25.};self.assertIn('pad_median_abs_distance_mm',evaluate(v,self.g))
    def test_open_thumb_rejected(self):self.assertTrue(evaluate({**self.v,'pad_min_gap_mm':30.},self.g))
    def test_penetration_rejected(self):self.assertTrue(evaluate({**self.v,'thumb_max_pen_mm':4.},self.g))
    def test_empty_patch_rejected(self):self.assertTrue(evaluate({**self.v,'pad_vertices':0},self.g))
    def test_nan_rejected(self):self.assertTrue(evaluate({**self.v,'pad_min_gap_mm':math.nan},self.g))
    def test_missing_metric_rejected(self):self.assertTrue(evaluate({},self.g))
if __name__=='__main__':unittest.main()
