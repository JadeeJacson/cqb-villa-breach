"""Independent geometry and authored texture acceptance for imported Villa foliage."""
from pathlib import Path
import base64,hashlib,json,struct,importlib.util,unittest
from collections import Counter
import numpy as np
from PIL import Image

ROOT=Path(__file__).resolve().parents[2]
DIRECTORY=ROOT/"assets/environment/villa_living"
FINISH=ROOT/"assets/environment/villa_leaf_finish"
TARGETS={
 "plant_large":("VL_Leaf","VL_LeafLight"),
 "garden_tree":("VL_Leaf","VL_LeafLight"),
 "garden":("VL_Leaf","VL_LeafLight"),
 "dining_props":("VL_LeafLight",),
}
FMT={5121:'B',5123:'H',5125:'I',5126:'f'}
N={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}
def sub(a,b):return tuple(x-y for x,y in zip(a,b))
def cross(a,b):return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def fingerprints(asset,data):
 d=json.loads(data);buf=base64.b64decode(d['buffers'][0]['uri'].split(',',1)[1])
 def access(aid):
  a=d['accessors'][aid];v=d['bufferViews'][a['bufferView']]
  fmt='<'+FMT[a['componentType']]*N[a['type']];size=struct.calcsize(fmt);start=v.get('byteOffset',0)+a.get('byteOffset',0)
  return [struct.unpack_from(fmt,buf,start+j*v.get('byteStride',size)) for j in range(a['count'])]
 geo=hashlib.sha256();uv=hashlib.sha256();count=0;removed=0;triangles=0
 target_meshes={node['mesh'] for node in d['nodes'] if node.get('name') in [asset+'__'+n for n in TARGETS[asset]]}
 for mi,m in enumerate(d['meshes']):
  for i,p in enumerate(m['primitives']):
   tag=f"{m['name']}/{i}".encode()+b'\0';geo.update(tag)
   pos=access(p['attributes']['POSITION']);normal=access(p['attributes']['NORMAL']);idx=[v[0] for v in access(p['indices'])]
   actual_uv=access(p['attributes']['TEXCOORD_0']) if 'TEXCOORD_0' in p['attributes'] else None
   if mi not in target_meshes:
    uv.update(tag)
    uv.update(b'present' if actual_uv is not None else b'none')
   for j in range(0,len(idx),3):
    a,b,c=idx[j:j+3]
    if mi in target_meshes:
     cr=cross(sub(pos[b],pos[a]),sub(pos[c],pos[a]))
     if sum(x*x for x in cr)<1e-15:
      removed+=1
      continue
    for v in (a,b,c):
     geo.update(struct.pack('<6f',*pos[v],*normal[v]))
     if mi not in target_meshes and actual_uv is not None:uv.update(struct.pack('<2f',*actual_uv[v]))
    count+=1
   triangles+=len(idx)//3
 binding={k:d[k] for k in ('nodes','materials','scene','scenes')};binding['mesh_primitives']=[(m['name'],[p['material'] for p in m['primitives']]) for m in d['meshes']]
 return {'geometry':geo.hexdigest(),'untouched_uv':uv.hexdigest(),'bindings':hashlib.sha256(json.dumps(binding,sort_keys=True,separators=(',',':')).encode()).hexdigest(),'meaningful':count,'removed':removed,'total':triangles,'sha256':hashlib.sha256(data).hexdigest()}

# Captured independently at the verified stage-34 parent before modification.
REFERENCE = {'plant_large': {'geometry': 'edfa072ac1d42ffa74bcc6bbd9da42b69e2f6bb1f8dbf03209e5282908e941b9',
                 'untouched_uv': '1aad758e5ab6cd58694818801e893cadba197845b63720c5b34ea2171413acb7',
                 'bindings': 'e95353051937d549e7bcb69efe655a59b72146b0ee07e600ea72e7a52e77f5f5',
                 'meaningful': 6540,
                 'removed': 784,
                 'total': 7324,
                 'sha256': 'a228f1fac64d5159a09b0f74a32d1e7f72388917fcb7fa0d0ca8462b87e31259'},
 'garden_tree': {'geometry': '6433bc22e2ed5c9e4bb514defc451d26941a2449222e201f9df3d6a051422256',
                 'untouched_uv': 'e2991b8356728bc99f9a415ef2677732a33635d8dbc5b388b67b70af10dd67dd',
                 'bindings': 'ffa5b84523f252ab3e971f588800f918599a4f3197979d1082cc6307b982b1d3',
                 'meaningful': 6540,
                 'removed': 784,
                 'total': 7324,
                 'sha256': '9b38ffeab96f64427fcb73e3ed1f3769774305c455514aa177c06e93c56d1d1b'},
 'garden': {'geometry': 'f6f67d3d25ffed1978b9ae5e9ef6dd84d43448e3f0fd7b7df220a6ccd2bbddbb',
            'untouched_uv': 'bd1aaefbea64239ed0b05fccf0b03d95067668ee3b8e803be27da038443fb360',
            'bindings': '2712809aec5d67bc65c393e4516b45aee55b7ca2fed43bbd70d0082ba733ac8e',
            'meaningful': 11236,
            'removed': 280,
            'total': 11516,
            'sha256': 'de503db29053c1dedfeac1092f5af5a349680069bf97b5c563ee831f01cdbec6'},
 'dining_props': {'geometry': '71aabdffc2ed058708fc66c1394cf8ae51867f2417f7f610cbe818b9d3634149',
                  'untouched_uv': '842b358cd282454805a55565b88e843a4eabe45bd4084e9492dc7888ff8492dd',
                  'bindings': '8b68784357aec98a918f0e5c4b78039707b8717ed3522d125b1bfc4deac60566',
                  'meaningful': 7244,
                  'removed': 48,
                  'total': 7292,
                  'sha256': '570a2ab11ef9ee94aef6f2e0c89f156cd65d790db2286c208b5c65f753ac6f19'}}

