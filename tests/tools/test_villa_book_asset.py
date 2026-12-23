"""Independent stage-36 indexed triangle-corner fingerprints (not a visual test)."""
from pathlib import Path
import base64,hashlib,json,struct,sys,unittest
from PIL import Image
import numpy as np
ROOT=Path(__file__).resolve().parents[2];sys.path.insert(0,str(ROOT/"tools/art"))
from repair_villa_leaf_uv import access
from villa_book_layout import BOOKS,SERIES,CHARTS
from build_villa_book_finish import draw_tile

# Indexed POSITION/NORMAL of every triangle, including the unchanged controls;
# second hash includes UV of every non-target surface + transforms/material slots.
REF = {'bookcase': ('adba1b484fcf49149ed271d00e1975f6ff3467c0c2a13b9347f3594b1136d2cf', 'd9df0766e1061c51f422b18be10901f72ec33865d5c3308095a82aedf9529d53'), 'sideboard': ('4ebca80786577b84d5e9d7883c4f5c1afb958307d2620569ea2fc71671b904cd', '912b656334d00d39298c44bb34fa675dee6917a090a27d682459804dfdcd15de'), 'media_console': ('fff3c65bb929555beaa628f6e9bb1189602fcbea86edf0112281612136393e70', '8376f68a400561ab5eea2cd82013211fc2b0a39e10af7c5d8131c93df077d10d')}
def fingerprint(p):
    d=json.loads(p.read_bytes());buf=base64.b64decode(d["buffers"][0]["uri"].split(",")[1]);geo=hashlib.sha256();controls=hashlib.sha256()
    controls.update(json.dumps([d["nodes"],d["materials"]],sort_keys=True).encode())
    for n in d["nodes"]:
        prim,=d["meshes"][n["mesh"]]["primitives"];att=prim["attributes"]
        values={k:access(d,buf,v) for k,v in att.items()}; idx=[i for i, in access(d,buf,prim["indices"])]
        for i in idx:
            geo.update(struct.pack("<6f",*values["POSITION"][i],*values["NORMAL"][i]))
            if n.get("extras",{}).get("material_binding") not in SERIES:
                controls.update(struct.pack("<2f",*values["TEXCOORD_0"][i]))
    return geo.hexdigest(),controls.hexdigest()
class Bindings(unittest.TestCase):
    def test_geometry_normals_transforms_untargeted_uv_exact(self):
        for a in BOOKS:self.assertEqual(fingerprint(ROOT/f"assets/environment/villa_living/{a}.gltf"),REF[a],a)
    def test_both_outer_covers_read_left_to_right(self):
        # In glTF Y-up space the viewer's right points towards -Z at the
        # +X board and +Z at the -X board. Check actual shipped face corners,
        # not the code which authored them. Mirroring the title must fail.
        for key,count in BOOKS.items():
            d=json.loads((ROOT/f"assets/environment/villa_living/{key}.gltf").read_bytes())
            buf=base64.b64decode(d["buffers"][0]["uri"].split(",")[1])
            seen=[0,0]
            for n in d["nodes"]:
                if n.get("extras",{}).get("material_binding") not in SERIES:continue
                prim,=d["meshes"][n["mesh"]]["primitives"];att=prim["attributes"]
                points=np.array(access(d,buf,att["POSITION"]));uv=np.array(access(d,buf,att["TEXCOORD_0"]))
                for row in np.array(access(d,buf,prim["indices"])).reshape(-1,3):
                    tri=points[row];edge1,edge2=tri[1:]-tri[0];normal=np.cross(edge1,edge2)
                    if abs(normal[0])<.01 or max(abs(normal[1:]))>1e-6:continue
                    sign=1 if normal[0]>0 else -1
                    # Select widest span to avoid a vertical corner pair.
                    top=int(np.argmax(tri[:,2]));bottom=int(np.argmin(tri[:,2]))
                    self.assertGreater((uv[row[bottom],0]-uv[row[top],0])*sign,.1)
                    seen[int(sign>0)]+=1
            self.assertEqual(seen,[count*2,count*2])
    def test_source_receipt_and_books_in_placed_layout(self):
        folder=ROOT/"assets/environment/villa_living";manifest=json.loads((folder/"manifest.json").read_bytes());rows={r["id"]:r for r in manifest["assets"]};spec=json.loads((ROOT/"data/levels/villa_living_wing.json").read_bytes())
        count=0
        for key,n in BOOKS.items():
            p=folder/(key+".gltf");row=manifest["clothbound_books"][key]
            self.assertEqual(sum(row["books"].values()),n)
            self.assertEqual(row["after"],hashlib.sha256(p.read_bytes()).hexdigest())
            self.assertEqual(rows[key]["sha256"],row["after"]);self.assertNotEqual(row["before"],row["after"])
            count+=n*sum(e["asset"]==key for e in spec["instances"])
        self.assertGreaterEqual(count,42)
    def test_all_charts_are_isolated_with_bled_gutters(self):
        for s in range(4):
            c,f=draw_tile(s)
            for l,t,r,b in CHARTS.values():
                for a in (c,f):
                    self.assertTrue(np.array_equal(a[t:b,l-6],a[t:b,l]))
                    self.assertTrue(np.array_equal(a[t-6,l:r],a[t,l:r]))
                self.assertTrue(np.all(f[t:b,l:r,0]==255))
            l,t,r,b=CHARTS["ends"];self.assertGreater(c[(t+b)//2,l+8:r-8,0].mean(),190)
            self.assertEqual(f[(t+b)//2,l+8:r-8,2].max(),0)
            l,t,r,b=CHARTS["spine"]
            self.assertGreater(c[t:b,l:r,0].std(),10)
            self.assertLess(np.count_nonzero(f[t:b,l:r,2])/((r-l)*(b-t)),.16)
    def test_shipped_packed_data_matches_generated(self):
        folder=ROOT/"assets/environment/villa_books"
        colors,orm=zip(*(draw_tile(i) for i in range(4)))
        def join(p):return np.vstack((np.hstack(p[:2]),np.hstack(p[2:])))
        packed=np.array(Image.fromarray(join(orm)).resize((512,512),Image.Resampling.BOX))
        self.assertTrue(np.array_equal(packed,np.asarray(Image.open(folder/"bindings_orm.png"))))
        expected=join(colors).astype(float); actual=np.array(Image.open(folder/"bindings_color.jpg"),dtype=float)
        self.assertAlmostEqual(np.abs(actual-expected).mean(),0,delta=3.)
if __name__=="__main__":unittest.main()
