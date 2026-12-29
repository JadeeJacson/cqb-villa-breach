"""Update the three shipped merged book prototypes, not the historical .blend.
Reuses the exact source vertices/normals, splitting only at new UV seams.
Byte-for-byte verifies old fingerprints, failing closed on changed topology.
"""
from pathlib import Path
import argparse,base64,hashlib,json,struct
from repair_villa_leaf_uv import access,cross,sub
from villa_book_layout import BOOKS,SERIES,atlas

ROOT=Path(__file__).resolve().parents[2]/"assets/environment/villa_living"
SHA=lambda b:hashlib.sha256(b).hexdigest()

def patch(raw,asset):
    doc=json.loads(raw); b=doc["buffers"][0]; prefix,src=b["uri"].split(",")
    buf=base64.b64decode(src); replacements={}; counts={}
    def rewrite(i,values,fmt):
        a=doc["accessors"][i]; vi=a["bufferView"]; v=doc["bufferViews"][vi]
        if a.get("byteOffset",0) or v.get("byteStride",struct.calcsize(fmt))!=struct.calcsize(fmt) or vi in replacements:
            raise ValueError("unexpected shared/interleaved data")
        replacements[vi]=b"".join(struct.pack(fmt,*x) for x in values)
        a["count"]=len(values)
        if "min" in a:a["min"]=[min(t) for t in zip(*values)]
        if "max" in a:a["max"]=[max(t) for t in zip(*values)]
    for n in doc["nodes"]:
        material=n.get("extras",{}).get("material_binding")
        if material not in SERIES:continue
        assert n['name']==asset+"__"+material and n["extras"]["source_id"].startswith("Book_")
        prim,=doc["meshes"][n["mesh"]]["primitives"]; at=prim["attributes"]; ii=prim["indices"]
        assert set(at)=={"POSITION","TEXCOORD_0","NORMAL"} and doc["materials"][prim["material"]]["name"]==material
        pos=access(doc,buf,at["POSITION"]); norm=access(doc,buf,at["NORMAL"])
        ind=[i for i, in access(doc,buf,ii)]; assert len(pos)%144==0 and len(ind)==len(pos)//144*188*3
        count=len(pos)//144; series=SERIES.index(material)
        xyz=[]; normal=[]; tex=[]; indices=[]; remap={}
        for book in range(count):
            start=book*144; points=pos[start:start+144]; lo=[min(a) for a in zip(*points)]
            ext=[max(a)-v for a,v in zip(zip(*points),lo)]
            if not (.027<ext[0]<.053 and .22<ext[1]<.32 and .169<ext[2]<.171):
                raise ValueError("not an authored upright book")
            rows=ind[book*564:(book+1)*564]
            assert min(rows)>=start and max(rows)<start+144
            for off in range(0,len(rows),3):
                tri=rows[off:off+3];a,bp,c=[pos[i] for i in tri];face=cross(sub(bp,a),sub(c,a))
                if max(map(abs,face))<1e-13:raise ValueError("degenerate source triangle")
                for i in tri:
                    uv=atlas(series,face,[(pos[i][k]-lo[k])/ext[k] for k in range(3)])
                    key=(i,uv)
                    if key not in remap:
                        remap[key]=len(xyz);xyz.append(pos[i]);normal.append(norm[i]);tex.append(uv)
                    indices.append((remap[key],))
        rewrite(at["POSITION"],xyz,"<3f");rewrite(at["NORMAL"],normal,"<3f")
        rewrite(at["TEXCOORD_0"],tex,"<2f")
        assert doc["accessors"][ii]["componentType"]==5123
        rewrite(ii,indices,"<H");counts[material]=count
    assert sum(counts.values())==BOOKS[asset] and set(counts)==set(SERIES)
    out=bytearray()
    for i,v in sorted(enumerate(doc["bufferViews"]),key=lambda item:item[1].get("byteOffset",0)):
        assert v["buffer"]==0
        off=v.get("byteOffset",0); data=replacements.get(i,buf[off:off+v["byteLength"]])
        out.extend(bytes(-len(out)%4));v["byteOffset"]=len(out);v["byteLength"]=len(data);out.extend(data)
    b["uri"]=prefix+","+base64.b64encode(out).decode("ascii");b["byteLength"]=len(out)
    return json.dumps(doc,ensure_ascii=False,separators=(",",":")).encode()+b"\n",counts

def apply(root):
    mf=root/"manifest.json";doc=json.loads(mf.read_bytes()); prior=doc.get("clothbound_books",{}); rows={r["id"]:r for r in doc["assets"]}; receipt={}; changes=[]
    for name in BOOKS:
        p=root/(name+".gltf");raw=p.read_bytes();row=rows[name]
        if len(raw)!=row["bytes"] or SHA(raw)!=row["sha256"]:raise ValueError(str(p)+": fingerprint mismatch")
        if prior:
            if SHA(raw)!=prior[name]["after"]:raise ValueError("changed binding asset")
            continue
        output,counts=patch(raw,name);receipt[name]={"before":SHA(raw),"after":SHA(output),"books":counts};changes.append((p,output))
        row.update(bytes=len(output),sha256=SHA(output))
    if not prior:
        doc["clothbound_books"]=receipt
        # Preserve the hashes recorded for the original full .blend export. A
        # subsequent authoring-source audit checks the current box UV authoring.
        doc.setdefault("full_export_source_sha256", dict(doc["source_sha256"]))
        # The parent already includes the reviewed 0924735 Windows UTF-8 fix.
        # The only edit to the historical texture prep is read_text(encoding="utf-8").
        # Do not silently accept another change or rewrite the historical hash.
        prep="tools/art/prepare_villa_textures.py"
        current=SHA(Path(__file__).with_name("prepare_villa_textures.py").read_bytes())
        if doc["source_sha256"][prep]!="54e5c2ccd43ac8b914b3d3335663ca2d64fd86794edc14fb9aece36e6fd8a612" or current!="d6809c95e876b0c1f6ed3b88efbf140c3dc05c2c807368ff9989330790b98ff7":
            raise ValueError("unexpected texture authoring source")
        doc["source_sha256"][prep]=current
        for name in ("build_villa_living.py","villa_book_layout.py"):
            doc["source_sha256"]["tools/art/"+name]=SHA(Path(__file__).with_name(name).read_bytes())
        for p,output in changes:p.write_bytes(output)
        mf.write_text(json.dumps(doc,ensure_ascii=False,indent=2)+"\n")
    return prior or receipt
if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument("--directory",type=Path,default=ROOT)
    print(json.dumps(apply(parser.parse_args().directory),indent=2))
