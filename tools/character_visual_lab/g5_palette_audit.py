"""Read actual original material channels and estimate a matching clothing color.
Input-level reference only: no lighting/renderer/pose estimates.
"""
import argparse,base64,hashlib,io,json
from pathlib import Path
from PIL import Image
import numpy as np

def linear(x):return np.where(x<=.04045,x/12.92,((x+.055)/1.055)**2.4)
def srgb(x):return np.where(x<=.0031308,x*12.92,1.055*np.maximum(x,0)**(1/2.4)-.055)
def derive(shirt,tiles):
    source=shirt.read_bytes()
    j=json.loads(source)
    t=j["materials"][0]["pbrMetallicRoughness"]["baseColorTexture"]["index"]
    v=j["bufferViews"][j["images"][j["textures"][t]["source"]]["bufferView"]]
    b=base64.b64decode(j["buffers"][0]["uri"].split(",",1)[1]);start=v.get("byteOffset",0)
    original=b[start:start+v["byteLength"]]
    base=np.asarray(Image.open(io.BytesIO(original)).convert("RGB"),dtype=float)/255
    doc=json.loads(tiles.read_bytes())
    fabric=base64.b64decode(doc["textures_png_base64"]["fabric_detail"])
    data=np.asarray(Image.open(io.BytesIO(fabric)).convert("RGB"),dtype=float)/255
    mult=(.80+.40*data[:,:,0])*(.94+.12*data[:,:,2])
    base_linear=linear(base).mean((0,1))
    shader_default=np.array([.29,.34,.30])
    current=linear(shader_default)*mult.mean()
    matched=srgb(base_linear/mult.mean())
    result={"reference_kind":"non-cuff, uniformly sampled packed material input only; not native rendering or spatial UV weighting","source_shirt_sha256":hashlib.sha256(source).hexdigest(),"source_shirt_texture_sha256":hashlib.sha256(original).hexdigest(),"source_tiles_sha256":hashlib.sha256(tiles.read_bytes()).hexdigest(),"fabric_detail_sha256":hashlib.sha256(fabric).hexdigest(),"source_srgb_mean":base.mean((0,1)).tolist(),"source_linear_mean":base_linear.tolist(),"fabric_albedo_multiplier_mean":float(mult.mean()),"old_shader_default_srgb":shader_default.tolist(),"old_estimated_output_linear":current.tolist(),"old_estimated_output_srgb":srgb(current).tolist(),"matched_input_srgb":matched.tolist(),"matched_input_rounded":[round(float(v),6) for v in matched],"matched_estimated_output_linear":(linear(matched)*mult.mean()).tolist(),"old_linear_mean_abs_error":float(np.abs(current-base_linear).mean())}
    return result
if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("--shirt",type=Path,required=True);p.add_argument("--tiles",type=Path,required=True);p.add_argument("--out",type=Path,required=True);p.add_argument("--export-tiles",action="store_true")
    a=p.parse_args();a.out.parent.mkdir(parents=True,exist_ok=True);a.out.write_text(json.dumps(derive(a.shirt,a.tiles),indent=2))
    if a.export_tiles:
        doc=json.loads(a.tiles.read_bytes())
        for name in ("fabric_detail","fabric_normal"):
            (a.out.parent/(name+".png")).write_bytes(base64.b64decode(doc["textures_png_base64"][name]))
