"""Check visible geometry and actual printed material in the five *native* framed-art GLBs.
Arguments: earlier original-art directory, current export directory, original atlas.
"""
import argparse
import hashlib
import io
import json
import struct
from pathlib import Path
from PIL import Image, ImageChops, ImageStat

ROOMS = ("dining", "entry", "gallery", "upper", "upper_gallery")


def inspect(file):
    raw = file.read_bytes()
    if raw[:4] != b"glTF" or struct.unpack_from("<I", raw, 4)[0] != 2:
        raise ValueError("expected glTF 2: "+str(file))
    length, = struct.unpack_from("<I", raw, 12)
    data = json.loads(raw[20:20+length])
    buf = raw[28+length:]

    def acc(index):
        a = data["accessors"][index]
        v = data["bufferViews"][a["bufferView"]]
        w = {"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[a["type"]] * {5121:1,5123:2,5125:4,5126:4}[a["componentType"]]
        start = v.get("byteOffset",0) + a.get("byteOffset",0); stride = v.get("byteStride",w)
        return b"".join(buf[o:o+w] for o in range(start,start+a["count"]*stride,stride))

    images = []
    for im in data["images"]:
        view = data["bufferViews"][im["bufferView"]]
        o = view.get("byteOffset",0)
        images.append(buf[o:o+view["byteLength"]])
    parts = {}
    for node in data["nodes"]:
        if "mesh" not in node: continue
        prim, = data["meshes"][node["mesh"]]["primitives"]
        mat = data["materials"][prim["material"]]
        part = (acc(prim["indices"]),
                tuple((k,acc(i)) for k,i in sorted(prim["attributes"].items())),
                {k:v for k,v in node.items() if k not in {"mesh","name"}},
                data["accessors"][prim["indices"]]["count"]//3)
        parts[node["name"].split("__")[-1]] = (part, mat)
    return parts, images, data["textures"], data["samplers"]


def check(before, after, atlas):
    art = Image.open(atlas).convert("RGB")
    assert art.size == (1536,904)
    unique_atlases=set(); total_saved=0; errors=[]
    for cell,room in enumerate(ROOMS,-1):
        old, oi, _, _ = inspect(before/(room+".glb")); new, ni, textures, samplers=inspect(after/(room+".glb"))
        assert set(old)=={"VL_Walnut","VL_Paper","VL_Ink","VL_Clay","VL_Brass"}
        assert old["VL_Walnut"]==new["VL_Walnut"] and old["VL_Paper"][0]==new["VL_Paper"][0], (room,"mesh/wood drift")
        assert all(b in ni for b in oi), (room,"underlying wood texture changed")
        old_count=sum(piece[0][-1] for piece in old.values()); new_count=sum(piece[0][-1] for piece in new.values())
        assert old_count==5492
        if room=="dining":
            assert old==new and oi==ni, "unchanged original relief"
            continue
        assert set(new)=={"VL_Paper","VL_Walnut"} and new_count==376
        total_saved += old_count-new_count
        mat=new["VL_Paper"][1]; pbr=mat["pbrMetallicRoughness"]
        assert pbr["metallicFactor"]==0 and pbr["roughnessFactor"]>=.88
        info=pbr["baseColorTexture"]
        trans=info["extensions"]["KHR_texture_transform"]
        assert len(trans["scale"])==2 and trans["scale"][0]<0<trans["scale"][1]
        for x,y in [(-.823,-.483),(-.823,.483),(.823,-.483),(.823,.483)]:
            u=x*trans["scale"][0]+trans["offset"][0]
            v=(1-y)*trans["scale"][1]+trans["offset"][1]
            cx,cy=(cell%2)*.5,(cell//2)*.5
            assert cx<=u<=cx+.5 and cy<=v<=cy+.5
            assert ((u-cx)>.47 if x<0 else (u-cx)<.03) and ((v-cy)>.47 if y<0 else (v-cy)<.03)
        texture=textures[info["index"]]
        sampler=samplers[texture["sampler"]]
        assert sampler=={"magFilter":9729,"minFilter":9987,"wrapS":33071,"wrapT":33071}, "expected clamped linear mip filtering"
        embedded=ni[texture["source"]]
        unique_atlases.add(hashlib.sha256(embedded).hexdigest())
        native=Image.open(io.BytesIO(embedded)).convert("RGB")
        assert native.size==art.size
        err=sum(ImageStat.Stat(ImageChops.difference(native,art)).mean)/3
        assert err<7, (room,"art source mismatch",err)
        errors.append(err)
    assert len(unique_atlases)==1 and total_saved==20464
    print(f"Five native artworks. Original dining relief and source wood retained; "
          f"four correctly oriented opaque prints, one embedded atlas, RGB MAE {max(errors):.2f}/255. "
          f"Visible triangles 27460 -> 6996 (-{total_saved}); no frame-time claim.")


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    for arg in ("before","after","atlas"):parser.add_argument(arg,type=Path)
    args=parser.parse_args()
    check(args.before,args.after,args.atlas)
