"""Source geometry/control invariants + deterministic surface-response fields, independent of renderer."""
from pathlib import Path
import hashlib
import json
import math
import struct
import sys
import tempfile
import unittest
import numpy as np
from PIL import Image

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'tools/art'))
from repair_villa_lathe_uv import access,decode
from repair_villa_spun_brass import PROFILE,SEGMENTS,fractions
from build_villa_spun_brass import build,field
ASSETS=ROOT/'assets/environment/villa_living'
FINISH=ROOT/'assets/environment/villa_spun_brass'


class SpunBrass(unittest.TestCase):
    def test_exact_previous_geometry_normals_and_unrelated_materials_and_uv(self):
        doc=json.loads((ASSETS/'pendant_round.gltf').read_bytes());buf=decode(doc)[1];h=hashlib.sha256()
        for node in doc['nodes']:
            p=doc['meshes'][node['mesh']]['primitives'][0];attrs=p['attributes'];ids=[t[0] for t in access(doc,buf,p['indices'])]
            for name in sorted(attrs):
                if name=='TEXCOORD_0' and node['name'].endswith('VL_Brass'):continue
                values=access(doc,buf,attrs[name]);h.update(node['name'].encode());h.update(name.encode())
                h.update(b''.join(struct.pack('<'+'f'*len(values[i]),*values[i]) for i in ids))
        for k in ['nodes','materials','scenes']:h.update(json.dumps(doc[k],sort_keys=True).encode())
        self.assertEqual(h.hexdigest(),'f79b4d803a5ba6fb61db9555e3d8c996b57937adf812e8b82f6fd8db9bf936bb')

    def test_physical_arc_aspect_and_wrap_on_every_shade_corner(self):
        doc=json.loads((ASSETS/'pendant_round.gltf').read_bytes());buf=decode(doc)[1]
        node=next(n for n in doc['nodes'] if n['name'].endswith('VL_Brass'))
        p=doc['meshes'][node['mesh']]['primitives'][0];attrs=p['attributes']
        pos=access(doc,buf,attrs['POSITION']);uv=access(doc,buf,attrs['TEXCOORD_0'])
        ids=[t[0] for t in access(doc,buf,p['indices'])];arc=fractions()
        self.assertEqual((len(pos),len(ids)),(539,2880))
        for j in range(0,len(ids),3):
            t=[uv[i] for i in ids[j:j+3]]
            self.assertAlmostEqual(max(x for x,y in t)-min(x for x,y in t),1/SEGMENTS,places=5)
            area=abs((t[1][0]-t[0][0])*(t[2][1]-t[0][1])-(t[1][1]-t[0][1])*(t[2][0]-t[0][0]))
            self.assertGreater(area,.0002)
            for i in ids[j:j+3]:
                x,y,z=pos[i];u,v=uv[i]
                self.assertLess(math.dist((math.cos(math.tau*u),math.sin(math.tau*u)),(x/math.hypot(x,z),z/math.hypot(x,z))),.00001)
                ring=min(range(len(PROFILE)),key=lambda k:abs(arc[k]-v))
                self.assertAlmostEqual(math.hypot(x,z),PROFILE[ring][1],places=6)
                self.assertAlmostEqual(y,PROFILE[ring][0],places=6)

    def test_reproducible_maps_and_periodic_turning(self):
        with tempfile.TemporaryDirectory() as tmp:
            d=Path(tmp);build(d)
            for name in ['turned_roughness.png','turned_normal.png']:
                self.assertTrue(np.array_equal(np.array(Image.open(d/name)),np.array(Image.open(FINISH/name))))
        v,u=np.mgrid[0:16,0:16]/16
        a,n=field(u,v);b,m=field(u+1,v);c,l=field(u,v+1)
        self.assertTrue(np.allclose(a,b) and np.allclose(a,c) and np.allclose(n,m) and np.allclose(n,l))
        rough=np.array(Image.open(FINISH/'turned_roughness.png')).astype(float)/255
        self.assertTrue(.19<=rough.min()<.26 and .46<rough.max()<.57)
        self.assertGreater(np.mean(np.abs(np.diff(rough,axis=0))),8*np.mean(np.abs(np.diff(rough,axis=1))))
        n=np.array(Image.open(FINISH/'turned_normal.png')).astype(float)/127.5-1
        self.assertLess(np.abs(np.linalg.norm(n,axis=2)-1).max(),.009)
        self.assertGreater(n[:,:,2].min(),.88)

    def test_production_receipt_and_original_fixture_mat_survive(self):
        data=(ASSETS/'pendant_round.gltf').read_bytes();manifest=json.loads((ASSETS/'manifest.json').read_bytes())
        entry=next(x for x in manifest['assets'] if x['id']=='pendant_round')
        rec=manifest['spun_brass_chart']
        self.assertEqual((entry['sha256'],entry['bytes']),(hashlib.sha256(data).hexdigest(),len(data)))
        self.assertEqual(rec['target_sha256'],entry['sha256'])
        self.assertEqual((rec['collapsed_before'],rec['collapsed_after'],rec['seam_triangles_before'],rec['split_vertices']),(96,0,20,11))
        for name in ['turned_normal','turned_roughness']:
            src=(FINISH/(name+'.png.import')).read_text()
            self.assertIn('mipmaps/generate=true',src);self.assertIn('compress/mode=2',src)
        self.assertIn('compress/normal_map=1',(FINISH/'turned_normal.png.import').read_text())


if __name__=='__main__':unittest.main()
