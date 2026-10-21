import pathlib,sys,unittest,numpy as np
sys.path.insert(0,str(pathlib.Path(__file__).resolve().parents[2]/'tools/fps'))
from audit_v4_self_contact import triangles_cross,crossing_pairs
class TriangleContactTests(unittest.TestCase):
 def test_crossing_fingers_are_not_clearance_success(self):
  A=np.array([[-1.,-1,0],[1,-1,0],[0,1,0]]);B=np.array([[0.,0,-1],[0,0,1],[1,0,0]])
  self.assertTrue(triangles_cross(A,B))
 def test_disjoint_triangles(self):
  A=np.array([[-1.,-1,0],[1,-1,0],[0,1,0]]);self.assertFalse(triangles_cross(A,A+[0,0,1]))
 def test_shared_webbing_is_not_an_intersection(self):
  P=np.array([[0.,0,0],[1,0,0],[0,1,0],[0,0,1]]);F=np.array([[0,1,2],[0,1,3]])
  self.assertEqual(crossing_pairs(P,F,np.array([0]),np.array([1])),[])
if __name__=='__main__':unittest.main()
