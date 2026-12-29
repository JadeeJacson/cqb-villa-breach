"""Keep the UV-only retrofit honest against the previous real asset geometry."""
import base64
import hashlib
import importlib.util
import json
from pathlib import Path
import struct
import unittest

ROOT = Path(__file__).resolve().parents[2]
DIRECTORY = ROOT / "assets/environment/villa_living"
TOOL = ROOT / "tools/art/repair_villa_lathe_uv.py"
spec = importlib.util.spec_from_file_location("repair_villa_lathe_uv", TOOL)
repair = importlib.util.module_from_spec(spec)
spec.loader.exec_module(repair)

# The full per-corner POSITION+NORMAL bytes, mesh/triangle order, node data,
# and unaffected UVs of the three original assets at the stage-33 checkpoint.
REFERENCE = {
    "coffee_table": (
        "0b213b570743b3cfee1a9db29129087e7f659f32477f0a1852d34333994fefdd",
        "b6bf87758b2e2fc1c7cdea83ad9c84861d039bda518c321e4acaa25e00de6b6e",
        1876,
        "fa07f9933a003273e1731d0f12fc17f545a7af63df1f649b0d21a7e9a8185ba5",
        {"StoneTop.002/0":"c879d7d23fa2ab40ea721f8c9fe996cdef8dd6f41a2864e0f68296511358a173"},
    ),
    "side_table": (
        "7f864a6a7d1d80cf03943dca21e4f644cd29d91d127c80892b699c375c9f56a4",
        "d4487249c3b73c77f6a5178229c5dbb18d93d814ae03a8347cce7feba78c0a10",
        952,
        "e6d9654ae4880a3b7a20fa7d0deb1aa0aa6ed78fa211ccb6f7aab6b3a7476fc2",
        {"CeramicCup.001/0":"833ce4474ac2994b5659edd60fcdc147f9401c1183e11ed780da7a9c5b713ba4"},
    ),
    "floor_lamp": (
        "7614ae38c34ad5d4c6454a09c6d81d17997ef78a638283e3d7ca52df279a62f0",
        "311b8c4f7ae496f9e25f4c80a1845b4e5647aaf911460328b2c6e3281520b77a",
        1040,
        "63bc512f80fcaae4c71669d2834823b64d16135385867d34e2710d5366c4f8d7",
        {"WeightedBase.001/0":"4a372e2a8316eec14d67088c2c11f568962f1a3aefe91a35e9eb3fc3c3e7f307",
         "Cylinder.411/0":"c629796c8c140021114b48e6049b9aa55e34561e55e437f7f53fd0c30c88d6d4",
         "Bulb.001/0":"ec618a96d00e410f4029e0dc548f57e169c653a1f741801e7fa60f7837e7e65b"},
    ),
}
FMT={5121:"B",5123:"H",5125:"I",5126:"f"}
NUM={"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}

def fingerprints(data):
    d=json.loads(data)
    buf=base64.b64decode(d["buffers"][0]["uri"].split(",",1)[1])
    def get(aid):
        a=d["accessors"][aid];view=d["bufferViews"][a["bufferView"]]
        fmt="<"+FMT[a["componentType"]]*NUM[a["type"]]
        size=struct.calcsize(fmt)
        start=view.get("byteOffset",0)+a.get("byteOffset",0)
        return [struct.unpack_from(fmt,buf,start+i*view.get("byteStride",size)) for i in range(a["count"])]
    geo=hashlib.sha256();uv={};triangles=0
    for m in d["meshes"]:
        for i,p in enumerate(m["primitives"]):
            tag=f"{m['name']}/{i}"
            pos=get(p["attributes"]["POSITION"]);nor=get(p["attributes"]["NORMAL"])
            u=get(p["attributes"]["TEXCOORD_0"]);idx=[v[0] for v in get(p["indices"])]
            h=hashlib.sha256();geo.update(tag.encode()+b"\0")
            for v in idx:
                geo.update(struct.pack("<6f",*pos[v],*nor[v]))
                h.update(struct.pack("<2f",*u[v]))
            uv[tag]=h.hexdigest()
            triangles+=len(idx)//3
    binding={k:d[k] for k in ("nodes","materials","scene","scenes")}
    binding["mesh_primitives"]=[(m["name"],[p["material"] for p in m["primitives"]]) for m in d["meshes"]]
    bind=hashlib.sha256(json.dumps(binding,sort_keys=True,separators=(",",":")).encode()).hexdigest()
    return geo.hexdigest(),bind,triangles,uv

class VillaLatheUVAssetTests(unittest.TestCase):
    def test_geometry_and_bindings_unchanged(self):
        for name,(geometry,bindings,triangles,_,uv) in REFERENCE.items():
            with self.subTest(asset=name):
                data=(DIRECTORY/(name+".gltf")).read_bytes()
                a,b,c,tex=fingerprints(data)
                self.assertEqual((a,b,c),(geometry,bindings,triangles))
                for mesh,digest in uv.items():
                    self.assertEqual(tex[mesh],digest,mesh)

    def test_asset_manifest_records_the_selective_postprocess(self):
        manifest=json.loads((DIRECTORY/"manifest.json").read_text(encoding="utf-8"))
        rows={r["id"]:r for r in manifest["assets"]}
        record=manifest["lathe_uv_repair"]
        self.assertEqual(record["tool_sha256"],hashlib.sha256(TOOL.read_bytes()).hexdigest())
        self.assertEqual(set(record["assets"]),set(REFERENCE))
        facets=seams=added=0
        for name,(_,_,tris,original,_) in REFERENCE.items():
            with self.subTest(asset=name):
                data=(DIRECTORY/(name+".gltf")).read_bytes()
                r=record["assets"][name]
                self.assertEqual(r["from_sha256"],original)
                self.assertEqual(r["to_sha256"],hashlib.sha256(data).hexdigest())
                self.assertEqual(rows[name]["sha256"],r["to_sha256"])
                self.assertEqual(rows[name]["bytes"],len(data))
                self.assertEqual(rows[name]["triangles"],tris)
                for info in r["meshes"].values():
                    self.assertEqual(info["collapsed_after"],0)
                    facets+=info["caps_repaired"]
                    seams+=info["seams_repaired"]
                    added+=info["extra_vertices"]
        self.assertEqual((facets,seams,added),(240,38,24))

    def test_repair_is_idempotent_and_rejects_an_unexpected_asset(self):
        for name in REFERENCE:
            with self.subTest(asset=name):
                data=(DIRECTORY/(name+".gltf")).read_bytes()
                output,report=repair.patch(data,name)
                self.assertEqual(output,data)
                self.assertTrue(all(r["caps_repaired"]==0 and r["seams_repaired"]==0 and r["collapsed_after"]==0
                                    for r in report.values()))
        # Mismatched prototype must not be silently processed.
        with self.assertRaises(ValueError):
            repair.patch((DIRECTORY/"side_table.gltf").read_bytes(),"coffee_table")

if __name__=="__main__":
    unittest.main()