def load_tool(name):
    path=ROOT/"tools/art"/(name+".py")
    spec=importlib.util.spec_from_file_location(name,path)
    mod=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod

class VillaLeafAssetTests(unittest.TestCase):
    def test_every_meaningful_corner_and_binding_unchanged(self):
        for name,old in REFERENCE.items():
            with self.subTest(asset=name):
                result=fingerprints(name,(DIRECTORY/(name+".gltf")).read_bytes())
                for key in ("geometry","untouched_uv","bindings","meaningful"):
                    self.assertEqual(result[key],old[key])
                self.assertEqual(result["removed"],0)
                self.assertEqual(result["total"],old["total"]-old["removed"])

    def test_manifest_records_only_known_leaf_components(self):
        manifest=json.loads((DIRECTORY/"manifest.json").read_text(encoding="utf-8"))
        rows={row["id"]:row for row in manifest["assets"]}
        record=manifest["leaf_uv_finish"]
        tool=ROOT/record["tool"]
        self.assertEqual(hashlib.sha256(tool.read_bytes()).hexdigest(),record["tool_sha256"])
        self.assertEqual(set(record["assets"]),set(REFERENCE))
        count=removed=0
        for name,old in REFERENCE.items():
            data=(DIRECTORY/(name+".gltf")).read_bytes()
            row=rows[name];r=record["assets"][name]
            self.assertEqual(r["from_sha256"],old["sha256"])
            self.assertEqual(r["to_sha256"],hashlib.sha256(data).hexdigest())
            self.assertEqual(row["sha256"],r["to_sha256"])
            self.assertEqual(row["bytes"],len(data))
            self.assertEqual(row["triangles"],old["meaningful"])
            for mesh in r["meshes"].values():
                count+=mesh["leaves"];removed+=mesh["removed_zero_area"]
                self.assertEqual(mesh["removed_zero_area"],mesh["leaves"]*4)
        self.assertEqual((count,removed),(474,1896))

    def test_uv_charts_and_repair_idempotence(self):
        repair=load_tool("repair_villa_leaf_uv")
        for asset,targets in repair.TARGETS.items():
            data=(DIRECTORY/(asset+".gltf")).read_bytes()
            after,_=repair.patch(data,asset)
            self.assertEqual(after,data)
            d=json.loads(data);buf=base64.b64decode(d["buffers"][0]["uri"].split(",",1)[1])
            for name,n in targets.items():
                node=next(node for node in d["nodes"] if node.get("name")==asset+"__"+name)
                primitive,=d["meshes"][node["mesh"]]["primitives"]
                uv=repair.access(d,buf,primitive["attributes"]["TEXCOORD_0"])
                expected=Counter()
                for ring in range(9):
                    if ring in (0,8):expected[(.5,1-ring/8)]=3*n
                    else:
                        for u in (0,.5,1):expected[(u,1-ring/8)]=n
                self.assertEqual(Counter(uv),expected)
        with self.assertRaises(ValueError):
            repair.patch((DIRECTORY/"dining_props.gltf").read_bytes(),"garden")

    def test_original_pbr_maps_rebuild_with_valid_channels(self):
        baker=load_tool("build_villa_leaf_finish")
        for filename,generated in baker.bake().items():
            with self.subTest(map=filename):
                saved=Image.open(FINISH/filename)
                self.assertEqual(saved.size,(256,512))
                self.assertTrue(np.array_equal(np.asarray(generated),np.asarray(saved)))
        normal=np.asarray(Image.open(FINISH/"leaf_normal.png"),dtype=np.float64)*2/255-1
        self.assertGreater(normal[...,2].min(),.94)
        self.assertLess(np.abs(np.linalg.norm(normal,axis=-1)-1).max(),.015)
        self.assertGreater(np.std(normal[...,0])+.01*np.std(normal[...,1]),.01)
        rough=np.asarray(Image.open(FINISH/"leaf_roughness.png"),dtype=np.float64)/255
        self.assertGreaterEqual(rough.min(),.47)
        self.assertLessEqual(rough.max(),.73)
        self.assertGreater(rough.max()-rough.min(),.08)
        albedo=np.asarray(Image.open(FINISH/"leaf_albedo.png"),dtype=np.float64)/255
        self.assertGreater(albedo[:,127,0].mean()-albedo[:,0,0].mean(),.045)

if __name__=="__main__":
    unittest.main()
