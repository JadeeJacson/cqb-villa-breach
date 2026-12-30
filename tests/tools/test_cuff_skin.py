import contextlib,io,json,pathlib,sys,tempfile,unittest,base64
import numpy as np
ROOT=pathlib.Path(__file__).resolve().parents[2];sys.path.insert(0,str(ROOT/'tools/fps'))
from build_cuff_skin import build
class CuffSkinTests(unittest.TestCase):
    def test_deterministic_weight_only_derivative(self):
        source=ROOT/'assets/fps/ak/square_ads/arms_ads.gltf'
        with tempfile.TemporaryDirectory() as tmp:
            a=pathlib.Path(tmp)/'a.gltf';b=pathlib.Path(tmp)/'b.gltf';report=pathlib.Path(tmp)/'report.json'
            with contextlib.redirect_stdout(io.StringIO()):build(source,a,report);build(source,b,report)
            self.assertEqual(a.read_bytes(),b.read_bytes())
            old=json.loads(source.read_text(encoding="utf-8"));new=json.loads(a.read_text(encoding="utf-8"))
            for key in old:
                if key!='buffers':self.assertEqual(old[key],new[key],key)
            ob=base64.b64decode(old['buffers'][0]['uri'].split(',')[1]);nb=base64.b64decode(new['buffers'][0]['uri'].split(',')[1]);self.assertEqual(len(ob),len(nb))
            changed=[]
            for i,(x,y) in enumerate(zip(old['bufferViews'],new['bufferViews'])):
                start=x.get('byteOffset',0);end=start+x['byteLength']
                if ob[start:end]!=nb[start:end]:changed.append(i)
            attrs=next(m for m in old['meshes'] if m.get('name')=='Combat_Shirt')['primitives'][0]['attributes']
            expected=[old['accessors'][attrs[k]]['bufferView'] for k in ['JOINTS_0','WEIGHTS_0']]
            self.assertEqual(sorted(changed),sorted(expected))
            acc=old['accessors'][attrs['WEIGHTS_0']];view=old['bufferViews'][acc['bufferView']];w=np.frombuffer(nb,dtype='<f4',count=acc['count']*4,offset=view.get('byteOffset',0)+acc.get('byteOffset',0)).reshape(-1,4)
            self.assertTrue(np.isfinite(w).all());self.assertTrue((w>=0).all());self.assertTrue(np.allclose(w.sum(1),1,atol=1e-6))
            self.assertEqual(json.loads(report.read_text(encoding="utf-8"))['rigid_anchor'],'lowerarm02')
if __name__=='__main__':unittest.main()
